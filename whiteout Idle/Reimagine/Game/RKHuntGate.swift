// North entrance to the hunting grounds. Only the two stone footings are
// permanent obstacles. The camp adds a cross barrier until hunting unlocks.
import RealityKit
import simd

@MainActor
final class RKHuntGate {
    static let center = RKCamp.huntGate
    static let postRadius: Float = 0.32

    private let lintel: CampSolid
    private let left = Entity()
    private let right = Entity()
    private let latch = Entity()
    private var travel: Float = 0
    private var opening = false

    init(camp: RKCamp) {
        let center = Self.center
        let jamb = Self.post()
        for side: Float in [-1, 1] {
            camp.placeSolid(jamb.clone(recursive: true), center.x + side * 2, center.y,
                            trunk: Self.postRadius)
        }
        let roof = Self.roof()
        camp.place(roof, center.x, center.y)
        // The lintel participates in sight-line fading only. A wide collider
        // here would make the gate impassable even with both panels retracted.
        lintel = CampSolid(roof)

        for (side, panel) in [(Float(-1), left), (Float(1), right)] {
            if let mesh = Self.leaf(side: side) { panel.addChild(mesh) }
            camp.place(panel, center.x, center.y)
        }
        let lock = MeshBuilder()
        lock.torus(ring: 0.164, pipe: 0.044, at: 0, 1.20, 0.21, rx: .pi / 2, color: solid(Pal.ember))
        lock.box(0.48, 0.35, 0.145, r: 0.045, at: 0, 1.0, 0.22, color: solid(Pal.scarf))
        lock.sphere(radius: 0.053, at: 0, 1.038, 0.294, sz: 0.34, segments: 10, color: solid(Pal.navy))
        lock.box(0.043, 0.106, 0.026, r: 0.01, at: 0, 0.979, 0.295, color: solid(Pal.navy))
        if let mesh = lock.rkModel() { latch.addChild(mesh) }
        camp.place(latch, center.x, center.y)
    }

    /// Begin opening well before the threshold and close only when everyone
    /// is clear. A late frame or a fast runner still gets a clear passage.
    func update(unlocked: Bool, distance: Float, dt: Float) {
        let locked = !unlocked
        if latch.isEnabled != locked { latch.isEnabled = locked }
        opening = unlocked && distance < (opening ? 7.5 : 6.0)
        let next: Float
        if !unlocked { next = 0 }
        else if opening { next = distance < 3.5 ? 1 : min(1, travel + dt * 2.15) }
        else { next = max(0, travel - dt * 1.24) }
        guard next != travel else { return }
        travel = next
        let eased = smoothstep(0, 1, travel)
        // Move just behind the fence before the panels slide apart.
        let depth = Self.center.y - 0.292 * smoothstep(0, 0.37, travel)
        left.position = V3(Self.center.x - 1.98 * eased, left.position.y, depth)
        right.position = V3(Self.center.x + 1.98 * eased, right.position.y, depth)
    }

    func revealChief(at chest: V3, camera: V3, dt: Float) {
        lintel.revealChief(at: chest, camera: camera, dt: dt, opponent: chest + V3(0, 0.86, 0))
    }

    /// A pair of caged lanterns faces both the outbound and returning Chief.
    /// Emissive glass keeps the portal visible at night without extra lights.
    private static func post() -> Entity {
        let b = MeshBuilder()
        let glass = MeshBuilder()
        let root = Entity()
        b.cyl(radius: postRadius, height: 0.74, at: 0, 0.25, 0, segments: 8,
              color: ao(Pal.stoneDark, 0, 0.66, 0.48))
        b.cyl(radius: 0.265, height: 4.56, at: 0, 2.51, 0, segments: 10,
              color: ao(Pal.woodDark, 0.35, 2.62, 0.55))
        for y: Float in [0.61, 0.82, 2.10, 3.61, 4.42] {
            b.cyl(radius: 0.282, height: 0.116, at: 0, y, 0, segments: 10, color: solid(Pal.navy))
        }
        b.cyl(radius: 0.27, height: 0.325, at: 0, 1.84, 0, segments: 10, color: solid(Pal.roof))
        for side: Float in [-1, 1] {
            let z = side * 0.426
            b.box(0.134, 0.127, 0.41, r: 0.026, at: 0, 3.20, 0.344 * side, color: solid(Pal.navy))
            b.cone(top: 0.09, bottom: 0.27, height: 0.18, at: 0, 3.047, z, segments: 8, color: solid(Pal.navy))
            b.cyl(radius: 0.225, height: 0.088, at: 0, 2.468, z, segments: 8, color: solid(Pal.navy))
            glass.cyl(radius: 0.202, height: 0.48, at: 0, 2.73, z, segments: 8,
                      color: ao(Pal.c(0xFFCD5E), 2.5, 2.9, 0.64))
            for sign: Float in [-1, 1] {
                b.cyl(radius: 0.025, height: 0.51, at: sign * 0.159, 2.73, z + side * 0.113,
                      segments: 6, color: solid(Pal.woodDeep))
            }
        }
        if let frame = b.rkModel() { root.addChild(frame) }
        if let light = RKKit.emissive(glass, intensity: 2.75) ?? glass.rkModel() { root.addChild(light) }
        return root
    }

    private static func roof() -> Entity {
        let b = MeshBuilder()
        let root = Entity()
        // Leave enough headroom for seven high cargo items.
        b.box(5.08, 0.383, 0.495, r: 0.053, at: 0, 4.71, 0, color: solid(Pal.woodDark))
        for side: Float in [-1, 1] {
            let x = side * 1.32
            b.cylBetween(V3(side * 1.99, 3.81, 0), V3(side * 1.26, 4.62, 0),
                         radius: 0.124, segments: 8, color: solid(Pal.wood))
            b.box(2.84, 0.278, 1.08, r: 0.042, at: x, 5.17, 0, rz: -side * 0.29, color: solid(Pal.roofDark))
            b.box(2.888, 0.201, 1.16, r: 0.083, at: x, 5.35, 0, rz: -side * 0.29, color: solid(Pal.snow))
            b.box(0.222, 0.464, 0.55, r: 0.032, at: side * 2.012, 4.709, 0, color: solid(Pal.navy))
            for face: Float in [-1, 1] {
                b.sphere(radius: 0.076, at: side * 2.012, 4.708, face * 0.269, segments: 8, color: solid(Pal.ember))
            }
        }
        // Two-sided trail medallion. The gold paw is legible from overhead.
        b.cyl(radius: 0.713, height: 1.17, at: 0, 5.19, 0, rx: .pi / 2, segments: 20, color: solid(Pal.navy))
        for side: Float in [-1, 1] {
            let z = side * 0.606
            b.torus(ring: 0.643, pipe: 0.042, at: 0, 5.19, z, rx: .pi / 2, color: solid(Pal.woodLight))
            b.sphere(radius: 0.281, at: 0, 5.054, z, sx: 1.13, sy: 0.816, sz: 0.23,
                     segments: 14, color: solid(Pal.ember))
            for x: Float in [-0.352, -0.128, 0.128, 0.352] {
                let y: Float = abs(x) > 0.2 ? 5.332 : 5.498
                b.sphere(radius: 0.103, at: x, y, z, sy: 1.28, sz: 0.446, segments: 10, color: solid(Pal.ember))
            }
        }
        if let badge = b.rkModel() { root.addChild(badge) }
        return root
    }

    private static func leaf(side: Float) -> ModelEntity? {
        let b = MeshBuilder()
        for i in 0..<7 {
            let x = (0.137 + Float(i) * 0.266) * side
            let tone = i.isMultiple(of: 2) ? Pal.wood : mixc(Pal.wood, Pal.woodDark, 0.34)
            b.box(0.253, 1.846, 0.135, r: 0.024, at: x, 1.00, 0, color: ao(tone, 0.1, 1.7, 0.65))
        }
        for face: Float in [-1, 1] {
            b.box(2.083, 0.133, 0.055, r: 0.022, at: side * 0.928, 1.01, face * 0.098,
                  rz: side * 0.641, color: solid(Pal.woodDark))
            for y: Float in [0.328, 1.694] {
                b.box(1.86, 0.134, 0.086, r: 0.018, at: side * 0.935, y, face * 0.102, color: solid(Pal.navy))
                for x: Float in [0.18, 1.55] {
                    b.sphere(radius: 0.048, at: side * x, y, face * 0.149, segments: 8, color: solid(Pal.ember))
                }
            }
        }
        b.box(1.87, 0.124, 0.264, r: 0.052, at: side * 0.937, 1.944, 0, color: solid(Pal.snow))
        return b.rkModel()
    }
}
