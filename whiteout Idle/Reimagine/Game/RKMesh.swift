//
//  RKMesh.swift
//  whiteout Idle
//
//  Bridges the procedural kit to RealityKit: meshes from the kit's raw geometry
//  and textures built from pixel buffers, plus the shared material library.
//

import UIKit
import RealityKit
import CoreGraphics
import Metal
import simd

// MARK: - Meshes

enum RKMesh {
    /// Plain mesh: it takes a material's constant colour or texture.
    static func resource(positions: [V3], normals: [V3], indices: [UInt32],
                         uvs: [V2]? = nil, name: String = "mesh") throws -> MeshResource {
        var d = MeshDescriptor(name: name)
        d.positions = MeshBuffers.Positions(positions)
        d.normals = MeshBuffers.Normals(normals)
        if let uvs { d.textureCoordinates = MeshBuffers.TextureCoordinates(uvs) }
        d.primitives = .triangles(indices)
        return try MeshResource.generate(from: [d])
    }

    static func resource(_ raw: RawMesh, name: String = "mesh") throws -> MeshResource {
        try resource(positions: raw.p, normals: raw.n, indices: raw.i, name: name)
    }

    static func model(_ mesh: MeshResource, _ material: any Material) -> ModelEntity {
        ModelEntity(mesh: mesh, materials: [material])
    }
}

// MARK: - Textures

enum RKTex {
    @inline(__always) private static func byte(_ v: Float) -> UInt8 {
        UInt8(clampf(v, 0, 1) * 255 + 0.5)
    }

    /// 8-bit sRGB image. `fill(x, y)` returns linear RGBA; y = 0 is the top row.
    static func image(width: Int, height: Int, fill: (Int, Int) -> V4) -> CGImage? {
        var px = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let c = fill(x, y)
                let a = clampf(c.w, 0, 1)
                let o = (y * width + x) * 4
                px[o] = byte(linearToSRGB(clampf(c.x, 0, 1)) * a)
                px[o + 1] = byte(linearToSRGB(clampf(c.y, 0, 1)) * a)
                px[o + 2] = byte(linearToSRGB(clampf(c.z, 0, 1)) * a)
                px[o + 3] = byte(a)
            }
        }
        return image(from: px, width: width, height: height)
    }

    /// sRGB-encoded RGBA8 bytes, premultiplied, row 0 at the top.
    static func image(from px: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false,
                       intent: .defaultIntent)
    }

    @MainActor
    static func texture(_ image: CGImage?, mipmaps: Bool = true) -> TextureResource? {
        guard let image else { return nil }
        return try? TextureResource(
            image: image, withName: nil,
            options: .init(semantic: .color, mipmapsMode: mipmaps ? .allocateAndGenerateAll : .none))
    }
}

// MARK: - Materials

enum RKMat {
    /// The haze the lit surfaces are seen through (see `RKStage.haze`). nil draws none.
    static var haze: CustomMaterial.SurfaceShader?

    /// `m` with the current haze applied. A custom surface shader replaces a surface's
    /// shading unless it keeps it, so the shader only mixes the shaded colour.
    static func hazed(_ m: PhysicallyBasedMaterial) -> any Material {
        guard let haze, let c = try? CustomMaterial(from: m, surfaceShader: haze) else { return m }
        return c
    }

    /// Bilinear, clamped, no mipmaps: for atlases whose texels are addressed
    /// exactly (the kit's vertex-colour atlas) and must not bleed.
    static let atlasSampler: MTLSamplerDescriptor = {
        let s = MTLSamplerDescriptor()
        s.sAddressMode = .clampToEdge
        s.tAddressMode = .clampToEdge
        s.minFilter = .linear
        s.magFilter = .linear
        s.mipFilter = .notMipmapped
        return s
    }()

    /// Matte painted surface: the storyboard's default look.
    static func matte(_ color: UIColor = .white, texture: TextureResource? = nil) -> any Material {
        return hazed(base(color, texture: texture))
    }

    private static func base(_ color: UIColor, texture: TextureResource? = nil) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: color, texture: texture.map { MaterialParameters.Texture($0) })
        m.roughness = .init(floatLiteral: 0.92)
        m.metallic = .init(floatLiteral: 0)
        return m
    }

    /// Steel and wet ice.
    static func satin(_ color: UIColor = .white) -> any Material {
        var m = base(color)
        m.roughness = .init(floatLiteral: 0.42)
        return hazed(m)
    }

    /// Self-lit surface: windows, lamps, embers.
    static func glow(_ color: UIColor, _ intensity: Float) -> any Material {
        var m = base(color)
        m.roughness = .init(floatLiteral: 0.6)
        m.emissiveColor = .init(color: color)
        m.emissiveIntensity = intensity
        return hazed(m)
    }

    /// Unlit surface, optionally textured and blended. `tint` may exceed 1.0:
    /// the scene is HDR and the post chain rolls the highlights off.
    static func unlit(tint: UIColor = .white, texture: TextureResource? = nil, opacity: Float = 1,
                      writesDepth: Bool = true, repeatS: Bool = false) -> UnlitMaterial {
        var m = UnlitMaterial()
        let tex: MaterialParameters.Texture? = texture.map { resource in
            guard repeatS else { return MaterialParameters.Texture(resource) }
            let s = MTLSamplerDescriptor()
            s.sAddressMode = .repeat
            s.tAddressMode = .clampToEdge
            s.minFilter = .linear
            s.magFilter = .linear
            return MaterialParameters.Texture(resource, sampler: .init(s))
        }
        m.color = .init(tint: tint, texture: tex)
        if opacity < 1 { m.blending = .transparent(opacity: .init(floatLiteral: opacity)) }
        m.faceCulling = .none
        m.writesDepth = writesDepth
        return m
    }
}

/// How a kit part is shaded in RealityKit: the twin of the SceneKit material
/// it was built with (`Mats.shared`).
enum RKKitShade {
    case matte, satin, ice, window, lamp, ember

    /// Emission of the lit parts. The look sets these (see `RKStage.apply`).
    static var windowGlow: Float = 1
    static var lampGlow: Float = 1

    private var glow: (color: UIColor, power: Float)? {
        switch self {
        case .window: return (UIColor(hex: 0xFFC24A), RKKitShade.windowGlow)
        case .lamp: return (UIColor(hex: 0xFFB45A), RKKitShade.lampGlow)
        case .ember: return (UIColor(hex: 0xFF6A1A), 3)
        default: return nil
        }
    }

    func material(texture: TextureResource) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        let g = glow
        m.baseColor = .init(tint: g?.color ?? .white,
                            texture: MaterialParameters.Texture(texture, sampler: .init(RKMat.atlasSampler)))
        m.roughness = .init(floatLiteral: g != nil ? 0.6 : (self == .satin ? 0.42 : (self == .ice ? 0.14 : 0.92)))
        m.metallic = .init(floatLiteral: 0)
        if let g {
            m.emissiveColor = .init(color: g.color)
            m.emissiveIntensity = g.power
        }
        return m
    }
}
