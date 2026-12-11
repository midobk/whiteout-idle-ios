//
//  SpriteAnimator.swift
//  whiteout Idle
//
//  A2: drives ASSET_SPEC frame animations on an SKSpriteNode.
//  - fr/bk from the movement's dy, mirrored (xScale < 0) when moving left.
//    Art faces screen-right, so left-facing is a mirror (ASSET_SPEC §3).
//  - Loops (idle/walk) at the spec fps, one-shots (swing/chop/attack/die)
//    with an `onImpact` callback on the spec's impact frame.
//  - Inert when the asset's frames are not in the bundle, so actors keep
//    their legacy visuals until an art drop lands (A15 wires each actor).
//

import SpriteKit

nonisolated struct ArtFacing: Equatable {
    var dir: ArtDirection
    var mirrored: Bool

    static let `default` = ArtFacing(dir: .fr, mirrored: false)

    /// Speeds below this (pt/s) keep the previous facing, so idling or
    /// jitter never flips the sprite.
    static let movementThreshold: CGFloat = 6

    static func resolve(velocity: CGVector, previous: ArtFacing) -> ArtFacing {
        let speed = hypot(velocity.dx, velocity.dy)
        guard speed >= movementThreshold else { return previous }
        var next = previous
        // Mostly-horizontal motion keeps the vertical facing it had.
        if abs(velocity.dy) >= speed * 0.2 {
            next.dir = velocity.dy > 0 ? .bk : .fr
        }
        if abs(velocity.dx) >= speed * 0.2 {
            next.mirrored = velocity.dx < 0
        }
        return next
    }
}

@MainActor
final class SpriteAnimator {
    let asset: String
    private weak var sprite: SKSpriteNode?
    private let baseXScale: CGFloat
    private(set) var facing = ArtFacing.default
    private(set) var currentLoop: String?
    private(set) var isPlayingOneShot = false

    private static let loopKey = "wi.anim.loop"
    private static let oneShotKey = "wi.anim.oneShot"

    init(sprite: SKSpriteNode, asset: String) {
        self.sprite = sprite
        self.asset = asset
        self.baseXScale = abs(sprite.xScale)
    }

    /// No main-actor work happens on teardown, so skip the isolated-deinit
    /// hop. Its iOS 18 back-deploy shim crashes the XCTest host (D-005).
    nonisolated deinit {}

    /// True when the idle cycle ships, i.e. B's art for this asset is in.
    var isAvailable: Bool {
        !ArtCatalog.frames(asset: asset, anim: "idle", dir: .fr).isEmpty
    }

    /// Per-frame: picks idle/walk and facing from the actor's velocity.
    func update(velocity: CGVector) {
        guard let sprite else { return }
        let newFacing = ArtFacing.resolve(velocity: velocity, previous: facing)
        let facingChanged = newFacing != facing
        facing = newFacing
        sprite.xScale = baseXScale * (facing.mirrored ? -1 : 1)
        guard !isPlayingOneShot else { return }
        let moving = hypot(velocity.dx, velocity.dy) >= ArtFacing.movementThreshold
        let loop = moving ? "walk" : "idle"
        if loop != currentLoop || facingChanged {
            playLoop(loop)
        }
    }

    func playLoop(_ anim: String) {
        guard let sprite, let spec = ArtSpec.entries[asset]?.anim(anim) else { return }
        let frames = ArtCatalog.frames(asset: asset, anim: anim, dir: facing.dir)
        guard !frames.isEmpty else { return }
        currentLoop = anim
        sprite.removeAction(forKey: Self.loopKey)
        sprite.texture = frames[0]
        let animate = SKAction.animate(with: frames, timePerFrame: 1 / spec.fps, resize: false, restore: false)
        sprite.run(.repeatForever(animate), withKey: Self.loopKey)
    }

    /// Plays a one-shot. `onImpact` fires on the spec's impact frame (or
    /// immediately when the art is missing, so gameplay never stalls).
    func playOnce(_ anim: String, onImpact: (() -> Void)? = nil, completion: (() -> Void)? = nil) {
        guard let sprite, let spec = ArtSpec.entries[asset]?.anim(anim) else {
            onImpact?(); completion?(); return
        }
        let frames = ArtCatalog.frames(asset: asset, anim: anim, dir: facing.dir)
        guard !frames.isEmpty else {
            onImpact?(); completion?(); return
        }
        isPlayingOneShot = true
        sprite.removeAction(forKey: Self.loopKey)
        sprite.removeAction(forKey: Self.oneShotKey)
        let steps = Self.oneShotSteps(frameCount: frames.count, fps: spec.fps, impactFrame: spec.impactFrame)
        var actions: [SKAction] = []
        for step in steps {
            switch step {
            case .frame(let index): actions.append(.setTexture(frames[index], resize: false))
            case .wait(let seconds): actions.append(.wait(forDuration: seconds))
            case .impact: actions.append(.run { onImpact?() })
            }
        }
        actions.append(.run { [weak self] in
            guard let self else { return }
            self.isPlayingOneShot = false
            self.currentLoop = nil
            completion?()
        })
        sprite.run(.sequence(actions), withKey: Self.oneShotKey)
    }

    // MARK: Pure timeline (unit tested)

    nonisolated enum Step: Equatable {
        case frame(Int)
        case wait(TimeInterval)
        case impact
    }

    /// The one-shot timeline: each frame is shown for 1/fps; the impact
    /// fires the moment the impact frame appears.
    nonisolated static func oneShotSteps(frameCount: Int, fps: Double, impactFrame: Int?) -> [Step] {
        guard frameCount > 0, fps > 0 else { return [] }
        var steps: [Step] = []
        let impact = impactFrame.map { min(max(0, $0), frameCount - 1) }
        for index in 0..<frameCount {
            steps.append(.frame(index))
            if index == impact { steps.append(.impact) }
            steps.append(.wait(1 / fps))
        }
        return steps
    }
}
