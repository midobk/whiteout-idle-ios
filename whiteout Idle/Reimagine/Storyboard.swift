//
//  Storyboard.swift
//  whiteout Idle
//
//  Six in-engine style frames for the 3D reimagining. Launch with
//  `-reimagine 1 -frame N` (1...6) to view one.
//

import SceneKit
import UIKit
import simd

struct HUDModel {
    struct Dialogue { let name: String; let line: String }
    var cash = ""
    var chapter = ""
    var mode: String?
    var objective: String?
    var button: String?
    var dialogue: Dialogue?
}

final class StoryboardScene {
    enum Terrain { case frostwood, gorge }

    let scene = SCNScene()
    let rig = LookRig()
    private(set) var hud: HUDModel?

    private var rng = SplitMix(seed: 2026)
    private var terrain: Terrain = .frostwood
    private var fires: [(fire: Buildings.Fire, base: CGFloat)] = []
    private var looseFlames: [(node: SCNNode, base: SCNVector3)] = []
    private var actors: [(actor: Humanoid, pose: (Float) -> Pose, phase: Float)] = []
    private var focus = V3(0, 1, 0)
    private var start: TimeInterval?
    /// Trodden paths and the packed ring around the furnace, drawn into the snow.
    private var trails: [[V2]] = []
    private var plaza: (center: V2, radius: Float)?
    private var lamps: CGFloat { rig.look.lampPower }

    init(frame: Int) {
        rig.install(in: scene)
        let h: HUDModel
        switch frame {
        case 2: h = frame2()
        case 3: h = frame3()
        case 4: h = frame4()
        case 5: h = frame5()
        case 6: h = frame6()
        case 7: h = frame7()
        case 8: h = frame8()
        case 9: h = frame9()
        case 10: h = frame10()
        case 11: h = frame11()
        case 12: h = frame12()
        default: h = frame1()
        }
        hud = h
        rig.update(focus: focus)
    }

    // MARK: - Frame loop

    func update(time: TimeInterval, dt: TimeInterval) {
        if start == nil { start = time }
        let t = Float(time - (start ?? time))

        for (f, base) in fires {
            let fl = 1 + 0.07 * sin(t * 13.1) + 0.05 * sin(t * 23.7 + 1.3) + 0.03 * sin(t * 5.3 + 0.4)
            f.light.intensity = base * CGFloat(fl)
            for (i, node) in f.flames.enumerated() where i < f.flameBase.count {
                let ph = Float(i) * 1.7
                let b = f.flameBase[i]
                let sy = 1 + 0.14 * sin(t * 9 + ph) + 0.08 * sin(t * 17 + ph * 2.1)
                let sx = 1 + 0.07 * sin(t * 11 + ph * 1.3)
                node.scale = SCNVector3(b.x * sx, b.y * sy, b.z * sx)
            }
        }
        for (i, f) in looseFlames.enumerated() {
            let ph = Float(i) * 2.3
            let sy = 1 + 0.16 * sin(t * 10 + ph) + 0.08 * sin(t * 19 + ph)
            f.node.scale = SCNVector3(f.base.x, f.base.y * sy, f.base.z)
        }
        for a in actors { a.actor.apply(a.pose(t + a.phase)) }
        rig.update(focus: focus)
    }

    // MARK: - Terrain

    private func gorgeCentre(_ z: Float) -> Float {
        sin(z * 0.11) * 2.2 + sin(z * 0.043 + 1) * 3
    }

    private func height(_ x: Float, _ z: Float) -> Float {
        switch terrain {
        case .frostwood:
            let r = sqrt(x * x + z * z)
            let flat = smoothstep(20, 46, r)
            var h = (fbm(x * 0.045 + 11, z * 0.045 + 5, octaves: 4, seed: 2) - 0.45) * 5.5 * flat
            h += smoothstep(48, 95, r) * (4 + fbm(x * 0.02 + 3, z * 0.02 + 8, octaves: 3, seed: 7) * 20)
            // shallow drifts across the camp
            h += (fbm(x * 0.22 + 4, z * 0.22 + 9, octaves: 3, seed: 9) - 0.5) * 0.2 * (1 - smoothstep(15, 21, r))
            return h
        case .gorge:
            let wall = smoothstep(3.4, 8.0, abs(x - gorgeCentre(z)))
            var h = wall * (10 + fbm(x * 0.06 + 2, z * 0.06 + 9, octaves: 3, seed: 4) * 10)
            h += smoothstep(38, 100, abs(z)) * 10
            return h
        }
    }

    /// 0...1: how trodden the snow is at a point (paths and the plaza).
    private func packed(_ p: V3) -> Float {
        let q = V2(p.x, p.z)
        var t: Float = 0
        for trail in trails where trail.count > 1 {
            for k in 0..<(trail.count - 1) {
                let a = trail[k], ab = trail[k + 1] - trail[k]
                let l2 = simd_dot(ab, ab)
                let u = l2 > 0 ? clampf(simd_dot(q - a, ab) / l2, 0, 1) : 0
                t = max(t, 1 - smoothstep(0.4, 1.2, simd_distance(q, a + ab * u)))
            }
        }
        if let pl = plaza {
            t = max(t, 1 - smoothstep(0.2, 1.2, abs(simd_distance(q, pl.center) - pl.radius)))
        }
        return t
    }

    /// A line of footprints in the snow along a polyline.
    private func addFootprints(along path: [V2], spacing: Float = 0.62) {
        let b = MeshBuilder()
        let tone = mixc(Pal.snowBlue, Pal.snowShade, 0.3)
        var side: Float = 1
        var carry: Float = 0
        for k in 0..<(path.count - 1) {
            let a = path[k], c = path[k + 1]
            let len = simd_distance(a, c)
            guard len > 0.01 else { continue }
            let dir = (c - a) / len
            var t = carry
            while t < len {
                let q = a + dir * t + V2(-dir.y, dir.x) * (0.14 * side)
                b.box(0.14, 0.05, 0.26, r: 0.02, at: q.x, height(q.x, q.y), q.y, ry: atan2(dir.x, dir.y),
                      color: solid(tone))
                side = -side
                t += spacing
            }
            carry = t - len
        }
        let n = b.makeNode(material: Mats.shared.matte)
        n.castsShadow = false
        scene.rootNode.addChildNode(n)
    }

    private func addTerrain() {
        var radii: [Float] = [0]
        var rad: Float = 0
        while rad < 26 { rad += 0.5; radii.append(rad) }
        while rad < 50 { rad += 1; radii.append(rad) }
        while rad < 90 { rad += 2.5; radii.append(rad) }
        while rad < 165 { rad += 6; radii.append(rad) }
        let mesh = Gen.polar(radii: radii, segments: 168, height: height)
        let kind = terrain
        let b = MeshBuilder()
        b.addRaw(positions: mesh.p, normals: mesh.n, indices: mesh.i) { p, n in
            var c: V4
            switch kind {
            case .frostwood:
                let shade = fbm(p.x * 0.12, p.z * 0.12, octaves: 3, seed: 31)
                c = mixc(Pal.snowShade, Pal.snow, smoothstep(0.22, 0.62, shade + n.y * 0.25))
                let r = sqrt(p.x * p.x + p.z * p.z)
                c = mixc(c, Pal.snowBlue, (1 - smoothstep(5, 14, r)) * 0.22)
                c = mixc(c, Pal.stoneDark, smoothstep(0.84, 0.6, n.y) * 0.85)
                c = mixc(c, Pal.snowBlue, packed(p) * 0.45)
            case .gorge:
                let cx = sin(p.z * 0.11) * 2.2 + sin(p.z * 0.043 + 1) * 3
                let stream = smoothstep(2.4, 1.3, abs(p.x - cx - sin(p.z * 0.3) * 0.9))
                c = mixc(Pal.snowShade, Pal.snow, smoothstep(0.3, 0.7, n.y))
                c = mixc(c, Pal.ice, stream * 0.75)
                c = mixc(c, mixc(Pal.iceDeep, Pal.stone, 0.35), smoothstep(0.9, 0.55, n.y) * 0.9)
                c = mixc(c, Pal.snowShade, packed(p) * 0.55)
            }
            return c
        }
        // The ground receives shadows but never casts them: a low sun would
        // otherwise put the whole valley in the shadow of its own hills.
        let ground = b.makeNode(material: Mats.shared.matte)
        ground.castsShadow = false
        scene.rootNode.addChildNode(ground)
        addMountains()
    }

    private func addMountains() {
        let rings = 9, segs = 110
        var p: [V3] = [], idx: [UInt32] = []
        let inner: Float = 125, outer: Float = 290
        for j in 0...rings {
            let t = Float(j) / Float(rings)
            let r = mixf(inner, outer, t)
            for i in 0...segs {
                let a = Float(i) / Float(segs) * (.pi * 2)
                let ridge = fbm(cos(a) * 2.6 + 7, sin(a) * 2.6 + 2, octaves: 4, seed: 12)
                let peak = 22 + 85 * pow(ridge, 1.6)
                let prof = pow(sin(.pi * min(t * 1.15, 1)), 0.8)
                let jitter = fbm(Float(i) * 0.37, Float(j) * 0.9, octaves: 2, seed: 5) - 0.5
                p.append(V3(r * cos(a), peak * prof + jitter * 9 - 8, r * sin(a)))
            }
        }
        let row = UInt32(segs + 1)
        for j in 0..<UInt32(rings) {
            for i in 0..<UInt32(segs) {
                let a = j * row + i, b = a + 1, c = a + row, d = c + 1
                idx += [a, b, c, c, b, d]
            }
        }
        let mesh = RawMesh(p: p, n: p, i: idx).flat()
        let b = MeshBuilder()
        b.addRaw(positions: mesh.p, normals: mesh.n, indices: mesh.i) { pos, n in
            let rock = mixc(Pal.stoneDark, mixc(Pal.stone, Pal.iceDeep, 0.35),
                            fbm(pos.x * 0.03, pos.z * 0.03 + pos.y * 0.05, octaves: 3, seed: 8))
            let snow = smoothstep(14, 46, pos.y + fbm(pos.x * 0.05, pos.z * 0.05, octaves: 2, seed: 3) * 22)
                * smoothstep(0.25, 0.6, n.y)
            return mixc(rock, Pal.snow, snow)
        }
        let range = b.makeNode(material: Mats.shared.matte)
        range.castsShadow = false
        scene.rootNode.addChildNode(range)
    }

    // MARK: - Scattering

    private func pineVariants() -> [SCNNode] {
        (0..<6).map { i in
            Props.pine(height: Float(3.6 + Double(i) * 0.45), radius: Float(1.15 + Double(i % 3) * 0.14), seed: i + 1)
        }
    }

    private func scatterPines(count: Int, variants: [SCNNode], accept: (Float, Float) -> Bool) {
        var placed = 0, tries = 0
        while placed < count && tries < count * 40 {
            tries += 1
            let x = Float.random(in: -75...75, using: &rng)
            let z = Float.random(in: -100...32, using: &rng)
            guard accept(x, z) else { continue }
            let v = variants[Int.random(in: 0..<variants.count, using: &rng)].clone()
            let s = Float.random(in: 0.8...1.35, using: &rng)
            v.placed(x, z, yaw: Float.random(in: 0...6.28, using: &rng), y: height(x, z) - 0.06, scale: s)
            scene.rootNode.addChildNode(v)
            placed += 1
        }
    }

    private func scatterRocks(count: Int, accept: (Float, Float) -> Bool) {
        var placed = 0, tries = 0
        while placed < count && tries < count * 40 {
            tries += 1
            let x = Float.random(in: -40...40, using: &rng)
            let z = Float.random(in: -50...20, using: &rng)
            guard accept(x, z) else { continue }
            let s = Float.random(in: 0.5...1.5, using: &rng)
            let r = Props.rock(size: s, seed: Int.random(in: 1...999, using: &rng))
            r.placed(x, z, y: height(x, z) - 0.05)
            scene.rootNode.addChildNode(r)
            placed += 1
        }
    }

    private func pine(_ x: Float, _ z: Float, _ variants: [SCNNode], scale: Float = 1.1) {
        let v = variants[Int.random(in: 0..<variants.count, using: &rng)].clone()
        v.placed(x, z, yaw: Float.random(in: 0...6.28, using: &rng), y: height(x, z) - 0.06, scale: scale)
        scene.rootNode.addChildNode(v)
    }

    // MARK: - Placement helpers

    private func addModel(_ m: Model, _ x: Float, _ z: Float, yaw: Float = 0, lamps: Bool = true) {
        let n = m.node().placed(x, z, yaw: yaw, y: height(x, z))
        scene.rootNode.addChildNode(n)
        let tm = simd_float4x4(xf(x, height(x, z), z, ry: yaw))
        for s in m.smoke {
            let p = tm * SIMD4<Float>(s, 1)
            addSmoke(at: V3(p.x, p.y, p.z))
        }
        guard lamps else { return }
        for l in m.lamps {
            let p = tm * SIMD4<Float>(l, 1)
            addLight(at: V3(p.x, p.y, p.z), color: 0xFFB45A, intensity: 16, distance: 5)
        }
    }

    /// Local (x, z) of a building placed at (bx, bz, yaw) -> world (x, z).
    private func local(_ bx: Float, _ bz: Float, _ yaw: Float) -> (Float, Float) -> (Float, Float) {
        { lx, lz in
            (bx + lx * cos(yaw) + lz * sin(yaw), bz - lx * sin(yaw) + lz * cos(yaw))
        }
    }

    private func addLight(at p: V3, color: UInt32, intensity: CGFloat, distance: CGFloat) {
        let l = SCNLight()
        l.type = .omni
        l.color = UIColor(hex: color)
        l.intensity = intensity * lamps
        l.attenuationStartDistance = 0.5
        l.attenuationEndDistance = distance
        l.attenuationFalloffExponent = 1.6
        let n = SCNNode()
        n.light = l
        n.position = SCNVector3(p.x, p.y, p.z)
        scene.rootNode.addChildNode(n)
    }

    private func addLantern(_ x: Float, _ z: Float, yaw: Float, intensity: CGFloat = 26) {
        let (m, lamp) = Props.lanternPost()
        let y = height(x, z)
        scene.rootNode.addChildNode(m.node().placed(x, z, yaw: yaw, y: y))
        let p = simd_float4x4(xf(x, y, z, ry: yaw)) * SIMD4<Float>(lamp, 1)
        addLight(at: V3(p.x, p.y, p.z), color: 0xFFB45A, intensity: intensity, distance: 8)
    }

    private func addFire(_ level: Int, _ x: Float, _ z: Float, lit: Bool = true) {
        let f = Buildings.furnace(level: level, lit: lit)
        f.node.placed(x, z, y: height(x, z))
        scene.rootNode.addChildNode(f.node)
        guard lit else {
            f.light.intensity = 0
            for flame in f.flames { flame.isHidden = true }
            return
        }
        f.light.intensity *= lamps
        fires.append((f, f.light.intensity))

        let ps = SCNParticleSystem()
        ps.birthRate = 16
        ps.emitterShape = SCNSphere(radius: 0.4)
        ps.particleLifeSpan = 1.7
        ps.particleLifeSpanVariation = 0.6
        ps.particleVelocity = 1.7
        ps.particleVelocityVariation = 0.6
        ps.emittingDirection = SCNVector3(0.1, 0.99, 0)
        ps.spreadingAngle = 28
        ps.acceleration = SCNVector3(0.3, 0.4, 0.1)
        ps.isAffectedByGravity = false
        ps.particleSize = 0.055
        ps.particleSizeVariation = 0.5
        ps.particleColor = UIColor(hex: 0xFFB45A)
        ps.particleImage = Tex.softDot(size: 32, hardness: 0.8)
        ps.blendMode = .additive
        ps.isLightingEnabled = false
        ps.orientationMode = .billboardScreenAligned
        ps.warmupDuration = 2
        ps.writesToDepthBuffer = false
        let n = SCNNode()
        n.position = SCNVector3(x, height(x, z) + 1.4, z)
        n.addParticleSystem(ps)
        scene.rootNode.addChildNode(n)
    }

    private func addSmoke(at p: V3) {
        let ps = SCNParticleSystem()
        ps.birthRate = 8
        ps.emitterShape = SCNSphere(radius: 0.12)
        ps.particleLifeSpan = 4.6
        ps.particleLifeSpanVariation = 1
        ps.particleVelocity = 0.9
        ps.particleVelocityVariation = 0.25
        ps.emittingDirection = SCNVector3(0.15, 0.99, 0)
        ps.spreadingAngle = 12
        ps.acceleration = SCNVector3(0.35, 0.1, 0.05)
        ps.isAffectedByGravity = false
        ps.particleSize = 0.4
        ps.particleSizeVariation = 0.2
        ps.particleColor = UIColor(red: 0.86, green: 0.89, blue: 0.94, alpha: 0.4)
        ps.particleImage = Tex.softDot(size: 64)
        ps.blendMode = .alpha
        ps.isLightingEnabled = false
        ps.orientationMode = .billboardScreenAligned
        ps.warmupDuration = 5
        ps.writesToDepthBuffer = false

        let sizeAnim = CAKeyframeAnimation(keyPath: SCNParticleSystem.ParticleProperty.size.rawValue)
        sizeAnim.values = [0.3, 0.7, 1.2, 1.8]
        sizeAnim.keyTimes = [0, 0.3, 0.7, 1]
        let sizeCtl = SCNParticlePropertyController()
        sizeCtl.animation = sizeAnim
        let opAnim = CAKeyframeAnimation(keyPath: SCNParticleSystem.ParticleProperty.opacity.rawValue)
        opAnim.values = [0.0, 0.55, 0.3, 0.0]
        opAnim.keyTimes = [0, 0.15, 0.6, 1]
        let opCtl = SCNParticlePropertyController()
        opCtl.animation = opAnim
        ps.propertyControllers = [.size: sizeCtl, .opacity: opCtl]

        let n = SCNNode()
        n.position = SCNVector3(p.x, p.y, p.z)
        n.addParticleSystem(ps)
        scene.rootNode.addChildNode(n)
    }

    private func still(_ p: Pose) -> (Float) -> Pose {
        { t in
            var q = p
            q.bob += sin(t * 2.2) * 0.006
            return q
        }
    }

    @discardableResult
    private func actor(_ o: Outfit, _ x: Float, _ z: Float, facing: V3? = nil, yaw: Float = 0,
                       tool: SCNNode? = nil, carrying: SCNNode? = nil, torch: Bool = false,
                       pose: @escaping (Float) -> Pose) -> Humanoid {
        let h = Humanoid(o)
        var yaw = yaw
        if let t = facing { yaw = atan2(t.x - x, t.z - z) }
        h.root.placed(x, z, yaw: yaw, y: height(x, z))
        if torch {
            let (node, flame) = Tools.torch()
            h.handR.addChildNode(node)
            looseFlames.append((flame, flame.scale))
            addLight(at: V3(x, height(x, z) + 2.0, z), color: 0xFF9A4A, intensity: 14, distance: 6)
        } else if let tool {
            h.handR.addChildNode(tool)
        }
        if let carrying { h.carry.addChildNode(carrying) }
        h.apply(pose(0))
        scene.rootNode.addChildNode(h.root)
        actors.append((h, pose, Float.random(in: 0...6.28, using: &rng)))
        return h
    }

    private func ruinColumn(h: Float, seed: Int) -> SCNNode {
        var rng = SplitMix(seed: UInt64(seed))
        let b = MeshBuilder()
        let mesh = Gen.lathe([V2(0, 0), V2(0.62, 0), V2(0.66, 0.18), V2(0.5, 0.3), V2(0.44, h), V2(0.52, h + 0.06),
                              V2(0.52, h + 0.28), V2(0, h + 0.28)], segments: 10, smooth: false)
        let lean = Float.random(in: -0.07...0.07, using: &rng)
        b.raw(mesh, rx: lean) { p, n in
            let v = fbm(atan2(p.z, p.x) * 2 + Float(seed), p.y * 2.4, octaves: 2, seed: seed)
            let c = mixc(Pal.stoneDark, Pal.stone, v)
            return mixc(scalec(c, mixf(0.75, 1, smoothstep(0, 1.5, p.y))), Pal.snow, smoothstep(0.55, 0.9, n.y) * 0.9)
        }
        return b.makeNode(material: Mats.shared.matte)
    }

    private func cloud(radius: Float, seed: Int) -> SCNNode {
        var rng = SplitMix(seed: UInt64(seed))
        let b = MeshBuilder()
        for _ in 0..<7 {
            let r = radius * Float.random(in: 0.45...1.0, using: &rng)
            let x = Float.random(in: -1.1...1.1, using: &rng) * radius
            let y = Float.random(in: -0.25...0.3, using: &rng) * radius
            let z = Float.random(in: -0.7...0.7, using: &rng) * radius
            b.sphere(radius: r, at: x, y, z, sy: 0.62, segments: 14) { _, n in
                mixc(Pal.c(0x0E1630), Pal.c(0x2B3A5E), smoothstep(-0.6, 0.9, n.y))
            }
        }
        return b.makeNode(material: Mats.shared.matte)
    }

    // MARK: - Asset checks (frames 7...9)
    //
    // Not part of the storyboard: close-ups used to judge the models themselves.

    /// Transform sanity check: known primitives and one character, flat light.
    private func frame10() -> HUDModel {
        LookRig.postEnabled = false
        LookRig.envEnabled = false
        rig.apply(.day, scene: scene)
        LookRig.envEnabled = true
        terrain = .frostwood
        addTerrain()

        let red = MeshBuilder()
        red.box(0.5, 0.5, 0.5, at: -1.5, 0.25, 0, color: solid(Pal.c(0xD03030)))
        scene.rootNode.addChildNode(red.makeNode(material: Mats.shared.matte))
        let blue = MeshBuilder()
        blue.box(0.5, 0.5, 0.5, at: 1.5, 0.25, 0, ry: 0.785, color: solid(Pal.c(0x3060D0)))
        scene.rootNode.addChildNode(blue.makeNode(material: Mats.shared.matte))
        let green = MeshBuilder()
        green.sphere(radius: 0.25, at: 0, 0.25, -1.5, color: solid(Pal.c(0x30A050)))
        scene.rootNode.addChildNode(green.makeNode(material: Mats.shared.matte))

        let h = Humanoid(Cast.chief)
        h.root.placed(0, 0, yaw: 0, y: 0)
        h.apply(Pose())
        scene.rootNode.addChildNode(h.root)

        rig.setCamera(pos: V3(0, 1.6, 5.5), target: V3(0, 0.7, 0), fov: 40)
        focus = V3(0, 0.7, 0)

        return HUDModel()
    }

    /// Light calibration: point lights of known intensity over flat snow, no sun,
    /// no ambient, no post. Row 1 sweeps intensity at 2.2 units above the ground,
    /// row 2 sweeps height at intensity 64.
    private func frame11() -> HUDModel {
        Mats.fogEnabled = false
        LookRig.postEnabled = false
        LookRig.envEnabled = false
        var look = Look.day
        look.sunIntensity = 0
        look.envIntensity = 0
        look.snowRate = 0
        rig.apply(look, scene: scene)
        LookRig.envEnabled = true
        terrain = .frostwood
        addTerrain()

        let xs: [Float] = [-16, -8, 0, 8, 16]
        let levels: [CGFloat] = [4, 16, 64, 256, 1024]
        for (x, i) in zip(xs, levels) {
            addLight(at: V3(x, 2.2, 0), color: 0xFFFFFF, intensity: i, distance: 7)
        }
        let hs: [Float] = [1.0, 2.6, 4.5, 8]
        for (k, h) in hs.enumerated() {
            addLight(at: V3(-12 + Float(k) * 8, h, 14), color: 0xFFFFFF, intensity: 64, distance: 7)
        }
        rig.setCamera(pos: V3(0, 110, 1), target: V3(0, 0, 0), fov: 46)
        focus = V3(0, 0, 0)
        return HUDModel()
    }

    /// Sun and ambient calibration: flat snow under the day look, no post.
    private func frame12() -> HUDModel {
        LookRig.postEnabled = false
        var look = Look.day
        look.snowRate = 0
        rig.apply(look, scene: scene)
        terrain = .frostwood
        addTerrain()
        for x: Float in [-6, -3, 0, 3, 6] {
            let b = MeshBuilder()
            b.box(0.6, 4, 0.6, at: x, 2, 0, color: solid(Pal.wood))
            scene.rootNode.addChildNode(b.makeNode(material: Mats.shared.matte))
        }
        rig.setCamera(pos: V3(0, 110, 1), target: V3(0, 0, 0), fov: 46)
        focus = V3(0, 0, 0)
        return HUDModel()
    }

    /// The cast and the bear, up close.
    private func frame7() -> HUDModel {
        LookRig.postEnabled = false
        rig.apply(.day, scene: scene)
        terrain = .frostwood
        addTerrain()

        actor(Cast.chief, -3.6, 0.6, yaw: 0, tool: Tools.axe(), pose: still(.ready))
        actor(Cast.maren, -2.4, 0.6, yaw: 0, pose: still(.warm(0)))
        actor(Cast.lumberjack, -1.2, 0.6, yaw: 0, tool: Tools.axe(), pose: still(.chop(0.58)))
        actor(Cast.hunter, 0, 0.6, yaw: 0, tool: Tools.spear(), pose: still(.ready))
        actor(Cast.server, 1.2, 0.6, yaw: 0, carrying: Tools.tray(), pose: still(.carry(0)))
        actor(Cast.runner, 2.4, 0.6, yaw: 0, carrying: Tools.plankStack(4), pose: still(.carry(1)))
        actor(Cast.sela, 3.6, 0.6, yaw: 0, pose: still(.idle(0)))

        actor(Cast.villagerA, -3.3, -2.6, yaw: 0, torch: true, pose: still(.thrust(0.3)))
        actor(Cast.villagerB, -1.9, -2.6, yaw: 0, pose: { Pose.shiver($0) })
        actor(Cast.chief, -0.5, -2.6, yaw: 0, tool: Tools.mug(), pose: { Pose.cheer($0) })
        actor(Cast.runner, 0.9, -2.6, yaw: 0.6, pose: { Pose.walk($0 * 6) })
        actor(Cast.villagerA, 2.3, -2.6, yaw: -0.5, pose: { Pose.idle($0) })

        let bear = Bear(size: 1)
        bear.root.placed(3.9, -3.4, yaw: -0.7, y: height(3.9, -3.4))
        bear.pose(rearAmount: 0.75, headPitch: 0.25)
        scene.rootNode.addChildNode(bear.root)

        rig.setCamera(pos: V3(0, 5.0, 14), target: V3(0, 1.0, -1), fov: 50)
        focus = V3(0, 1.0, -1)
        return HUDModel()
    }

    /// Every building.
    private func frame8() -> HUDModel {
        LookRig.postEnabled = false
        rig.apply(.day, scene: scene)
        terrain = .frostwood
        addTerrain()

        addModel(Buildings.townHall(tier: 1), -5.6, -10, yaw: 0.25)
        addModel(Buildings.townHall(tier: 3), 5.2, -11, yaw: -0.25)
        addModel(Buildings.house(), -6.0, -1.5, yaw: 0.3)
        addModel(Buildings.cookhouse(), 5.6, -1.5, yaw: -0.3)
        addModel(Buildings.sawmill(), -5.6, 7, yaw: 0.5)
        addModel(Buildings.lodge(), 5.6, 7.5, yaw: -0.4)
        addModel(Buildings.tent(lit: true), 0, 2.5)
        addFire(3, 0, -4.5)

        rig.setCamera(pos: V3(0, 30, 42), target: V3(0, 0, -2), fov: 50)
        focus = V3(0, 0, -2)
        return HUDModel()
    }

    /// Props, the beacon and both bears.
    private func frame9() -> HUDModel {
        LookRig.postEnabled = false
        rig.apply(.day, scene: scene)
        terrain = .frostwood
        addTerrain()

        let items: [SCNNode] = [
            Props.pine(height: 4.2, seed: 1), Props.deadPine(), Props.stump(), Props.rock(size: 1.2, seed: 3),
            Props.snowMound(w: 2, h: 0.5, d: 1.4), Props.iceBlock(w: 1.4, h: 1.6, d: 1.2, seed: 2),
            Props.crystal(h: 2.2, seed: 3, lit: true), Props.logPile(), Props.planks(), Props.crate(), Props.barrel(),
            Props.fence(length: 3), Props.signpost()
        ]
        for (i, n) in items.enumerated() {
            let col = i % 4, row = i / 4
            let x = (Float(col) - 1.5) * 3.4, z = Float(row) * 3.6 - 1
            scene.rootNode.addChildNode(n.placed(x, z, y: height(x, z)))
        }
        addLantern(-5.1, 3.0, yaw: 0)

        let beacon = Buildings.beacon(height: 9, lit: true, seed: 1)
        beacon.node.placed(0, -12)
        scene.rootNode.addChildNode(beacon.node)

        let b1 = Bear(size: 1), b2 = Bear(storm: true, size: 1.25)
        b1.root.placed(-5.2, 8.5, yaw: 0.6, y: height(-5.2, 8.5))
        b1.pose(rearAmount: 0, stride: 0.3)
        b2.root.placed(5.0, 8.8, yaw: -0.6, y: height(5.0, 8.8))
        b2.pose(rearAmount: 0.8, headPitch: 0.2)
        scene.rootNode.addChildNode(b1.root)
        scene.rootNode.addChildNode(b2.root)

        rig.setCamera(pos: V3(0, 22, 34), target: V3(0, 1, 1), fov: 50)
        focus = V3(0, 1, 1)
        return HUDModel()
    }

    // MARK: - Frame 1: First Light (Frostwood, dawn)

    private func frame1() -> HUDModel {
        rig.apply(.dawn, scene: scene)
        terrain = .frostwood
        plaza = (V2(0, 1.0), 2.3)
        trails = [[V2(1.8, 18), V2(1.0, 11), V2(0.5, 6), V2(0.1, 3.2)],
                  [V2(-1.7, -0.4), V2(-2.5, -3.4)],
                  [V2(1.8, -0.3), V2(3.7, -2.6)]]
        addTerrain()
        let forest = pineVariants()
        scatterPines(count: 120, variants: forest) { x, z in
            let r = sqrt(x * x + z * z)
            return r > 12.5 && !(abs(x) < 10.5 && z > -13) && z < 30
        }
        scatterRocks(count: 16) { x, z in
            sqrt(x * x + z * z) > 9 && !(abs(x) < 8 && z > 2)
        }
        for p: (Float, Float, Float) in [(-7.4, 9.6, 1.25), (8.0, 11.4, 1.35), (-5.6, 15.2, 1.0), (6.2, 16.4, 1.1),
                                         (-9.2, 3.2, 1.0), (9.6, 2.0, 1.15)] {
            pine(p.0, p.1, forest, scale: p.2)
        }

        addFire(1, 0, 1.0, lit: false)
        addModel(Buildings.townHall(tier: 1, lit: false), -3.6, -6.4, yaw: 0.38, lamps: false)
        addModel(Buildings.tent(lit: false), 4.6, -4.4, yaw: -0.55)
        addModel(Buildings.tent(lit: false), 5.6, 0.6, yaw: -1.15)
        scene.rootNode.addChildNode(Props.logPile().placed(-3.4, 3.6, yaw: 0.7))
        scene.rootNode.addChildNode(Props.stump().placed(3.2, 5.2))
        scene.rootNode.addChildNode(Props.crate(0.7).placed(-2.4, -2.4, yaw: 0.3))
        scene.rootNode.addChildNode(Props.crate(0.5).placed(-1.6, -3.0, yaw: -0.4))
        addLantern(3.0, 4.4, yaw: 2.5)
        scene.rootNode.addChildNode(Props.fence(length: 3.2).placed(-4.2, 12.6, yaw: 0.12))
        scene.rootNode.addChildNode(Props.fence(length: 3.2).placed(5.0, 13.2, yaw: -0.2))
        scene.rootNode.addChildNode(Props.signpost().placed(2.9, 9.2, yaw: -0.3))
        scene.rootNode.addChildNode(Props.rock(size: 0.85, seed: 5).placed(-4.6, 8.8, y: height(-4.6, 8.8) - 0.1))
        scene.rootNode.addChildNode(Props.rock(size: 0.6, seed: 8).placed(4.4, 7.8, y: height(4.4, 7.8) - 0.1))
        addFootprints(along: trails[0])

        let fire = V3(0, 0, 1.0)
        actor(Cast.maren, 1.9, 2.3, facing: fire, pose: still(.warm(0)))
        actor(Cast.chief, -1.9, 3.0, facing: fire, tool: Tools.axe(), pose: still(.ready))
        actor(Cast.villagerA, 3.5, -0.9, facing: fire, pose: { Pose.shiver($0) })
        actor(Cast.villagerB, -3.6, 0.4, facing: fire, pose: { Pose.shiver($0 + 1) })

        rig.setCamera(pos: V3(0, 21, 29), target: V3(0, 0.8, -3.2), fov: 46)
        focus = V3(0, 0.8, -3.2)
        return HUDModel(cash: "120", chapter: "Frostwood",
                        dialogue: .init(name: "Maren", line: "The furnace is cold. Start there, Chief."))
    }

    // MARK: - Frame 2: The Hearth (camp at dusk)

    private func frame2() -> HUDModel {
        rig.apply(.dusk, scene: scene)
        terrain = .frostwood
        plaza = (V2(0, 0.6), 2.6)
        trails = [[V2(1.4, 18), V2(0.8, 11), V2(0.3, 6.2), V2(0.1, 3.2)],
                  [V2(1.9, -1.2), V2(3.1, -1.7), V2(4.0, -3.6)],
                  [V2(-1.7, -1.8), V2(-2.6, -5.2)],
                  [V2(-2.3, 1.6), V2(-4.2, 2.4)],
                  [V2(2.4, 1.8), V2(4.6, 2.6)]]
        addTerrain()
        let forest = pineVariants()
        scatterPines(count: 110, variants: forest) { x, z in
            let r = sqrt(x * x + z * z)
            return r > 15 && !(abs(x) < 11 && z > -17) && z < 30
        }
        scatterRocks(count: 12) { x, z in
            sqrt(x * x + z * z) > 11 && !(abs(x) < 9 && z > 1)
        }
        for p: (Float, Float, Float) in [(-8.6, -4.4, 1.0), (8.8, -3.2, 1.0), (-8.4, 7.4, 1.0), (8.6, 8.0, 1.0),
                                         (2.4, -12.6, 1.0), (-3.0, -13.4, 1.0), (-7.6, 12.6, 1.3), (8.2, 13.4, 1.25),
                                         (-5.2, 16.4, 1.05), (5.8, 17.0, 1.1)] {
            pine(p.0, p.1, forest, scale: p.2)
        }

        addFire(3, 0, 0.6)
        addModel(Buildings.townHall(tier: 3), -3.4, -8.2, yaw: 0.3)
        addModel(Buildings.cookhouse(), 4.4, -6.8, yaw: -0.35)
        addModel(Buildings.house(), 0.4, -13.6, yaw: 0.05)
        addModel(Buildings.sawmill(), -5.4, 1.8, yaw: 1.1)
        addModel(Buildings.lodge(), 6.0, 2.6, yaw: -1.0)

        addLantern(-2.7, 4.8, yaw: 2.6)
        addLantern(2.9, 4.6, yaw: 0.5)
        addLantern(-1.6, -4.2, yaw: -1.2)
        scene.rootNode.addChildNode(Props.fence(length: 3.2).placed(-6.4, 7.4, yaw: 0.2))
        scene.rootNode.addChildNode(Props.fence(length: 3.2).placed(6.6, 7.6, yaw: -0.25))
        scene.rootNode.addChildNode(Props.logPile().placed(-4.6, 4.6, yaw: 0.9))
        scene.rootNode.addChildNode(Props.logPile(logs: 2, length: 1.8).placed(3.6, 6.0, yaw: -0.4))
        scene.rootNode.addChildNode(Props.crate(0.7).placed(2.5, -4.6, yaw: 0.4))
        scene.rootNode.addChildNode(Props.barrel().placed(7.4, -3.4))
        scene.rootNode.addChildNode(Props.barrel().placed(8.0, -2.8))
        scene.rootNode.addChildNode(Props.planks().placed(-3.6, -1.4, yaw: 0.5))
        scene.rootNode.addChildNode(Props.stump().placed(-3.2, 6.6))
        scene.rootNode.addChildNode(Props.signpost().placed(4.6, 8.6, yaw: -0.3))
        scene.rootNode.addChildNode(Props.rock(size: 0.8, seed: 6).placed(-4.4, 10.4, y: height(-4.4, 10.4) - 0.1))
        scene.rootNode.addChildNode(Props.rock(size: 0.6, seed: 2).placed(3.6, 11.6, y: height(3.6, 11.6) - 0.1))
        addFootprints(along: trails[0])

        actor(Cast.lumberjack, -2.75, 5.85, facing: V3(-3.2, 0, 6.6), tool: Tools.axe(), pose: still(.chop(0.58)))
        actor(Cast.runner, -2.5, 2.6, facing: V3(2, 0, 1.5), carrying: Tools.plankStack(4), pose: { Pose.carry($0 * 6) })
        actor(Cast.villagerB, -1.4, -2.6, facing: V3(0, 0, 0.6), pose: still(.warm(0)))

        let ch = local(4.4, -6.8, -0.35)
        let counter = ch(0.75, 2.6)
        actor(Cast.maren, ch(0.75, 2.15).0, ch(0.75, 2.15).1, yaw: -0.35, pose: still(.warm(1)))
        actor(Cast.villagerA, ch(0.6, 3.55).0, ch(0.6, 3.55).1, facing: V3(counter.0, 0, counter.1), pose: still(.idle(0)))
        actor(Cast.villagerB, ch(0.95, 4.4).0, ch(0.95, 4.4).1, facing: V3(counter.0, 0, counter.1), pose: still(.idle(2)))
        actor(Cast.villagerA, ch(0.55, 5.25).0, ch(0.55, 5.25).1, facing: V3(counter.0, 0, counter.1), pose: still(.idle(4)))
        actor(Cast.server, ch(2.3, 3.3).0, ch(2.3, 3.3).1, facing: V3(ch(0.75, 4.4).0, 0, ch(0.75, 4.4).1),
              carrying: Tools.tray(), pose: { Pose.carry($0 * 6 + 1) })

        actor(Cast.hunter, 5.2, 4.4, facing: V3(0, 0, -20), tool: Tools.spear(), pose: still(.ready))
        actor(Cast.chief, 1.0, 3.2, yaw: 0.25, tool: Tools.mug(), pose: { Pose.cheer($0) })

        rig.setCamera(pos: V3(0, 21, 30), target: V3(0, 0.8, -3.6), fov: 46)
        focus = V3(0, 0.8, -3.6)
        return HUDModel(cash: "12.4K", chapter: "Frostwood", objective: "Serve 6 meals", button: "Hire Lumberjack · 450")
    }

    // MARK: - Frame 3: The Bear (storm)

    private func frame3() -> HUDModel {
        rig.apply(.storm, scene: scene)
        terrain = .frostwood
        addTerrain()
        let forest = pineVariants()
        scatterPines(count: 130, variants: forest) { x, z in
            let dx = x, dz = z + 15
            let r = sqrt(dx * dx + dz * dz)
            let corridor = abs(x + 0.8) < 4.5 && z > -13.5 && z < -3
            return r > 8.5 && !corridor && z < 4
        }
        for p: (Float, Float) in [(-5.2, -12.2), (4.6, -11.6), (-6.4, -18.6), (6.6, -16.0), (-3.6, -21.5)] {
            pine(p.0, p.1, forest, scale: 1.15)
        }
        scene.rootNode.addChildNode(Props.rock(size: 1.5, seed: 4).placed(-4.0, -17.6, y: height(-4.0, -17.6) - 0.1))
        scene.rootNode.addChildNode(Props.rock(size: 1.0, seed: 9).placed(4.4, -13.4, y: height(4.4, -13.4) - 0.1))
        scene.rootNode.addChildNode(Props.logPile(logs: 1, length: 3.4, radius: 0.3).placed(4.8, -18.2, yaw: 0.5,
                                                                                         y: height(4.8, -18.2)))
        addModel(Buildings.house(w: 3.4, d: 2.8), 7.0, -27, yaw: -0.55)
        addLantern(-2.0, -13.2, yaw: 0.4, intensity: 9)

        let bearPos = V3(1.5, 0, -16.4)
        let bear = Bear(size: 1.15)
        bear.root.placed(bearPos.x, bearPos.z, yaw: atan2(-0.5 - bearPos.x, -14.3 - bearPos.z), y: height(bearPos.x, bearPos.z))
        bear.pose(rearAmount: 0.78, headPitch: 0.25, stride: 0.25)
        scene.rootNode.addChildNode(bear.root)

        let bear2 = Bear(size: 1.05)
        bear2.root.placed(5.4, -22.0, yaw: atan2(-0.5 - 5.4, -15 - (-22.0)), y: height(5.4, -22.0))
        bear2.pose(rearAmount: 0.0, headPitch: 0.15, stride: 0.35)
        scene.rootNode.addChildNode(bear2.root)

        for p: (Float, Float, Float) in [(0.6, -15.4, 0.9), (2.6, -15.2, 0.7), (1.9, -17.6, 1.0)] {
            scene.rootNode.addChildNode(Props.snowMound(w: p.2, h: 0.3, d: p.2).placed(p.0, p.1, y: height(p.0, p.1)))
        }

        actor(Cast.chief, -0.5, -14.3, facing: bearPos, tool: Tools.axe(), pose: still(.chop(0.5)))
        actor(Cast.hunter, -1.1, -16.6, facing: bearPos, tool: Tools.spear(), pose: still(.thrust(0.4)))

        rig.setCamera(pos: V3(-2.2, 2.2, -7.2), target: V3(0.4, 1.5, -15.6), fov: 56)
        focus = V3(0.4, 1.5, -15.6)
        return HUDModel(cash: "31.0K", chapter: "Whiteout Ridge", mode: "Bear Rush",
                        objective: "Drive it back", button: "Rally · Horn")
    }

    // MARK: - Frame 4: The Beacon (Aurora Basin, night)

    private func frame4() -> HUDModel {
        rig.apply(.night, scene: scene)
        terrain = .frostwood
        addTerrain()
        let forest = pineVariants()
        scatterPines(count: 110, variants: forest) { x, z in
            let r = sqrt(x * x + (z + 9) * (z + 9))
            return r > 24 && z < 12 && !(abs(x) < 6 && z < -12)
        }

        let beacon = Buildings.beacon(height: 10.5, lit: true)
        beacon.node.placed(0, -9.5)
        beacon.light.intensity *= lamps
        scene.rootNode.addChildNode(beacon.node)

        let ruins: [(Float, Float, Float, Int)] = [(-5.6, -5.6, 3.4, 1), (5.8, -5.0, 2.2, 2), (-7.6, -10.5, 4.6, 3),
                                                   (7.8, -11.4, 3.8, 4), (3.2, -2.6, 1.3, 5), (-3.4, -3.2, 1.9, 6)]
        for r in ruins {
            scene.rootNode.addChildNode(ruinColumn(h: r.2, seed: r.3).placed(r.0, r.1, y: height(r.0, r.1) - 0.05))
        }
        scene.rootNode.addChildNode(Props.crystal(h: 2.4, seed: 3, lit: true).placed(-4.4, -7.0, y: height(-4.4, -7.0)))
        scene.rootNode.addChildNode(Props.crystal(h: 1.8, seed: 5, lit: true).placed(4.8, -8.0, y: height(4.8, -8.0)))
        scene.rootNode.addChildNode(Props.crystal(h: 1.2, seed: 8, lit: true).placed(-2.6, -12.6, y: height(-2.6, -12.6)))
        addLantern(-4.7, 0.4, yaw: 0.2)
        addLantern(4.7, 0.4, yaw: 2.9)

        let north = V3(0, 0, -9.5)
        actor(Cast.chief, 0, -3.4, facing: north, pose: still(.idle(0)))
        actor(Cast.sela, 1.2, -3.0, facing: north, pose: { Pose.cheer($0 + 0.4) })
        actor(Cast.maren, -1.3, -3.1, facing: north, pose: still(.warm(0)))
        actor(Cast.hunter, 2.5, -1.8, facing: north, tool: Tools.spear(), pose: still(.idle(1)))
        actor(Cast.villagerA, -2.6, -1.7, facing: north, torch: true, pose: { Pose.cheer($0 + 1.1) })
        actor(Cast.villagerB, -3.6, -0.4, facing: north, pose: still(.idle(2)))
        actor(Cast.villagerA, 3.6, -0.5, facing: north, torch: true, pose: still(.idle(3)))
        actor(Cast.villagerB, 2.2, 0.3, facing: north, pose: { Pose.cheer($0 + 0.8) })
        actor(Cast.lumberjack, -2.0, 0.7, facing: north, torch: true, pose: still(.idle(5)))
        actor(Cast.runner, 0.6, 0.8, facing: north, pose: { Pose.cheer($0 + 1.6) })

        rig.setCamera(pos: V3(0, 3.0, 20), target: V3(0, 5.6, -9.5), fov: 56)
        focus = V3(0, 3.0, -6)
        return HUDModel(cash: "96.5K", chapter: "Aurora Basin", objective: "Light the beacon",
                        dialogue: .init(name: "Sela", line: "The storm never put them out. Someone did."))
    }

    // MARK: - Frame 5: The Expedition (Icefall Pass)

    private func frame5() -> HUDModel {
        rig.apply(.day, scene: scene)
        terrain = .gorge
        var trail: [V2] = []
        for t: (Float, Float) in [(16, -1.5), (8, -1.5), (2, -1.5), (-6, -1.4), (-16, 1.4), (-28, -1.4), (-40, -1.5)] {
            trail.append(V2(gorgeCentre(t.0) + t.1, t.0))
        }
        trails = [trail]
        addTerrain()

        // trailhead gate: the party has just walked through it
        let gz: Float = 11.5
        let gx: Float = 2.6
        let gate = Model()
        for sx: Float in [-1, 1] {
            gate.matte.box(0.32, 3.6, 0.32, r: 0.08, at: sx * 2.3, 1.8, 0, color: ao(Pal.woodDark, 0, 3.6, 0.75))
            gate.matte.box(0.5, 0.16, 0.5, r: 0.05, at: sx * 2.3, 3.68, 0, color: solid(Pal.snow))
        }
        gate.matte.box(5.4, 0.3, 0.36, r: 0.08, at: 0, 3.3, 0, color: solid(Pal.wood))
        gate.matte.box(2.2, 0.9, 0.06, r: 0.03, at: 0, 2.7, 0.05, color: solid(Pal.chiefRed))
        gate.matte.box(0.42, 0.42, 0.07, r: 0.03, at: 0, 2.72, 0.06, rz: .pi / 4, color: solid(Pal.gold))
        gate.lamp.box(0.2, 0.28, 0.2, r: 0.04, at: -2.3, 2.5, 0.3, color: solid(V4(1, 1, 1, 1)))
        gate.lamp.box(0.2, 0.28, 0.2, r: 0.04, at: 2.3, 2.5, 0.3, color: solid(V4(1, 1, 1, 1)))
        scene.rootNode.addChildNode(gate.node().placed(gx, gz, y: height(gx, gz)))

        var z: Float = 14
        var k = 0
        while z > -50 {
            let cx = gorgeCentre(z)
            for side: Float in [-1, 1] {
                let off = Float.random(in: 6.4...8.8, using: &rng)
                let w = Float.random(in: 4...7, using: &rng)
                let h = Float.random(in: 5...11, using: &rng)
                let d = Float.random(in: 4...7, using: &rng)
                let x = cx + side * off
                scene.rootNode.addChildNode(Props.iceBlock(w: w, h: h, d: d, seed: k).placed(x, z, y: height(x, z) - 1.5))
                k += 1
            }
            z -= Float.random(in: 3.6...5.2, using: &rng)
        }
        for p: (Float, Float, Float, Int) in [(-2.4, -4.0, 1.5, 1), (2.9, -8.5, 1.2, 2), (-2.6, -14.0, 1.8, 3),
                                              (3.0, -20.0, 1.4, 4), (-2.3, -27.0, 1.7, 5)] {
            let x = gorgeCentre(p.1) + p.0
            scene.rootNode.addChildNode(Props.crystal(h: p.2, seed: p.3).placed(x, p.1, y: height(x, p.1)))
        }
        for p: (Float, Float, Float, Int) in [(-2.8, 3.4, 1.0, 3), (3.1, -1.6, 0.9, 6), (-3.0, -22.5, 1.2, 8)] {
            let x = gorgeCentre(p.1) + p.0
            scene.rootNode.addChildNode(Props.rock(size: p.2, seed: p.3).placed(x, p.1, y: height(x, p.1) - 0.1))
        }

        for c: (Float, Float) in [(-6, -1.6), (-16, 1.6), (-28, -1.6)] {
            let x = gorgeCentre(c.0) + c.1, y = height(x, c.0)
            let cache = Model()
            cache.matte.box(0.9, 0.7, 0.9, r: 0.06, at: 0, 0.35, 0, color: ao(Pal.wood, 0, 0.7, 0.78))
            cache.matte.box(0.94, 0.1, 0.94, r: 0.03, at: 0, 0.5, 0, color: solid(Pal.steelDark))
            cache.part(Mats.shared.rune).box(0.5, 0.06, 0.5, r: 0.02, at: 0, 0.73, 0, color: solid(V4(1, 1, 1, 1)))
            scene.rootNode.addChildNode(cache.node().placed(x, c.0, yaw: 0.3, y: y))
            addLight(at: V3(x, y + 1.0, c.0), color: 0x5CF2C8, intensity: 26, distance: 4.5)
        }

        let b1 = Bear(size: 1.05)
        let b1x = gorgeCentre(-10) + 1.2
        b1.root.placed(b1x, -10, yaw: atan2(gorgeCentre(1) + 2 - b1x, 1 + 10), y: height(b1x, -10))
        b1.pose(rearAmount: 0.25, headPitch: 0.1)
        scene.rootNode.addChildNode(b1.root)
        let b2 = Bear(size: 1.05)
        let b2x = gorgeCentre(-22) - 0.6
        b2.root.placed(b2x, -22, yaw: atan2(gorgeCentre(1) - b2x, 1 + 22), y: height(b2x, -22))
        b2.pose(rearAmount: 0.0, headPitch: 0.1, stride: 0.3)
        scene.rootNode.addChildNode(b2.root)

        actor(Cast.chief, gorgeCentre(5) - 1.5, 5, facing: V3(gorgeCentre(-10), 0, -10), torch: true,
              pose: { Pose.walk($0 * 6) })
        actor(Cast.hunter, gorgeCentre(1.5) + 1.2, 1.5, facing: V3(gorgeCentre(-10), 0, -10), tool: Tools.spear(),
              pose: { Pose.walk($0 * 6 + 1.4) })

        rig.setCamera(pos: V3(gorgeCentre(24), 13, 25), target: V3(gorgeCentre(-4), 1.5, -6), fov: 50)
        focus = V3(gorgeCentre(-4), 1.5, -6)
        return HUDModel(cash: "48.2K", chapter: "Icefall Pass", mode: "Expedition", objective: "Caches 1 / 3")
    }

    // MARK: - Frame 6: The Crown (climax)

    private func frame6() -> HUDModel {
        var look = Look.night
        look.aurora = 1.5
        look.snowRate = 75
        look.fStop = 4.0
        rig.apply(look, scene: scene)
        terrain = .frostwood
        plaza = (V2(0, 0.5), 2.6)
        trails = [[V2(1.2, 18), V2(0.7, 11), V2(0.2, 6), V2(0.05, 3.1)]]
        addTerrain()
        let forest = pineVariants()
        scatterPines(count: 90, variants: forest) { x, z in
            let r = sqrt(x * x + z * z)
            return r > 20 && !(abs(x) < 13 && z > -8) && z < 20
        }

        let beacon = Buildings.beacon(height: 17, lit: true, seed: 4)
        beacon.node.placed(0, -17)
        beacon.light.intensity *= lamps
        scene.rootNode.addChildNode(beacon.node)

        let clouds: [(Float, Float, Float, Float, Int)] = [(-42, 34, -70, 22, 1), (-62, 26, -52, 18, 2), (-30, 52, -92, 20, 3),
                  (44, 36, -72, 22, 4), (64, 28, -54, 18, 5), (32, 54, -94, 20, 6)]
        for c in clouds {
            scene.rootNode.addChildNode(cloud(radius: c.3, seed: c.4).placed(c.0, c.1, yaw: 0, y: c.2))
        }

        addFire(3, 0, 0.5)
        addModel(Buildings.townHall(tier: 3), -4.4, -3.6, yaw: 0.4)
        addModel(Buildings.cookhouse(), 4.8, -3.0, yaw: -0.4)
        addModel(Buildings.tent(lit: true), -3.4, 4.4, yaw: 0.3)
        addModel(Buildings.tent(lit: true), 3.6, 4.6, yaw: -0.3)
        addLantern(-2.6, 3.2, yaw: 2.6)
        addLantern(2.8, 3.2, yaw: 0.5)
        scene.rootNode.addChildNode(Props.logPile().placed(-5.6, 2.2, yaw: 0.6))

        let north = V3(0, 0, -17)
        actor(Cast.chief, 0, -1.6, facing: north, torch: true, pose: still(.idle(0)))
        actor(Cast.maren, -1.3, -1.2, facing: north, pose: still(.warm(0)))
        actor(Cast.sela, 1.4, -1.4, facing: north, pose: { Pose.cheer($0) })
        actor(Cast.hunter, 2.9, -0.6, facing: north, tool: Tools.spear(), pose: still(.ready))
        actor(Cast.lumberjack, -3.0, -0.2, facing: north, torch: true, pose: { Pose.cheer($0 + 0.7) })
        actor(Cast.villagerA, -4.6, 0.6, facing: north, pose: still(.idle(2)))
        actor(Cast.villagerB, 4.6, 0.8, facing: north, torch: true, pose: still(.idle(3)))
        actor(Cast.runner, -2.2, 2.2, facing: north, pose: { Pose.cheer($0 + 1.3) })
        actor(Cast.server, 2.4, 2.4, facing: north, pose: { Pose.cheer($0 + 0.3) })

        rig.setCamera(pos: V3(0, 6, 36), target: V3(0, 8.5, -12), fov: 50)
        focus = V3(0, 6, -6)
        return HUDModel(cash: "1.2M", chapter: "Glacial Crown", objective: "Keep the light",
                        dialogue: .init(name: "Maren", line: "A light kept by one dies. Kept by many, it endures."))
    }
}
