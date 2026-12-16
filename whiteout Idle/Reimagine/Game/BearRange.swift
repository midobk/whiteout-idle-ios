import RealityKit
import simd

/// Bears follow the same trails that leave tracks in the snow. The trees
/// continue past the playable ground, with no change in density at the edge.
@MainActor
enum BearRange {
    static let routes: [[V2]] = [
        [V2(-38,-33), V2(-32,-34), V2(-26,-31), V2(-22,-27), V2(-16,-26),
         V2(-11,-27), V2(-7,-25), V2(-4.8,-23.6)],
        [V2(7,-63), V2(4,-55), V2(5,-48), V2(2,-40), V2(3,-34),
         V2(5,-29), V2(4.6,-21.6)],
        [V2(-8,-75), V2(-5,-66), V2(-8,-58), V2(-9,-50), V2(-5,-44),
         V2(-3,-37), V2(-3.5,-32), V2(-1,-27), V2(0.8,-24.6)],
        [V2(-36,-69), V2(-32,-60), V2(-24,-55), V2(-21,-46), V2(-15,-41),
         V2(-14,-35), V2(-9,-31), V2(-5,-29), V2(-2.1,-22)]
    ]

    // Keep AI paths in the meadow. The farm's own north wall seals the
    // southern side from x = -13.6 to the eastern valley, except at the gate.
    static let boundaries: [CampNavigation.Obstacle] = {
        let west = RKCamp.huntMin.x - 0.65, east = RKCamp.huntMax.x + 0.65
        let north = RKCamp.huntMin.y - 0.65, south = RKCamp.huntGate.y
        let side = V2(0.25, south - north + 0.25)
        let corner = RKCamp.walkMin.x - 0.6
        return [
            .box(center: V2(west, (north + south)/2), size: side),
            .box(center: V2(east, (north + south)/2), size: side),
            .box(center: V2((west + east)/2, north), size: V2(east - west, 0.25)),
            .box(center: V2((west + corner)/2, south), size: V2(corner - west, 0.25))
        ]
    }()

    static func containsScenery(_ x: Float, _ z: Float) -> Bool {
        x > RKCamp.huntMin.x - 2 && x < RKCamp.huntMax.x + 2 &&
        z > RKCamp.huntMin.y - 2 && z < RKCamp.huntMax.y + 2
    }

    private static func clearOfTracks(_ p: V2, margin: Float) -> Bool {
        for path in routes {
            for (a, b) in zip(path, path.dropFirst()) {
                let d = b - a
                let t = clampf(simd_dot(p - a, d) / simd_length_squared(d), 0, 1)
                if simd_distance_squared(p, a + d * t) < margin * margin { return false }
            }
        }
        return true
    }

    static func build(in camp: RKCamp) {
        var rng = SplitMix(seed: 3804)
        func jitter(_ n: Float) -> Float { Float.random(in: -n...n, using: &rng) }
        let snow = MeshBuilder()
        let rock = MeshBuilder()
        rock.raw(Gen.icosphere(subdiv: 1).flat(), at: 0, 0.04, 0, sx: 1, sy: 0.73, sz: 0.87) { _, n in
            mixc(Pal.stoneDark, Pal.snow, smoothstep(0.24, 0.71, n.y))
        }
        rock.sphere(radius: 0.77, at: -0.06, 0.54, 0, sy: 0.36, sz: 0.8, segments: 10,
                    color: solid(Pal.snow))
        let crag = rock.rkModel()
        // A shoulder of the mountain runs down to the west corner of camp.
        let ridge: [(Float,Float,Float)] = [
            (-43,-16,3.6), (-38,-15.7,3.9), (-33,-16.8,2.7), (-29,-16.8,2.3),
            (-25,-15.9,3.7), (-20.3,-16.2,2.8), (-16,-16.7,2.35)
        ]
        for (x,z,r) in ridge {
            camp.placeSolid(crag?.clone(recursive: true), x, z, yaw: jitter(0.4), scale: r, trunk: r * 0.9)
        }

        let groves = [
            V2(-13,-22), V2(-24,-22), V2(-35,-27), V2(-40,-38), V2(-29,-40),
            V2(-19,-32), V2(-6,-36), V2(0,-31), V2(10,-32), V2(8,-42),
            V2(-1,-48), V2(-14,-49), V2(-25,-47), V2(-37,-52), V2(-44,-60),
            V2(-33,-66), V2(-23,-62), V2(-15,-57), V2(-2,-61), V2(10,-58),
            V2(-41,-73), V2(-28,-75), V2(-14,-71), V2(1,-71), V2(10,-78),
            V2(-37,-83), V2(-18,-84), V2(-5,-82)
        ]
        var occupied: [V2] = []
        for (i, grove) in groves.enumerated() {
            for j in 0..<(3 + i % 3) {
                let p = j == 0 ? grove : grove + V2(jitter(3.6), jitter(3.6))
                guard p.x < 12, p.y < -20.5, abs(p.x) > 10 || p.y < -29.5,
                      clearOfTracks(p, margin: 2.55),
                      !occupied.contains(where: { simd_distance_squared(p, $0) < 3.6 }) else { continue }
                occupied.append(p)
                let scale = (j == 0 ? 1.32 : 0.92) + jitter(0.28)
                if j == 1 || (j == 0 && i.isMultiple(of: 4)) {
                    camp.placeSolid(crag?.clone(recursive: true), p.x, p.y, yaw: jitter(3),
                                    scale: scale, trunk: scale * 0.92)
                } else {
                    let pine = RKKit.pine(variant: Int.random(in: 0..<6, using: &rng))
                    camp.placeSolid(pine, p.x, p.y, yaw: jitter(3), scale: scale,
                                    sink: 0.08, trunk: scale * 0.22)
                }
                snow.sphere(radius: scale, at: p.x + 0.28, -0.12, p.y, sx: 1.25, sy: 0.32,
                            sz: 0.78, segments: 9, color: solid(Pal.snow))
            }
        }
        for path in routes { tracks(along: path, into: snow) }
        if let detail = snow.rkModel() { camp.root.addChild(detail) }
    }

    /// Stamp alternating paw prints on the flat meadow in a single batch,
    /// leaving the bundled camp snow texture and its cache key untouched.
    private static func tracks(along path: [V2], into snow: MeshBuilder) {
        let shade = mixc(Pal.snowBlue, Pal.iceDeep, 0.35)
        var side: Float = 1
        var carry: Float = 0
        for (a, b) in zip(path, path.dropFirst()) {
            let length = simd_distance(a, b)
            let forward = (b - a) / length
            let across = V2(-forward.y, forward.x)
            var distance = carry
            while distance < length {
                let paw = a + forward * distance + across * (side * 0.21)
                func stamp(_ center: V2, _ width: Float, _ depth: Float) {
                    var rim: [V3] = []
                    for i in 0..<8 {
                        let angle = Float(i) * (.pi / 4)
                        let q = center + across * (width * cos(angle)) + forward * (depth * sin(angle))
                        rim.append(V3(q.x, 0.016, q.y))
                    }
                    snow.addRaw(positions: rim, normals: Array(repeating: V3(0,1,0), count: 8),
                                indices: [0,1,2, 0,2,3, 0,3,4, 0,4,5, 0,5,6, 0,6,7], color: solid(shade))
                }
                stamp(paw, 0.145, 0.115)
                for i in -2...2 {
                    let toe = paw + across * (0.069 * Float(i))
                    stamp(toe + forward * (0.17 - 0.012 * Float(i*i)), 0.03, 0.039)
                }
                side = -side
                distance += 0.93
            }
            carry = distance - length
        }
    }
}
