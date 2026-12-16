//
//  Props.swift
//  whiteout Idle
//
//  Model container and the small set-dressing pieces: pines, rocks, snow
//  mounds, logs, crates, lanterns, ice.
//

import SceneKit
import UIKit
import RealityKit
import simd

/// A static model: one merged mesh per material, plus attachment points.
final class Model {
    private var parts: [(material: SCNMaterial, builder: MeshBuilder)] = []
    private var index: [ObjectIdentifier: Int] = [:]

    /// Chimney-top smoke emitters, model space.
    var smoke: [V3] = []
    /// Suggested point-light positions (lanterns), model space.
    var lamps: [V3] = []

    /// Pre-multiplied onto everything added from now on (for sub-models).
    var base: SCNMatrix4 = SCNMatrix4Identity {
        didSet { for i in parts.indices { parts[i].builder.base = base } }
    }

    func part(_ material: SCNMaterial) -> MeshBuilder {
        let key = ObjectIdentifier(material)
        if let i = index[key] { return parts[i].builder }
        let b = MeshBuilder()
        b.base = base
        parts.append((material, b))
        index[key] = parts.count - 1
        return b
    }

    var matte: MeshBuilder { part(Mats.shared.matte) }
    var satin: MeshBuilder { part(Mats.shared.satin) }
    var ice: MeshBuilder { part(Mats.shared.ice) }
    var glow: MeshBuilder { part(Mats.shared.window) }
    var lamp: MeshBuilder { part(Mats.shared.lamp) }

    func node() -> SCNNode {
        let n = SCNNode()
        for (m, b) in parts where !b.isEmpty {
            n.addChildNode(b.makeNode(material: m))
        }
        return n
    }

    /// RealityKit twin of `node()`: one model per material part.
    @MainActor
    func rkEntity() -> Entity {
        let root = Entity()
        for (m, b) in parts where !b.isEmpty {
            let shade: RKKitShade = m === Mats.shared.satin ? .satin
                : m === Mats.shared.ice ? .ice
                : m === Mats.shared.window ? .window
                : m === Mats.shared.lamp ? .lamp
                : m === Mats.shared.glow(0xFF6A1A, 2.4) ? .ember : .matte
            if let e = b.rkModel(shade: shade) { root.addChild(e) }
        }
        return root
    }
}

extension SCNNode {
    @discardableResult
    func placed(_ x: Float, _ z: Float, yaw: Float = 0, y: Float = 0, scale: Float = 1) -> SCNNode {
        position = SCNVector3(x, y, z)
        eulerAngles.y = yaw
        self.scale = SCNVector3(scale, scale, scale)
        return self
    }
}

enum Props {

    // MARK: - Vegetation

    static func pine(height: Float = 4.2, radius: Float = 1.35, seed: Int = 1, snow: Float = 1) -> SCNNode {
        pineBuilder(height: height, radius: radius, seed: seed, snow: snow).makeNode(material: Mats.shared.matte)
    }

    static func pineBuilder(height: Float = 4.2, radius: Float = 1.35, seed: Int = 1, snow: Float = 1) -> MeshBuilder {
        var rng = SplitMix(seed: UInt64(bitPattern: Int64(seed &* 7919 &+ 13)))
        let b = MeshBuilder()
        let trunkH = height * 0.24
        b.cyl(radius: radius * 0.12, height: trunkH + 0.5, at: 0, (trunkH + 0.5) / 2 - 0.2, 0, segments: 8,
              color: ao(Pal.woodDark, 0, trunkH, 0.6))

        let tiers = 4
        let y0 = trunkH * 0.7
        let span = height - y0
        for t in 0..<tiers {
            let f = Float(t) / Float(tiers - 1)
            let ty = y0 + span * f * 0.84
            let r = radius * (1 - 0.7 * f) * Float.random(in: 0.93...1.07, using: &rng)
            let h = span * (0.46 - 0.08 * f)
            let profile: [V2] = [V2(0, 0.2 * h), V2(r * 0.55, 0.1 * h + 0.04), V2(r, 0), V2(r * 0.42, 0.42 * h), V2(0, h)]
            let mesh = Gen.lathe(profile, segments: 11, smooth: true)
            let tilt = Float.random(in: -0.04...0.04, using: &rng)
            let rot = Float.random(in: 0...(.pi * 2), using: &rng)
            let sd = Float(seed * 13 + t * 7)
            b.raw(mesh, at: 0, ty, 0, rx: tilt, ry: rot) { p, n in
                let hf = (p.y - ty) / h
                let nz = fbm(p.x * 2.1 + sd, p.z * 2.1 + p.y * 1.3, octaves: 2, seed: seed)
                let s = smoothstep(0.18, 0.48, hf + (nz - 0.5) * 0.6) * snow * smoothstep(-0.4, 0.0, n.y)
                let under = smoothstep(0.1, -0.5, n.y)
                let base = mixc(Pal.pine, Pal.pineDark, clampf(under * 0.9 + (1 - hf) * 0.3, 0, 1))
                return mixc(base, Pal.snow, s)
            }
        }
        return b
    }

    /// Bare storm-blasted pine for the Ridge.
    static func deadPine(height: Float = 4.5, seed: Int = 1) -> SCNNode {
        var rng = SplitMix(seed: UInt64(bitPattern: Int64(seed &* 31 &+ 5)))
        let b = MeshBuilder()
        let bark = ao(mixc(Pal.woodDark, Pal.woodDeep, 0.5), 0, height, 0.65)
        b.cylBetween(V3(0, -0.2, 0), V3(0.15, height, 0.05), radius: 0.16, color: bark)
        for k in 0..<7 {
            let y = height * (0.3 + 0.1 * Float(k))
            let a = Float.random(in: 0...(.pi * 2), using: &rng)
            let len = Float.random(in: 0.7...1.5, using: &rng) * (1 - Float(k) * 0.09)
            let tip = V3(0.15 * (y / height) + cos(a) * len, y + len * 0.25, sin(a) * len)
            b.cylBetween(V3(0.1 * (y / height), y, 0), tip, radius: 0.05, segments: 6, color: bark)
            b.sphere(radius: 0.1, at: tip.x, tip.y + 0.03, tip.z, sy: 0.5, segments: 8, color: solid(Pal.snow))
        }
        return b.makeNode(material: Mats.shared.matte)
    }

    static func stump(radius: Float = 0.32) -> SCNNode {
        let b = MeshBuilder()
        b.cyl(radius: radius, height: 0.42, at: 0, 0.21, 0, segments: 12, color: ao(Pal.woodDark, 0, 0.4, 0.7))
        b.cyl(radius: radius * 0.9, height: 0.04, at: 0, 0.43, 0, segments: 12, color: solid(Pal.woodLight))
        return b.makeNode(material: Mats.shared.matte)
    }

    // MARK: - Stone and snow

    static func rock(size: Float = 1, seed: Int = 1, snow: Float = 1) -> SCNNode {
        var rng = SplitMix(seed: UInt64(bitPattern: Int64(seed &* 31 &+ 7)))
        var mesh = Gen.icosphere(subdiv: 1)
        for k in mesh.p.indices {
            let d = simd_normalize(mesh.p[k])
            let n1 = fbm(d.x * 1.7 + 3.1, d.y * 1.7 + d.z * 1.3, octaves: 3, seed: seed)
            mesh.p[k] = d * (0.7 + 0.62 * n1)
        }
        mesh = mesh.flat()
        let sx = Float.random(in: 0.85...1.25, using: &rng)
        let sy = Float.random(in: 0.6...0.85, using: &rng)
        let sz = Float.random(in: 0.8...1.15, using: &rng)
        let yaw = Float.random(in: 0...(.pi * 2), using: &rng)
        let b = MeshBuilder()
        b.raw(mesh, at: 0, size * sy * 0.3, 0, ry: yaw, sx: size * sx, sy: size * sy, sz: size * sz) { p, n in
            let up = smoothstep(0.3, 0.75, n.y)
            let tone = mixc(Pal.stoneDark, Pal.stone, fbm(p.x * 1.9 + Float(seed), p.y * 1.9 + p.z * 1.4, octaves: 2, seed: seed))
            let shaded = scalec(tone, mixf(0.72, 1, smoothstep(0, size * 0.5, p.y)))
            return mixc(shaded, Pal.snow, up * snow)
        }
        return b.makeNode(material: Mats.shared.matte)
    }

    static func snowMound(w: Float, h: Float, d: Float) -> SCNNode {
        let b = MeshBuilder()
        b.sphere(radius: 1, at: 0, 0, 0, sx: w / 2, sy: h, sz: d / 2, segments: 14) { p, _ in
            mixc(Pal.snowShade, Pal.snow, smoothstep(-h * 0.2, h * 0.8, p.y))
        }
        return b.makeNode(material: Mats.shared.matte)
    }

    /// Faceted ice block / cliff, pale on top and deep blue at the base.
    static func iceBlock(w: Float, h: Float, d: Float, seed: Int = 1, snow: Float = 0.7) -> SCNNode {
        var rng = SplitMix(seed: UInt64(bitPattern: Int64(seed &* 17 &+ 3)))
        var mesh = Gen.icosphere(subdiv: 1)
        for k in mesh.p.indices {
            let p = mesh.p[k]
            let n1 = fbm(p.x * 2.3 + 1.7, p.y * 2.3 + p.z * 1.9, octaves: 3, seed: seed)
            let n2 = fbm(p.z * 2.1 + 5.2, p.x * 1.7 + p.y * 2.6, octaves: 3, seed: seed + 9)
            mesh.p[k] = V3(p.x * (0.75 + 0.5 * n1), p.y * (0.8 + 0.4 * n2), p.z * (0.75 + 0.5 * n2))
        }
        mesh = mesh.flat()
        let yaw = Float.random(in: 0...(.pi * 2), using: &rng)
        let b = MeshBuilder()
        b.raw(mesh, at: 0, h * 0.42, 0, ry: yaw, sx: w / 2, sy: h / 2, sz: d / 2) { p, n in
            let t = smoothstep(0, h, p.y)
            let ice = mixc(Pal.iceDeep, Pal.ice, t)
            let pale = mixc(ice, Pal.snow, smoothstep(0.55, 0.95, t) * 0.6)
            return mixc(pale, Pal.snow, smoothstep(0.45, 0.8, n.y) * snow)
        }
        return b.makeNode(material: Mats.shared.ice)
    }

    /// Pointed crystal shard (Aurora Basin, Polar Night).
    static func crystal(h: Float = 2, seed: Int = 1, lit: Bool = false) -> SCNNode {
        var rng = SplitMix(seed: UInt64(bitPattern: Int64(seed &* 11 &+ 1)))
        let b = MeshBuilder()
        let count = Int.random(in: 3...5, using: &rng)
        for k in 0..<count {
            let hh = h * Float.random(in: 0.45...1.0, using: &rng)
            let r = hh * Float.random(in: 0.14...0.22, using: &rng)
            let a = Float.random(in: 0...(.pi * 2), using: &rng)
            let dist = k == 0 ? 0 : Float.random(in: 0.15...0.5, using: &rng) * h * 0.5
            let lean = k == 0 ? 0 : Float.random(in: 0.1...0.4, using: &rng)
            let mesh = Gen.lathe([V2(0, 0), V2(r, hh * 0.18), V2(r * 0.8, hh * 0.7), V2(0, hh)], segments: 6, smooth: false)
            let tone = k == 0 ? Pal.teal : mixc(Pal.teal, Pal.violet, Float.random(in: 0.2...0.9, using: &rng))
            b.raw(mesh, at: cos(a) * dist, -0.05, sin(a) * dist, rx: cos(a) * lean, rz: -sin(a) * lean) { p, n in
                let c = lit ? scalec(tone, 2.6) : mixc(scalec(tone, 0.55), Pal.snow, smoothstep(0.5, 0.9, n.y) * 0.5)
                return V4(c.x, c.y, c.z, 1)
            }
        }
        return b.makeNode(material: lit ? Mats.shared.unlit("crystalUnlit", additive: true) : Mats.shared.ice)
    }

    // MARK: - Camp dressing

    static func logPile(logs: Int = 3, length: Float = 2.2, radius: Float = 0.2) -> SCNNode {
        logPileBuilder(logs: logs, length: length, radius: radius).makeNode(material: Mats.shared.matte)
    }

    static func logPileBuilder(logs: Int = 3, length: Float = 2.2, radius: Float = 0.2) -> MeshBuilder {
        let b = MeshBuilder()
        var y = radius
        var row = logs
        while row > 0 {
            for i in 0..<row {
                let x = (Float(i) - Float(row - 1) / 2) * radius * 2.02
                let tone = (i % 2 == 0) ? Pal.woodDark : mixc(Pal.woodDark, Pal.woodDeep, 0.5)
                b.cyl(radius: radius, height: length, at: x, y, 0, rx: .pi / 2, segments: 10) { p, n in
                    if abs(n.z) > 0.9 {
                        let rr = sqrt((p.x - x) * (p.x - x) + (p.y - y) * (p.y - y)) / radius
                        let ring = 0.5 + 0.5 * sin(rr * 22)
                        return mixc(Pal.woodLight, Pal.wood, ring * 0.6)
                    }
                    return scalec(tone, mixf(0.8, 1, smoothstep(0, y + radius, p.y)))
                }
            }
            y += radius * 1.74
            row -= 1
        }
        return b
    }

    static func planks(count: Int = 5, length: Float = 2.0) -> SCNNode {
        let b = MeshBuilder()
        for i in 0..<count {
            let tone = (i % 2 == 0) ? Pal.woodLight : Pal.wood
            b.box(0.34, 0.09, length, r: 0.03, at: 0, 0.05 + Float(i) * 0.095, 0,
                  ry: Float(i % 2 == 0 ? 0.04 : -0.05), color: ao(tone, 0, 0.6, 0.85))
        }
        return b.makeNode(material: Mats.shared.matte)
    }

    static func crate(_ s: Float = 0.7) -> SCNNode {
        crateBuilder(s).makeNode(material: Mats.shared.matte)
    }

    static func crateBuilder(_ s: Float = 0.7) -> MeshBuilder {
        let b = MeshBuilder()
        b.box(s, s, s, r: 0.05, at: 0, s / 2, 0, color: ao(Pal.wood, 0, s, 0.78))
        for dy: Float in [-0.3, 0.3] {
            b.box(s * 1.03, s * 0.12, s * 1.03, r: 0.03, at: 0, s / 2 + dy * s, 0, color: solid(Pal.woodDark))
        }
        b.box(s * 1.02, s * 1.02, s * 0.1, r: 0.03, at: 0, s / 2, 0, color: solid(Pal.woodDark))
        return b
    }

    static func barrel() -> SCNNode {
        let b = MeshBuilder()
        let mesh = Gen.lathe([V2(0, 0), V2(0.3, 0), V2(0.37, 0.28), V2(0.37, 0.52), V2(0.3, 0.8), V2(0, 0.8)],
                             segments: 12, smooth: true)
        b.raw(mesh, at: 0, 0, 0, color: ao(Pal.wood, 0, 0.8, 0.78))
        b.torus(ring: 0.355, pipe: 0.03, at: 0, 0.2, 0, color: solid(Pal.steelDark))
        b.torus(ring: 0.355, pipe: 0.03, at: 0, 0.6, 0, color: solid(Pal.steelDark))
        return b.makeNode(material: Mats.shared.matte)
    }

    /// Post with a hanging lantern. Returns the model and the lamp position.
    static func lanternPost(height: Float = 2.1) -> (model: Model, lamp: V3) {
        let m = Model()
        let b = m.matte
        b.box(0.13, height, 0.13, r: 0.04, at: 0, height / 2, 0, color: ao(Pal.woodDeep, 0, height, 0.75))
        b.box(0.6, 0.08, 0.08, r: 0.03, at: 0.24, height - 0.12, 0, color: solid(Pal.woodDeep))
        b.box(0.03, 0.2, 0.03, r: 0.01, at: 0.46, height - 0.24, 0, color: solid(Pal.navy))
        b.box(0.22, 0.05, 0.22, r: 0.02, at: 0.46, height - 0.34, 0, color: solid(Pal.navy))
        b.box(0.2, 0.04, 0.2, r: 0.02, at: 0.46, height - 0.64, 0, color: solid(Pal.navy))
        m.lamp.box(0.16, 0.26, 0.16, r: 0.03, at: 0.46, height - 0.49, 0, color: solid(V4(1, 1, 1, 1)))
        b.box(0.3, 0.12, 0.3, r: 0.05, at: 0, 0.06, 0, color: solid(Pal.snow))
        return (m, V3(0.46, height - 0.49, 0))
    }

    static func fence(length: Float = 3, posts: Int = 3) -> SCNNode {
        fenceBuilder(length: length, posts: posts).makeNode(material: Mats.shared.matte)
    }

    static func fenceBuilder(length: Float = 3, posts: Int = 3) -> MeshBuilder {
        let b = MeshBuilder()
        for i in 0..<posts {
            let x = (Float(i) / Float(max(posts - 1, 1)) - 0.5) * length
            b.box(0.14, 0.95, 0.14, r: 0.04, at: x, 0.47, 0, color: ao(Pal.woodDark, 0, 0.9, 0.75))
            b.box(0.2, 0.1, 0.2, r: 0.04, at: x, 0.98, 0, color: solid(Pal.snow))
        }
        b.box(length + 0.1, 0.1, 0.07, r: 0.03, at: 0, 0.68, 0, color: solid(Pal.wood))
        b.box(length + 0.1, 0.1, 0.07, r: 0.03, at: 0, 0.36, 0, color: solid(Pal.wood))
        return b
    }

    static func signpost() -> SCNNode {
        signpostBuilder().makeNode(material: Mats.shared.matte)
    }

    static func signpostBuilder() -> MeshBuilder {
        let b = MeshBuilder()
        b.box(0.12, 1.5, 0.12, r: 0.04, at: 0, 0.75, 0, color: ao(Pal.woodDark, 0, 1.4, 0.75))
        b.box(0.9, 0.34, 0.07, r: 0.03, at: 0.12, 1.25, 0.02, rz: 0.06, color: solid(Pal.woodLight))
        b.box(0.6, 0.26, 0.07, r: 0.03, at: -0.1, 0.86, 0.02, rz: -0.05, color: solid(Pal.wood))
        b.box(0.2, 0.1, 0.2, r: 0.04, at: 0, 1.53, 0, color: solid(Pal.snow))
        return b
    }
}
