//
//  RKCamp.swift
//  whiteout Idle
//
//  The Frostwood camp as RealityKit content: terrain, forest and the props
//  that never change, laid out as in the approved storyboard (frame 01,
//  "First Light"). The game layer adds the people and everything that changes
//  as the camp grows; nothing here knows the economy.
//

import UIKit
import RealityKit
import simd

/// Kit props that the exported art does not have (tents, fences, crates, log
/// piles, signposts, lantern posts), converted once and shared.
@MainActor
enum RKKit {
    private static var cache: [String: Entity] = [:]

    private static func shared(_ key: String, _ make: () -> Entity?) -> Entity? {
        if let base = cache[key] { return base.clone(recursive: true) }
        guard let base = make() else { return nil }
        cache[key] = base
        return base.clone(recursive: true)
    }

    private static func single(_ key: String, _ make: () -> MeshBuilder) -> Entity? {
        shared(key) {
            guard let model = make().rkModel() else { return nil }
            let e = Entity()
            e.addChild(model)
            return e
        }
    }

    /// A real front porch, lit panes and a tower as the camp grows.
    static func hall(upgraded: Bool) -> Entity? {
        shared("cabin-\(upgraded)") {
            let model = Model()
            var spec = Buildings.CabinSpec(w: 4.65, d: 3.45, wallH: 2.42, roofH: 1.48)
            spec.tower = upgraded
            spec.banners = upgraded
            spec.porch = upgraded
            Buildings.cabin(spec, into: model)
            dressCabin(model)
            let house = model.rkEntity()
            if let flue = model.smoke.first {
                let smoke = chimneySmoke()
                smoke.position = flue
                house.addChild(smoke)
            }
            return house
        }
    }

    static func timberDeck() -> Entity? {
        single("timber-deck") {
            let b = MeshBuilder()
            let span = 2 * ProjectDeck.halfWidth
            let wood = solid(Pal.wood)
            let brass = solid(Pal.c(0xECB348))
            b.box(span, 0.21, span, r: 0.08, at: 0, -0.014, 0, color: solid(Pal.woodDeep))
            for side: Float in [-1, 1] {
                let x = side * ProjectDeck.socketX
                b.box(0.25, 0.14, span, r: 0.025, at: x, 0.07, 0, color: wood)
                b.box(2.34, 0.14, 0.18, r: 0.025, at: 0, 0.07, side * 1.32, color: wood)
                b.box(0.23, 0.07, 0.72, r: 0.025, at: x, 0.125, 0.37, color: brass)
                b.box(0.11, 0.035, 0.55, r: 0.012, at: x, 0.152, 0.37, color: solid(Pal.woodDeep))
                for z: Float in [-1.23, 1.23] {
                    b.box(0.33, 0.12, 0.36, r: 0.035, at: x, 0.11, z, color: brass)
                    b.cyl(radius: 0.066, height: 0.05, at: x, 0.17, z, segments: 6, color: solid(Pal.woodDeep))
                }
                b.box(0.56, 0.10, 0.21, r: 0.045, at: side*0.84, 0.15, -1.32, color: solid(Pal.snow))
                b.sphere(radius: 0.15, at: side*1.36, 0.13, -0.82, sy: 0.55, sz: 1.65, color: solid(Pal.snow))
            }
            return b
        }
    }

    static func tent(lit: Bool = false) -> Entity? {
        shared("tent-\(lit)") { Buildings.tent(lit: lit).rkEntity() }
    }

    /// The storyboard's hearth: a stone dome under a tripod and its pot.
    static func furnace(lit: Bool) -> Entity? {
        shared("furnace-\(lit)") { hearth(lit: lit) }
    }

    /// The storyboard's snow-laden pine, in the sizes the scatter uses.
    static func pine(variant: Int, harvestable: Bool = false) -> Entity? {
        single("pine-\(variant)-\(harvestable)") {
            let h: Float = harvestable ? 4.82 : 3.65 + Float(variant) * 0.4
            let radius: Float = harvestable ? 1.04 : 1.22 + Float(variant % 3) * 0.14
            let b = MeshBuilder()
            b.cyl(radius: harvestable ? 0.20 : 0.16, height: h * (harvestable ? 0.73 : 0.44),
                  at: 0, h * (harvestable ? 0.32 : 0.18), 0,
                  segments: 8, color: ao(Pal.woodDark, 0, 1, 0.7))
            // Stagger the lobes of the boughs. Each tier has a dark underside
            // and a separate overhanging lip of snow.
            for level in 0..<4 {
                let f = Float(level) / 3
                let y = h * (harvestable ? (0.55 + 0.27 * f) : (0.18 + 0.56 * f))
                let r = radius * (1 - f * 0.63)
                let span = h * (harvestable ? (0.32 - 0.10 * f) : (0.41 - 0.14 * f))
                let angle = Float(level) * 1.9 + Float(variant)
                @MainActor func tier(_ profile: [V2], color: ColorFn) {
                    var raw = Gen.lathe(profile, segments: 16, smooth: false)
                    for i in raw.p.indices {
                        var v = raw.p[i]
                        let a = atan2(v.z, v.x)
                        let lobe = (cos(8 * a) + 1) * 0.5
                        let weight = simd_length(V2(v.x, v.z))
                        let shape = 0.81 + 0.19 * lobe + 0.05 * cos(3 * a + angle)
                        v.y -= weight * (0.08 * lobe + 0.035 * sin(3 * a + angle))
                        raw.p[i] = V3(v.x * shape * r, v.y * span, v.z * shape * r)
                    }
                    b.raw(raw.flat(), at: 0, y, 0, ry: angle, color: color)
                }
                tier([V2(0,0.15), V2(1,0), V2(0.48,0.55), V2(0,0.97)]) { _, n in
                    mixc(Pal.pineDark, Pal.pineLight, clampf(n.y, 0, 1))
                }
                tier([V2(0,0.24), V2(0.94,0.17), V2(0.90,0.26), V2(0.36,0.67), V2(0,1)]) { _, n in
                    mixc(Pal.snowBlue, Pal.snow, smoothstep(-0.35, 0.58, n.y))
                }
            }
            return b
        }
    }

    static func lanternPost() -> (model: Entity, lamp: V3)? {
        guard let model = shared("lantern", { Props.lanternPost().model.rkEntity() }) else { return nil }
        return (model, Props.lanternPost().lamp)
    }

    static func logPile(logs: Int = 3, length: Float = 2.2) -> Entity? {
        single("logs-\(logs)-\(length)") { Props.logPileBuilder(logs: logs, length: length) }
    }

    static func crate(_ s: Float) -> Entity? {
        single("crate-\(s)") { Props.crateBuilder(s) }
    }

    static func fence(length: Float) -> Entity? {
        single("fence-\(length)") { Props.fenceBuilder(length: length) }
    }

    static func signpost() -> Entity? {
        single("signpost") { Props.signpostBuilder() }
    }
}

@MainActor
final class RKCamp {
    /// Where the furnace stands; the camp is laid out around it.
    static let fire = V2(0, 1.0)
    // Centre of the Chief at the inside of the perimeter rails.
    static let walkMin = V2(-13, -17)
    static let walkMax = V2(13, 19.5)
    static let huntGate = V2(0, -17.6)
    static let huntMin = V2(-40, -78)
    static let huntMax = V2(10, -17.6)
    private(set) var huntingGate: RKHuntGate?
    private(set) var passOpen = false
    private var passGate: CampSolid?

    let root = Entity()
    let terrain: RKTerrain
    var deck: ProjectDeck?

    /// Feet and contact shadows use the top surface, scenery stays seated in snow.
    func walkingHeight(_ x: Float, _ z: Float) -> Float {
        let snow = height(x, z)
        if x > 14 {
            for stand in WorldLayout.stands where abs(x - stand.x) < 1.4 && abs(z - stand.y) < 1.4 {
                let d = simd_distance(V2(x, z), stand)
                return mixf(0.135, snow, smoothstep(0.95, 1.4, d))
            }
        }
        return deck?.floor(at: V2(x, z), snow: snow) ?? snow
    }
    private(set) var solids: [CampSolid] = []
    /// How long each build phase took, for the diagnostics file.
    private(set) var timings: [String] = []
    private var rng = SplitMix(seed: 2026)
    private let pineCount = 6
    private let rockVariants = ["prp_rock_l_a", "prp_rock_s_a", "prp_rock_s_b"]

    init() {
        // The trail in, then the paths the camp grows along: town hall,
        // cookhouse, timberline, mill, stall and woodlot.
        let trails = [[V2(0, 30), V2(0, 20.1), V2(1.8, 17.5), V2(1.0, 11), V2(0.5, 6), V2(0.1, 3.2)],
                      [V2(-1.7, -0.4), V2(-3.9, -4.8), V2(-5.7, -7.1)],
                      [V2(0.2, -3.7), V2(2.9, -6.7), V2(5.3, -7.3)],
                      [V2(0.0, -1.3), V2(0, -9.6), V2(0, -17.6), V2(0.3, -20.2), V2(-1.2, -24.4)],
                      [V2(-1.8, 0.8), V2(-4.7, 2.3), V2(-6.8, 5.9)],
                      [V2(-0.4, 4.4), V2(-1.9, 8.1)],
                      [V2(1.2, 5.0), V2(3.1, 5.4), V2(5.4, 6.3)]]
        terrain = RKTerrain(kind: .frostwood, trails: trails, plaza: (RKCamp.fire, 2.3))
        for i in [0, 1, 3, 6] { terrain.addFootprints(along: trails[i]) }
    }

    /// Ground height at a camp position.
    func height(_ x: Float, _ z: Float) -> Float { terrain.height(x, z) }

    func build() async {
        let t0 = ProcessInfo.processInfo.systemUptime
        func mark(_ name: String) {
            let now = ProcessInfo.processInfo.systemUptime
            timings.append(String(format: "%@=%.2fs", name, now - t0))
        }
        await terrain.build()
        root.addChild(terrain.root)
        mark("terrain")

        // Distant scenery has no colliders, so keep it beyond both valleys.
        scatterPines(count: 100) { x, z in
            (abs(x) > 15 || z < -33) && z < 30 && !BearRange.containsScenery(x, z)
        }
        scatterRocks(count: 12) { x, z in
            (abs(x) > 15 || z < -34) && !BearRange.containsScenery(x, z)
        }

        // The market and mill occupy the western hillside. Keep the central
        // trail clear all the way from the hearth to the north gate.
        let forest: [(Float, Float, Float)] = [
            (-10.9, 8.7, 1.2), (10.35, 10.5, 1.3), (-6, 15.8, 1.15), (6.2, 16.4, 1.1),
            (-11.9, 3.6, 1.05), (11.85, 3.6, 1.1), (-12,-13.8,1.15), (-9.1,-15.7,0.86),
            (-6.3,-15.1,0.97), (-3.8,-16.2,1.16), (3.9,-16.1,1.16), (6,-15.9,0.85),
            (11.5,-13.9,1.22), (11.8,-9.7,0.96), (-11.7,-7.9,1.1), (-11.8,-0.6,0.84),
            (-8.7,11.2,1.05), (-5.8,11.6,0.82), (8.4,12.9,1.07), (3.6,13.8,0.77),
            (-7.7,-19.6,0.97), (7.7,-20.1,1.42), (8.4,-22.4,0.98)
        ]
        for (x,z,size) in forest { pine(x, z, scale: size) }
        BearRange.build(in: self)
        mark("forest")
        buildPerimeter()
        huntingGate = RKHuntGate(camp: self)

        placeSolid(RKKit.logPile(length: 1.65), -8.75, 5.37, yaw: 1.24)
        placeSolid(RKKit.crate(0.68), -9.65, -6.82, yaw: 0.32)
        placeSolid(RKKit.crate(0.49), -9.02, -6.78, yaw: -0.24)
        lantern(7.04, 3.1, yaw: 2.5, power: 0.65)
        lantern(-3.32, -3.95, yaw: -0.3, power: 0.8)
        placeSolid(RKKit.fence(length: 1.85), -6.25, -5.43, yaw: 0.26)
        placeSolid(RKKit.fence(length: 1.85), 10.81, -1.48, yaw: -0.22)
        placeSolid(RKKit.crate(0.6), -4.1, 7.47, yaw: -0.27)
        placeSolid(RKKit.crate(0.41), -4.08, 8.03, yaw: 0.2)
        placeSolid(RKKit.signpost(), 1.76, 9.15, yaw: -0.3, trunk: 0.14)
        placeSolid(RKAssets.model("prp_rock_l_a"), -10.25, 9.84, scale: 1.6, sink: 0.1)
        placeSolid(RKAssets.model("prp_rock_s_a"), 9.78, 6.08, scale: 1.9, sink: 0.1)
        placeSolid(RKAssets.model("prp_rock_l_a"), -7.64, -21.32, scale: 1.6, sink: 0.12)
        placeSolid(RKAssets.model("prp_rock_s_a"), 8.85, -26.83, scale: 1.85, sink: 0.12)
        dressPlaza()
        mark("camp")
    }

    // MARK: - Perimeter

    /// One batched mesh per straight run. The caller places it at the midpoint
    /// of the two ends. These rails also continue along the expedition trail.
    static func snowFence(from start: V2, to end: V2, gate: Bool = false) -> Entity {
        let b = MeshBuilder()
        let span = end - start
        let length = simd_length(span)
        let axis = V3(span.x, 0, span.y) / length
        func point(_ t: Float, _ y: Float) -> V3 {
            axis * (length * (t - 0.5)) + V3(0, y, 0)
        }
        let sections = max(1, Int((length / 1.9).rounded()))
        for i in 0...sections {
            let inset: Float = i == 0 ? 0.11 : i == sections ? -0.11 : 0
            let p = point(Float(i) / Float(sections) + inset / length, 0)
            b.cyl(radius: 0.095, height: 1.08, at: p.x, 0.37, p.z, segments: 8,
                  color: ao(Pal.woodDark, 0, 0.9, 0.62))
            b.cone(top: 0.074, bottom: 0.115, height: 0.085, at: p.x, 0.945, p.z,
                   segments: 8, color: solid(Pal.snow))
            if gate || i.isMultiple(of: 4) {
                b.cyl(radius: 0.099, height: 0.09, at: p.x, 0.82, p.z,
                      segments: 8, color: solid(Pal.chiefRed))
            }
        }
        let wood = gate ? Pal.roofDark : Pal.wood
        for y: Float in [0.32, 0.68] {
            b.cylBetween(point(0, y), point(1, y), radius: 0.063, segments: 8, color: solid(wood))
        }
        b.cylBetween(point(0, 0.73), point(1, 0.73), radius: 0.044,
                     segments: 6, color: solid(Pal.snow))
        if gate {
            for h: Float in [0.30, 0.70] {
                b.cylBetween(point(0.05, h), point(0.95, 1 - h),
                             radius: 0.052, segments: 6, color: solid(Pal.woodLight))
            }
        }
        let root = Entity()
        if let mesh = b.rkModel() { root.addChild(mesh) }
        return root
    }

    private func buildPerimeter() {
        // 48 cm body radius and 12 cm for the capped posts. Nothing blocks
        // open snow between the old camp limits and this fence.
        let lo = Self.walkMin - V2(repeating: 0.60)
        let hi = Self.walkMax + V2(repeating: 0.60)
        let left = V2(-1.3, hi.y), right = V2(1.3, hi.y)
        let nw = lo, ne = V2(hi.x, lo.y), sw = V2(lo.x, hi.y), se = hi
        // Only the farm has rails. Its north wall opens into the forest.
        for (a, b) in [(nw, V2(-2, lo.y)), (V2(2, lo.y), ne),
                       (nw, sw), (sw, left), (right, se)] + WorldLayout.rails {
            let mid = (a + b) / 2
            placeSolid(Self.snowFence(from: a, to: b), mid.x, mid.y)
        }
        let gate = Self.snowFence(from: left, to: right, gate: true)
        place(gate, 0, hi.y)
        let panel = CampSolid(gate)
        passGate = panel
        solids.append(panel)
    }

    func setPassOpen(_ open: Bool) {
        guard open != passOpen, let gate = passGate else { return }
        passOpen = open
        gate.entity.isEnabled = !open
        if open { solids.removeAll { $0 === gate } }
        else { solids.append(gate) }
    }

    // MARK: - Placement

    @discardableResult
    func place(_ entity: Entity?, _ x: Float, _ z: Float, yaw: Float = 0, scale: Float = 1, sink: Float = 0) -> Entity? {
        guard let entity else { return nil }
        entity.position = V3(x, height(x, z) - sink, z)
        entity.orientation = simd_quatf(angle: yaw, axis: V3(0, 1, 0))
        entity.scale = SIMD3(repeating: scale)
        root.addChild(entity)
        return entity
    }

    @discardableResult
    func place(_ id: String, _ x: Float, _ z: Float, yaw: Float = 0, scale: Float = 1, sink: Float = 0) -> Entity? {
        place(RKAssets.model(id), x, z, yaw: yaw, scale: scale, sink: sink)
    }

    func placeSolid(_ model: Entity?, _ x: Float, _ z: Float, yaw: Float = 0,
               scale: Float = 1, sink: Float = 0, trunk: Float? = nil, id: String? = nil) {
        if let entity = place(model, x, z, yaw: yaw, scale: scale, sink: sink) {
            solids.append(CampSolid(entity, trunk: trunk, id: id))
        }
    }

    /// Kit lantern post with its warm point light.
    func lantern(_ x: Float, _ z: Float, yaw: Float, power: Float = 1) {
        guard let (model, lamp) = RKKit.lanternPost() else { return }
        let y = height(x, z)
        placeSolid(model, x, z, yaw: yaw, trunk: 0.13)
        let q = simd_quatf(angle: yaw, axis: V3(0, 1, 0))
        let p = V3(x, y, z) + q.act(lamp)
        let light = Entity()
        light.position = p
        // Same units as the sun (see RKStage.sunScale): about 4,500 lights a
        // pool of snow 1.6 m below the lamp.
        light.components.set(PointLightComponent(color: UIColor(hex: 0xFFB45A), intensity: 4500 * power,
                                                 attenuationRadius: 8))
        root.addChild(light)
    }

    private func pine(_ x: Float, _ z: Float, scale: Float = 1.1) {
        let v = Int.random(in: 0..<pineCount, using: &rng)
        let tree = RKKit.pine(variant: v)
        tree?.name = "region-pine"
        placeSolid(tree, x, z, yaw: Float.random(in: 0...6.28, using: &rng), scale: scale, sink: 0.06, trunk: 0.22 * scale)
    }

    private func scatterPines(count: Int, accept: (Float, Float) -> Bool) {
        var placed = 0, tries = 0
        while placed < count && tries < count * 40 {
            tries += 1
            let x = Float.random(in: -75...75, using: &rng)
            let z = Float.random(in: -100...32, using: &rng)
            guard accept(x, z), !(x > 13 && x < 77 && z > -47 && z < 43) else { continue }
            let v = Int.random(in: 0..<pineCount, using: &rng)
            let s = Float.random(in: 0.8...1.35, using: &rng)
            let yaw = Float.random(in: 0...6.28, using: &rng)
            place(RKKit.pine(variant: v), x, z, yaw: yaw, scale: s, sink: 0.06)
            placed += 1
        }
    }

    private func scatterRocks(count: Int, accept: (Float, Float) -> Bool) {
        var placed = 0, tries = 0
        while placed < count && tries < count * 40 {
            tries += 1
            let x = Float.random(in: -40...40, using: &rng)
            let z = Float.random(in: -50...20, using: &rng)
            guard accept(x, z), !(x > 13 && x < 77 && z > -47 && z < 43) else { continue }
            let s = Float.random(in: 0.5...1.5, using: &rng)
            let id = rockVariants[Int.random(in: 0..<rockVariants.count, using: &rng)]
            place(id, x, z, yaw: Float.random(in: 0...6.28, using: &rng),
                  scale: s * (id == "prp_rock_l_a" ? 1.9 : 3.2), sink: 0.05)
            placed += 1
        }
    }
}
