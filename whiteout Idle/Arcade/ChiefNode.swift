//
//  ChiefNode.swift
//  whiteout Idle
//
//  The playable chief: joystick-driven, carries a tall swaying stack of
//  intentional haul cargo, and swings an axe at trees and bears. Produced
//  food is buffered at camp stations instead of silently filling this pack.
//

import Foundation
import SpriteKit

/// A layered, procedural contact shadow for characters. The broad translucent
/// halo and tighter contact patch read as soft on snow without relying on any
/// baked shadow artwork.
final class CharacterGroundShadow: SKNode {
    private let restingAlpha: CGFloat

    init(size: CGSize, strength: CGFloat = 1) {
        restingAlpha = max(0, min(1, strength))
        super.init()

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
            let sprite = SKSpriteNode(imageNamed: "meat_raw")
            sprite.size = CGSize(width: 36, height: 30)
            return sprite
        case .cookedMeat:
            let sprite = SKSpriteNode(imageNamed: "meat_cooked")
            sprite.size = CGSize(width: 36, height: 30)
            return sprite
        case .rawFish:
            let sprite = SKSpriteNode(imageNamed: "arctic_fish")
            sprite.size = CGSize(width: 48, height: 48)
            sprite.texture?.filteringMode = .linear
            return sprite
        case .cookedFish:
            let group = SKNode()
            let plate = SKShapeNode(ellipseOf: CGSize(width: 42, height: 23))
            plate.fillColor = SKColor(red: 0.93, green: 0.97, blue: 1.0, alpha: 1)
            plate.strokeColor = SKColor(red: 0.35, green: 0.47, blue: 0.58, alpha: 1)
            plate.lineWidth = 1.5
            let sprite = SKSpriteNode(imageNamed: "arctic_fish")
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
        sprite = SKSpriteNode(imageNamed: "chief")
        sprite.size = CGSize(width: 104, height: 104)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.22)
        sprite.texture?.filteringMode = .linear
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

        if moving {
            let strideRate = 11 + min(6, speed * 0.025)
            walkPhase += CGFloat(dt) * strideRate
            let stride = sin(walkPhase)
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
        CampLogisticsController.shared.update(chief: self, dt: dt)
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

    /// Production calls this API. Raw and cooked meat are first offered to
    /// their typed camp buffers; only deliberate withdrawals enter the pack.
    func addItem(_ kind: CarryKind) {
        if CampLogisticsController.shared.acceptProduced(kind: kind, from: self) {
            return
        }
        addItemDirect(kind)
    }

    /// Storage withdrawals use this route so they cannot immediately bounce
    /// back into the same output buffer.
    func addItemFromStorage(_ kind: CarryKind) {
        addItemDirect(kind)
    }

    private func addItemDirect(_ kind: CarryKind) {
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

    func setAxeVisible(_ visible: Bool) {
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

// MARK: - Buffered camp logistics

/// A compact, typed station buffer. The left circle stores matching cargo and
/// the right circle takes it, making transfers deliberate without modal UI.
private final class BufferedStorageNode: SKNode {
    let kind: CarryKind
    private let countLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let backlogLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let takePad = SKShapeNode(circleOfRadius: 25)
    private let storePad = SKShapeNode(circleOfRadius: 25)

    var takePosition: CGPoint { CGPoint(x: position.x + 66, y: position.y - 4) }
    var storePosition: CGPoint { CGPoint(x: position.x - 66, y: position.y - 4) }

    init(title: String, kind: CarryKind) {
        self.kind = kind
        super.init()

        let shadow = SKShapeNode(ellipseOf: CGSize(width: 126, height: 34))
        shadow.fillColor = SKColor(red: 0.06, green: 0.10, blue: 0.15, alpha: 0.16)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 0, y: -19)
        shadow.zPosition = -3
        addChild(shadow)

        let body = SKShapeNode(rectOf: CGSize(width: 116, height: 74), cornerRadius: 16)
        body.fillColor = SKColor(red: 0.30, green: 0.20, blue: 0.12, alpha: 0.96)
        body.strokeColor = SKColor(red: 0.84, green: 0.64, blue: 0.35, alpha: 1)
        body.lineWidth = 4
        addChild(body)

        let slatColor = SKColor(red: 0.58, green: 0.37, blue: 0.18, alpha: 1)
        for y in [-20, 0, 20] as [CGFloat] {
            let slat = SKSpriteNode(color: slatColor, size: CGSize(width: 103, height: 6))
            slat.position = CGPoint(x: 0, y: y)
            slat.zPosition = 1
            addChild(slat)
        }

        let icon = CarryItemNode.makeVisual(kind: kind)
        icon.position = CGPoint(x: 0, y: 7)
        icon.setScale(0.9)
        icon.zPosition = 4
        addChild(icon)

        let titleLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        titleLabel.text = title
        titleLabel.fontSize = 13
        titleLabel.fontColor = .white
        titleLabel.position = CGPoint(x: 0, y: 49)
        titleLabel.zPosition = 5
        addChild(titleLabel)

        countLabel.fontSize = 13
        countLabel.fontColor = .white
        countLabel.position = CGPoint(x: 0, y: -53)
        countLabel.zPosition = 5
        addChild(countLabel)

        backlogLabel.fontSize = 10
        backlogLabel.fontColor = SKColor(red: 1.0, green: 0.76, blue: 0.30, alpha: 1)
        backlogLabel.position = CGPoint(x: 0, y: -68)
        backlogLabel.zPosition = 5
        addChild(backlogLabel)

        configurePad(storePad, text: "STORE", x: -66,
                     color: SKColor(red: 0.25, green: 0.63, blue: 0.82, alpha: 0.86))
        configurePad(takePad, text: "TAKE", x: 66,
                     color: SKColor(red: 0.25, green: 0.78, blue: 0.42, alpha: 0.86))

        zPosition = 25
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    private func configurePad(_ pad: SKShapeNode, text: String, x: CGFloat, color: SKColor) {
        pad.fillColor = color
        pad.strokeColor = SKColor(white: 1, alpha: 0.9)
        pad.lineWidth = 2.5
        pad.position = CGPoint(x: x, y: -4)
        pad.zPosition = -1
        addChild(pad)

        let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        label.text = text
        label.fontSize = 8
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: 0, y: -1)
        pad.addChild(label)
    }

    func setStock(count: Int, capacity: Int, backlog: Int) {
        countLabel.text = "\(count)/\(capacity)"
        backlogLabel.text = backlog > 0 ? "+\(backlog) WAITING" : ""
        takePad.alpha = count > 0 ? 1 : 0.35
        storePad.alpha = 1
    }

    func pulse() {
        removeAction(forKey: "pulse")
        setScale(1)
        run(SKAction.sequence([
            SKAction.scale(to: 1.06, duration: 0.08),
            SKAction.scale(to: 1.0, duration: 0.12)
        ]), withKey: "pulse")
    }
}

/// Owns the first logistics layer without making GameScene a second economy.
/// It persists typed station stock, routes production away from the backpack,
/// and exposes reversible TAKE / STORE interactions around each buffer.
private final class CampLogisticsController {
    static let shared = CampLogisticsController()

    private let economy = Economy.shared
    private let defaults = UserDefaults.standard
    private let rawStockKey = "arcade.logistics.gameSled.raw.v1"
    private let rawBacklogKey = "arcade.logistics.gameSled.backlog.v1"
    private let readyStockKey = "arcade.logistics.readyRack.meals.v1"
    private let readyBacklogKey = "arcade.logistics.readyRack.backlog.v1"

    private weak var campParent: SKNode?
    private var gameSled: BufferedStorageNode?
    private var readyRack: BufferedStorageNode?

    private var rawStock: Int
    private var rawBacklog: Int
    private var readyStock: Int
    private var readyBacklog: Int
    private var transferCooldown: TimeInterval = 0

    private init() {
        rawStock = max(0, defaults.integer(forKey: rawStockKey))
        rawBacklog = max(0, defaults.integer(forKey: rawBacklogKey))
        readyStock = max(0, defaults.integer(forKey: readyStockKey))
        readyBacklog = max(0, defaults.integer(forKey: readyBacklogKey))
    }

    private var rawCapacity: Int {
        6 + (economy.isBuilt("expand") ? 2 : 0) + economy.frontierLevel(for: .supplyDepot) * 6
    }

    private var readyCapacity: Int {
        6 + economy.frontierLevel(for: .fieldKitchen) * 3
            + economy.frontierLevel(for: .counterRacks) * 2
    }

    /// Returns true when the produced item was captured by a typed station.
    /// Planks and fish retain their existing routes.
    func acceptProduced(kind: CarryKind, from chief: ChiefNode) -> Bool {
        switch kind {
        case .rawMeat:
            guard economy.isBuilt("hunt") else { return false }
            ensureAttached(to: chief)
            depositRawProduced()
            animateProduced(kind: kind, from: chief, to: gameSled)
            return true
        case .cookedMeat:
            guard economy.isBuilt("fire") else { return false }
            ensureAttached(to: chief)
            depositReadyProduced()
            animateProduced(kind: kind, from: chief, to: readyRack)
            return true
        case .plank, .rawFish, .cookedFish:
            return false
        }
    }

    func update(chief: ChiefNode, dt: TimeInterval) {
        ensureAttached(to: chief)
        refreshNodes()

        guard let campParent, chief.parent === campParent else { return }
        transferCooldown = max(0, transferCooldown - dt)
        guard transferCooldown <= 0 else { return }

        if let gameSled, economy.isBuilt("hunt") {
            if distance(chief.position, gameSled.storePosition) < 42,
               let item = chief.popItem(.rawMeat) {
                transferCooldown = 0.14
                storeRaw(item: item, from: chief, at: gameSled)
                return
            }
            if distance(chief.position, gameSled.takePosition) < 42,
               chief.canCarryMore(capacity: economy.carryCapacity),
               takeRaw() {
                transferCooldown = 0.14
                load(kind: .rawMeat, into: chief, from: gameSled)
                return
            }
        }

        if let readyRack, economy.isBuilt("fire") {
            if distance(chief.position, readyRack.storePosition) < 42,
               let item = chief.popItem(.cookedMeat) {
                transferCooldown = 0.14
                storeReady(item: item, from: chief, at: readyRack)
                return
            }
            if distance(chief.position, readyRack.takePosition) < 42,
               chief.canCarryMore(capacity: economy.carryCapacity),
               takeReady() {
                transferCooldown = 0.14
                load(kind: .cookedMeat, into: chief, from: readyRack)
            }
        }
    }

    private func ensureAttached(to chief: ChiefNode) {
        if campParent == nil, let parent = chief.parent {
            campParent = parent
        }
        guard let campParent else { return }

        if gameSled == nil {
            let node = BufferedStorageNode(title: "GAME SLED", kind: .rawMeat)
            node.position = CGPoint(x: -210, y: -360)
            node.isHidden = !economy.isBuilt("hunt")
            campParent.addChild(node)
            gameSled = node
        }
        if readyRack == nil {
            let node = BufferedStorageNode(title: "READY RACK", kind: .cookedMeat)
            node.position = CGPoint(x: 135, y: 190)
            node.isHidden = !economy.isBuilt("fire")
            campParent.addChild(node)
            readyRack = node
        }
    }

    private func refreshNodes() {
        promoteRawBacklog()
        promoteReadyBacklog()
        gameSled?.isHidden = !economy.isBuilt("hunt")
        readyRack?.isHidden = !economy.isBuilt("fire")
        gameSled?.setStock(count: rawStock, capacity: rawCapacity, backlog: rawBacklog)
        readyRack?.setStock(count: readyStock, capacity: readyCapacity, backlog: readyBacklog)
    }

    private func depositRawProduced() {
        if rawStock < rawCapacity { rawStock += 1 }
        else { rawBacklog += 1 }
        persist()
        refreshNodes()
        gameSled?.pulse()
    }

    private func depositReadyProduced() {
        if readyStock < readyCapacity { readyStock += 1 }
        else { readyBacklog += 1 }
        persist()
        refreshNodes()
        readyRack?.pulse()
    }

    private func takeRaw() -> Bool {
        promoteRawBacklog()
        guard rawStock > 0 else { return false }
        rawStock -= 1
        promoteRawBacklog()
        persist()
        refreshNodes()
        return true
    }

    private func takeReady() -> Bool {
        promoteReadyBacklog()
        guard readyStock > 0 else { return false }
        readyStock -= 1
        promoteReadyBacklog()
        persist()
        refreshNodes()
        return true
    }

    private func promoteRawBacklog() {
        let room = max(0, rawCapacity - rawStock)
        let promoted = min(room, rawBacklog)
        guard promoted > 0 else { return }
        rawStock += promoted
        rawBacklog -= promoted
    }

    private func promoteReadyBacklog() {
        let room = max(0, readyCapacity - readyStock)
        let promoted = min(room, readyBacklog)
        guard promoted > 0 else { return }
        readyStock += promoted
        readyBacklog -= promoted
    }

    private func storeRaw(item: CarryItemNode, from chief: ChiefNode,
                          at storage: BufferedStorageNode) {
        if rawStock < rawCapacity { rawStock += 1 }
        else { rawBacklog += 1 }
        animateCarried(item: item, from: chief, to: storage)
        persist()
        refreshNodes()
        storage.pulse()
    }

    private func storeReady(item: CarryItemNode, from chief: ChiefNode,
                            at storage: BufferedStorageNode) {
        if readyStock < readyCapacity { readyStock += 1 }
        else { readyBacklog += 1 }
        animateCarried(item: item, from: chief, to: storage)
        persist()
        refreshNodes()
        storage.pulse()
    }

    private func load(kind: CarryKind, into chief: ChiefNode, from storage: BufferedStorageNode) {
        chief.addItemFromStorage(kind)
        guard let parent = campParent else { return }
        let visual = CarryItemNode.makeVisual(kind: kind)
        visual.position = storage.takePosition
        visual.zPosition = 3000
        parent.addChild(visual)
        let target = CGPoint(x: chief.position.x, y: chief.position.y + 78)
        let move = SKAction.move(to: target, duration: 0.20)
        move.timingMode = .easeOut
        visual.run(SKAction.sequence([
            SKAction.group([move, SKAction.scale(to: 0.35, duration: 0.20)]),
            SKAction.removeFromParent()
        ]))
        storage.pulse()
    }

    private func animateCarried(item: CarryItemNode, from chief: ChiefNode,
                                to storage: BufferedStorageNode) {
        guard let parent = campParent else {
            item.removeFromParent()
            return
        }
        let worldPosition = chief.convert(item.position, to: parent)
        item.removeFromParent()
        item.position = worldPosition
        item.zPosition = 3000
        parent.addChild(item)
        let move = SKAction.move(to: storage.storePosition, duration: 0.20)
        move.timingMode = .easeIn
        item.run(SKAction.sequence([
            SKAction.group([move, SKAction.scale(to: 0.35, duration: 0.20)]),
            SKAction.removeFromParent()
        ]))
    }

    private func animateProduced(kind: CarryKind, from chief: ChiefNode,
                                 to storage: BufferedStorageNode?) {
        guard let parent = campParent, let storage, chief.parent === parent else { return }
        let visual = CarryItemNode.makeVisual(kind: kind)
        visual.position = CGPoint(x: chief.position.x, y: chief.position.y + 68)
        visual.setScale(0.68)
        visual.alpha = 0
        visual.zPosition = 3000
        parent.addChild(visual)
        let wait = SKAction.wait(forDuration: 0.22)
        let appear = SKAction.fadeIn(withDuration: 0.05)
        let move = SKAction.move(to: storage.position, duration: 0.27)
        move.timingMode = .easeInEaseOut
        visual.run(SKAction.sequence([
            wait,
            appear,
            SKAction.group([move, SKAction.scale(to: 0.35, duration: 0.27)]),
            SKAction.removeFromParent()
        ]))
    }

    private func persist() {
        defaults.set(rawStock, forKey: rawStockKey)
        defaults.set(rawBacklog, forKey: rawBacklogKey)
        defaults.set(readyStock, forKey: readyStockKey)
        defaults.set(readyBacklog, forKey: readyBacklogKey)
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }
}
