//
//  RKActor.swift
//  whiteout Idle
//
//  A rigged person or animal standing on the terrain: it walks, turns, plays
//  its baked clips and balances its cargo above the head.
//

import UIKit
import RealityKit
import simd

@MainActor
final class RKActor {
    let cargo: RKCarryStack
    private static let contact: ModelEntity? = {
        guard let texture = RKTex.texture(Tex.softDot(size: 64, hardness: 0.54).cgImage, mipmaps: false) else { return nil }
        let m = RKMat.unlit(tint: UIColor(hex: 0x193353), texture: texture, opacity: 0.38, writesDepth: false)
        let shadow = ModelEntity(mesh: .generatePlane(width: 1, depth: 1), materials: [m])
        shadow.components.set(DynamicLightShadowComponent(castsShadow: false))
        shadow.position.y = 0.033
        return shadow
    }()

    let rig: Rig
    let id: String
    private(set) var pos: V2
    var riding = false
    var speed: Float
    /// Bumped whenever a new command replaces the old one; work started under
    /// an older token quietly stops.
    var token = 0
    /// A hit makes the actor rock for a moment.
    var shake: Float = 0
    var moving: Bool { goal != nil }

    private var yaw: Float
    private var yawGoal: Float
    private let navigation: CampNavigation
    private let radius: Float
    var movingBodies: (() -> [CampNavigation.Obstacle])?
    private var backstepTarget: V2?
    private var goal: V2?
    /// Reversed so the next bend is always the last element.
    private var waypoints: [V2] = []
    private var arrive: (() -> Void)?
    private var clock: Float = 0
    private var manualStep: Float = 0
    private var velocity: Float = 0
    private var impactAt: Float = -1
    private var dodgeAt: Float = -1
    private var lungeAt: Float = -1
    private var choppingAt: Float = -1
    private var swipeAt: Float = -1
    private var dodgeSide: Float = 1
    private let height: (Float, Float) -> Float

    init?(_ id: String, at p: V2, facing: V2? = nil, speed: Float = 2,
          height: @escaping (Float, Float) -> Float, navigation: CampNavigation) {
        guard let rig = Rig(id) else { return nil }
        self.rig = rig
        cargo = RKCarryStack(on: rig.root, hero: id == "chr_chief")
        if let shadow = Self.contact?.clone(recursive: false) {
            shadow.scale = id.hasPrefix("enm_bear") ? V3(1.8, 1, 2.75) : V3(1.17, 1, 0.94)
            rig.root.addChild(shadow)
        }
        self.id = id
        self.navigation = navigation
        radius = id.hasPrefix("enm_bear") ? 0.85 : 0.48
        let start = navigation.outside(p, radius: radius)
        pos = start
        self.speed = speed
        self.height = height
        let a = facing.map { atan2($0.x - start.x, $0.y - start.y) } ?? 0
        yaw = a
        yawGoal = a
        place()
    }

    func play(_ clip: String, restart: Bool = true) { rig.play(clip, restart: restart) }

    /// Shows or hides a held tool: "axe" or "hunter".
    func tool(_ prefix: String, _ on: Bool) { rig.tool(prefix, on) }

    func chop(power: Bool) {
        choppingAt = clock
        rig.tool("axe", true)
        rig.perform(power ? .powerChop : .chop)
    }

    func strike(combo: Bool) {
        lungeAt = clock
        rig.tool(id == "chr_hunter" ? "hunter" : "axe", true)
        rig.perform(combo ? .counter : .strike)
    }

    func spinAttack() { strike(combo: false) }

    func bearSwipe() {
        swipeAt = clock
        rig.perform(.swipe)
    }

    func dodge() {
        dodgeAt = clock
        rig.perform(.evade)
        dodgeSide = -dodgeSide
        let side = V2(cos(yaw), -sin(yaw)) * (dodgeSide * 0.47)
        if !navigation.clear(pos, pos + side, radius: radius) { dodgeSide = -dodgeSide }
    }

    func recoil() {
        impactAt = clock
        shake = 0.65
    }

    func face(_ p: V2) { yawGoal = atan2(p.x - pos.x, p.y - pos.y) }

    /// Solve the order once. Taking a step never relies on RealityKit physics
    /// correcting a transform later. A sealed-off room cannot complete a job.
    @discardableResult
    func walk(to p: V2, backingFrom opponent: V2? = nil, then: (() -> Void)? = nil) -> Bool {
        guard let route = navigation.path(from: pos, to: p, radius: radius) else {
            halt()
            rig.play("idle")
            return false
        }
        backstepTarget = opponent
        goal = p
        arrive = then
        waypoints = route.reversed()
        if let next = waypoints.last, simd_distance(next, pos) > 0.01 {
            face(opponent ?? next)
            rig.play(riding ? "idle" : "walk", restart: rig.finished)
        }
        // Complete zero-length orders on the next update too. This prevents
        // recursive callbacks when a moving target is pressed against a wall.
        return true
    }

    func halt() {
        velocity = 0
        goal = nil
        backstepTarget = nil
        waypoints.removeAll(keepingCapacity: true)
        arrive = nil
    }

    func relocate(to p: V2) {
        halt()
        pos = navigation.outside(p, radius: radius)
        place()
    }

    /// A newly built wall can cover a walker or invalidate an existing bend.
    func replan() {
        pos = navigation.outside(pos, radius: radius)
        if let goal { walk(to: goal, backingFrom: backstepTarget, then: arrive) }
        place()
    }

    /// Approach from the current side when possible, rotating around the
    /// target if terrain would place us in a wall or behind a fence.
    func approach(_ target: V2, distance: Float, allowed: (V2) -> Bool) -> V2 {
        let a = atan2(pos.y - target.y, pos.x - target.x)
        let open = navigation.avoiding(movingBodies?() ?? [])
        for i in 0..<24 {
            let offset = Float((i + 1) / 2) * (i.isMultiple(of: 2) ? -1 : 1)
            let angle = a + offset * (.pi / 12)
            let candidate = target + V2(cos(angle), sin(angle)) * distance
            if allowed(candidate), open.free(candidate, radius: radius),
               navigation.clear(target, candidate, radius: radius) { return candidate }
        }
        return navigation.outside(target, radius: radius)
    }

    func steer(by delta: V2) {
        let q = navigation.slide(from: pos, by: delta, radius: radius, avoiding: movingBodies?() ?? [])
        manualStep = simd_distance(q, pos)
        if manualStep > 0.0001 {
            face(q)
            pos = q
            rig.play(riding ? "idle" : "walk", restart: rig.finished)
        } else {
            rig.play("idle", restart: false)
        }
    }

    func update(_ dt: Float) {
        clock += dt
        var distanceWalked = manualStep
        manualStep = 0
        // Accelerate out of a stop, ease into the last few centimetres and
        // preserve momentum through intermediate bends. Thumb input is direct.
        let pace = backstepTarget == nil ? speed : min(speed, 1.45)
        velocity = min(pace, velocity + pace * dt * 10)
        var remaining = velocity * dt
        if waypoints.count == 1, let end = waypoints.last {
            remaining = min(remaining, dt * max(0.62, 11 * simd_distance(pos, end)))
        }
        while let next = waypoints.last {
            let distance = simd_distance(pos, next)
            let step = distance > remaining ? (next - pos) * (remaining / distance) : next - pos
            if let bodies = movingBodies?(), CampNavigation.blocked(pos, by: step, radius: radius, bodies: bodies),
               let goal {
                // A bear may have moved into a route after it was planned.
                // Sweep again next frame, even after routing around it.
                if let route = navigation.avoiding(bodies).path(from: pos, to: goal, radius: radius) {
                    waypoints = route.reversed()
                } else {
                    halt()
                    rig.play("idle")
                }
                break
            }
            if distance > 0.001 { face(backstepTarget ?? next) }
            if distance > remaining {
                pos += step
                distanceWalked += remaining
                break
            }
            pos = next
            distanceWalked += distance
            remaining -= distance
            waypoints.removeLast()
            if waypoints.isEmpty {
                let done = arrive
                halt()
                rig.play("idle")
                done?()
                break
            }
        }
        rig.update(dt, distance: backstepTarget == nil ? distanceWalked : -distanceWalked)
        var turn = yawGoal - yaw
        while turn > .pi { turn -= 2 * .pi }
        while turn < -.pi { turn += 2 * .pi }
        let most = (moving || rig.current == "walk" ? 15 : 9) * dt
        yaw += min(max(turn, -most), most)
        shake = max(0, shake - dt * 2.5)
        place()
    }

    private func place() {
        let facing = simd_quatf(angle: yaw, axis: V3(0, 1, 0))
        rig.root.position = V3(pos.x, height(pos.x, pos.y), pos.y)
        rig.root.orientation = facing
        // A hop, lunge or flinch affects the body and its cargo, never the
        // destination, marker or collision centre. Sweep even that short move.
        func pulse(_ start: Float, _ duration: Float) -> Float {
            let age = clock - start
            return age >= 0 && age < duration ? sin(.pi * age / duration) : 0
        }
        let dodge = pulse(dodgeAt, 0.42)
        let hit = pulse(impactAt, 0.24)
        // Let the joints carry the wind-up, then shift weight forward on
        // contact. A new move cancels the previous action's forward travel.
        let standing = !moving && rig.current != "walk" && rig.current != "die"
        let lunge = standing ? pulse(lungeAt + 0.08, 0.26) : 0
        let swipe = standing ? pulse(swipeAt + 0.16, 0.30) : 0
        let chop = standing ? pulse(choppingAt + 0.09, 0.22) : 0
        let roll = sin(clock * 46) * shake * 0.07 - 0.26 * dodgeSide * dodge
        let pitch = -0.125 * hit - 0.045 * dodge
        let tilt = simd_quatf(angle: roll, axis: V3(0, 0, 1))
        let lean = simd_quatf(angle: pitch, axis: V3(1, 0, 0))
        var local = V3(0.47 * dodge * dodgeSide, 0.19 * dodge, 0.17 * lunge + 0.23 * swipe + 0.056 * chop - 0.16 * hit - 0.24 * dodge)
        if local != .zero {
            let world = facing.act(local)
            let end = navigation.slide(from: pos, by: V2(world.x, world.z), radius: radius, avoiding: movingBodies?() ?? []) - pos
            local = facing.inverse.act(V3(end.x, local.y, end.y))
        }
        if riding { local.y += 0.26 }
        rig.motion.transform = Transform(scale: V3(repeating: 1), rotation: lean * tilt, translation: local)
    }

    func updateCargo(_ elapsed: Float, camera: Float) {
        cargo.tick(elapsed, at: pos, yaw: yaw, camera: camera)
    }
}
