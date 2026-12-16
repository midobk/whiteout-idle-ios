// Short, original action clips for the rigid winter cast. Every piece is
// modelled in common rest space, so composing about a joint also carries the
// child joint with it. Bake once per model to share the ordinary clip player.
import RealityKit
import UIKit
import simd

struct RKJointPose {
    let p: V3
    let q: simd_quatf

    func toward(_ other: Self, _ amount: Float) -> Self {
        Self(p: p + amount * (other.p - p), q: simd_slerp(q, other.q, amount))
    }

    func point(_ v: V3) -> V3 { p + q.act(v) }

    func child(_ child: Self) -> Self { Self(p: point(child.p), q: q * child.q) }

    static func pivot(_ center: V3, _ rotation: simd_quatf, shift: V3 = .zero) -> Self {
        Self(p: center - rotation.act(center) + shift, q: rotation)
    }

    static let rest = Self(p: .zero, q: simd_quatf(angle: 0, axis: V3(0, 1, 0)))
}

/// Contact times are shared with the job scheduler. A loading pose, fast
/// downswing, short hold and slower return keep each beat visible at 30 fps.
enum RKAction: String {
    case chop, powerChop, strike, counter, swipe, evade

    var hit: Float {
        switch self {
        case .chop, .powerChop: return 0.20
        case .strike, .counter: return 0.21
        case .swipe: return 0.31
        case .evade: return 0.17
        }
    }

    var duration: Float {
        switch self {
        case .chop: return 0.36
        case .powerChop: return 0.41
        case .strike, .counter: return 0.44
        case .swipe: return 0.56
        case .evade: return 0.42
        }
    }

    private static func angles(_ x: Float, _ y: Float = 0, _ z: Float = 0) -> simd_quatf {
        let yaw = simd_quatf(angle: y, axis: V3(0, 1, 0))
        let pitch = simd_quatf(angle: x, axis: V3(1, 0, 0))
        return yaw * pitch * simd_quatf(angle: z, axis: V3(0, 0, 1))
    }

    func joints(at time: Float) -> [String: RKJointPose] {
        let start = hit * 0.49
        let load = smoothstep(0, start, time) * (1 - smoothstep(start, hit, time))
        let swing = smoothstep(start, hit, time) * (1 - smoothstep(hit + 0.035, duration, time))
        let follow = smoothstep(hit, hit + 0.057, time) * (1 - smoothstep(hit + 0.057, duration, time))
        if self == .swipe { return bear(load, swing, follow) }
        return person(load, swing, follow)
    }

    private func person(_ load: Float, _ swing: Float, _ follow: Float) -> [String: RKJointPose] {
        typealias Pose = RKJointPose
        let cut = self == .chop || self == .powerChop
        let evade = self == .evade
        let backhand = self == .counter
        let extra: Float = self == .powerChop ? 1.22 : 1
        let power = load * extra
        let twist: Float
        let lean: Float
        if evade {
            twist = 0.57 * swing
            lean = -0.23 * swing
        } else {
            twist = (backhand ? -0.63 : 0.52) * power - (backhand ? 0.08 : 0.54) * swing - 0.2 * follow
            lean = -0.12 * power + (cut ? 0.24 : 0.15) * swing
        }
        let sink = evade ? 0.16 * swing : 0.036 * power + 0.06 * swing
        let body = Pose.pivot(V3(0, 0.74, 0), Self.angles(lean, twist, -0.06 * swing),
                              shift: V3(0, -sink, 0))
        let look = Self.angles(-0.52 * lean, -0.78 * twist, 0.035 * swing)
        var joints = ["body": body, "head": body.child(.pivot(V3(0, 1.34, 0), look))]
        for side: Float in [-1, 1] {
            let suffix = side < 0 ? "_L" : "_R"
            let hip = V3(side * 0.181, 0.71, 0)
            // Boots stay on the snow. The knee bends into the compression.
            let bend = -1.83 * sink
            joints["hip" + suffix] = .pivot(hip, Self.angles(bend, 0, side * sink * 0.55),
                                           shift: V3(0, -sink * 0.58, 0))
            let shoulder = V3(side * 0.322, 1.348, 0)
            let grip = V3(side * 0.404, 0.91, 0.03)
            let arm: simd_quatf
            if evade {
                arm = Self.angles(-1.14 * swing, -side * swing * 0.24, side * swing * 0.62)
            } else if side > 0 {
                let raise: Float = backhand ? 0.81 : 1.76
                let wind = raise * power + (cut ? 1.24 : 1.5) * swing
                let cross = (backhand ? -0.58 : 0.22) * power - 0.25 * swing
                arm = Self.angles(-wind, cross, 0.51 * load)
            } else {
                // The free hand comes forward on the wind-up and counterbalances.
                arm = Self.angles(-1.03 * load + 0.57 * swing, 0, -0.51 * swing)
            }
            let sleeve = body.child(.pivot(shoulder, arm))
            joints["arm" + suffix] = sleeve
            let wrist: simd_quatf
            if side > 0 && !evade {
                let lift: Float = backhand ? -0.45 : 1.27
                let pitch = -lift * power + (cut ? 0.54 : 0.08) * swing + 0.19 * follow
                let turn = (backhand ? -1.35 : 0.58) * load - 0.24 * swing - 0.2 * follow
                wrist = Self.angles(pitch, turn, 0.25 * swing)
            } else {
                wrist = sleeve.q
            }
            let hand = Pose(p: sleeve.point(grip) - wrist.act(grip), q: wrist)
            joints["hand" + suffix] = hand
            if side > 0 {
                joints["tool_axe"] = hand
                joints["tool_hunter"] = hand
                joints["tool_ice_blue"] = hand
            }
        }
        return joints
    }

    private func bear(_ load: Float, _ swing: Float, _ follow: Float) -> [String: RKJointPose] {
        // Rock up around the haunches and bring the shoulder ridge forward
        // as the paw crosses. The hind feet remain fixed throughout.
        let lift = 0.65 * load + 0.115 * swing
        let roll = 0.13 * load - 0.12 * swing
        let trunk = RKJointPose.pivot(V3(0, 0.8, -0.64), Self.angles(-lift, 0.17 * load - 0.105 * swing, roll))
        let neck = Self.angles(0.63 * lift + 0.11 * follow, -0.18 * load, -roll)
        var joints = ["trunk": trunk, "head": trunk.child(.pivot(V3(0, 1.06, 0.72), neck))]
        for side: Float in [-1, 1] {
            let prefix = side < 0 ? "front_L" : "front_R"
            let shoulder = V3(side * 0.32, 0.98, 0.55)
            let wrist = V3(side * 0.32, 0.38, 0.55)
            let right = side > 0
            let reach: Float = right ? 1.00 : 0.27
            let raise: Float = right ? 1.16 : 0.54
            let spread = 0.46 * side * load - (right ? 0.16 : 0.05) * swing
            let upper = Self.angles(-raise * load - reach * swing + 0.27 * follow, spread, 0.42 * side * load)
            let leg = trunk.child(.pivot(shoulder, upper))
            joints[prefix] = leg
            // Uncurl the leading paw beneath the muzzle at contact.
            let curl = 0.66 * load + 0.45 * follow - (right ? 0.51 * swing : 0)
            joints[prefix + "_paw"] = leg.child(.pivot(wrist, Self.angles(curl)))
        }
        return joints
    }

    // An exaggerated silhouette remains legible from the high camp camera.
    // The pivot is in the same common rest space as the right mitten.
    @MainActor
    static func workProp(scale: Float) -> ModelEntity? {
        let b = MeshBuilder()
        b.cylBetween(V3(0.404, 0.91, -0.117), V3(0.404, 0.91, 0.722),
                     radius: 0.042, segments: 10, color: solid(Pal.woodLight))
        b.box(0.135, 0.256, 0.228, r: 0.035, at: 0.404, 0.937, 0.635, color: solid(Pal.steelDark))
        b.box(0.108, 0.15, 0.318, r: 0.036, at: 0.404, 0.838, 0.635, color: solid(Pal.ice))
        b.box(0.15, 0.076, 0.131, r: 0.018, at: 0.404, 0.958, 0.64, color: solid(Pal.ember))
        guard let node = b.rkModel() else { return nil }
        node.name = "tool_axe"
        node.scale = V3(repeating: scale)
        return node
    }
}

extension RKAction {
    /// Sample the moving paw or tool directly in rig space. Taper both ends
    /// of the ribbon and let it fade just after the point of contact.
    @MainActor
    func ribbon() -> Entity? {
        var mesh = RawMesh()
        for i in 0...14 {
            let u = Float(i) / 14
            let sample = joints(at: hit * (0.54 + 0.46 * u))
            let animal = self == .swipe
            let key = animal ? "front_R_paw" : "hand_R"
            guard let hand = sample[key] else { return nil }
            let outer = animal ? V3(0.32, 0.04, 0.83) : V3(0.404, 0.82, 0.79)
            let inner = animal ? V3(0.32, 0.42, 0.62) : V3(0.404, 0.91, 0.40)
            let width: Float = self == .powerChop ? 0.50 : animal ? 0.32 : 0.27
            let thin = max(0.01, sin(u * .pi))
            let inset = outer + (inner - outer) * (width * thin)
            mesh.p.append(hand.point(outer))
            mesh.p.append(hand.point(inset))
            mesh.n.append(contentsOf: [V3(1, 0, 0), V3(1, 0, 0)])
            if i > 0 {
                let a = UInt32(i * 2)
                mesh.i += [a - 2, a - 1, a, a, a - 1, a + 1]
            }
        }
        guard let model = try? RKMesh.resource(mesh) else { return nil }
        let color = UIColor(hex: self == .swipe ? 0x99E9FF : 0xFFDF80)
        let mat = RKMat.unlit(tint: color, opacity: 0.81, writesDepth: false)
        let arc = ModelEntity(mesh: model, materials: [mat])
        arc.components.set(DynamicLightShadowComponent(castsShadow: false))
        return arc
    }
}
