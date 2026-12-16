import RealityKit
import simd
import UIKit

/// Follow the Chief's footprints so the team rounds gates and corners in order.
@MainActor
final class TrailDogTeam {
    private var pups: [TrailPup] = []
    private var tracks: [V2] = []
    private var sled: ModelEntity?
    private var clock: Float = 0

    func update(dogs: TrailDogs, parent: Entity, chief: V2, dt: Float, height: (Float, Float) -> Float) {
        if pups.count != dogs.count {
            for dog in pups { dog.root.removeFromParent() }
            sled?.removeFromParent()
            sled = nil
            pups = TrailDogs.breeds.prefix(dogs.count).map { TrailPup(breed: $0) }
            for dog in pups { parent.addChild(dog.root) }
            if dogs.count >= 2, let model = Self.buildSled() {
                sled = model
                parent.addChild(model)
            }
            tracks.removeAll(keepingCapacity: true)
        }
        guard !pups.isEmpty else { return }
        clock += dt
        if tracks.isEmpty || simd_distance(tracks.last!, chief) > 2.5 {
            tracks = [chief + V2(-3.7, 1.6), chief]
            for dog in pups { dog.last = nil }
        }
        if simd_distance(tracks.last!, chief) > 0.12 {
            tracks.append(chief)
            if tracks.count > 50 { tracks.removeFirst() }
        }
        var ahead = chief
        for order in pups.indices {
            let index = (dogs.lead + order) % pups.count
            let dog = pups[index]
            let target = footprint(from: chief, distance: 1.05 + 0.88 * Float(order))
            let p = dog.last.map { mixPosition($0, target, min(1, dt * 14)) } ?? target
            let facing = ahead - p
            let distance = dog.last.map { simd_distance($0, p) } ?? 0
            dog.last = p
            dog.pose(time: clock + Float(order), travelled: distance, dt: dt, facing: facing)
            dog.root.position = V3(p.x, height(p.x, p.y), p.y)
            ahead = p
        }
        if let sled {
            let p = footprint(from: chief, distance: 1.05 + 0.88 * Float(pups.count))
            let direction = ahead - p
            sled.position = V3(p.x, height(p.x, p.y), p.y)
            sled.orientation = simd_quatf(angle: atan2(direction.x, direction.y), axis: V3(0, 1, 0))
        }
    }

    private func mixPosition(_ a: V2, _ b: V2, _ amount: Float) -> V2 { a + (b - a) * amount }

    private func footprint(from chief: V2, distance: Float) -> V2 {
        var previous = chief
        var remaining = distance
        for next in tracks.reversed() {
            let length = simd_distance(previous, next)
            if length >= remaining { return mixPosition(previous, next, remaining / length) }
            previous = next
            remaining -= length
        }
        return previous
    }

    private static func buildSled() -> ModelEntity? {
        let m = MeshBuilder()
        for side: Float in [-0.18, 0.18] {
            m.box(0.05, 0.07, 0.76, r: 0.02, at: side, 0.065, 0, color: solid(Pal.chiefRed))
            m.box(0.05, 0.07, 0.18, r: 0.02, at: side, 0.113, 0.43, rx: -0.65, color: solid(Pal.chiefRed))
        }
        m.box(0.46, 0.09, 0.66, r: 0.02, at: 0, 0.14, 0, color: solid(Pal.wood))
        m.box(0.42, 0.28, 0.46, r: 0.07, at: 0, 0.30, -0.06, color: solid(Pal.pine))
        m.box(0.08, 0.29, 0.48, r: 0.02, at: 0, 0.30, -0.06, color: solid(Pal.gold))
        return m.rkModel()
    }
}

@MainActor
private final class TrailPup {
    let root = Entity()
    private let body = Entity()
    private let tail = Entity()
    private var legs: [Entity] = []
    private var phase: Float = 0
    private var yaw: Float = 0
    var last: V2?

    init(breed: TrailDogs.Breed) {
        let fur = solid(Pal.c(breed.fur))
        let bib = solid(Pal.c(0xFFF5DB))
        let dark = solid(Pal.c(0x172339))
        let band = solid(Pal.c(breed.harness))
        let m = MeshBuilder()
        m.sphere(radius: 0.18, at: 0, 0.32, 0, sz: 1.76, segments: 12, color: fur)
        m.sphere(radius: 0.173, at: 0, 0.32, 0.18, sy: 1.15, segments: 10, color: bib)
        m.sphere(radius: 0.19, at: 0, 0.42, 0.18, sy: 0.38, segments: 12, color: band)
        m.sphere(radius: 0.203, at: 0, 0.535, 0.23, segments: 12, color: fur)
        for s: Float in [-1, 1] {
            m.cone(top: 0.014, bottom: 0.099, height: 0.21, at: 0.123*s, 0.715, 0.21,
                   rz: -0.19*s, segments: 6, color: fur)
            m.cone(top: 0.005, bottom: 0.05, height: 0.115, at: 0.129*s, 0.73, 0.264,
                   rz: -0.19*s, segments: 5, color: solid(Pal.c(0xFFB8A5)))
            m.sphere(radius: 0.095, at: 0.078*s, 0.537, 0.357, sy: 1.15, segments: 10, color: bib)
            m.sphere(radius: 0.031, at: 0.089*s, 0.552, 0.444, segments: 8, color: dark)
            m.sphere(radius: 0.009, at: 0.092*s, 0.563, 0.47, segments: 6, color: solid(Pal.snow))
        }
        m.sphere(radius: 0.098, at: 0, 0.49, 0.432, sy: 0.68, segments: 10, color: bib)
        m.sphere(radius: 0.048, at: 0, 0.517, 0.511, sy: 0.76, segments: 8, color: dark)
        if let model = m.rkModel() { body.addChild(model) }
        root.addChild(body)
        let brush = MeshBuilder()
        brush.cylBetween(V3(0, 0, 0), V3(0, 0.14, -0.16), radius: 0.067, color: fur)
        brush.sphere(radius: 0.073, at: 0, 0.165, -0.163, sy: 1.27, segments: 9, color: bib)
        if let model = brush.rkModel() { tail.addChild(model) }
        tail.position = V3(0, 0.335, -0.232)
        body.addChild(tail)
        let foot = MeshBuilder()
        foot.cone(top: 0.076, bottom: 0.045, height: 0.235, at: 0, -0.108, 0, segments: 8, color: fur)
        foot.sphere(radius: 0.067, at: 0, -0.221, 0.02, sy: 0.8, sz: 1.27, segments: 8, color: bib)
        if let leg = foot.rkModel() {
            for z: Float in [-0.18, 0.18] {
                for x: Float in [-0.098, 0.098] {
                    let part = leg.clone(recursive: false)
                    part.position = V3(x, 0.277, z)
                    root.addChild(part)
                    legs.append(part)
                }
            }
        }
        if let texture = RKTex.texture(Tex.softDot(size: 64, hardness: 0.54).cgImage, mipmaps: false) {
            let mat = RKMat.unlit(tint: UIColor(hex: 0x193353), texture: texture, opacity: 0.36, writesDepth: false)
            let shadow = ModelEntity(mesh: .generatePlane(width: 0.74, depth: 1.04), materials: [mat])
            shadow.position.y = 0.027
            shadow.components.set(DynamicLightShadowComponent(castsShadow: false))
            root.addChild(shadow)
        }
    }

    func pose(time: Float, travelled: Float, dt: Float, facing: V2) {
        let target = atan2(facing.x, facing.y)
        yaw += atan2(sin(target - yaw), cos(target - yaw)) * min(1, dt * 14)
        root.orientation = simd_quatf(angle: yaw, axis: V3(0, 1, 0))
        let pace = min(1, travelled / max(0.001, dt))
        phase += min(0.75, travelled * 7.2)
        body.position.y = 0.012 * sin(time * 3.4) + abs(sin(phase)) * pace * 0.038
        tail.orientation = simd_quatf(angle: 0.58 * sin(time * 10), axis: V3(0, 1, 0))
        for (i, leg) in legs.enumerated() {
            let sign: Float = i == 0 || i == 3 ? 1 : -1
            leg.orientation = simd_quatf(angle: sign * pace * 0.61 * sin(phase), axis: V3(1, 0, 0))
        }
    }
}
