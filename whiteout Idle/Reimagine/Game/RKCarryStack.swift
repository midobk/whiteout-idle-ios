// Visible cargo mirrors the inventory. It has no colliders and never affects
// route planning. The Chief's cargo sways with movement.
import RealityKit
import simd

@MainActor
final class RKCarryStack {
    enum Kind {
        case wood, raw, cooked

        var thickness: Float { self == .wood ? 0.205 : 0.31 }
    }
    private struct Item {
        let kind: Kind
        let node: Entity
        var age: Float
        var sway = V2.zero
        var level: Float
        var pickupOrigin: V3?
    }

    private let anchor = Entity()
    private var items: [Item] = []
    private var time: Float = 0
    private var last: V2?
    private weak var world: Entity?
    private var inertia = V2.zero
    private let hero: Bool
    private var deliveries: [(node: Entity, start: V3, end: V3, age: Float, scale: Float)] = []
    private static var timber: Entity? = {
        let b = MeshBuilder()
        let warm = Pal.c(0xEB943E)
        b.box(1.13, 0.193, 0.472, r: 0.039, at: 0, 0.096, 0, color: ao(warm, 0, 0.18, 0.66))
        for side: Float in [-1, 1] {
            b.box(0.047, 0.143, 0.4, r: 0.02, at: side * 0.557, 0.096, 0, color: solid(Pal.c(0xFFD381)))
            b.box(0.066, 0.203, 0.489, r: 0.018, at: side * 0.357, 0.103, 0, color: solid(Pal.woodDeep))
            b.box(0.413, 0.022, 0.012, r: 0.004, at: 0.052, 0.128, side * 0.235, color: solid(Pal.c(0xFFC45D)))
        }
        return b.rkModel()
    }()

    init(on root: Entity, hero: Bool) {
        self.hero = hero
        root.addChild(anchor)
    }

    static func model(_ kind: Kind) -> Entity? {
        if kind == .wood { return Self.timber?.clone(recursive: true) }
        guard let food = RKAssets.model(kind == .raw ? "res_meat_raw" : "res_meat_cooked") else { return nil }
        let node = Entity()
        food.orientation = simd_quatf(angle: .pi / 2, axis: V3(0, 1, 0))
        food.scale = V3(1.4, 0.85, 1.65)
        food.position.y = 0.15
        node.addChild(food)
        return node
    }

    // Keep existing pieces in place. Only fresh pickups should bounce.
    func set(wood: Int = 0, raw: Int = 0, cooked: Int = 0) {
        // Helpers show their whole load (up to 8) so a Bigger Pack trip reads
        // as twice the stack of an early one.
        let limit = hero ? 10 : 8
        let total = wood + raw + cooked
        var wanted: [Kind] = []
        for (kind, count) in [(Kind.wood, wood), (.raw, raw), (.cooked, cooked)] where count > 0 {
            let reserve = kind == .wood ? (raw > 0 ? 1 : 0) + (cooked > 0 ? 1 : 0) : (kind == .raw && cooked > 0 ? 1 : 0)
            wanted += Array(repeating: kind, count: min(count, limit - wanted.count - reserve))
        }
        var previous = items
        items.removeAll(keepingCapacity: true)
        var level: Float = 0
        var delay: Float = 0
        for kind in wanted {
            if let i = previous.firstIndex(where: { $0.kind == kind }) {
                items.append(previous.remove(at: i))
            } else if let node = Self.model(kind) {
                node.isEnabled = false
                anchor.addChild(node)
                items.append(Item(kind: kind, node: node, age: -delay, level: level))
                delay += 0.055
            }
            level += kind.thickness
        }
        for item in previous { item.node.removeFromParent() }
        if total == 0 { last = nil; inertia = .zero }
    }

    // Animate the actual new pieces from their source. Return any excess so
    // a full visual stack still has a pickup effect for upgraded pack sizes.
    func receive(_ kind: Kind, count: Int, from origin: V3, in world: Entity) -> Int {
        self.world = world
        var left = count
        for i in items.indices where left > 0 && items[i].kind == kind &&
            items[i].age <= 0 && items[i].pickupOrigin == nil {
            items[i].pickupOrigin = origin
            left -= 1
        }
        return left
    }

    /// Detach visual pieces when selling. The balance changes once, immediately.
    func handOver(_ kind: Kind, to end: V3, in world: Entity) {
        var delay: Float = 0
        for item in items.reversed() where item.kind == kind && item.node.isEnabled {
            let node = item.node.clone(recursive: true)
            node.transform = Transform(matrix: item.node.transformMatrix(relativeTo: world))
            world.addChild(node)
            deliveries.append((node, node.position, end, -delay, node.scale.x))
            delay += 0.046
        }
    }

    func tick(_ dt: Float, at pos: V2, yaw: Float, camera: Float) {
        for i in deliveries.indices.reversed() {
            deliveries[i].age += dt
            let d = deliveries[i]
            let t = max(0, d.age / 0.33)
            if t >= 1 {
                d.node.removeFromParent()
                deliveries.remove(at: i)
            } else {
                d.node.position = d.start + (d.end - d.start) * t + V3(0, 0.56 * sin(t * .pi), 0)
                d.node.scale = V3(repeating: d.scale * (1 - t * t))
            }
        }
        guard !items.isEmpty else { return }
        time += dt
        let delta = pos - (last ?? pos)
        last = pos
        let velocity = simd_length(delta) > 0.7 ? V2.zero : delta / max(dt, 0.001)
        let screen = V2(velocity.x * cos(camera) - velocity.y * sin(camera),
                        velocity.x * sin(camera) + velocity.y * cos(camera))
        inertia += (screen - inertia) * (1 - exp(-10 * dt))
        let size: Float = hero ? 1 : 0.77
        let bob = sin(3.5 * time) * 0.025
        anchor.transform = Transform(scale: V3(repeating: size),
            rotation: simd_quatf(angle: camera - yaw, axis: V3(0, 1, 0)),
            translation: V3(0, (hero ? 2.24 : 2.16) + bob, 0))
        var level: Float = 0
        for i in items.indices {
            var item = items[i]
            item.age += dt
            let index = Float(i)
            let target = -inertia * (0.012 * (1 + min(index, 7))) + V2(sin(2.2 * time - index * 0.44) * 0.026, 0)
            item.sway += (target - item.sway) * (1 - exp(-(16 - index * 1.15) * dt))
            item.level += (level - item.level) * (1 - exp(-19 * dt))
            var flight: V3?
            if let origin = item.pickupOrigin, let world {
                let progress = clampf(item.age / 0.32, 0, 1)
                if progress < 1 {
                    let arc = V3(0, 2.8 * progress * (1 - progress), 0)
                    let start = anchor.convert(position: origin, from: world)
                    let end = V3(item.sway.x, item.level, item.sway.y)
                    flight = start + (end - start) * progress + arc
                }
            }
            let t = clampf((item.age - (item.pickupOrigin == nil ? 0 : 0.25)) / 0.205, 0, 1)
            let scale = 1 - (item.pickupOrigin == nil ? 0.65 : 0.12) * (1 - t) * (1 - t) + sin(t * .pi) * 0.124
            let tilt = simd_quatf(angle: -item.sway.x * 0.35, axis: V3(0, 0, 1))
            let offset = simd_quatf(angle: i.isMultiple(of: 2) ? 0.17 : -0.14, axis: V3(0, 1, 0))
            let y = item.level + (item.pickupOrigin == nil ? 0.44 : 0) * (1 - t) * (1 - t)
            item.node.transform = Transform(scale: V3(repeating: scale), rotation: tilt * offset,
                                            translation: flight ?? V3(item.sway.x, y, item.sway.y))
            item.node.isEnabled = item.age >= 0
            items[i] = item
            level += item.kind.thickness
        }
    }
}
