// From the worktree root:
// swiftc -O "whiteout Idle/Reimagine/Game/CampNavigation.swift" tools/CampNavigationTests.swift -o /tmp/camp-nav && /tmp/camp-nav
import Foundation
import simd

typealias V2 = SIMD2<Float>

@main
enum CampNavigationTests {
    static func main() {
        let nav = CampNavigation()
        let wall = CampNavigation.Obstacle.box(center: .zero, size: V2(4, 2))
        let from = V2(-4, 0), to = V2(4, 0)
        precondition(nav.path(from: from, to: to) == [to])
        precondition(nav.replace([wall]))
        precondition(!nav.replace([wall]))
        precondition(!nav.clear(from, to))
        let blocked = nav.slide(from: from, by: V2(9, 0))
        precondition(abs(blocked.x + 2.48) < 0.005)
        let slide = nav.slide(from: from, by: V2(4, 1))
        precondition(slide.y > 0.99 && slide.x < -2.47 && nav.free(slide))
        precondition(nav.free(nav.outside(.zero, radius: 0.48)))

        @discardableResult
        func checkPath(_ a: V2, _ b: V2, radius: Float = 0.48) -> [V2] {
            guard let route = nav.path(from: a, to: b, radius: radius) else {
                fatalError("Missing path from \(a) to \(b)")
            }
            var last = a
            for point in route {
                precondition(nav.clear(last, point, radius: radius))
                for t in 0...100 {
                    let p = last + (point - last) * (Float(t) / 100)
                    precondition(nav.free(p, radius: radius), "Clipped at \(p) from \(last) to \(point)")
                }
                last = point
            }
            if nav.free(b, radius: radius) { precondition(last == b) }
            return route
        }

        checkPath(from, to)
        checkPath(from, .zero)
        checkPath(from, to, radius: 0.85)

        // A steady push against the centre of a trunk or the last few
        // centimetres of a wall should carry the Chief around it.
        func heldStick(from start: V2, by step: V2, steps: Int = 150) -> V2 {
            var p = start
            for _ in 0..<steps {
                let q = nav.slide(from: p, by: step)
                precondition(nav.free(q) && simd_distance(q, p) <= simd_length(step) + 0.0001)
                p = q
            }
            return p
        }
        precondition(heldStick(from: V2(-4, 0.85), by: V2(0.06, 0)).x > 2)
        nav.replace([.disk(center: .zero, radius: 0.22)])
        precondition(heldStick(from: V2(-3, 0), by: V2(0.06, 0)).x > 3)
        // This assist must never push through another obstacle.
        nav.replace([.disk(center: .zero, radius: 0.22),
                     .box(center: V2(0, -0.57), size: V2(8, 0.1))])
        let around = heldStick(from: V2(-3, 0), by: V2(0.06, 0))
        precondition(around.x > 3 && around.y > 0.69)

        // Upgrading the hall adds a porch and tower. Snow below the eaves
        // remains walkable beside each feature, even with a rotated pivot.
        let hall = V2(-4.74, -8.17), yaw: Float = 0.30
        func local(_ x: Float, _ z: Float) -> V2 {
            hall + V2(cos(yaw), -sin(yaw)) * x + V2(sin(yaw), cos(yaw)) * z
        }
        nav.replace(CampNavigation.building("kit:grand", at: hall, yaw: yaw, scale: 1)!)
        precondition(!nav.free(local(-3.25, -1.52)) && !nav.free(local(0, 2.85)))
        precondition(nav.free(local(-3.05, 0.3)) && nav.free(local(2, 2.47)))
        checkPath(local(-3.05, 0.3), local(2, 2.47))
        checkPath(local(-5, 0.3), local(5, 0.3))
        nav.replace(CampNavigation.building("kit:tent-lit", at: .zero, yaw: 0, scale: 1.13)!)
        precondition(nav.free(V2(0.9, 1.97)) && !nav.free(V2(0, 1.97)))
        checkPath(V2(0.9, 1.97), V2(0.9, -1.97))
        for id in ["bld_lumbermill_t1", "bld_cookhouse_t3", "bld_hunterlodge_t1", "bld_supplydepot_t2"] {
            nav.replace(CampNavigation.building(id, at: .zero, yaw: .pi / 2, scale: 1.1)!)
            precondition(nav.free(V2(0.54, 0)) && !nav.free(V2(-2.5, 0)))
            checkPath(V2(0.54, 0), V2(-4, 0))
        }

        // Standing in a tight gap is legal even where the grid's safety
        // margin places the first available waypoint beyond half a metre.
        nav.replace([.box(center: V2(1, 0), size: V2(1, 3)),
                     .box(center: V2(-1, 0), size: V2(1, 3))])
        checkPath(.zero, V2(4, 0))

        // Two independent gates. The northern hunting ground is enclosed
        // outside the camp. The expedition pass lies to the south.
        let north: Float = -17.6
        var boundary: [CampNavigation.Obstacle] = [
            .box(center: V2(0, -31.6), size: V2(19.2, 0.23))
        ]
        for side: Float in [-1, 1] {
            boundary += [
                .box(center: V2(side * 13.6, 1.25), size: V2(0.23, 37.7)),
                .box(center: V2(side * 7.45, 20.1), size: V2(12.3, 0.23)),
                .box(center: V2(side * 7.8, north), size: V2(11.6, 0.23)),
                .disk(center: V2(side * 2, north), radius: 0.32),
                .box(center: V2(side * 9.6, -24.6), size: V2(0.23, 14))
            ]
        }
        let huntGate = CampNavigation.Obstacle.box(center: V2(0, north), size: V2(4, 0.26))
        let passGate = CampNavigation.Obstacle.box(center: V2(0, 20.1), size: V2(2.6, 0.23))
        let inside = V2(0, -14), bear = V2(0, -24.8)
        nav.replace(boundary + [passGate, huntGate])
        checkPath(V2(-13, -17), V2(13, 19.5))
        precondition(nav.path(from: V2(0, 18), to: V2(0, 21)) == nil)
        precondition(nav.slide(from: .zero, by: V2(0, 40)).y < 19.51)
        precondition(!nav.clear(inside, bear) && !nav.clear(bear, inside))
        precondition(nav.path(from: inside, to: bear) == nil)
        precondition(nav.path(from: bear, to: inside) == nil)
        precondition(heldStick(from: inside, by: V2(0, -0.1)).y > north + 0.60)
        precondition(nav.slide(from: bear, by: V2(0, 25)).y < north - 0.60)

        nav.replace(boundary + [passGate])
        precondition(nav.clear(inside, bear))
        precondition(heldStick(from: inside, by: V2(0, -0.1)).y < bear.y)
        precondition(heldStick(from: bear, by: V2(0, 0.1)).y > inside.y)
        precondition(nav.slide(from: inside, by: V2(0, -40)).y > -31.01)
        for side: Float in [-1, 1] {
            let camp = V2(side * 8, -11)
            // The outer wall and the full stretch alongside the arch remain
            // solid for direct casts, stick input and long single-frame steps.
            precondition(!nav.clear(bear, bear + V2(side * 12, 0)))
            precondition(abs(nav.slide(from: bear, by: V2(side * 20, 0)).x) < 9.01)
            precondition(heldStick(from: camp, by: V2(0, -0.1)).y > north + 0.59)
            precondition(!nav.clear(V2(side * 1.6, -16), V2(side * 1.6, -19)))

            // Force A* then intersect its smoothed segments with the fence.
            // Neither the outbound nor the return route may skirt a corner.
            for (start, end) in [(camp, bear), (bear, camp)] {
                precondition(!nav.clear(start, end))
                let route = checkPath(start, end)
                var crossings = 0, last = start
                for point in route {
                    if (last.y < north) != (point.y < north) {
                        let t = (north - last.y) / (point.y - last.y)
                        let x = last.x + t * (point.x - last.x)
                        precondition(abs(x) <= 2 - 0.32 - 0.48 + 0.001)
                        crossings += 1
                    }
                    last = point
                }
                precondition(crossings == 1)
            }
        }

        // Opening the southern pass cannot provide a way around a locked
        // hunting gate or reuse the path cached while the gate was open.
        nav.replace(boundary + [huntGate, .box(center: .zero, size: V2(20.1, 1))])
        precondition(nav.path(from: V2(8, -11), to: bear) == nil)
        checkPath(V2(-7, -1), V2(-7, 1))
        checkPath(V2(7, -1), V2(7, 1))
        for radius: Float in [0.48, 0.85] {
            checkPath(V2(-6, 15), V2(0, 21), radius: radius)
            checkPath(V2(0, 21), V2(6, 15), radius: radius)
        }

        // Staggered pine rows force a detour beyond both old grid edges.
        // Exercise the journey through the hunting gate in both directions.
        var grove = Array(boundary.dropFirst()) + [passGate]
        for row in 0..<4 {
            let z = Float(-38 - row * 9)
            let x = Float(-10 - row * 5)
            for offset in -3...3 {
                grove.append(.disk(center: V2(x + Float(offset), z), radius: 0.27))
            }
        }
        nav.replace(grove)
        for remote in [V2(-30, -74), V2(26, -70)] {
            for (start, end) in [(inside, remote), (remote, inside)] {
                precondition(!nav.clear(start, end))
                checkPath(start, end)
            }
        }

        let rotated = CampNavigation.Obstacle.box(center: .zero, size: V2(4.25, 2.6), yaw: 0.66)
        nav.replace([rotated, .disk(center: V2(3.0, 2), radius: 0.75)])
        for i in 0..<64 {
            let a = Float(i) * .pi / 32
            let start = V2(cos(a), sin(a)) * 6
            for radius: Float in [0.48, 0.85] {
                checkPath(start, -start, radius: radius)
                var point = start
                for _ in 0..<140 {
                    point = nav.slide(from: point, by: -start / 65, radius: radius)
                    precondition(nav.free(point, radius: radius))
                }
            }
        }

        // A building appears beneath a walker, overlapping another building.
        nav.replace([wall, .box(center: V2(0, 1.8), size: V2(3, 2))])
        let moved = nav.outside(V2(0, 0.88), radius: 0.48)
        precondition(nav.free(moved))
        checkPath(moved, V2(1, 28))

        // Grid routes must not tunnel through an impassable line of fences.
        nav.replace([.box(center: .zero, size: V2(0.08, 160))])
        precondition(nav.path(from: from, to: to) == nil)
        print("Camp navigation checks passed")
    }
}
