// From the worktree root:
// swiftc -O "whiteout Idle/Reimagine/Game/"{CampNavigation,WorldLayout}.swift tools/YardNavigationTests.swift -o /tmp/yard-nav && /tmp/yard-nav
import Foundation
import simd

typealias V2 = SIMD2<Float>

@main
enum YardNavigationTests {
    static func main() {
        typealias Obstacle = CampNavigation.Obstacle
        let nav = CampNavigation()
        // Close the hunting and expedition gates. The yard shares the
        // three openings in the east wall with the main camp.
        let divider: Float = 13.6
        let gates: [ClosedRange<Float>] = [-13 ... -8, 5.4 ... 11, 14 ... 18]
        func rail(_ a: V2, _ b: V2) -> Obstacle {
            .box(center: (a + b) / 2, size: simd_max(abs(b - a), V2(repeating: 0.23)))
        }
        let campWalls = [
            rail(V2(-divider, -17.6), V2(divider, -17.6)),
            rail(V2(-divider, -17.6), V2(-divider, 20.1)),
            rail(V2(-divider, 20.1), V2(divider, 20.1))
        ]
        let walls = campWalls + WorldLayout.rails.map(rail) + WorldLayout.obstacles
        let centers = WorldLayout.points, stands = WorldLayout.stands
        precondition(centers.count == 15 && stands.count == centers.count)
        nav.replace(walls)
        var timings: [Double] = []

        func checkRoute(_ from: V2, _ to: V2, crossings expected: Int) {
            let before = ProcessInfo.processInfo.systemUptime
            guard let path = nav.path(from: from, to: to), path.last == to else {
                fatalError("Cannot reach exact destination \(to) from \(from)")
            }
            timings.append((ProcessInfo.processInfo.systemUptime - before) * 1000)
            var a = from, crossings = 0
            for b in path {
                precondition(nav.clear(a, b), "Blocked leg \(a) to \(b)")
                let steps = max(1, Int(ceil(simd_distance(a, b) / 0.05)))
                for i in 0...steps {
                    let p = a + (b - a) * (Float(i) / Float(steps))
                    precondition(nav.free(p), "Clipped at \(p) on leg \(a) to \(b)")
                }
                if (a.x < divider) != (b.x < divider) {
                    let z = a.y + (b.y - a.y) * ((divider - a.x) / (b.x - a.x))
                    precondition(gates.contains { z >= $0.lowerBound + 0.48 && z <= $0.upperBound - 0.48 }, "Missed gate at z = \(z)")
                    crossings += 1
                }
                a = b
            }
            precondition(crossings == expected, "Unexpected crossings from \(from) to \(to)")
        }

        let camp = V2(-2, 2.12)
        for (center, stand) in zip(centers, stands) {
            precondition(nav.free(stand) && !nav.free(center) && !nav.clear(stand, center))
            let stop = nav.slide(from: stand, by: V2(0, -5))
            // The station half-depth plus the walking radius leaves 2.73 m.
            precondition(nav.free(stop) && abs(stop.y - center.y - 2.73) < 0.005)
            checkRoute(camp, stand, crossings: 1)
            checkRoute(stand, camp, crossings: 1)
            for other in stands where other != stand {
                checkRoute(stand, other, crossings: 0)
            }
        }

        // Long single-frame joystick steps can use each entrance, but
        // cannot tunnel through any intervening divider or outer rail.
        for z: Float in [-10, 8, 16] {
            precondition(nav.slide(from: V2(12, z), by: V2(5, 0)) == V2(17, z))
            precondition(nav.slide(from: V2(17, z), by: V2(-5, 0)) == V2(12, z))
        }
        for z: Float in [-15, 0, 12.5, 19] {
            precondition(nav.slide(from: V2(12, z), by: V2(5, 0)).x < divider)
            precondition(nav.slide(from: V2(14.5, z), by: V2(-5, 0)).x > divider)
        }
        precondition(nav.slide(from: V2(70, 14), by: V2(10, 0)).x < 71.41)
        precondition(nav.slide(from: V2(48, 34), by: V2(0, 10)).y < 37.41)
        precondition(nav.slide(from: V2(40, -38), by: V2(0, -10)).y > -41.41)

        // Closing every lane must invalidate the grid and leave no alternate path.
        nav.replace(walls + gates.map { rail(V2(divider, $0.lowerBound), V2(divider, $0.upperBound)) })
        precondition(nav.path(from: camp, to: stands[14]) == nil)
        precondition(nav.path(from: stands[14], to: camp) == nil)
        // Reopening just one gate should restore the whole journey.
        for open in gates {
            let closed = gates.filter { $0 != open }
            nav.replace(walls + closed.map { rail(V2(divider, $0.lowerBound), V2(divider, $0.upperBound)) })
            let entry = V2(12, (open.lowerBound + open.upperBound) / 2)
            precondition(nav.clear(entry, entry + V2(5, 0)))
            precondition(nav.path(from: camp, to: stands[14])?.last == stands[14])
            precondition(nav.path(from: stands[14], to: camp)?.last == camp)
        }
        timings.sort()
        print("Yard navigation passed: 15 outbound, 15 return, 210 inter-station routes and collision checks")
        print(String(format: "Pathfinding (ms) median %.3f, p95 %.3f, max %.3f",
                     timings[timings.count / 2], timings[timings.count * 95 / 100], timings.last!))
    }
}
