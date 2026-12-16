// Measure geometry once at construction. Using each asset's own local bounds
// accommodates the front-pivot USDZ files and centre-pivot procedural meshes.
import RealityKit
import simd

@MainActor
final class CampSolid {
    let entity: Entity
    let obstacles: [CampNavigation.Obstacle]
    var obstacle: CampNavigation.Obstacle { obstacles[0] }
    private let center: V3
    private let half: V3
    private let inverse: simd_quatf
    private(set) var opacity: Float = 1

    init(_ entity: Entity, trunk: Float? = nil, id: String? = nil) {
        self.entity = entity
        let b = entity.visualBounds(relativeTo: entity)
        let rotation = entity.orientation
        inverse = rotation.inverse
        center = entity.position + rotation.act(b.center * entity.scale)
        half = b.extents * entity.scale / 2
        let pivot = V2(entity.position.x, entity.position.z)
        let front = rotation.act(V3(0, 0, 1))
        let yaw = atan2(front.x, front.z)
        if let trunk {
            obstacles = [.disk(center: pivot, radius: trunk)]
        } else if let id, let walls = CampNavigation.building(id, at: pivot, yaw: yaw, scale: entity.scale.x) {
            obstacles = walls
        } else {
            obstacles = [.box(center: V2(center.x, center.z), size: V2(half.x, half.z) * 2, yaw: yaw)]
        }
    }

    /// Keep full visual bounds, including overhangs, for camera occlusion.
    /// Test the actual sight line from any direction as the camera orbits.
    private func obscures(_ subject: V3, from camera: V3) -> Bool {
        let o = inverse.act(subject - center)
        let ray = inverse.act(camera - subject)
        var enter: Float = 0, exit: Float = 1
        for i in 0..<3 {
            let r = half[i] + (i == 1 ? 0.48 : 0.28)
            if abs(ray[i]) < 0.0001 {
                if abs(o[i]) > r { return false }
            } else {
                let t1 = (-r - o[i]) / ray[i], t2 = (r - o[i]) / ray[i]
                enter = max(enter, min(t1, t2))
                exit = min(exit, max(t1, t2))
                if exit <= enter { return false }
            }
        }
        return true
    }

    func revealChief(at chest: V3, camera: V3, dt: Float, opponent: V3? = nil, forceVisible: Bool = false) {
        guard half.y > 0.6 else { return }
        let hidden = !forceVisible && (obscures(chest, from: camera) || opponent.map { obscures($0, from: camera) } == true)
        // At eye level even a translucent roof hides a face. Clear it
        // completely and keep only a faint outline in the wide view.
        let target: Float = hidden ? 0.135 * smoothstep(12, 28, simd_distance(chest, camera)) : 1
        guard target != opacity else { return }
        opacity += clampf(target - opacity, -dt * 6, dt * 4)
        if abs(target - opacity) < 0.001 { opacity = target }
        if opacity == 1 { entity.components.remove(OpacityComponent.self) }
        else { entity.components.set(OpacityComponent(opacity: opacity)) }
    }
}
