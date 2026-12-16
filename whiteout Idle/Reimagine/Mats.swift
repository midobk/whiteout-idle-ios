//
//  Mats.swift
//  whiteout Idle
//
//  Material library. World materials share one distance-fog fragment modifier
//  so the sky, the aurora and the particles can stay fog-free.
//

import SceneKit
import UIKit
import simd

final class Mats {
    static let shared = Mats()
    private init() {}

    private var cache: [String: SCNMaterial] = [:]
    private var fogged: [SCNMaterial] = []
    private var fog = (color: V3(0.9, 0.93, 0.97), start: Float(50), end: Float(170), power: Float(1.4))

    /// Debug switch: build lit materials without the fog modifier.
    static var fogEnabled = true

    /// Distance fog applied to every lit world material.
    static let fogModifier = """
    #pragma arguments
    float3 fogColor;
    float fogStart;
    float fogEnd;
    float fogPower;
    #pragma body
    float fogD = length(_surface.position);   // view space: distance to the camera
    float fogF = pow(saturate((fogD - fogStart) / max(fogEnd - fogStart, 0.001)), fogPower);
    _output.color.rgb = mix(_output.color.rgb, fogColor, fogF);
    """

    /// Gives a material the fog modifier and the current fog values. Materials are
    /// created lazily, so this has to work for materials made after `setFog`.
    private func attachFog(_ m: SCNMaterial) {
        guard Mats.fogEnabled else { return }
        m.shaderModifiers = [.fragment: Mats.fogModifier]
        applyFog(to: m)
        fogged.append(m)
    }

    private func applyFog(to m: SCNMaterial) {
        let v = NSValue(scnVector3: SCNVector3(fog.color.x, fog.color.y, fog.color.z))
        m.setValue(v, forKey: "fogColor")
        m.setValue(fog.start, forKey: "fogStart")
        m.setValue(fog.end, forKey: "fogEnd")
        m.setValue(fog.power, forKey: "fogPower")
    }

    // MARK: Lit, vertex-coloured

    private func pbr(_ key: String, roughness: CGFloat, metalness: CGFloat = 0) -> SCNMaterial {
        if let m = cache[key] { return m }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor.white
        m.roughness.contents = roughness
        m.metalness.contents = metalness
        attachFog(m)
        cache[key] = m
        return m
    }

    /// Matte clay / wood / cloth / snow.
    var matte: SCNMaterial { pbr("matte", roughness: 0.92) }
    /// Slightly glossy: steel, wet ice.
    var satin: SCNMaterial { pbr("satin", roughness: 0.42) }
    /// Clear ice.
    var ice: SCNMaterial { pbr("ice", roughness: 0.14) }

    // MARK: Emissive (blooms under HDR)

    func glow(_ hex: UInt32, _ intensity: CGFloat) -> SCNMaterial {
        let key = "glow-\(hex)-\(Int(intensity * 10))"
        if let m = cache[key] { return m }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        let c = UIColor(hex: hex)
        m.diffuse.contents = c
        m.emission.contents = c
        m.emission.intensity = intensity
        m.roughness.contents = 0.6
        attachFog(m)
        cache[key] = m
        return m
    }

    private lazy var windowMaterial = glow(0xFFC24A, 2)
    var window: SCNMaterial { windowMaterial }
    var lamp: SCNMaterial { glow(0xFFB45A, 2.6) }
    var crystal: SCNMaterial { glow(0x5CF2C8, 2.0) }
    var rune: SCNMaterial { glow(0x5CF2C8, 2.0) }
    var torch: SCNMaterial { glow(0xFF8A2B, 2.6) }

    func setWindowGlow(_ v: CGFloat) { windowMaterial.emission.intensity = v }

    // MARK: Unlit

    /// Vertex-coloured, unlit. Used for the sky dome, stars and flames.
    func unlit(_ key: String, additive: Bool = false, depthWrite: Bool = false) -> SCNMaterial {
        if let m = cache[key] { return m }
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = UIColor.white
        m.isDoubleSided = true
        m.writesToDepthBuffer = depthWrite
        if additive { m.blendMode = .add }
        cache[key] = m
        return m
    }

    var sky: SCNMaterial { unlit("sky") }

    var stars: SCNMaterial { unlit("stars", additive: true) }
    var flame: SCNMaterial { unlit("flame", additive: true) }
    var beam: SCNMaterial { unlit("beam", additive: true) }

    /// Additive textured material (aurora curtains).
    func additiveTexture(_ key: String, _ image: UIImage) -> SCNMaterial {
        if let m = cache[key] { return m }
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .clamp
        m.diffuse.magnificationFilter = .linear
        m.diffuse.minificationFilter = .linear
        m.blendMode = .add
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        cache[key] = m
        return m
    }

    // MARK: Fog

    func setFog(color: V3, start: Float, end: Float, power: Float) {
        fog = (color, start, end, power)
        for m in fogged { applyFog(to: m) }
    }
}

// MARK: - Procedural textures

enum Tex {

    /// Soft round sprite for snow, embers and smoke.
    static func softDot(size: Int = 64, hardness: Float = 0.0) -> UIImage {
        let s = CGFloat(size)
        let r = UIGraphicsImageRenderer(size: CGSize(width: s, height: s))
        return r.image { ctx in
            let c = ctx.cgContext
            c.clear(CGRect(x: 0, y: 0, width: s, height: s))
            let colors = [UIColor(white: 1, alpha: 1).cgColor,
                          UIColor(white: 1, alpha: CGFloat(mixf(0.75, 0.95, hardness))).cgColor,
                          UIColor(white: 1, alpha: 0).cgColor] as CFArray
            let locs: [CGFloat] = [0, CGFloat(mixf(0.25, 0.6, hardness)), 1]
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locs) {
                c.drawRadialGradient(g, startCenter: CGPoint(x: s / 2, y: s / 2), startRadius: 0,
                                     endCenter: CGPoint(x: s / 2, y: s / 2), endRadius: s / 2, options: [])
            }
        }
    }

    /// Aurora curtain: vertical streaks, teal at the base fading to violet.
    /// Opaque on black; drawn with additive blending.
    /// `alpha` also stores the ribbon's strength in the alpha channel, premultiplied,
    /// for renderers that cannot add light (RealityKit's is in `RKStage`).
    static func aurora(seed: Int, width: Int = 512, height: Int = 128, alpha: Bool = false) -> UIImage {
        var rng = SplitMix(seed: UInt64(seed))
        let phase = (0..<6).map { _ in Float.random(in: 0...(.pi * 2), using: &rng) }
        let freq = (0..<6).map { _ in Float.random(in: 3...40, using: &rng) }
        let amp = (0..<6).map { _ in Float.random(in: 0.15...1.0, using: &rng) }

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let teal = Pal.teal, violet = Pal.violet
        let alphaMode = alpha
        for x in 0..<width {
            let u = Float(x) / Float(width)
            var streak: Float = 0
            for k in 0..<6 {
                streak += amp[k] * (0.5 + 0.5 * sin(u * freq[k] * .pi * 2 + phase[k]))
            }
            streak = pow(clampf(streak / 3.2, 0, 1), 1.8)
            let edge = smoothstep(0, 0.1, u) * smoothstep(1, 0.9, u)
            for y in 0..<height {
                let v = 1 - Float(y) / Float(height - 1)          // 0 bottom ... 1 top
                let prof = smoothstep(0, 0.1, v) * pow(1 - v, 1.5)
                let c = mixc(teal, violet, smoothstep(0.12, 0.85, v))
                let k = prof * (0.25 + 0.75 * streak) * edge
                let o = (y * width + x) * 4
                // Stored sRGB-encoded; SceneKit decodes colour textures to linear.
                pixels[o] = UInt8(clampf(linearToSRGB(c.x * k), 0, 1) * 255)
                pixels[o + 1] = UInt8(clampf(linearToSRGB(c.y * k), 0, 1) * 255)
                pixels[o + 2] = UInt8(clampf(linearToSRGB(c.z * k), 0, 1) * 255)
                pixels[o + 3] = alphaMode ? UInt8(clampf(k, 0, 1) * 255) : 255
            }
        }
        return image(from: pixels, width: width, height: height, alpha: alphaMode)
    }

    static func image(from pixels: [UInt8], width: Int, height: Int, alpha: Bool = false) -> UIImage {
        let alphaMode = alpha
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                              bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGBitmapInfo(rawValue: (alphaMode ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue),
                              provider: provider, decode: nil, shouldInterpolate: true,
                              intent: .defaultIntent) else { return UIImage() }
        return UIImage(cgImage: cg)
    }
}
