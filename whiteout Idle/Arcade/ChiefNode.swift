//
//  ChiefNode.swift
//  whiteout Idle
//
//  The playable chief: joystick-driven, carries a tall swaying stack of
//  planks/meat on his back (the signature "arcade idle" tower), and swings
//  an axe at trees and bears.
//

import SpriteKit

/// A layered, procedural contact shadow for characters. The broad translucent
/// halo and tighter contact patch read as soft on snow without relying on any
/// baked shadow artwork.
final class CharacterGroundShadow: SKNode {
    private let restingAlpha: CGFloat

    init(size: CGSize, strength: CGFloat = 1) {
        restingAlpha = max(0, min(1, strength))
        super.init()

        // A15 (art-drop-02): B's blob. Its visible ellipse fills about 57% ×
        // 52% of the 64 × 32 cell, so the sprite is scaled to cover `size`.
        if ArtCatalog.has("fx_shadow_blob") {
            let blob = ArtCatalog.sprite("fx_shadow_blob", fallback: "fx_shadow_blob")
            blob.size = CGSize(width: size.width / 0.57, height: size.height / 0.52)
            blob.texture?.filteringMode = .linear
            addChild(blob)
            alpha = restingAlpha
            zPosition = -20
            return
        }

        let halo = SKShapeNode(ellipseOf: size)
        halo.fillColor = SKColor(red: 0.07, green: 0.12, blue: 0.18, alpha: 0.08)
        halo.strokeColor = .clear
        addChild(halo)

        let middle = SKShapeNode(ellipseOf: CGSize(width: size.width * 0.78,
                                                   height: size.height * 0.58))
        middle.fillColor = SKColor(red: 0.07, green: 0.12, blue: 0.18, alpha: 0.11)
        middle.strokeColor = .clear
        middle.position = CGPoint(x: 0, y: -size.height * 0.03)
        addChild(middle)

        let contact = SKShapeNode(ellipseOf: CGSize(width: size.width * 0.46,
                                                    height: size.height * 0.28))
        contact.fillColor = SKColor(red: 0.05, green: 0.09, blue: 0.14, alpha: 0.12)
        contact.strokeColor = .clear
        contact.position = CGPoint(x: 0, y: -size.height * 0.06)
        addChild(contact)

        alpha = restingAlpha
        zPosition = -20
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Tightens and lightens as the character lifts away from the ground.
    func update(lift: CGFloat, lateralOffset: CGFloat = 0) {
        let normalizedLift = min(1, max(0, lift) / 14)
        xScale = 1 - normalizedLift * 0.12
        yScale = 1 - normalizedLift * 0.18
        alpha = restingAlpha * (1 - normalizedLift * 0.28)
        position = CGPoint(x: lateralOffset, y: position.y)
    }
}

/// One item riding in a carry stack. Knows its kind so stations can pull
/// the right thing off the tower.
final class CarryItemNode: SKNode {
    let kind: CarryKind

    init(kind: CarryKind) {
        self.kind = kind
        super.init()
        addChild(Self.makeVisual(kind: kind))
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Planks are procedural (crisp at any size); meat uses the art assets.
    static func makeVisual(kind: CarryKind) -> SKNode {
        // A15 (art-drop-02): B's 48-pt res_* items replace the procedural
        // plank and plated fish; stack spacing is unchanged (ASSET_SPEC §5).
        let artID = ArtSpec.resourceID(for: kind)
        if ArtCatalog.has(artID) {
            return ArtCatalog.specSprite(artID, category: .carryItem, fallback: artID,
                                         legacySize: ArtCategory.carryItem.cell)
        }
        switch kind {
        case .plank:
            let group = SKNode()
            let rim = SKSpriteNode(color: SKColor(red: 0.42, green: 0.25, blue: 0.12, alpha: 1),
                                   size: CGSize(width: 48, height: 15))
            let body = SKSpriteNode(color: SKColor(red: 0.80, green: 0.55, blue: 0.30, alpha: 1),
                                    size: CGSize(width: 44, height: 11))
            let shine = SKSpriteNode(color: SKColor(red: 0.92, green: 0.70, blue: 0.42, alpha: 1),
                                     size: CGSize(width: 44, height: 4))
            shine.position = CGPoint(x: 0, y: 3)
            group.addChild(rim)
            group.addChild(body)
            group.addChild(shine)
            return group
        case .rawMeat:
            let sprite = ArtCatalog.sprite(ArtSpec.resourceID(for: .rawMeat), fallback: "meat_raw")
            sprite.size = CGSize(width: 36, height: 30)
            return sprite
        case .cookedMeat:
            let sprite = ArtCatalog.sprite(ArtSpec.resourceID(for: .cookedMeat), fallback: "meat_cooked")
            sprite.size = CGSize(width: 36, height: 30)
            return sprite
        case .rawFish:
            let sprite = ArtCatalog.sprite(ArtSpec.resourceID(for: .rawFish), fallback: "arctic_fish")
            sprite.size = CGSize(width: 48, height: 48)
            sprite.texture?.filteringMode = .linear
            return sprite
        case .cookedFish:
            let group = SKNode()
            let plate = SKShapeNode(ellipseOf: CGSize(width: 42, height: 23))
            plate.fillColor = SKColor(red: 0.93, green: 0.97, blue: 1.0, alpha: 1)
            plate.strokeColor = SKColor(red: 0.35, green: 0.47, blue: 0.58, alpha: 1)
            plate.lineWidth = 1.5
            let sprite = ArtCatalog.sprite(ArtSpec.resourceID(for: .cookedFish), fallback: "arctic_fish")
            sprite.size = CGSize(width: 44, height: 44)
            sprite.color = SKColor(red: 0.95, green: 0.50, blue: 0.18, alpha: 1)
            sprite.colorBlendFactor = 0.32
            sprite.texture?.filteringMode = .linear
            sprite.zPosition = 1
            group.addChild(plate)
            group.addChild(sprite)
            return group
        }
    }
}

final class ChiefNode: SKNode {
    /// Flips with facing (sprite + axe); the stack does NOT flip.
    private let body = SKNode()
    /// Keeps joystick lean separate from attack rotations on `body`.
    private let leanRoot = SKNode()
    /// Owns procedural bob and squash without disturbing facing or attacks.
    private let motionRoot = SKNode()
    private let sprite: SKSpriteNode
    private let axe = SKNode()
    private let groundShadow: CharacterGroundShadow
    private let healthBar = SKNode()
    private let healthFill: SKSpriteNode
    private let weaponBadge = SKNode()

    private(set) var stack: [CarryItemNode] = []
    private var stackOffsets: [CGPoint] = []
    /// Late-game capacity can be large; show a readable pack rather than a
    /// screen-height tower while retaining every item in the real inventory.
    private let maxVisibleStackItems = 7

    private var smoothedVelocity = CGVector(dx: 0, dy: 0)
    private var walkPhase: CGFloat = 0
    private var idlePhase: CGFloat = .random(in: 0...(2 * .pi))
    private(set) var facing: CGFloat = 1
    /// Frame animation once B's chief art ships (nil keeps the legacy rig only).
    private var artAnimator: SpriteAnimator?
    var isBusySwinging = false
    private var axeShown = false
    private var health: Int = 100
    private var maxHealth: Int = 100

    var carriedCount: Int { stack.count }
    var currentHealth: Int { health }
    var maximumHealth: Int { maxHealth }

    override init() {
        // The clean transparent base stays fixed; locomotion is generated by
        // the node rig rather than swapping in checkerboard-backed frames.
        sprite = ArtCatalog.sprite(ArtSpec.stillFrame("chr_chief"), fallback: "chief")
        sprite.size = CGSize(width: 104, height: 104)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.22)
        sprite.texture?.filteringMode = .linear
        // A15 (art-drop-00): B's chief uses the 128 pt character cell with
        // feet at anchor y 0.16 and drives idle/walk frames.
        if ArtCatalog.applySpecGeometry(sprite, id: ArtSpec.stillFrame("chr_chief"), category: .character) {
            let animator = SpriteAnimator(sprite: sprite, asset: "chr_chief")
            artAnimator = animator.isAvailable ? animator : nil
        }
        groundShadow = CharacterGroundShadow(size: CGSize(width: 82, height: 22), strength: 0.96)
        healthFill = SKSpriteNode(color: SKColor(red: 0.28, green: 0.82, blue: 0.38, alpha: 1),
                                  size: CGSize(width: 58, height: 6))
        healthFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        healthFill.position = CGPoint(x: -29, y: 0)

        super.init()

        groundShadow.position = CGPoint(x: 0, y: -6)
        addChild(groundShadow)
        motionRoot.addChild(sprite)
        leanRoot.addChild(motionRoot)
        body.addChild(leanRoot)
        buildAxe()
        addChild(body)
        buildHealthBar()
        buildWeaponBadge()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    private func buildAxe() {
        let handle = SKSpriteNode(color: SKColor(red: 0.45, green: 0.29, blue: 0.15, alpha: 1),
                                  size: CGSize(width: 7, height: 40))
        handle.position = CGPoint(x: 0, y: 14)

        let headPath = CGMutablePath()
        headPath.move(to: CGPoint(x: -3, y: 0))
        headPath.addLine(to: CGPoint(x: 16, y: 6))
        headPath.addLine(to: CGPoint(x: 16, y: -14))
        headPath.addLine(to: CGPoint(x: -3, y: -8))
        headPath.closeSubpath()
        let head = SKShapeNode(path: headPath)
        head.fillColor = SKColor(red: 0.72, green: 0.76, blue: 0.80, alpha: 1)
        head.strokeColor = SKColor(red: 0.30, green: 0.34, blue: 0.40, alpha: 1)
        head.lineWidth = 2
        head.position = CGPoint(x: 2, y: 34)

        axe.addChild(handle)
        axe.addChild(head)
        axe.position = CGPoint(x: 34, y: 26)
        axe.zRotation = -0.35
        axe.alpha = 0
        motionRoot.addChild(axe)
    }

    private func buildHealthBar() {
        let background = SKShapeNode(rectOf: CGSize(width: 68, height: 12), cornerRadius: 6)
        background.fillColor = ArcadeColor.ink.withAlphaComponent(0.84)
        background.strokeColor = SKColor(white: 1, alpha: 0.55)
        background.lineWidth = 1.5
        healthBar.addChild(background)
        healthBar.addChild(healthFill)
        // Below the feet — the space above the head belongs to the stack.
        healthBar.position = CGPoint(x: 0, y: -28)
        healthBar.zPosition = 22
        healthBar.alpha = 0
        addChild(healthBar)
    }

    private func buildWeaponBadge() {
        let ring = SKShapeNode(circleOfRadius: 13)
        ring.fillColor = SKColor(red: 0.18, green: 0.48, blue: 0.72, alpha: 0.92)
        ring.strokeColor = SKColor(white: 1, alpha: 0.85)
        ring.lineWidth = 2
        weaponBadge.addChild(ring)
        let axeMark = SKLabelNode(text: "⚒")
        axeMark.fontName = "AvenirNext-Heavy"
        axeMark.fontSize = 15
        axeMark.verticalAlignmentMode = .center
        axeMark.horizontalAlignmentMode = .center
        axeMark.position = CGPoint(x: 0, y: -1)
        weaponBadge.addChild(axeMark)
        weaponBadge.position = CGPoint(x: 46, y: 70)
        weaponBadge.zPosition = 23
        weaponBadge.alpha = 0
        addChild(weaponBadge)
    }

    // MARK: - Per-frame

    /// Scene calls this every frame with the joystick-driven velocity
    /// (points/second, already applied to position by the scene).
    func update(dt: TimeInterval, velocity: CGVector) {
        let blend = CGFloat(min(1, dt * 10))
        smoothedVelocity.dx += (velocity.dx - smoothedVelocity.dx) * blend
        smoothedVelocity.dy += (velocity.dy - smoothedVelocity.dy) * blend

        let speed = hypot(velocity.dx, velocity.dy)
        let moving = speed > 12
        // Facing (left = mirror) stays with `body.xScale`; the animator only
        // picks fr/bk and idle/walk, so it is given |dx| and never mirrors.
        artAnimator?.update(velocity: CGVector(dx: abs(velocity.dx), dy: velocity.dy))
        // Drawn walk frames carry their own bob; keep only a hint of the rig's.
        let procedural: CGFloat = artAnimator == nil ? 1 : 0.25

        if moving {
            let strideRate = 11 + min(6, speed * 0.025)
            walkPhase += CGFloat(dt) * strideRate
            let stride = sin(walkPhase) * procedural
            let lift = abs(stride) * 6
            let footfall = 1 - abs(stride)
            motionRoot.position = CGPoint(x: stride * 0.8, y: lift)
            motionRoot.zRotation = stride * 0.018
            motionRoot.xScale = 1 + footfall * 0.022
            motionRoot.yScale = 1 - footfall * 0.032
            if abs(velocity.dx) > 20 {
                facing = velocity.dx < 0 ? -1 : 1
            }
            // Lean into the run a touch.
            leanRoot.zRotation = max(-0.09, min(0.09, -smoothedVelocity.dx * 0.00035))
            groundShadow.update(lift: lift, lateralOffset: -stride * 0.35)
        } else {
            idlePhase += CGFloat(dt) * 2.1
            let breath = (sin(idlePhase) + 1) * 0.5
            let settle = CGFloat(min(1, dt * 10))
            motionRoot.position = CGPoint(x: 0, y: breath * 0.7)
            motionRoot.zRotation = sin(idlePhase * 0.5) * 0.004
            motionRoot.xScale = 1 + breath * 0.004
            motionRoot.yScale = 1 - breath * 0.003
            leanRoot.zRotation += (0 - leanRoot.zRotation) * settle
            groundShadow.update(lift: breath * 0.7)
        }
        body.xScale = facing

        updateStack(dt: dt, moving: moving, baseLift: motionRoot.position.y)
    }

    /// The tower on the chief's back. Items chase the point above the item
    /// below them with lag that grows toward the top — that's what makes
    /// the whole thing bend and whip as the chief runs.
    private func updateStack(dt: TimeInterval, moving: Bool, baseLift: CGFloat) {
        guard !stack.isEmpty else { return }
        while stackOffsets.count < stack.count { stackOffsets.append(.zero) }

        let time = CGFloat(CACurrentMediaTime())
        // Base sits above the hat so the first item never covers the face.
        var yCursor: CGFloat = 86 + baseLift * 0.55
        let firstVisibleIndex = max(0, stack.count - maxVisibleStackItems)
        for (index, item) in stack.enumerated() {
            guard index >= firstVisibleIndex else {
                item.isHidden = true
                item.position = CGPoint(x: 0, y: 86)
                stackOffsets[index] = item.position
                continue
            }
            item.isHidden = false
            let visibleIndex = index - firstVisibleIndex
            let bendPerItem = max(-9, min(9, -smoothedVelocity.dx * 0.006))
            let idleWobble = moving ? 0 : sin(time * 2.2 + CGFloat(visibleIndex) * 0.55) * 0.7
            let target = CGPoint(x: bendPerItem * CGFloat(visibleIndex + 1) * 0.55 + idleWobble,
                                 y: yCursor)
            // Higher items react later — chase slower near the top.
            let chase = CGFloat(min(1, dt * Double(16 - min(10, visibleIndex))))
            stackOffsets[index] = stackOffsets[index].lerped(toward: target, factor: chase)
            item.position = stackOffsets[index]
            item.zRotation = -stackOffsets[index].x * 0.02
            item.zPosition = 10 + CGFloat(index) * 0.01
            yCursor += item.kind.stackHeight
        }
    }

    // MARK: - Stack API

    func canCarryMore(capacity: Int) -> Bool { stack.count < capacity }

    func hasItem(_ kind: CarryKind) -> Bool { stack.contains { $0.kind == kind } }

    /// Adds an item with a little hop so pickups feel physical.
    func addItem(_ kind: CarryKind) {
        let item = CarryItemNode(kind: kind)
        var y: CGFloat = 86
        for existing in stack.suffix(maxVisibleStackItems) { y += existing.kind.stackHeight }
        item.position = CGPoint(x: 0, y: y + 26)
        item.setScale(0.3)
        stack.append(item)
        stackOffsets.append(CGPoint(x: 0, y: y + 26))
        addChild(item)
        item.run(SKAction.scale(to: 1.0, duration: 0.14))
    }

    /// Removes the topmost item of a kind and hands it back still parented
    /// to the chief — the caller reparents/animates it.
    func popItem(_ kind: CarryKind) -> CarryItemNode? {
        guard let index = stack.lastIndex(where: { $0.kind == kind }) else { return nil }
        let item = stack.remove(at: index)
        stackOffsets.remove(at: index)
        item.isHidden = false
        item.alpha = 1
        return item
    }

    // MARK: - Axe theatrics

    /// Quick overhead chop. `onImpact` fires at the moment the blade lands.
    func swingAxe(onImpact: @escaping () -> Void) {
        guard !isBusySwinging else { return }
        isBusySwinging = true
        if let artAnimator {
            playArtSwing(artAnimator, onImpact: onImpact)
            return
        }
        axe.alpha = 1
        axeShown = true
        axe.zRotation = 0.9
        let down = SKAction.rotate(toAngle: -1.5, duration: 0.10)
        down.timingMode = .easeIn
        let back = SKAction.rotate(toAngle: 0.9, duration: 0.16)
        back.timingMode = .easeOut
        axe.run(SKAction.sequence([
            down,
            SKAction.run(onImpact),
            back,
            SKAction.run { [weak self] in self?.isBusySwinging = false }
        ]))
    }

    /// Spinning attack for bear fights — reads like the ad's whirlwind.
    func spinAttack(onImpact: @escaping () -> Void) {
        guard !isBusySwinging else { return }
        isBusySwinging = true
        if let artAnimator {
            playArtSwing(artAnimator, onImpact: onImpact)
            return
        }
        axe.alpha = 1
        axeShown = true
        let spin = SKAction.rotate(byAngle: -.pi * 2, duration: 0.30)
        spin.timingMode = .easeInEaseOut
        body.run(spin)
        axe.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.15),
            SKAction.run(onImpact),
            SKAction.wait(forDuration: 0.15),
            SKAction.run { [weak self] in self?.isBusySwinging = false }
        ]))
    }

    /// A15 (art-drop-01): B's `swing` carries the axe; the hit lands on its
    /// impact frame (03) instead of a fixed delay.
    private func playArtSwing(_ animator: SpriteAnimator, onImpact: @escaping () -> Void) {
        axe.alpha = 0
        axeShown = false
        animator.playOnce("swing", onImpact: onImpact) { [weak self] in self?.isBusySwinging = false }
    }

    func setAxeVisible(_ visible: Bool) {
        guard artAnimator == nil else { return }
        guard !isBusySwinging, visible != axeShown else { return }
        axeShown = visible
        axe.removeAllActions()
        axe.run(SKAction.fadeAlpha(to: visible ? 1 : 0, duration: 0.15))
    }

    // MARK: - Survival and weapon feedback

    func configureHealth(maximum: Int) {
        let safeMaximum = max(1, maximum)
        let fraction = CGFloat(health) / CGFloat(maxHealth)
        maxHealth = safeMaximum
        health = max(1, Int((CGFloat(safeMaximum) * fraction).rounded()))
        updateHealthBar(visible: health < maxHealth)
    }

    func restoreHealth() {
        health = maxHealth
        updateHealthBar(visible: false)
    }

    /// Returns true if the chief has been downed. The scene decides where to
    /// respawn him so combat consequences remain understandable on mobile.
    @discardableResult
    func takeDamage(_ amount: Int) -> Bool {
        guard amount > 0 else { return false }
        health = max(0, health - amount)
        updateHealthBar(visible: true)

        let flash = SKAction.sequence([
            SKAction.colorize(with: SKColor(red: 1, green: 0.25, blue: 0.22, alpha: 1), colorBlendFactor: 0.52, duration: 0.06),
            SKAction.colorize(withColorBlendFactor: 0, duration: 0.18)
        ])
        sprite.run(flash)
        body.run(SKAction.sequence([
            SKAction.moveBy(x: -8 * facing, y: 0, duration: 0.05),
            SKAction.moveBy(x: 8 * facing, y: 0, duration: 0.10)
        ]))
        return health <= 0
    }

    func setWeaponLevel(_ level: Int) {
        let active = level > 0
        weaponBadge.alpha = active ? 1 : 0
        let glow = SKColor(red: 0.35, green: 0.82, blue: 1.0, alpha: 0.9)
        let head = axe.children.compactMap { $0 as? SKShapeNode }.first
        head?.fillColor = active ? glow : SKColor(red: 0.72, green: 0.76, blue: 0.80, alpha: 1)
        if active {
            weaponBadge.removeAllActions()
            weaponBadge.setScale(1)
            weaponBadge.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.scale(to: 1.10, duration: 0.55),
                SKAction.scale(to: 0.94, duration: 0.55)
            ])))
        }
    }

    private func updateHealthBar(visible: Bool) {
        let fraction = max(0, min(1, CGFloat(health) / CGFloat(maxHealth)))
        healthFill.xScale = fraction
        healthFill.color = fraction > 0.45
            ? SKColor(red: 0.28, green: 0.82, blue: 0.38, alpha: 1)
            : SKColor(red: 0.93, green: 0.25, blue: 0.22, alpha: 1)
        healthBar.removeAllActions()
        if visible {
            healthBar.run(SKAction.fadeIn(withDuration: 0.12))
        } else {
            healthBar.run(SKAction.fadeOut(withDuration: 0.35))
        }
    }
}
