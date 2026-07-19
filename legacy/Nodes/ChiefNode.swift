//
//  ChiefNode.swift
//  whiteout Idle
//
//  The player avatar. Stands in front of the cabin. Tap-to-move on the
//  ground. Has a 2-frame walk cycle and an idle "breathing" animation
//  when standing still — so even at rest the chief feels alive.
//

import SpriteKit

final class ChiefNode: SKNode {
    private let sprite: SKSpriteNode
    private var standTexture: SKTexture
    private var walk1Texture: SKTexture
    private var walk2Texture: SKTexture
    private var isWalking: Bool = false
    private var breathing: SKAction?

    override init() {
        // The generated idle and walk frames contain a baked checkerboard,
        // not transparent alpha. Keep the real-alpha hero sprite for every
        // state until those source frames are repaired.
        standTexture = SKTexture(imageNamed: "chief")
        walk1Texture = standTexture
        walk2Texture = standTexture
        for t in [standTexture, walk1Texture, walk2Texture] {
            t.filteringMode = .linear
        }
        sprite = SKSpriteNode(texture: standTexture)
        // Bigger so the chief feels like the hero, not a lost prop.
        sprite.size = CGSize(width: 122, height: 122)
        super.init()
        addChild(sprite)
        startBreathing()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Walk to the target point with a smooth ease.
    func walk(to target: CGPoint, duration: TimeInterval) {
        walk(to: target, duration: duration, completion: nil)
    }

    /// The expedition sequence needs to chain several legs of movement. Keep
    /// the same walk presentation while exposing a completion hook to the
    /// scene instead of timing game rewards with arbitrary delays.
    func walk(to target: CGPoint, duration: TimeInterval, completion: (() -> Void)?) {
        let dx = target.x - position.x
        let dy = target.y - position.y
        sprite.zRotation = atan2(dy, dx) - .pi / 2
        sprite.xScale = (dx < 0) ? -1 : 1

        let move = SKAction.move(to: target, duration: duration)
        move.timingMode = .easeInEaseOut

        startWalkCycle()
        // Pronounced vertical bob — makes the walk READ as walking, not
        // just sliding. Combined with the frame swap it looks like a
        // waddle.
        let bob = SKAction.repeatForever(
            SKAction.sequence([
                SKAction.moveBy(x: 0, y: 8, duration: 0.14),
                SKAction.moveBy(x: 0, y: -8, duration: 0.14)
            ])
        )
        sprite.run(bob, withKey: "bob")

        // Forward lean while walking.
        let lean = SKAction.rotate(toAngle: 0.08, duration: 0.14)
        sprite.run(lean, withKey: "lean")

        run(SKAction.sequence([move, SKAction.run { [weak self] in
            self?.stopWalkCycle()
            self?.sprite.removeAction(forKey: "bob")
            self?.sprite.run(SKAction.rotate(toAngle: 0, duration: 0.10), withKey: "lean")
            completion?()
        }]))
    }

    private func startWalkCycle() {
        guard !isWalking else { return }
        isWalking = true
        let swap = SKAction.repeatForever(
            SKAction.sequence([
                SKAction.run { [weak self] in self?.sprite.texture = self?.walk1Texture },
                SKAction.wait(forDuration: 0.16),
                SKAction.run { [weak self] in self?.sprite.texture = self?.walk2Texture },
                SKAction.wait(forDuration: 0.16)
            ])
        )
        sprite.run(swap, withKey: "walkCycle")
    }

    private func stopWalkCycle() {
        sprite.removeAction(forKey: "walkCycle")
        sprite.texture = standTexture
        isWalking = false
    }

    /// Subtle scale pulse so the chief feels alive at rest.
    private func startBreathing() {
        let pulse = SKAction.repeatForever(
            SKAction.sequence([
                SKAction.scale(to: 1.03, duration: 1.6),
                SKAction.scale(to: 1.00, duration: 1.6)
            ])
        )
        pulse.timingMode = .easeInEaseOut
        breathing = pulse
        sprite.run(pulse, withKey: "breathe")
    }
}
