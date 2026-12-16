//
//  Look.swift
//  whiteout Idle
//
//  Time-of-day art direction: sun, sky dome, image-based ambient, fog, snow and
//  the camera's HDR post-processing (bloom, depth of field, grade).
//

import SceneKit
import UIKit
import simd
import Metal

struct Look {
    /// Unit vector from the scene toward the sun.
    var sunDir = V3(-0.55, 0.62, 0.42)
    var sunColor = UIColor(hex: 0xFFF1DC)
    var sunIntensity: CGFloat = 1500

    var skyTop = UIColor(hex: 0x2F6FB0)
    var skyMid = UIColor(hex: 0x7FB9E6)
    var skyHorizon = UIColor(hex: 0xE6F1FA)
    var ground = UIColor(hex: 0xDCE8F5)
    var glowColor = UIColor(hex: 0xFFC94A)
    var glowStrength: Float = 0

    var envIntensity: CGFloat = 1
    var fogColor = UIColor(hex: 0xE6F1FA)
    var fogStart: Float = 50
    var fogEnd: Float = 170
    var fogPower: Float = 1.4

    var bloom: CGFloat = 0.6
    var bloomThreshold: CGFloat = 1.0
    var bloomRadius: CGFloat = 12
    var saturation: CGFloat = 1.08
    var contrast: CGFloat = 0.05
    var fStop: CGFloat = 0.35

    var snowRate: CGFloat = 120
    var stars: Float = 0
    var aurora: Float = 0
    var shadowColor = UIColor(hex: 0x1B2C4A)
    var shadowAlpha: CGFloat = 0.42
    /// Emission of lit windows and lanterns.
    var windowGlow: CGFloat = 2
    /// Scale applied to every point light, so lamps read at noon and glow at night.
    var lampPower: CGFloat = 1
    /// Falling-snow direction and speed (units per second).
    var wind = V3(0.12, -0.99, 0.05)
    var snowSpeed: CGFloat = 1.5
    /// Haze as drawn on the surfaces themselves (RealityKit, `RKStage`): how near the haze
    /// starts and ends relative to `fogStart` / `fogEnd`, and how much of the horizon's
    /// tint it takes. The SceneKit rig draws its haze as the Look's fog values alone.
    var hazeScale: Float = 1
    var hazeWarm: Float = 0

    /// Frostwood, first light: cold blue with a peach horizon.
    static let dawn = Look(
        sunDir: V3(-0.7, 0.5, 0.4), sunColor: UIColor(hex: 0xFFD8B4), sunIntensity: 1250,
        skyTop: UIColor(hex: 0x4A6CA8), skyMid: UIColor(hex: 0x9CB4DA), skyHorizon: UIColor(hex: 0xFFD4BC),
        ground: UIColor(hex: 0xA8B8D8), glowColor: UIColor(hex: 0xFF9E6B), glowStrength: 0.7,
        envIntensity: 1.1, fogColor: UIColor(hex: 0xD8D2E0), fogStart: 55, fogEnd: 230, fogPower: 1.3,
        bloom: 0.35, bloomThreshold: 1.6, bloomRadius: 14, saturation: 1.08, contrast: 0.09,
        fStop: 5.6, snowRate: 45, stars: 0, aurora: 0,
        shadowColor: UIColor(hex: 0x1B2C4A), shadowAlpha: 0.85, windowGlow: 0.8, lampPower: 0.35, hazeScale: 0.5, hazeWarm: 1)

    /// Icefall Pass: crisp midday.
    static let day = Look(
        sunDir: V3(-0.45, 0.75, 0.45), sunColor: UIColor(hex: 0xFFEBD2), sunIntensity: 950,
        skyTop: UIColor(hex: 0x2F6FB0), skyMid: UIColor(hex: 0x7FB9E6), skyHorizon: UIColor(hex: 0xE6F1FA),
        ground: UIColor(hex: 0xDCE8F5), glowColor: UIColor(hex: 0xFFFFFF), glowStrength: 0.2,
        envIntensity: 1.0, fogColor: UIColor(hex: 0xDCE9F6), fogStart: 60, fogEnd: 260, fogPower: 1.4,
        bloom: 0.25, bloomThreshold: 2.0, bloomRadius: 12, saturation: 1.08, contrast: 0.05,
        fStop: 5.6, snowRate: 30, stars: 0, aurora: 0,
        shadowColor: UIColor(hex: 0x1B2C4A), shadowAlpha: 0.82, windowGlow: 0.6, lampPower: 0.35)

    /// The camp at golden hour.
    static let dusk = Look(
        sunDir: V3(-0.75, 0.42, 0.3), sunColor: UIColor(hex: 0xFFAE70), sunIntensity: 1500,
        skyTop: UIColor(hex: 0x283C8C), skyMid: UIColor(hex: 0x5E6CBA), skyHorizon: UIColor(hex: 0xFF9C60),
        ground: UIColor(hex: 0x8088BC), glowColor: UIColor(hex: 0xFF7A3D), glowStrength: 0.9,
        envIntensity: 1.25, fogColor: UIColor(hex: 0xAE90B6), fogStart: 55, fogEnd: 230, fogPower: 1.3,
        bloom: 0.45, bloomThreshold: 1.5, bloomRadius: 16, saturation: 1.14, contrast: 0.1,
        fStop: 5.6, snowRate: 55, stars: 0.15, aurora: 0,
        shadowColor: UIColor(hex: 0x1A1F4A), shadowAlpha: 0.88, windowGlow: 2.0, lampPower: 0.75)

    /// Aurora Basin and the Crown: moonlit night under the lights.
    static let night = Look(
        sunDir: V3(0.45, 0.7, 0.5), sunColor: UIColor(hex: 0xC7D7FF), sunIntensity: 485,
        skyTop: UIColor(hex: 0x0C1A40), skyMid: UIColor(hex: 0x1C3A6C), skyHorizon: UIColor(hex: 0x30608E),
        ground: UIColor(hex: 0x263A66), glowColor: UIColor(hex: 0x5CF2C8), glowStrength: 0.25,
        envIntensity: 2.6, fogColor: UIColor(hex: 0x1E3C68), fogStart: 50, fogEnd: 210, fogPower: 1.3,
        bloom: 0.55, bloomThreshold: 1.1, bloomRadius: 18, saturation: 1.06, contrast: 0.025,
        fStop: 2.8, snowRate: 50, stars: 1, aurora: 1,
        shadowColor: UIColor(hex: 0x050A1C), shadowAlpha: 0.8, windowGlow: 2.4, lampPower: 1.0)

    /// Whiteout Ridge: flat grey light, heavy snow, short visibility.
    static let storm = Look(
        sunDir: V3(-0.3, 0.72, 0.42), sunColor: UIColor(hex: 0xC6D3E0), sunIntensity: 380,
        skyTop: UIColor(hex: 0x4A5666), skyMid: UIColor(hex: 0x6E7A88), skyHorizon: UIColor(hex: 0x98A4B0),
        ground: UIColor(hex: 0x8E9AA8), glowColor: UIColor(hex: 0xFFFFFF), glowStrength: 0,
        envIntensity: 1.0, fogColor: UIColor(hex: 0x8E9AA8), fogStart: 16, fogEnd: 80, fogPower: 1.0,
        bloom: 0.35, bloomThreshold: 1.4, bloomRadius: 12, saturation: 0.9, contrast: 0.08,
        fStop: 2.8, snowRate: 420, stars: 0, aurora: 0,
        shadowColor: UIColor(hex: 0x1B2C4A), shadowAlpha: 0.6, windowGlow: 2.2, lampPower: 1.3,
        wind: V3(0.5, -0.82, 0.25), snowSpeed: 4.2)
}

/// Sky radiance for a world direction, linear RGB.
func skyColor(_ d: V3, _ look: Look, glow: Bool) -> V3 {
    let top = look.skyTop.lin3, mid = look.skyMid.lin3
    let hor = look.skyHorizon.lin3, gnd = look.ground.lin3
    let h = d.y
    var c: V3
    if h >= 0 {
        c = mix3(hor, mid, smoothstep(0.0, 0.28, h))
        c = mix3(c, top, smoothstep(0.22, 0.95, h))
    } else {
        c = mix3(hor, gnd, smoothstep(0.0, -0.25, h))
    }
    if glow, look.glowStrength > 0 {
        let s = simd_normalize(look.sunDir)
        let toward = max(simd_dot(d, s), 0)
        let flat = V3(d.x, 0, d.z), sFlat = V3(s.x, 0, s.z)
        let az = max(simd_dot(simd_normalize(flat), simd_normalize(sFlat)), 0)
        let g = pow(toward, 8) * 0.7 + pow(az, 3) * (1 - smoothstep(0.0, 0.45, abs(h))) * 0.55
        c += look.glowColor.lin3 * g * look.glowStrength
    }
    return c
}

final class LookRig {
    /// Debug switch: skip bloom / depth of field so the raw render can be inspected.
    static var postEnabled = true
    /// Debug switch: turn the sun's shadows off.
    static var shadowsEnabled = true
    /// Debug switch: turn image-based ambient off.
    static var envEnabled = true
    /// Debug switch: forward shadows instead of deferred.
    static var forwardShadows = true
    /// Debug switch: hide the sky.
    static var skyEnabled = true
    /// Debug switch: turn the sun off (ambient only).
    static var sunEnabled = true
    /// How much of the sky's saturation reaches the ambient light.
    static var ambientSaturation: Float = 0.6

    let cameraNode = SCNNode()
    let camera = SCNCamera()
    let sunNode = SCNNode()
    let sun = SCNLight()
    let skyNode = SCNNode()
    let snowNode = SCNNode()

    private let domeNode = SCNNode()
    private let starsNode = SCNNode()
    private let auroraNode = SCNNode()
    private var auroraMaterials: [SCNMaterial] = []
    private let snow = SCNParticleSystem()
    private let device = MTLCreateSystemDefaultDevice()
    private(set) var look: Look = .day

    init() {
        cameraNode.camera = camera
        camera.zNear = 0.5
        camera.zFar = 4000
        sunNode.light = sun

        skyNode.addChildNode(domeNode)
        skyNode.addChildNode(starsNode)
        skyNode.addChildNode(auroraNode)
        for n in [domeNode, starsNode, auroraNode] { n.castsShadow = false }

        buildStars()
        buildAurora()
        configureSnow()
        snowNode.addParticleSystem(snow)
    }

    func install(in scene: SCNScene) {
        scene.rootNode.addChildNode(cameraNode)
        scene.rootNode.addChildNode(sunNode)
        scene.rootNode.addChildNode(skyNode)
        scene.rootNode.addChildNode(snowNode)
    }

    func setCamera(pos: V3, target: V3, fov: CGFloat) {
        cameraNode.position = SCNVector3(pos.x, pos.y, pos.z)
        cameraNode.look(at: SCNVector3(target.x, target.y, target.z))
        camera.fieldOfView = fov
        update(focus: target)
    }

    func apply(_ l: Look, scene: SCNScene) {
        look = l

        sun.type = .directional
        sun.color = l.sunColor
        sun.intensity = LookRig.sunEnabled ? l.sunIntensity : 0
        sun.castsShadow = LookRig.shadowsEnabled
        sun.shadowMode = LookRig.forwardShadows ? .forward : .deferred
        sun.shadowColor = l.shadowColor.withAlphaComponent(l.shadowAlpha)
        sun.shadowMapSize = CGSize(width: 4096, height: 4096)
        sun.shadowRadius = 3
        sun.shadowSampleCount = 16
        sun.shadowBias = 0.002
        sun.maximumShadowDistance = 95
        sunNode.simdOrientation = simd_quatf(from: V3(0, 0, 1), to: simd_normalize(l.sunDir))

        camera.wantsHDR = true
        // Auto exposure would drag sunlit snow down to middle grey. The looks
        // are lit by hand, so the exposure is fixed.
        camera.wantsExposureAdaptation = false
        camera.bloomIntensity = LookRig.postEnabled ? l.bloom : 0
        camera.bloomThreshold = l.bloomThreshold
        camera.bloomBlurRadius = l.bloomRadius
        camera.bloomIterationCount = 6
        camera.wantsDepthOfField = LookRig.postEnabled
        camera.fStop = l.fStop
        camera.apertureBladeCount = 0
        camera.saturation = l.saturation
        camera.contrast = l.contrast

        rebuildDome(l)
        skyNode.isHidden = !LookRig.skyEnabled
        starsNode.isHidden = l.stars <= 0
        auroraNode.isHidden = l.aurora <= 0
        for m in auroraMaterials { m.diffuse.intensity = CGFloat(l.aurora) }

        if LookRig.envEnabled, let dev = device, let tex = makeEnvCube(l, device: dev) {
            scene.lightingEnvironment.contents = tex
            scene.lightingEnvironment.intensity = l.envIntensity
        }

        Mats.shared.setFog(color: l.fogColor.lin3, start: l.fogStart, end: l.fogEnd, power: l.fogPower)
        Mats.shared.setWindowGlow(l.windowGlow)
        snow.birthRate = l.snowRate
        snow.particleVelocity = l.snowSpeed
        snow.emittingDirection = SCNVector3(l.wind.x, l.wind.y, l.wind.z)
        snow.acceleration = SCNVector3(l.wind.x * 0.18, -0.1, l.wind.z * 0.18)
    }

    /// Call every frame: keeps the sky centred on the camera and the lens focused.
    func update(focus: V3) {
        let cp = cameraNode.worldPosition
        skyNode.position = cp
        let c = simd_float3(cp), f = simd_float3(SCNVector3(focus.x, focus.y, focus.z))
        camera.focusDistance = CGFloat(max(simd_distance(c, f), 1))
        // Kept in front of the camera: flakes right at the lens turn into huge blobs.
        snowNode.position = SCNVector3(focus.x, 15, cp.z - 30)
    }

    // MARK: Sky

    private func rebuildDome(_ l: Look) {
        let b = MeshBuilder()
        b.raw(Gen.sphere(radius: 1500, segments: 40)) { p, _ in
            let c = skyColor(simd_normalize(p), l, glow: true)
            return V4(c.x, c.y, c.z, 1)
        }
        domeNode.geometry = b.makeGeometry()
        domeNode.geometry?.materials = [Mats.shared.sky]
    }

    private func buildStars() {
        var rng = SplitMix(seed: 42)
        let b = MeshBuilder()
        let R: Float = 1300
        for _ in 0..<520 {
            let az = Float.random(in: 0..<(2 * .pi), using: &rng)
            let el = Float.random(in: 0.03..<1.25, using: &rng)
            let d = V3(cos(el) * sin(az), sin(el), -cos(el) * cos(az))
            let t = simd_normalize(simd_cross(d, V3(0, 1, 0)))
            let bt = simd_cross(d, t)
            let big = Float.random(in: 0...1, using: &rng) < 0.07
            let s = Float.random(in: 0.8...1.9, using: &rng) * (big ? 2.0 : 1.0)
            let br = Float.random(in: 0.35...1.0, using: &rng) * (big ? 1.5 : 1.0)
            let warm = Float.random(in: 0...1, using: &rng)
            let col = V4(br * mixf(1.0, 1.0, warm), br * mixf(1.0, 0.9, warm), br * mixf(1.0, 0.78, warm), 1)
            let q = Gen.quad(center: d * R, right: t * s, up: bt * s)
            b.addRaw(positions: q.p, normals: q.n, indices: q.i, color: solid(col))
        }
        starsNode.geometry = b.makeGeometry()
        starsNode.geometry?.materials = [Mats.shared.stars]
    }

    private func buildAurora() {
        let ribbons: [(a0: Float, a1: Float, R: Float, y: Float, H: Float, seed: Int)] = [
            (-0.85, 0.7, 1000, 150, 420, 1),
            (-0.2, 1.2, 1150, 240, 380, 2),
            (-1.3, -0.05, 1250, 300, 330, 3)
        ]
        for r in ribbons {
            var rng = SplitMix(seed: UInt64(r.seed * 97))
            let ph1 = Float.random(in: 0...6.28, using: &rng)
            let ph2 = Float.random(in: 0...6.28, using: &rng)
            let S = 56
            let rows: [Float] = [0, 0.3, 1]
            var pos: [Float] = [], uv: [Float] = [], nrm: [Float] = [], idx: [UInt32] = []
            for s in 0...S {
                let t = Float(s) / Float(S)
                let a = mixf(r.a0, r.a1, t) + 0.1 * sin(t * 9 + ph1)
                let rad = r.R * (1 + 0.08 * sin(t * 6 + ph2))
                let yb = r.y + 45 * sin(t * 5 + ph2)
                for v in rows {
                    pos += [rad * sin(a), yb + v * r.H, -rad * cos(a)]
                    uv += [t * 2, v]
                    nrm += [0, 1, 0]
                }
            }
            let rc = UInt32(rows.count)
            for s in 0..<UInt32(S) {
                for k in 0..<UInt32(rc - 1) {
                    let a = s * rc + k, b = a + 1, c = a + rc, d = c + 1
                    idx += [a, b, c, b, d, c]
                }
            }
            let n = pos.count / 3
            let g = SCNGeometry(sources: [
                SCNGeometrySource(data: pos.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .vertex,
                                  vectorCount: n, usesFloatComponents: true, componentsPerVector: 3,
                                  bytesPerComponent: 4, dataOffset: 0, dataStride: 12),
                SCNGeometrySource(data: nrm.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .normal,
                                  vectorCount: n, usesFloatComponents: true, componentsPerVector: 3,
                                  bytesPerComponent: 4, dataOffset: 0, dataStride: 12),
                SCNGeometrySource(data: uv.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .texcoord,
                                  vectorCount: n, usesFloatComponents: true, componentsPerVector: 2,
                                  bytesPerComponent: 4, dataOffset: 0, dataStride: 8)
            ], elements: [
                SCNGeometryElement(data: idx.withUnsafeBufferPointer { Data(buffer: $0) },
                                   primitiveType: .triangles, primitiveCount: idx.count / 3, bytesPerIndex: 4)
            ])
            let mat = Mats.shared.additiveTexture("aurora-\(r.seed)", Tex.aurora(seed: r.seed))
            g.materials = [mat]
            auroraMaterials.append(mat)
            auroraNode.addChildNode(SCNNode(geometry: g))
        }
    }

    /// Small cube map rendered from the same gradient as the dome: image-based ambient.
    private func makeEnvCube(_ l: Look, device: MTLDevice) -> MTLTexture? {
        let size = 32
        let desc = MTLTextureDescriptor.textureCubeDescriptor(pixelFormat: .rgba16Float, size: size, mipmapped: true)
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        var px = [Float16](repeating: 0, count: size * size * 4)
        for face in 0..<6 {
            for y in 0..<size {
                for x in 0..<size {
                    let u = (Float(x) + 0.5) / Float(size) * 2 - 1
                    let v = (Float(y) + 0.5) / Float(size) * 2 - 1
                    let d: V3
                    switch face {
                    case 0: d = V3(1, -v, -u)
                    case 1: d = V3(-1, -v, u)
                    case 2: d = V3(u, 1, v)
                    case 3: d = V3(u, -1, -v)
                    case 4: d = V3(u, -v, 1)
                    default: d = V3(-u, -v, -1)
                    }
                    var c = skyColor(simd_normalize(d), l, glow: false)
                    let lum = simd_dot(c, V3(0.2126, 0.7152, 0.0722))
                    c = lum + (c - lum) * LookRig.ambientSaturation
                    let o = (y * size + x) * 4
                    px[o] = Float16(c.x); px[o + 1] = Float16(c.y); px[o + 2] = Float16(c.z); px[o + 3] = Float16(1)
                }
            }
            px.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return }
                tex.replace(region: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0, slice: face,
                            withBytes: base, bytesPerRow: size * 8, bytesPerImage: size * size * 8)
            }
        }
        if let q = device.makeCommandQueue(), let cb = q.makeCommandBuffer(), let blit = cb.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: tex)
            blit.endEncoding()
            cb.commit()
        }
        return tex
    }

    // MARK: Snow

    private func configureSnow() {
        snow.birthRate = 120
        snow.emitterShape = SCNBox(width: 48, height: 0.1, length: 48, chamferRadius: 0)
        snow.birthLocation = .surface
        snow.particleLifeSpan = 11
        snow.particleLifeSpanVariation = 2
        snow.particleVelocity = 1.5
        snow.particleVelocityVariation = 0.5
        snow.emittingDirection = SCNVector3(0.12, -0.99, 0.05)
        snow.spreadingAngle = 10
        snow.acceleration = SCNVector3(0.22, -0.1, 0.1)
        snow.isAffectedByGravity = false
        snow.particleSize = 0.03
        snow.particleSizeVariation = 0.45
        snow.particleColor = UIColor(white: 1, alpha: 0.92)
        snow.particleImage = Tex.softDot(size: 64)
        snow.blendMode = .alpha
        snow.isLightingEnabled = false
        snow.orientationMode = .billboardScreenAligned
        snow.sortingMode = .distance
        snow.warmupDuration = 11
        snow.writesToDepthBuffer = false
    }
}
