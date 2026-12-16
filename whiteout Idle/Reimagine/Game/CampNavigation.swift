//  CampNavigation.swift
//
//  Ground-plane navigation shared by direct input, orders and workers.
//  World x/z are metres. All queries use the same building footprints.

import Foundation
import simd

final class CampNavigation {
    /// Match the bases of the camp meshes in their local coordinates. The
    /// cabin and tents pivot at centre. The other models pivot at the front.
    /// Roof snow, ridge poles, lights and smoke never block the ground.
    static func building(_ id: String, at pivot: V2, yaw: Float, scale: Float) -> [Obstacle]? {
        let xAxis = V2(cos(yaw), -sin(yaw)), zAxis = V2(sin(yaw), cos(yaw))
        func box(_ width: Float, _ depth: Float, _ x: Float = 0, _ z: Float = 0) -> Obstacle {
            .box(center: pivot + (xAxis * x + zAxis * z) * scale,
                 size: V2(width, depth) * scale, yaw: yaw)
        }
        switch id {
        case "kit:cabin", "kit:grand":
            // Foundation and entrance from Buildings.cabin. The tower only
            // protrudes in one corner, and the porch ends at the doorposts.
            let base = box(4.95, 3.75)
            if id == "kit:grand" {
                return [base, box(2.4, 1.1, 0, 2.325), box(1.6, 1.6, -2.675, -1.525)]
            }
            return [base, box(1.5, 0.7, 0, 2.125)]
        case "kit:tent", "kit:tent-lit":
            return [box(2.5, 2.6), box(0.12, 0.12, 0, 1.36)]
        case "kit:market":
            return [box(1.5, 0.88, 0, -0.43)]
        default:
            // Local bounds of the USDZ foundation and walls below two
            // metres. Each tier shares the same footprint.
            if id.hasPrefix("bld_lumbermill_t") { return [box(3.95, 2.69, 0, -1.32)] }
            if id.hasPrefix("bld_cookhouse_t") { return [box(3.82, 2.51, 0, -1.24)] }
            if id.hasPrefix("bld_hunterlodge_t") { return [box(3.49, 2.65, 0, -1.31)] }
            if id.hasPrefix("bld_supplydepot_t") { return [box(4.21, 2.8, 0, -1.385)] }
            return nil
        }
    }

    struct Obstacle: Equatable {
        let center: V2
        fileprivate let half: V2
        fileprivate let xAxis: V2
        fileprivate let zAxis: V2
        fileprivate let extent: V2
        fileprivate let rounding: Float

        static func box(center: V2, size: V2, yaw: Float = 0) -> Self {
            // RealityKit rotates local +z toward +x around the up axis.
            let x = V2(cos(yaw), -sin(yaw)), z = V2(sin(yaw), cos(yaw))
            return Self(center: center, half: size / 2, xAxis: x, zAxis: z,
                        extent: (abs(x) * size.x + abs(z) * size.y) / 2, rounding: 0)
        }

        static func disk(center: V2, radius: Float) -> Self {
            Self(center: center, half: .zero, xAxis: V2(1, 0), zAxis: V2(0, 1),
                 extent: V2(repeating: radius), rounding: radius)
        }

        private func local(_ v: V2) -> V2 {
            V2(simd_dot(v, xAxis), simd_dot(v, zAxis))
        }

        private func world(_ v: V2) -> V2 { xAxis * v.x + zAxis * v.y }

        fileprivate func contains(_ p: V2, radius: Float) -> Bool {
            let d = simd_max(abs(local(p - center)) - half, .zero)
            let r = radius + rounding
            return simd_length_squared(d) < r * r
        }

        /// Nearest exit from the footprint, including points beneath the floor.
        fileprivate func exit(_ p: V2, radius: Float) -> V2 {
            let v = local(p - center)
            let q = simd_clamp(v, -half, half)
            let r = radius + rounding + 0.004
            if simd_length_squared(v - q) > 0.000001 {
                return center + world(q + r * simd_normalize(v - q))
            }
            let d = half - abs(v)
            let i = d.x < d.y ? 0 : 1
            var out = v
            out[i] = (half[i] + r) * (v[i] < 0 ? -1 : 1)
            return center + world(out)
        }

        /// Sweep a disk against a rotated rectangle. Its expanded shape has
        /// straight sides and circular corners, so a diagonal can skim a corner.
        fileprivate func hit(_ p: V2, _ delta: V2, radius: Float) -> Hit? {
            let a = local(p - center), d = local(delta)
            let r = radius + rounding
            var t: Float = 0
            if half != .zero {
                let bounds = half + V2(repeating: r)
                var end: Float = 1
                for i in 0..<2 {
                    if abs(d[i]) < 0.000001 {
                        if abs(a[i]) > bounds[i] { return nil }
                    } else {
                        let t0 = (-bounds[i] - a[i]) / d[i], t1 = (bounds[i] - a[i]) / d[i]
                        t = max(t, min(t0, t1))
                        end = min(end, max(t0, t1))
                        if t > end { return nil }
                    }
                }
            }
            let at = a + t * d
            let closest = simd_clamp(at, -half, half)
            let normal = at - closest
            if half != .zero && (normal.x == 0 || normal.y == 0) {
                guard simd_dot(normal, d) < 0 else { return nil }
                // Near a corner, a straight push can slide towards the open
                // side. Leave a broad wall entirely under the player's control.
                let axis = normal.x == 0 ? 0 : 1
                var assist = V2.zero
                if half[axis] - abs(at[axis]) < 0.32 {
                    assist[axis] = at[axis] < 0 ? -1 : 1
                }
                return Hit(t: t, normal: world(simd_normalize(normal)), assist: world(assist))
            }
            // A disk, or the rounded corner visited on entry into the bounds.
            let offset = a - closest
            let b = simd_dot(offset, d)
            guard b < 0 else { return nil }
            let speed2 = simd_length_squared(d)
            let det = b * b - speed2 * (simd_length_squared(offset) - r * r)
            guard det > 0 else { return nil }
            let contact = max(0, (-b - sqrt(det)) / speed2)
            guard contact <= 1 else { return nil }
            let n = world(simd_normalize(offset + contact * d))
            let tangent = V2(-n.y, n.x)
            return Hit(t: contact, normal: n, assist: simd_dot(tangent, delta) < 0 ? -tangent : tangent)
        }
    }

    fileprivate struct Hit {
        let t: Float
        let normal: V2
        let assist: V2
    }
    private var obstacles: [Obstacle] = []
    private var grids: [Float: Grid] = [:]

    @discardableResult
    func replace(_ new: [Obstacle]) -> Bool {
        guard new != obstacles else { return false }
        obstacles = new
        grids.removeAll()
        return true
    }

    func free(_ p: V2, radius: Float = 0.48) -> Bool {
        !obstacles.contains { $0.contains(p, radius: radius) }
    }

    /// Spawns, taps inside buildings, or an upgrade appearing under an actor.
    func outside(_ p: V2, radius: Float) -> V2 {
        var q = p
        for _ in 0..<6 {
            guard let wall = obstacles.first(where: { $0.contains(q, radius: radius) }) else { return q }
            q = wall.exit(q, radius: radius)
        }
        // Overlapping structures can push us repeatedly into one another.
        let grid = grid(for: radius)
        var best = q, distance = Float.infinity
        for i in grid.open.indices where grid.open[i] {
            let candidate = grid.point(i)
            let d = simd_distance_squared(candidate, p)
            if d < distance { distance = d; best = candidate }
        }
        return best
    }

    /// Only create a temporary route grid when a moving body actually
    /// intercepts a step. Keep the shared terrain grid intact.
    func avoiding(_ bodies: [Obstacle]) -> CampNavigation {
        if bodies.isEmpty { return self }
        let snapshot = CampNavigation()
        snapshot.replace(obstacles + bodies)
        return snapshot
    }

    static func blocked(_ p: V2, by delta: V2, radius: Float, bodies: [Obstacle]) -> Bool {
        bodies.contains { $0.hit(p, delta, radius: radius) != nil }
    }

    private func firstHit(_ p: V2, _ delta: V2, radius: Float, bodies: [Obstacle] = []) -> Hit? {
        let mid = p + delta * 0.5, span = abs(delta) * 0.5 + V2(repeating: radius)
        var best: Hit?
        for obstacle in obstacles {
            let diff = abs(mid - obstacle.center) - obstacle.extent
            if diff.x > span.x || diff.y > span.y { continue }
            if let hit = obstacle.hit(p, delta, radius: radius), hit.t < best?.t ?? 2 {
                best = hit
            }
        }
        for body in bodies {
            if let hit = body.hit(p, delta, radius: radius), hit.t < best?.t ?? 2 {
                // Holding straight into an animal should stop at contact.
                best = Hit(t: hit.t, normal: hit.normal, assist: .zero)
            }
        }
        return best
    }

    /// A cast assumes its origin has already been moved outside any solids.
    func clear(_ a: V2, _ b: V2, radius: Float = 0.48) -> Bool {
        firstHit(a, b - a, radius: radius) == nil
    }

    /// Sweep to contact, then spend the remaining movement along the wall.
    /// A second contact catches inside corners. Never take an unchecked step.
    func slide(from p: V2, by delta: V2, radius: Float = 0.48, avoiding bodies: [Obstacle] = []) -> V2 {
        var q = p, motion = delta
        for iteration in 0..<3 {
            let length = simd_length(motion)
            guard length > 0.00001 else { break }
            guard let hit = firstHit(q, motion, radius: radius, bodies: bodies) else {
                q += motion
                break
            }
            q += motion * max(0, hit.t - 0.002 / length)
            motion -= hit.normal * simd_dot(motion, hit.normal)
            // Help a held stick glance off a trunk or corner even on a
            // dead-centre hit. Sweep the adjustment too. Never help twice
            // in one step or steer against a deliberate turn.
            if iteration == 0 && hit.assist != .zero && simd_length_squared(motion) < 0.16 * length * length {
                let tangent = simd_dot(motion, hit.assist)
                var direction = tangent < -0.02 * length ? -hit.assist : hit.assist
                // A trunk beside a fence can have only one open side.
                // Pick it before a central push wedges us between the two.
                if abs(tangent) < 0.12 * length,
                   firstHit(q, direction * 0.30, radius: radius) != nil,
                   firstHit(q, -direction * 0.30, radius: radius) == nil {
                    direction = -direction
                }
                motion = direction * (0.4 * length)
            }
            motion *= 1 - hit.t
        }
        return free(q, radius: radius) && !bodies.contains { $0.contains(q, radius: radius) } ? q : p
    }

    /// Build lazily and share the same grid between all people. Only the
    /// occupied cells near each obstacle need to be rasterized on upgrades.
    private final class Grid {
        static let step: Float = 0.25
        static let origin = V2(-40, -78)
        static let limit = V2(72, 38)
        static let width = Int((limit.x - origin.x) / step) + 1
        static let height = Int((limit.y - origin.y) / step) + 1
        var open = Array(repeating: true, count: width * height)

        // Searches run synchronously. Reuse the buffers and reset only
        // discovered cells, so short routes stay cheap as the map grows.
        private var previous = Array(repeating: -1, count: width * height)
        private var cost = Array(repeating: Int.max, count: width * height)
        private var visited: [Int] = []

        func point(_ index: Int) -> V2 {
            Self.origin + V2(Float(index % Self.width), Float(index / Self.width)) * Self.step
        }

        init(_ obstacles: [Obstacle], radius: Float) {
            // With this extra margin, even the midpoint of a diagonal grid
            // edge clears a rounded corner by the full actor radius.
            let margin = sqrt(radius * radius + Self.step * Self.step / 2) + 0.002
            for obstacle in obstacles {
                let offset = obstacle.center - Self.origin
                let extent = obstacle.extent + V2(repeating: margin)
                let lo = (offset - extent) / Self.step, hi = (offset + extent) / Self.step
                let x0 = max(0, Int(floor(lo.x))), x1 = min(Self.width - 1, Int(ceil(hi.x)))
                let y0 = max(0, Int(floor(lo.y))), y1 = min(Self.height - 1, Int(ceil(hi.y)))
                guard x0 <= x1, y0 <= y1 else { continue }
                for y in y0...y1 {
                    for x in x0...x1 {
                        let index = y * Self.width + x
                        if obstacle.contains(point(index), radius: margin) { open[index] = false }
                    }
                }
            }
        }

        func nearest(_ p: V2, visible: (V2) -> Bool) -> Int? {
            let cell = (p - Self.origin) / Self.step
            let x = Int(round(cell.x)), y = Int(round(cell.y))
            var best: Int?, distance = Float.infinity
            // A person can stand in a gap too narrow for the grid margin.
            // Try a longer, fully swept connection out of the gap only then.
            for reach in [2, 10] {
                for j in (y - reach)...(y + reach) where (0..<Self.height).contains(j) {
                    for i in (x - reach)...(x + reach) where (0..<Self.width).contains(i) {
                        let index = j * Self.width + i
                        guard open[index] else { continue }
                        let d = simd_distance_squared(point(index), p)
                        if d < distance && visible(point(index)) { best = index; distance = d }
                    }
                }
                if best != nil { break }
            }
            return best
        }

        /// With octile distance, crossing an edge costing 10 or 14 can
        /// change the heuristic by at most the same amount. Priorities only
        /// increase by 0...28, so 29 cyclic buckets cover the whole frontier.
        func route(from start: Int, to end: Int) -> [Int]? {
            let w = Self.width
            func estimate(_ x: Int, _ y: Int) -> Int {
                let u = abs(end % w - x), v = abs(end / w - y)
                return 10 * max(u, v) + 4 * min(u, v)
            }
            visited.append(start)
            previous[start] = -1
            defer {
                for i in visited { cost[i] = Int.max }
                visited.removeAll(keepingCapacity: true)
            }
            let bucketCount = 29
            var queue = Array(repeating: [Int](), count: bucketCount)
            var priority = estimate(start % w, start / w)
            queue[priority % bucketCount].append(start)
            var pending = 1
            cost[start] = 0
            while pending > 0 {
                while queue[priority % bucketCount].isEmpty { priority += 1 }
                let i = queue[priority % bucketCount].removeLast()
                pending -= 1
                // Improved priorities can leave superseded entries in the queue.
                let current = cost[i]
                if current < 0 { continue }
                cost[i] = -1 // Closed cells cannot improve.
                if i == end {
                    var list = [i], prior = previous[i]
                    while prior != -1 { list.append(prior); prior = previous[prior] }
                    return list.reversed()
                }
                for dy in -1...1 {
                    for dx in -1...1 {
                        let x = i % w + dx, y = i / w + dy
                        guard x >= 0, x < w, y >= 0, y < Self.height else { continue }
                        let next = y * w + x
                        let g = current + (dx == 0 || dy == 0 ? 10 : 14)
                        guard open[next], g < cost[next] else { continue }
                        if cost[next] == Int.max { visited.append(next) }
                        cost[next] = g
                        previous[next] = i
                        let f = g + estimate(x, y)
                        queue[f % bucketCount].append(next)
                        pending += 1
                    }
                }
            }
            return nil
        }
    }

    private func grid(for radius: Float) -> Grid {
        if let cached = grids[radius] { return cached }
        let fresh = Grid(obstacles, radius: radius)
        grids[radius] = fresh
        return fresh
    }

    /// Return exact end points and the fewest intervening bends visible along
    /// this route. No straight-through fallback when an area is sealed off.
    func path(from p: V2, to target: V2, radius: Float = 0.48) -> [V2]? {
        let goal = outside(target, radius: radius)
        if clear(p, goal, radius: radius) { return [goal] }
        let grid = grid(for: radius)
        guard let start = grid.nearest(p, visible: { clear(p, $0, radius: radius) }),
              let end = grid.nearest(goal, visible: { clear(goal, $0, radius: radius) }),
              let indices = grid.route(from: start, to: end) else { return nil }
        let raw = indices.map(grid.point) + [goal]
        var output: [V2] = [], anchor = p, first = 0
        while first < raw.count {
            var next = raw.count - 1
            while next >= first && !clear(anchor, raw[next], radius: radius) { next -= 1 }
            guard next >= first else { return nil }
            anchor = raw[next]
            output.append(anchor)
            first = next + 1
        }
        return output
    }
}
