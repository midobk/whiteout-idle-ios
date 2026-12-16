//
//  RKAssets.swift
//  whiteout Idle
//
//  Loads the exported Blender art (USDZ, bundled flat as <id>.usdz) and plays
//  the baked rig clips (<id>.clips.json). The USDZ carries its own palette
//  materials, so loaded models keep their colours and emission.
//

import Foundation
import RealityKit
import simd

enum RKAssets {
    private static var cache: [String: Entity] = [:]

    /// A fresh instance of a model. Geometry is shared with the cached original.
    @MainActor
    static func model(_ id: String) -> Entity? {
        if let base = cache[id] { return base.clone(recursive: true) }
        guard let url = Bundle.main.url(forResource: id, withExtension: "usdz"),
              let entity = try? Entity.load(contentsOf: url) else { return nil }
        cache[id] = entity
        return entity.clone(recursive: true)
    }

    /// Model metadata as exported: bounds, materials, nodes, tools, actions.
    static func metadata(_ id: String) -> [String: Any]? {
        guard let url = Bundle.main.url(forResource: id, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}

/// Bind the Blender tracks once. USD replaces punctuation with underscores,
/// e.g. front.L.paw becomes front_L_paw, including on the original USDZ rigs.
@MainActor
final class Rig {
    private struct File: Decodable {
        struct Action: Decodable {
            let frames: Int
            let tracks: [String: [[Float]]]
        }
        let fps: Float
        let clips: [String: Action]
    }

    private typealias Pose = RKJointPose
    private struct Clip {
        let fps: Float
        let span: Float
        let tracks: [(index: Int, poses: [Pose])]
    }
    private struct Template {
        let art: Entity
        let names: [String]
        let clips: [String: Clip]
    }
    private static var templates: [String: Template] = [:]

    private static func load(_ id: String) -> Template? {
        if let cached = templates[id] { return cached }
        guard let url = Bundle.main.url(forResource: id, withExtension: "clips.json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        let model = id.hasPrefix("enm_bear") ? RKPolarBear.build(storm: id == "enm_bear_storm") : RKPeople.build(id)
        guard let art = model ?? RKAssets.model(id) else { return nil }
        if id == "chr_chief" || id == "chr_lumberjack" {
            let scale = art.findEntity(named: "body")?.scale.x ?? 1
            if let prop = RKAction.workProp(scale: scale) {
                art.findEntity(named: prop.name)?.removeFromParent()
                art.addChild(prop)
            }
        }
        let keys = Set(file.clips.values.flatMap { $0.tracks.keys }).sorted()
        let names = keys.map { $0.replacingOccurrences(of: ".", with: "_").replacingOccurrences(of: "-", with: "_") }
        var clips: [String: Clip] = [:]
        for (name, clip) in file.clips where !name.contains("draft") && clip.frames > 1 {
            var tracks: [(Int, [Pose])] = []
            for (i, key) in keys.enumerated() {
                guard let rows = clip.tracks[key], rows.count >= clip.frames, rows.allSatisfy({ $0.count == 7 }) else { continue }
                let frames = rows.map { v in
                    Pose(p: V3(v[0], v[1], v[2]), q: simd_quatf(ix: v[3], iy: v[4], iz: v[5], r: v[6]).normalized)
                }
                tracks.append((i, frames))
            }
            clips[name] = Clip(fps: file.fps, span: Float(clip.frames - 1), tracks: tracks)
        }
        let actions: [RKAction]
        switch id {
        case "chr_chief": actions = [.chop, .powerChop, .strike, .counter, .evade]
        case "chr_hunter": actions = [.strike, .counter, .evade]
        case "chr_lumberjack": actions = [.chop, .powerChop]
        case "enm_bear", "enm_bear_storm": actions = [.swipe]
        default: actions = []
        }
        for action in actions {
            // A hundredth of a second keeps authored contacts exactly on keys.
            let count = Int((action.duration * 100).rounded())
            let samples = (0...count).map { action.joints(at: Float($0) / 100) }
            let tracks = names.enumerated().map { index, name in
                (index, samples.map { $0[name] ?? Pose.rest })
            }
            clips[action.rawValue] = Clip(fps: 100, span: Float(count), tracks: tracks)
        }
        let template = Template(art: art, names: names, clips: clips)
        templates[id] = template
        return template
    }

    let root = Entity()
    let motion = Entity()
    private let art: Entity
    private let template: Template
    private let nodes: [Entity?]
    private let scales: [V3]
    private let isBear: Bool
    private let feet: [Int: V3]
    private let idleOffset: Float
    private var from: [Pose] = []
    private var pose: [Pose]
    private var blend: Float = 1
    private var frame: Float = 0
    private var clip: Clip?
    private var action: RKAction?
    private var ribbons: [RKAction: Entity] = [:]
    private var ribbon: Entity?
    private(set) var current: String?
    private(set) var finished = false
    private(set) var footfall = false

    init?(_ id: String) {
        guard let t = Rig.load(id) else { return nil }
        template = t
        let instance = t.art.clone(recursive: true)
        art = instance
        let joints = t.names.map { instance.findEntity(named: $0) }
        nodes = joints
        scales = joints.map { $0?.scale ?? V3(repeating: 1) }
        pose = joints.map { Pose(p: $0?.position ?? .zero, q: $0?.orientation ?? simd_quatf(angle: 0, axis: V3(0,1,0))) }
        isBear = id.hasPrefix("enm_bear")
        idleOffset = Float.random(in: 0..<1)
        var soles: [Int: V3] = [:]
        for (i, name) in t.names.enumerated() {
            if name.hasPrefix("tool_") { joints[i]?.isEnabled = false }
            else { assert(joints[i] != nil, "Unbound joint \(name) on \(id)") }
            if name.hasPrefix("shin_") {
                soles[i] = V3(name.hasSuffix("L") ? -0.181 : 0.181, 0, 0.055)
            } else if name.hasSuffix("_paw") {
                soles[i] = V3(name.contains("_L") ? -0.32 : 0.32, 0, name.hasPrefix("front") ? 0.66 : -0.54)
            }
        }
        feet = soles
        root.addChild(motion)
        motion.addChild(art)
    }

    func play(_ name: String, restart: Bool = true) {
        guard let next = template.clips[name], restart || current != name else { return }
        ribbon?.isEnabled = false
        ribbon = nil
        action = RKAction(rawValue: name)
        from = pose
        blend = current == nil ? 1 : 0
        frame = name == "idle" ? idleOffset * next.span : 0
        finished = false
        current = name
        clip = next
    }

    func perform(_ action: RKAction) {
        play(action.rawValue)
        guard current == action.rawValue, action != .evade else { return }
        if ribbons[action] == nil, let effect = action.ribbon() {
            effect.isEnabled = false
            effect.scale = V3(repeating: scales.first?.x ?? 1)
            art.addChild(effect)
            ribbons[action] = effect
        }
        ribbon = ribbons[action]
    }

    func tool(_ prefix: String, _ visible: Bool) {
        guard let index = template.names.firstIndex(of: "tool_" + prefix) else { return }
        nodes[index]?.isEnabled = visible
    }

    /// Advance the gait by metres travelled, including when sliding along a
    /// wall. Only idle and walk loop. The bear export reverses those flags
    /// for walk and attack, which used to replay hits between turns.
    func update(_ dt: Float, distance: Float) {
        footfall = false
        if finished && current != "die" { play("idle") }
        guard let clip else { return }
        if current == "walk" {
            let stride: Float = isBear ? 1.55 : 1.41 + 0.41 * smoothstep(2, 4.3, abs(distance) / max(dt, 0.001))
            let next = frame + distance / stride * clip.span
            // Negative travel plays the same gait backwards during a backstep.
            footfall = floor(2 * next / clip.span) != floor(2 * frame / clip.span)
            frame = next.truncatingRemainder(dividingBy: clip.span)
            if frame < 0 { frame += clip.span }
        } else {
            frame += dt * clip.fps
            if current == "idle" { frame.formTruncatingRemainder(dividingBy: clip.span) }
            else if frame >= clip.span { frame = clip.span; finished = true }
        }
        if let action, let ribbon {
            let phase = frame / clip.fps - action.hit
            let visible = phase >= -0.052 && phase < 0.08
            if visible != ribbon.isEnabled { ribbon.isEnabled = visible }
            if visible {
                let alpha = 1 - smoothstep(0, 0.08, phase)
                ribbon.components.set(OpacityComponent(opacity: alpha))
            }
        }
        blend = min(1, blend + dt / (action != nil ? 0.044 : 0.105))
        let weight = blend * blend * (3 - 2 * blend)
        let a = Int(frame), b = min(a + 1, Int(clip.span)), t = frame - Float(a)
        var lowest: Float = 1
        for (i, samples) in clip.tracks {
            guard let joint = nodes[i] else { continue }
            let next = samples[a].toward(samples[b], t)
            let value = blend < 1 ? from[i].toward(next, weight) : next
            pose[i] = value
            let scale = scales[i]
            let p = scale * value.p
            joint.transform = Transform(scale: scale, rotation: value.q, translation: p)
            if let sole = feet[i] {
                let center = value.q.act(sole * scale) + p
                let tilt = abs(value.q.act(V3(0, 0, 0.18 * scale.z)).y)
                lowest = min(lowest, center.y - tilt)
            }
        }
        if current == "walk" || current == "idle" {
            art.position.y = -clampf(lowest, -0.085, 0.15)
        } else { art.position.y *= 1 - min(1, dt * 18) }
    }
}
