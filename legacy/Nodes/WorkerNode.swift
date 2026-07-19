//
//  WorkerNode.swift
//  whiteout Idle
//
//  A worker is an NPC that walks from a source building to the furnace
//  carrying an item. Uses a 2-frame walk cycle and a pronounced bob so
//  it actually reads as walking, not gliding.
//

import SpriteKit

final class WorkerNode: SKNode {
    enum Carry: String {
        case meat           // raw red meat from the hunter's hut
        case wood
        case coal
        case cookedMeat     // brown cooked meat from the cookhouse
        case none
    }

    let carry: Carry
    private let sprite: SKSpriteNode
    private var standTexture: SKTexture
    private var walk1Texture: SKTexture
    private var walk2Texture: SKTexture
    private let walkSpeed: CGFloat = 90
    private var onArrived: (() -> Void)?
    private var isWalking: Bool = false

    init(carry: Carry) {
        self.carry = carry
        let baseName: String
        switch carry {
        case .meat: baseName = "worker_carry_meat"
        case .wood: baseName = "worker_carry_wood"
        case .coal: baseName = "worker_carry_coal"
        // This source frame has a baked checkerboard. We add the cooked-meat
        // cargo separately below while keeping the worker itself transparent.
        case .cookedMeat: baseName = "worker"
        case .none: baseName = "worker"
        }
        // For workers carrying things, use the carry sprite as the base
        // and skip the walk cycle (we don't have walk frames for every
        // carry variant). For an empty-handed worker, use the walk cycle.
        let tex = SKTexture(imageNamed: baseName)
        tex.filteringMode = .linear
        sprite = SKSpriteNode(texture: tex)
        sprite.size = CGSize(width: 90, height: 90)

        standTexture = tex
        walk1Texture = tex
        walk2Texture = tex
        for t in [walk1Texture, walk2Texture] {
            t.filteringMode = .linear
        }
        super.init()
        addChild(sprite)

        if carry == .cookedMeat {
            let cargo = SKSpriteNode(imageNamed: "meat_cooked")
            cargo.size = CGSize(width: 38, height: 38)
            cargo.position = CGPoint(x: 20, y: -4)
            cargo.zPosition = 1
            sprite.addChild(cargo)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Move from current position to the given point, then call completion and remove.
    func march(to target: CGPoint, duration: TimeInterval, completion: @escaping () -> Void) {
        onArrived = completion
        let dx = target.x - position.x
        let dy = target.y - position.y
        let angle = atan2(dy, dx)
        sprite.zRotation = angle - .pi / 2
        sprite.xScale = (dx < 0) ? -1 : 1

        let move = SKAction.move(to: target, duration: duration)
        move.timingMode = .easeInEaseOut

        // Pronounced bob — 8pt up/down is the difference between "sliding"
        // and "waddling like a cute winter character".
        let bob = SKAction.repeatForever(
            SKAction.sequence([
                SKAction.moveBy(x: 0, y: 7, duration: 0.14),
                SKAction.moveBy(x: 0, y: -7, duration: 0.14)
            ])
        )
        sprite.run(bob, withKey: "bob")

        // Frame swap (only visible for the empty-handed worker).
        if carry == .none {
            let swap = SKAction.repeatForever(
                SKAction.sequence([
                    SKAction.run { [weak self] in self?.sprite.texture = self?.walk1Texture },
                    SKAction.wait(forDuration: 0.14),
                    SKAction.run { [weak self] in self?.sprite.texture = self?.walk2Texture },
                    SKAction.wait(forDuration: 0.14)
                ])
            )
            sprite.run(swap, withKey: "walkCycle")
        } else {
            // Carrying workers get a stronger vertical waddle so the
            // carry is visible bouncing.
            let bigBob = SKAction.repeatForever(
                SKAction.sequence([
                    SKAction.moveBy(x: 0, y: 5, duration: 0.18),
                    SKAction.moveBy(x: 0, y: -5, duration: 0.18)
                ])
            )
            sprite.run(bigBob, withKey: "bob")
        }

        // Forward lean while marching.
        sprite.run(SKAction.rotate(toAngle: 0.10, duration: 0.12), withKey: "lean")

        run(SKAction.sequence([move, SKAction.run { [weak self] in
            self?.sprite.removeAllActions()
            self?.onArrived?()
            self?.onArrived = nil
            self?.removeFromParent()
        }]))
    }
}
