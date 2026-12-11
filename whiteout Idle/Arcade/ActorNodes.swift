//
//  ActorNodes.swift
//  whiteout Idle
//
//  Everything alive in the world besides the chief: choppable trees,
//  polar bears, frozen villagers queuing for a meal, and hired helpers.
//

import SpriteKit

// MARK: - Trees

final class TreeNode: SKNode {
    private let sprite: SKSpriteNode
    private let groundShadow: CharacterGroundShadow
    private var hitPoints = Tuning.treeHits
    /// False while felled and regrowing.
    private(set) var standing = true

    override init() {
        let variation = CGFloat.random(in: 0...22)
        sprite = ArtCatalog.specSprite(ArtSpec.pineVariant(Int.random(in: 0...2)), category: .tree,
                                       fallback: "pine_tree",
                                       legacySize: CGSize(width: 96 + variation, height: 112 + variation),
                                       legacyAnchor: CGPoint(x: 0.5, y: 0.06))
        groundShadow = CharacterGroundShadow(size: CGSize(width: 90, height: 24), strength: 0.88)

        super.init()

        groundShadow.position = CGPoint(x: 0, y: -2)
        addChild(groundShadow)
        addChild(sprite)
        // B's pines carry a baked shadow (ASSET_SPEC §5).
        if ArtSpec.pineVariants.contains(where: ArtCatalog.has) { groundShadow.isHidden = true }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// One axe hit: shake hard, and fall over when out of hit points.
    /// Returns true when this hit felled the tree.
    func chopHit() -> Bool {
        guard standing else { return false }
        hitPoints -= 1

        let shake = SKAction.sequence([
            SKAction.rotate(toAngle: 0.09, duration: 0.045),
            SKAction.rotate(toAngle: -0.07, duration: 0.06),
            SKAction.rotate(toAngle: 0.0, duration: 0.05)
        ])
        sprite.run(shake)

        if hitPoints <= 0 {
            fellAndRegrow()
            return true
        }
        return false
    }

    private func fellAndRegrow() {
        standing = false
        hitPoints = Tuning.treeHits
        let topple = SKAction.rotate(toAngle: 1.35, duration: 0.34)
        topple.timingMode = .easeIn
        let vanish = SKAction.group([
            SKAction.fadeOut(withDuration: 0.18),
            SKAction.scale(to: 0.7, duration: 0.18)
        ])
        // Several paid crews need a renewable wilderness; keep the timing
        // irregular but short enough that part of the forest remains standing.
        let regrowDuration = TimeInterval.random(in: 5...8)
        let regrowDelay = SKAction.wait(forDuration: regrowDuration)
        let reset = SKAction.run { [weak self] in
            guard let self else { return }
            self.sprite.zRotation = 0
            self.sprite.setScale(0.01)
            self.sprite.alpha = 1
        }
        let regrow = SKAction.scale(to: 1.0, duration: 0.5)
        regrow.timingMode = .easeOut
        let stand = SKAction.run { [weak self] in self?.standing = true }
        sprite.run(SKAction.sequence([topple, vanish, regrowDelay, reset, regrow, stand]))

        // The shadow belongs to the standing tree, not the empty stump. Keep
        // its timing locked to the sprite so harvested forests never leave a
        // field of floating grey ovals while the trees are regrowing.
        groundShadow.removeAllActions()
        let shadowVanish = SKAction.group([
            SKAction.fadeOut(withDuration: 0.18),
            SKAction.scale(to: 0.58, duration: 0.18)
        ])
        let resetShadow = SKAction.run { [weak self] in
            self?.groundShadow.setScale(0.01)
            self?.groundShadow.alpha = 0
        }
        let shadowRegrow = SKAction.group([
            SKAction.fadeAlpha(to: 0.88, duration: 0.5),
            SKAction.scale(to: 1, duration: 0.5)
        ])
        shadowRegrow.timingMode = .easeOut
        groundShadow.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.34),
            shadowVanish,
            SKAction.wait(forDuration: regrowDuration),
            resetShadow,
            shadowRegrow
        ]))
    }
}

// MARK: - Bears

/// Painted cartoon polar bear. Lumbers toward the camp fence and gets chopped
/// into meat, exactly like the ad.
final class BearNode: SKNode {
    /// A compact state the scene can use to sync the bear's intent with its
    /// animation. `alert` is the fence-side stare, while `windingUp` and
    /// `attacking` are deliberately distinct so an attack has a readable tell.
    enum ThreatState: Equatable {
        case prowling
        case alert
        case windingUp
        case attacking
        case enraged
        case defeated
    }

    private static let outline = SKColor(red: 0.20, green: 0.27, blue: 0.35, alpha: 1)
    private static let fur = SKColor(red: 0.97, green: 0.98, blue: 1.0, alpha: 1)
    private static let furShade = SKColor(red: 0.84, green: 0.90, blue: 0.97, alpha: 1)
    private static let innerEar = SKColor(red: 0.76, green: 0.84, blue: 0.93, alpha: 1)
    private static let danger = SKColor(red: 1.0, green: 0.38, blue: 0.17, alpha: 1)
    private static let rage = SKColor(red: 0.94, green: 0.18, blue: 0.21, alpha: 1)

    private let maxHitPoints: Int
    private(set) var hitPoints: Int
    private(set) var threatState: ThreatState = .prowling
    private(set) var isThreatened = false
    private(set) var isRaging = false
    private(set) var isWindingUpAttack = false
    private(set) var isAttacking = false
    private(set) var facingDirection: CGFloat = 1

    /// Remaining health in the 0...1 range, useful for scene-driven effects.
    var healthFraction: CGFloat {
        CGFloat(max(0, hitPoints)) / CGFloat(max(1, maxHitPoints))
    }

    var isFacingRight: Bool { facingDirection >= 0 }
    var isDefeated: Bool { threatState == .defeated }

    private let bodyGroup = SKNode()
    /// Holds walking and attack motion. It is mirrored by `bodyGroup` but is
    /// otherwise kept at a positive scale, so hit reactions never undo facing.
    private let motionGroup = SKNode()
    /// Keeps damage squash/recoil independent from walk and attack motion.
    private let impactGroup = SKNode()
    private let groundShadow: CharacterGroundShadow
    private let flash: SKShapeNode
    private let rageAura: SKShapeNode
    private let attackTelegraph = SKNode()
    private let damageMarks = SKNode()
    private let hpBar = SKNode()
    private let hpFill: SKSpriteNode
    private let hpCaption: SKLabelNode
    private let threatBadge = SKNode()
    private let threatBadgeShape: SKShapeNode
    private let threatLabel: SKLabelNode
    private var waddlePhase: CGFloat = .random(in: 0...6)
    private var gaitPaws: [SKShapeNode] = []
    /// A15 (art-drop-01): B's `enm_bear` frames when they ship. Facing stays
    /// with `bodyGroup.xScale`; the animator only picks fr/bk and the loop.
    private var artAnimator: SpriteAnimator?
    private var lastArtPosition: CGPoint?
    /// The painted bear's feet sat about 32 pt below the node origin (the
    /// shadow line); B's soles-anchored frames are placed on that same line
    /// so gameplay distances and the strike line read unchanged.
    static let artFootY: CGFloat = -32
    /// How long the scene should let the death frames play before fading.
    var deathAnimationDuration: TimeInterval {
        guard artAnimator != nil, let die = ArtSpec.entries[artAsset]?.anim("die") else { return 0 }
        return die.duration
    }

    /// Approximate contact points under the four painted feet. Small matching
    /// paw caps extend below the single-piece bear artwork, giving the static
    /// illustration a real planted/swinging gait without cutting up the asset.
    private static let gaitPawBases: [CGPoint] = [
        CGPoint(x: -61, y: -22),
        CGPoint(x: -25, y: -27),
        CGPoint(x: 13, y: -34),
        CGPoint(x: 58, y: -37)
    ]
    private static let gaitPhaseOffsets: [CGFloat] = [0, 0.50, 0.75, 0.25]

    /// The bear's face (head, ears, muzzle, nose, eyes, angry brows).
    /// Shared with the "hunt bears" sign so both read as the same creature.
    static func makeFace(scale: CGFloat = 1) -> SKNode {
        let face = SKNode()

        func blob(_ size: CGSize, _ fill: SKColor, at point: CGPoint, z: CGFloat) -> SKShapeNode {
            let shape = SKShapeNode(ellipseOf: size)
            shape.fillColor = fill
            shape.strokeColor = outline
            shape.lineWidth = 3
            shape.position = point
            shape.zPosition = z
            return shape
        }

        // Ears (with inner ear) poke out from behind the head.
        for (x, inner) in [(-20.0, true), (20.0, true)] {
            face.addChild(blob(CGSize(width: 22, height: 22), fur, at: CGPoint(x: x, y: 26), z: 0))
            if inner {
                let dot = SKShapeNode(circleOfRadius: 5)
                dot.fillColor = innerEar
                dot.strokeColor = .clear
                dot.position = CGPoint(x: x, y: 26)
                dot.zPosition = 0.5
                face.addChild(dot)
            }
        }
        face.addChild(blob(CGSize(width: 60, height: 54), fur, at: .zero, z: 1))
        face.addChild(blob(CGSize(width: 30, height: 22), furShade, at: CGPoint(x: 0, y: -12), z: 2))

        let nose = SKShapeNode(ellipseOf: CGSize(width: 13, height: 9))
        nose.fillColor = outline
        nose.strokeColor = .clear
        nose.position = CGPoint(x: 0, y: -8)
        nose.zPosition = 3
        face.addChild(nose)

        for x: CGFloat in [-12, 12] {
            let eye = SKShapeNode(circleOfRadius: 3.6)
            eye.fillColor = outline
            eye.strokeColor = .clear
            eye.position = CGPoint(x: x, y: 5)
            eye.zPosition = 3
            face.addChild(eye)
            let glint = SKShapeNode(circleOfRadius: 1.2)
            glint.fillColor = .white
            glint.strokeColor = .clear
            glint.position = CGPoint(x: x + 1.2, y: 6.2)
            glint.zPosition = 4
            face.addChild(glint)
            // Angry slanted brow.
            let brow = SKSpriteNode(color: outline, size: CGSize(width: 12, height: 3.5))
            brow.position = CGPoint(x: x, y: 13)
            brow.zRotation = x < 0 ? -0.35 : 0.35
            brow.zPosition = 3
            face.addChild(brow)
        }

        face.setScale(scale)
        return face
    }

    /// A15 (art-drop-05): expedition guards use `enm_bear_storm` when it ships.
    let artAsset: String

    init(maxHitPoints: Int = Tuning.bearHP, asset: String = "enm_bear") {
        artAsset = ArtCatalog.has(ArtSpec.stillFrame(asset)) ? asset : "enm_bear"
        self.maxHitPoints = max(1, maxHitPoints)
        self.hitPoints = max(1, maxHitPoints)
        groundShadow = CharacterGroundShadow(size: CGSize(width: 138, height: 32), strength: 1)
        flash = SKShapeNode(ellipseOf: CGSize(width: 150, height: 100))
        flash.fillColor = SKColor(red: 1, green: 0.25, blue: 0.2, alpha: 1)
        flash.strokeColor = .clear
        flash.alpha = 0
        flash.blendMode = .add
        flash.zPosition = 18

        rageAura = SKShapeNode(ellipseOf: CGSize(width: 156, height: 96))
        rageAura.fillColor = Self.rage.withAlphaComponent(0.34)
        rageAura.strokeColor = Self.rage.withAlphaComponent(0.72)
        rageAura.lineWidth = 3
        rageAura.alpha = 0
        rageAura.blendMode = .add
        rageAura.zPosition = -4

        hpFill = SKSpriteNode(color: SKColor(red: 0.38, green: 0.82, blue: 0.36, alpha: 1),
                              size: CGSize(width: 58, height: 6))
        hpFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        hpFill.position = CGPoint(x: -29, y: 0)

        hpCaption = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        hpCaption.fontSize = 7
        hpCaption.fontColor = .white
        hpCaption.verticalAlignmentMode = .center
        hpCaption.position = CGPoint(x: 0, y: 15)

        threatBadgeShape = SKShapeNode(circleOfRadius: 15)
        threatLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        threatLabel.fontSize = 19
        threatLabel.fontColor = .white
        threatLabel.verticalAlignmentMode = .center
        threatLabel.horizontalAlignmentMode = .center
        threatLabel.position = CGPoint(x: 0, y: -1)

        super.init()

        groundShadow.position = CGPoint(x: 0, y: -34)
        addChild(groundShadow)

        // Mirroring only this outer group gives the whole silhouette a clear,
        // directional side profile without ever mirroring UI above the bear.
        bodyGroup.addChild(motionGroup)
        motionGroup.addChild(impactGroup)

        // The source bear is a single painted pose. These restrained paw caps
        // sit behind its feet and become visible only as each foot swings a few
        // points forward. That is enough to read as walking while preserving
        // the premium painted silhouette.
        for (index, base) in Self.gaitPawBases.enumerated() {
            let paw = SKShapeNode(ellipseOf: CGSize(width: index < 2 ? 24 : 27,
                                                    height: index < 2 ? 11 : 12))
            paw.fillColor = index.isMultiple(of: 2) ? Self.furShade : Self.fur
            paw.strokeColor = Self.outline.withAlphaComponent(index.isMultiple(of: 2) ? 0.72 : 0.92)
            paw.lineWidth = 2.2
            paw.position = base
            paw.zPosition = index.isMultiple(of: 2) ? 0.8 : 1.2
            impactGroup.addChild(paw)
            gaitPaws.append(paw)
        }

        let bearSprite = ArtCatalog.sprite(ArtSpec.stillFrame(artAsset), fallback: "polar_bear")
        bearSprite.size = CGSize(width: 196, height: 196)
        bearSprite.anchorPoint = CGPoint(x: 0.5, y: 0.44)
        bearSprite.zPosition = 2
        bearSprite.texture?.filteringMode = .linear
        impactGroup.addChild(bearSprite)
        if ArtCatalog.applySpecGeometry(bearSprite, id: ArtSpec.stillFrame(artAsset), category: .enemy) {
            bearSprite.position = CGPoint(x: 0, y: Self.artFootY)
            gaitPaws.forEach { $0.isHidden = true }
            let animator = SpriteAnimator(sprite: bearSprite, asset: artAsset)
            artAnimator = animator.isAvailable ? animator : nil
        }

        // Directional orange slash lines sit just ahead of the painted muzzle.
        // Keeping them in `impactGroup` preserves facing, recoil, and lunge.
        for (index, x) in [83.0, 94.0, 105.0].enumerated() {
            let slash = SKSpriteNode(color: Self.danger, size: CGSize(width: 3.2, height: 15 - CGFloat(index) * 2))
            slash.position = CGPoint(x: x, y: 9 + CGFloat(index) * 5)
            slash.zRotation = -0.55
            slash.zPosition = 10
            attackTelegraph.addChild(slash)
        }
        attackTelegraph.alpha = 0
        attackTelegraph.zPosition = 10
        impactGroup.addChild(attackTelegraph)

        // Visible wound marks make low health readable even if the HP bar is
        // briefly obscured by an effect or another actor.
        for offset in [CGPoint(x: 4, y: 13), CGPoint(x: 12, y: 8), CGPoint(x: 20, y: 3)] {
            let slash = SKSpriteNode(color: Self.rage, size: CGSize(width: 3, height: 17))
            slash.position = offset
            slash.zRotation = -0.55
            damageMarks.addChild(slash)
        }
        damageMarks.alpha = 0
        damageMarks.zPosition = 12
        impactGroup.addChild(damageMarks)

        impactGroup.addChild(rageAura)
        impactGroup.addChild(flash)
        addChild(bodyGroup)

        // Ad-style HP bar; hidden until the first hit, then it advertises the
        // bear's escalating rage with a warm color shift and compact caption.
        let hpBackground = SKShapeNode(rectOf: CGSize(width: 66, height: 12), cornerRadius: 6)
        hpBackground.fillColor = SKColor(red: 0.16, green: 0.22, blue: 0.30, alpha: 0.85)
        hpBackground.strokeColor = SKColor(white: 1, alpha: 0.6)
        hpBackground.lineWidth = 2
        hpBar.addChild(hpBackground)
        hpBar.addChild(hpFill)
        hpBar.addChild(hpCaption)
        hpBar.position = CGPoint(x: 0, y: 88)
        hpBar.alpha = 0
        hpBar.zPosition = 20
        addChild(hpBar)

        threatBadgeShape.fillColor = Self.danger
        threatBadgeShape.strokeColor = SKColor(white: 1, alpha: 0.92)
        threatBadgeShape.lineWidth = 2.5
        threatBadge.addChild(threatBadgeShape)
        threatBadge.addChild(threatLabel)
        threatBadge.position = CGPoint(x: 0, y: 124)
        threatBadge.alpha = 0
        threatBadge.zPosition = 21
        addChild(threatBadge)

        refreshThreatState(animated: false)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Face the horizontal direction of travel. A zero direction intentionally
    /// preserves the current pose so callers can safely pass a near-zero vector.
    func setFacing(_ direction: CGFloat) {
        guard abs(direction) > 0.001 else { return }
        facingDirection = direction >= 0 ? 1 : -1
        bodyGroup.xScale = facingDirection
    }

    /// Convenience for a scene that tracks a target point instead of a vector.
    func face(toward point: CGPoint) {
        setFacing(point.x - position.x)
    }

    /// Shows or hides the at-a-glance threat language without starting an
    /// attack. Existing movement code gets this automatically when it passes
    /// `moving: false` to `animateWaddle` at the destination.
    func setThreatened(_ threatened: Bool, animated: Bool = true) {
        guard isThreatened != threatened else { return }
        isThreatened = threatened
        refreshThreatState(animated: animated)
    }

    /// Drives the red aura and RAGE badge. Damage uses this automatically below
    /// half health, but the scene may use it for scripted encounters as well.
    func setRaging(_ raging: Bool, animated: Bool = true) {
        guard isRaging != raging, !isDefeated else { return }
        isRaging = raging
        if raging { isThreatened = true }
        refreshThreatState(animated: animated)
    }

    /// Crouches into a held attack wind-up. Call `performAttack(toward:)` when
    /// damage or a fence impact should actually land, or use `attack(toward:)`
    /// for the complete telegraph-and-lunge sequence.
    func beginAttackWindup(toward direction: CGFloat? = nil, duration: TimeInterval = 0.30) {
        guard !isDefeated else { return }
        if let direction { setFacing(direction) }

        settleGaitPaws()

        removeAction(forKey: "bearAttackSequence")
        motionGroup.removeAction(forKey: "bearAttack")
        motionGroup.removeAction(forKey: "bearWindup")
        isThreatened = true
        isWindingUpAttack = true
        isAttacking = false
        refreshThreatState(animated: true)
        setAttackTelegraph(visible: true, animated: true)

        let crouchDuration = max(0.08, duration)
        let crouch = SKAction.group([
            SKAction.move(to: CGPoint(x: -6, y: -5), duration: crouchDuration),
            SKAction.scale(to: 0.94, duration: crouchDuration),
            SKAction.rotate(toAngle: -0.055, duration: crouchDuration)
        ])
        crouch.timingMode = .easeIn
        motionGroup.run(crouch, withKey: "bearWindup")
    }

    /// Lightweight alias for game-loop callers: start the visible warning now,
    /// then use `attackPulse()` when the actual impact frame occurs.
    func startAttack(toward direction: CGFloat? = nil, windupDuration: TimeInterval = 0.30) {
        beginAttackWindup(toward: direction, duration: windupDuration)
    }

    /// Plays the lunge portion of an attack. It is intentionally visual-only:
    /// the scene retains authority over hit testing, knockback, and rewards.
    func performAttack(toward direction: CGFloat? = nil, completion: (() -> Void)? = nil) {
        guard !isDefeated else { return }
        if let direction { setFacing(direction) }

        settleGaitPaws()

        removeAction(forKey: "bearAttackSequence")
        motionGroup.removeAction(forKey: "bearWindup")
        motionGroup.removeAction(forKey: "bearAttack")
        isThreatened = true
        isWindingUpAttack = false
        isAttacking = true
        refreshThreatState(animated: true)
        setAttackTelegraph(visible: true, animated: false)

        artAnimator?.playOnce("attack")
        let lungeDistance: CGFloat = isRaging ? 25 : 19
        let lunge = SKAction.group([
            SKAction.move(to: CGPoint(x: lungeDistance, y: 3), duration: 0.13),
            SKAction.scale(to: isRaging ? 1.10 : 1.06, duration: 0.13),
            SKAction.rotate(toAngle: 0.065, duration: 0.13)
        ])
        lunge.timingMode = .easeOut
        let recoil = SKAction.group([
            SKAction.move(to: .zero, duration: 0.18),
            SKAction.scale(to: 1, duration: 0.18),
            SKAction.rotate(toAngle: 0, duration: 0.18)
        ])
        recoil.timingMode = .easeIn
        let finish = SKAction.run { [weak self] in
            guard let self, !self.isDefeated else { return }
            self.isAttacking = false
            self.setAttackTelegraph(visible: false, animated: true)
            self.refreshThreatState(animated: true)
            completion?()
        }
        motionGroup.run(SKAction.sequence([lunge, recoil, finish]), withKey: "bearAttack")
    }

    /// Lightweight counterpart to `startAttack()`. It is visual-only and does
    /// not alter gameplay damage, so a scene can call it on its hit frame.
    func attackPulse(toward direction: CGFloat? = nil, completion: (() -> Void)? = nil) {
        performAttack(toward: direction, completion: completion)
    }

    /// One-call attack API for scene code that does not need to synchronize a
    /// separate damage frame. The completion fires after the visual lunge ends.
    func attack(toward direction: CGFloat? = nil,
                windupDuration: TimeInterval = 0.30,
                completion: (() -> Void)? = nil) {
        guard !isDefeated else { return }
        beginAttackWindup(toward: direction, duration: windupDuration)
        let wait = SKAction.wait(forDuration: max(0.08, windupDuration))
        let lunge = SKAction.run { [weak self] in
            self?.performAttack(toward: direction, completion: completion)
        }
        run(SKAction.sequence([wait, lunge]), withKey: "bearAttackSequence")
    }

    /// Stops a pending wind-up/lunge and returns to the appropriate alert or
    /// rage idle. Useful when the chief knocks the bear back before it lands.
    func cancelAttack() {
        removeAction(forKey: "bearAttackSequence")
        motionGroup.removeAction(forKey: "bearWindup")
        motionGroup.removeAction(forKey: "bearAttack")
        motionGroup.removeAllActions()
        motionGroup.position = .zero
        motionGroup.zRotation = 0
        motionGroup.setScale(1)
        settleGaitPaws()
        isWindingUpAttack = false
        isAttacking = false
        setAttackTelegraph(visible: false, animated: true)
        refreshThreatState(animated: true)
    }

    /// Grounded four-beat lumber. The scene moves the node through the world;
    /// this method transfers weight and advances the four paw contacts without
    /// lifting the whole bear off the snow.
    func animateWaddle(dt: TimeInterval, moving: Bool) {
        guard !isDefeated else { return }
        // In the current scene, a bear stops when it reaches the fence. Make
        // that existing signal produce a readable warning even before the scene
        // adopts the explicit attack API above.
        setThreatened(!moving)
        if let artAnimator {
            let previous = lastArtPosition ?? position
            let step = max(1e-3, CGFloat(dt))
            let velocity = moving
                ? CGVector(dx: abs(position.x - previous.x) / step, dy: (position.y - previous.y) / step)
                : .zero
            lastArtPosition = position
            if !isWindingUpAttack, !isAttacking, !artAnimator.isPlayingOneShot {
                artAnimator.update(velocity: velocity)
            }
        }
        guard !isWindingUpAttack, !isAttacking else { return }

        if moving {
            // A full stride is deliberately slow and heavy. Four offset paw
            // phases create distinct footfalls; the body rolls over the planted
            // side instead of bouncing upward twice per stride.
            waddlePhase += CGFloat(dt) * 5.2
            let weight = sin(waddlePhase)
            let compression = cos(waddlePhase * 2)
            let cycle = (waddlePhase / (.pi * 2)).truncatingRemainder(dividingBy: 1)
            motionGroup.zRotation = weight * 0.022
            motionGroup.position = CGPoint(x: -weight * 1.7,
                                           y: -0.28 + compression * 0.24)
            poseGaitPaws(cycle: cycle)

            // Keep the contact shadow fully planted. A tiny width change sells
            // weight compression without the fading/shrinking "hop" cue.
            groundShadow.update(lift: 0, lateralOffset: weight * 0.45)
            groundShadow.xScale = 1 + compression * 0.018
            groundShadow.yScale = 1
        } else {
            waddlePhase += CGFloat(dt) * 2.4
            motionGroup.zRotation = sin(waddlePhase) * 0.009
            motionGroup.position = .zero
            settleGaitPaws()
            groundShadow.update(lift: 0)
        }

    }

    /// Advances each paw through a long planted phase and a short forward
    /// swing. The paw never rises more than a few points, so the motion reads
    /// as a heavy animal walking rather than a character hopping.
    private func poseGaitPaws(cycle: CGFloat) {
        guard gaitPaws.count == Self.gaitPawBases.count else { return }

        for index in gaitPaws.indices {
            let paw = gaitPaws[index]
            let base = Self.gaitPawBases[index]
            let phase = (cycle + Self.gaitPhaseOffsets[index])
                .truncatingRemainder(dividingBy: 1)

            let horizontal: CGFloat
            let lift: CGFloat
            let planted: Bool
            if phase < 0.64 {
                let progress = phase / 0.64
                horizontal = 3.2 - progress * 7.2
                lift = 0
                planted = true
            } else {
                let progress = (phase - 0.64) / 0.36
                horizontal = -4 + progress * 7.2
                lift = sin(progress * .pi) * 3.2
                planted = false
            }

            paw.position = CGPoint(x: base.x + horizontal, y: base.y + lift)
            paw.zRotation = planted ? -horizontal * 0.006 : horizontal * 0.014
            paw.xScale = planted ? 1.05 : 0.96
            paw.yScale = planted ? 0.92 : 1.04
        }
    }

    private func settleGaitPaws() {
        guard gaitPaws.count == Self.gaitPawBases.count else { return }
        for index in gaitPaws.indices {
            gaitPaws[index].position = Self.gaitPawBases[index]
            gaitPaws[index].zRotation = 0
            gaitPaws[index].xScale = 1
            gaitPaws[index].yScale = 1
        }
    }

    /// Returns true when this hit killed the bear. The default preserves the
    /// original zero-argument call while allowing upgraded attacks to deal a
    /// larger integer amount in one visual reaction.
    func takeHit(damage: Int = 1) -> Bool {
        takeDamage(damage)
    }

    /// Applies arbitrary damage while retaining the one-hit `takeHit()` API
    /// used by the existing scene. Returns true when this call defeats the bear.
    @discardableResult
    func takeDamage(_ amount: Int = 1) -> Bool {
        guard !isDefeated else { return true }
        guard amount > 0 else { return false }

        hitPoints = max(0, hitPoints - amount)
        isThreatened = true
        isRaging = hitPoints > 0 && healthFraction <= 0.5
        isWindingUpAttack = false
        isAttacking = false
        removeAction(forKey: "bearAttackSequence")
        motionGroup.removeAction(forKey: "bearWindup")
        motionGroup.removeAction(forKey: "bearAttack")
        motionGroup.position = .zero
        motionGroup.zRotation = 0
        motionGroup.setScale(1)
        settleGaitPaws()

        updateHealthBar(animated: true)
        playDamageReaction(lethal: hitPoints == 0)
        refreshThreatState(animated: true)

        if hitPoints == 0 {
            artAnimator?.playOnce("die")
            setAttackTelegraph(visible: false, animated: false)
            let collapse = SKAction.rotate(toAngle: -0.16, duration: 0.12)
            collapse.timingMode = .easeIn
            impactGroup.run(collapse, withKey: "bearDefeatTilt")
        }
        return hitPoints == 0
    }

    private func resolvedThreatState() -> ThreatState {
        if hitPoints <= 0 { return .defeated }
        if isAttacking { return .attacking }
        if isWindingUpAttack { return .windingUp }
        if isRaging { return .enraged }
        if isThreatened { return .alert }
        return .prowling
    }

    private func refreshThreatState(animated: Bool) {
        let nextState = resolvedThreatState()
        let stateChanged = nextState != threatState
        threatState = nextState

        let active = nextState != .prowling && nextState != .defeated
        let badgeColor: SKColor
        let badgeText: String
        switch nextState {
        case .prowling:
            badgeColor = Self.danger
            badgeText = ""
        case .alert:
            badgeColor = Self.danger
            badgeText = "!"
        case .windingUp:
            badgeColor = SKColor(red: 1.0, green: 0.64, blue: 0.12, alpha: 1)
            badgeText = "!"
        case .attacking:
            badgeColor = Self.rage
            badgeText = "!"
        case .enraged:
            badgeColor = Self.rage
            badgeText = "RAGE"
        case .defeated:
            badgeColor = Self.outline
            badgeText = ""
        }
        threatBadgeShape.fillColor = badgeColor
        threatLabel.text = badgeText
        threatLabel.fontSize = nextState == .enraged ? 8.5 : 19

        updateThreatBadge(active: active, stateChanged: stateChanged, animated: animated)
        updateRageAura(animated: animated)
    }

    private func updateThreatBadge(active: Bool, stateChanged: Bool, animated: Bool) {
        guard active else {
            threatBadge.removeAction(forKey: "threatPulse")
            let hide = SKAction.group([
                SKAction.fadeOut(withDuration: animated ? 0.16 : 0),
                SKAction.scale(to: 0.8, duration: animated ? 0.16 : 0)
            ])
            threatBadge.run(hide, withKey: "threatTransition")
            return
        }

        if animated && (stateChanged || threatBadge.alpha < 0.05) {
            threatBadge.removeAction(forKey: "threatTransition")
            threatBadge.setScale(0.62)
            threatBadge.alpha = 0
            let appear = SKAction.group([
                SKAction.fadeIn(withDuration: 0.14),
                SKAction.scale(to: 1, duration: 0.18)
            ])
            appear.timingMode = .easeOut
            threatBadge.run(appear, withKey: "threatTransition")
        } else {
            threatBadge.alpha = 1
            threatBadge.setScale(1)
        }

        guard stateChanged || threatBadge.action(forKey: "threatPulse") == nil else { return }
        threatBadge.removeAction(forKey: "threatPulse")
        let pulseDuration: TimeInterval = isWindingUpAttack || isAttacking ? 0.12 : (isRaging ? 0.22 : 0.34)
        let pulse = SKAction.sequence([
            SKAction.scale(to: 1.10, duration: pulseDuration),
            SKAction.scale(to: 0.96, duration: pulseDuration)
        ])
        threatBadge.run(SKAction.repeatForever(pulse), withKey: "threatPulse")
    }

    private func updateRageAura(animated: Bool) {
        let targetAlpha: CGFloat
        if isRaging {
            rageAura.fillColor = Self.rage.withAlphaComponent(0.34)
            rageAura.strokeColor = Self.rage.withAlphaComponent(0.76)
            targetAlpha = 0.78
        } else if isThreatened {
            rageAura.fillColor = Self.danger.withAlphaComponent(0.12)
            rageAura.strokeColor = Self.danger.withAlphaComponent(0.36)
            targetAlpha = 0.28
        } else {
            targetAlpha = 0
        }

        if animated {
            rageAura.run(SKAction.fadeAlpha(to: targetAlpha, duration: 0.18), withKey: "rageFade")
        } else {
            rageAura.alpha = targetAlpha
        }

        guard isRaging else {
            rageAura.removeAction(forKey: "ragePulse")
            rageAura.setScale(1)
            return
        }
        guard rageAura.action(forKey: "ragePulse") == nil else { return }
        let pulse = SKAction.sequence([
            SKAction.scale(to: 1.08, duration: 0.32),
            SKAction.scale(to: 0.94, duration: 0.32)
        ])
        rageAura.run(SKAction.repeatForever(pulse), withKey: "ragePulse")
    }

    private func updateHealthBar(animated: Bool) {
        let fraction = healthFraction
        let healthColor: SKColor
        if fraction > 0.55 {
            healthColor = SKColor(red: 0.38, green: 0.82, blue: 0.36, alpha: 1)
        } else if fraction > 0.28 {
            healthColor = SKColor(red: 1.0, green: 0.66, blue: 0.18, alpha: 1)
        } else {
            healthColor = Self.rage
        }
        hpFill.color = healthColor
        hpCaption.text = isRaging ? "RAGE" : "BEAR"
        if animated {
            hpFill.run(SKAction.scaleX(to: fraction, duration: 0.14), withKey: "healthFill")
            hpBar.run(SKAction.fadeIn(withDuration: 0.12), withKey: "healthBar")
        } else {
            hpFill.xScale = fraction
            hpBar.alpha = 1
        }
    }

    private func setAttackTelegraph(visible: Bool, animated: Bool) {
        attackTelegraph.removeAllActions()
        guard visible else {
            if animated {
                attackTelegraph.run(SKAction.fadeOut(withDuration: 0.1), withKey: "attackTell")
            } else {
                attackTelegraph.alpha = 0
            }
            return
        }

        attackTelegraph.alpha = 1
        attackTelegraph.setScale(0.72)
        let pulse = SKAction.sequence([
            SKAction.group([
                SKAction.fadeAlpha(to: 1, duration: 0.10),
                SKAction.scale(to: 1.15, duration: 0.10)
            ]),
            SKAction.group([
                SKAction.fadeAlpha(to: 0.40, duration: 0.12),
                SKAction.scale(to: 0.84, duration: 0.12)
            ])
        ])
        attackTelegraph.run(SKAction.repeatForever(pulse), withKey: "attackTell")
    }

    private func playDamageReaction(lethal: Bool) {
        flash.removeAllActions()
        flash.alpha = lethal ? 0.72 : 0.55
        flash.setScale(0.72)
        flash.run(SKAction.group([
            SKAction.fadeOut(withDuration: lethal ? 0.28 : 0.22),
            SKAction.scale(to: 1.18, duration: lethal ? 0.28 : 0.22)
        ]), withKey: "damageFlash")

        damageMarks.removeAllActions()
        damageMarks.alpha = 1
        damageMarks.setScale(0.55)
        damageMarks.run(SKAction.sequence([
            SKAction.scale(to: 1, duration: 0.08),
            SKAction.fadeAlpha(to: healthFraction <= 0.32 ? 0.82 : 0.22, duration: 0.24)
        ]), withKey: "damageMarks")

        impactGroup.removeAction(forKey: "damageRecoil")
        let recoil = SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 0.91, duration: 0.055),
                SKAction.move(to: CGPoint(x: -5, y: 0), duration: 0.055)
            ]),
            SKAction.group([
                SKAction.scale(to: 1.0, duration: 0.12),
                SKAction.move(to: .zero, duration: 0.12)
            ])
        ])
        impactGroup.run(recoil, withKey: "damageRecoil")
    }
}

// MARK: - Villagers

/// A frozen survivor. Queues outside the serve window shivering; after a
/// hot meal they thaw, pay, and wander into camp to warm up by the fire.
final class VillagerNode: SKNode {
    /// Mirroring is isolated from locomotion so squash never collapses facing.
    private let facingRoot = SKNode()
    private let motionRoot = SKNode()
    private let sprite: SKSpriteNode
    private let groundShadow: CharacterGroundShadow
    private let bubble = SKNode()
    private let bubbleIcon: SKSpriteNode
    private var bubbleShown = false
    private(set) var isServed = false
    /// A15 (art-drop-01): `chr_villager_a` idle (shiver)/walk/cheer.
    private var artAnimator: SpriteAnimator?
    private var coldTint: CGFloat = 0.55

    let artAsset: String

    /// A15 (art-drop-05): half the villagers wear B's hooded brown coat.
    private static func pickVillagerAsset() -> String {
        ArtCatalog.has(ArtSpec.stillFrame("chr_villager_b")) && Bool.random() ? "chr_villager_b" : "chr_villager_a"
    }

    override init() {
        let villagerAsset = Self.pickVillagerAsset()
        artAsset = villagerAsset
        // Keep the clean transparent worker art as a single base pose. All
        // queueing, shivering, and walking motion is generated below.
        sprite = ArtCatalog.sprite(ArtSpec.stillFrame(villagerAsset), fallback: "worker")
        sprite.size = CGSize(width: 82, height: 82)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.2)
        sprite.texture?.filteringMode = .linear
        sprite.color = SKColor(red: 0.55, green: 0.75, blue: 0.98, alpha: 1)
        sprite.colorBlendFactor = 0.55
        groundShadow = CharacterGroundShadow(size: CGSize(width: 62, height: 18), strength: 0.92)
        bubbleIcon = ArtCatalog.sprite(ArtSpec.resourceID(for: .cookedMeat), fallback: "meat_cooked")

        super.init()

        groundShadow.position = CGPoint(x: 0, y: -4)
        addChild(groundShadow)
        motionRoot.addChild(sprite)
        facingRoot.addChild(motionRoot)
        addChild(facingRoot)

        // "I want food" thought bubble; shown while waiting.
        let chip = SKShapeNode(rectOf: CGSize(width: 40, height: 34), cornerRadius: 10)
        chip.fillColor = SKColor(white: 1, alpha: 0.95)
        chip.strokeColor = SKColor(red: 0.22, green: 0.30, blue: 0.38, alpha: 1)
        chip.lineWidth = 2
        bubbleIcon.size = CGSize(width: 26, height: 22)
        bubble.addChild(chip)
        bubble.addChild(bubbleIcon)
        bubble.position = CGPoint(x: 0, y: 84)
        bubble.alpha = 0
        addChild(bubble)

        if ArtCatalog.applySpecGeometry(sprite, id: ArtSpec.stillFrame(villagerAsset), category: .character) {
            let animator = SpriteAnimator(sprite: sprite, asset: villagerAsset)
            artAnimator = animator.isAvailable ? animator : nil
        }
        if let artAnimator {
            // The idle loop is B's shiver; keep a lighter cold tint on the art.
            coldTint = 0.3
            sprite.colorBlendFactor = coldTint
            bubble.position = CGPoint(x: 0, y: 124)
            artAnimator.update(velocity: .zero)
        } else {
            startShiver()
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    private func startShiver() {
        let shiver = SKAction.repeatForever(SKAction.sequence([
            SKAction.rotate(toAngle: 0.05, duration: 0.08),
            SKAction.rotate(toAngle: -0.05, duration: 0.08),
            SKAction.rotate(toAngle: 0, duration: 0.06),
            SKAction.wait(forDuration: .random(in: 0.3...0.9))
        ]))
        sprite.run(shiver, withKey: "shiver")
    }

    func showHungerBubble(_ show: Bool) {
        guard show != bubbleShown else { return }
        bubbleShown = show
        bubble.removeAllActions()
        bubble.run(SKAction.fadeAlpha(to: show ? 1 : 0, duration: 0.2))
    }

    func setRequestedFood(_ kind: CarryKind) {
        let spriteName = kind == .cookedFish ? "arctic_fish" : "meat_cooked"
        bubbleIcon.texture = ArtCatalog.texture(ArtSpec.resourceID(for: kind == .cookedFish ? .cookedFish : .cookedMeat),
                                                fallback: spriteName)
        bubbleIcon.texture?.filteringMode = .linear
        bubbleIcon.size = kind == .cookedFish
            ? CGSize(width: 31, height: 31)
            : CGSize(width: 26, height: 22)
        bubbleIcon.color = kind == .cookedFish
            ? SKColor(red: 0.95, green: 0.53, blue: 0.20, alpha: 1)
            : .white
        bubbleIcon.colorBlendFactor = kind == .cookedFish ? 0.25 : 0
    }

    /// Thaw: drop the icy tint, hop happily.
    func serve() {
        isServed = true
        sprite.removeAction(forKey: "shiver")
        sprite.zRotation = 0
        showHungerBubble(false)
        let startTint = coldTint
        let thaw = SKAction.customAction(withDuration: 0.5) { [weak self] _, elapsed in
            self?.sprite.colorBlendFactor = startTint * max(0, 1 - elapsed / 0.5)
        }
        artAnimator?.playOnce("cheer") { [weak self] in self?.artAnimator?.update(velocity: .zero) }
        sprite.run(thaw)
        let hop = SKAction.sequence([
            SKAction.moveBy(x: 0, y: 16, duration: 0.14),
            SKAction.moveBy(x: 0, y: -16, duration: 0.16)
        ])
        run(SKAction.repeat(hop, count: 2))
    }

    /// Waypoint walk with a waddle bob; used for queue shuffles and the
    /// stroll into camp.
    func walk(along points: [CGPoint], speed: CGFloat, completion: (() -> Void)? = nil) {
        removeAction(forKey: "walk")
        startWalkMotion()
        var legs: [SKAction] = []
        var from = position
        for point in points {
            let leg = SKAction.move(to: point, duration: TimeInterval(from.distance(to: point) / speed))
            let face = SKAction.run { [weak self] in
                guard let self else { return }
                if abs(point.x - self.position.x) > 4 {
                    self.facingRoot.xScale = point.x < self.position.x ? -1 : 1
                }
                if let animator = self.artAnimator, !animator.isPlayingOneShot {
                    animator.update(velocity: CGVector(dx: abs(point.x - self.position.x) * 4,
                                                       dy: (point.y - self.position.y) * 4))
                }
            }
            legs.append(face)
            legs.append(leg)
            from = point
        }
        run(SKAction.sequence(legs + [SKAction.run { [weak self] in
            self?.stopWalkMotion()
            if let animator = self?.artAnimator, !animator.isPlayingOneShot { animator.update(velocity: .zero) }
            completion?()
        }]), withKey: "walk")
    }

    private func startWalkMotion() {
        motionRoot.removeAction(forKey: "walkCycle")
        let duration: TimeInterval = 0.48
        let cycle = SKAction.customAction(withDuration: duration) { [weak self] _, elapsed in
            guard let self else { return }
            let phase = CGFloat(elapsed) / CGFloat(duration) * 2 * .pi
            let stride = sin(phase)
            let lift = abs(stride) * (self.artAnimator == nil ? 4.5 : 1.1)
            let footfall = 1 - abs(stride)
            self.motionRoot.position = CGPoint(x: stride * 0.6, y: lift)
            self.motionRoot.zRotation = stride * 0.022
            self.motionRoot.xScale = 1 + footfall * 0.02
            self.motionRoot.yScale = 1 - footfall * 0.03
            self.groundShadow.update(lift: lift, lateralOffset: -stride * 0.3)
        }
        motionRoot.run(SKAction.repeatForever(cycle), withKey: "walkCycle")
    }

    private func stopWalkMotion() {
        motionRoot.removeAction(forKey: "walkCycle")
        motionRoot.position = .zero
        motionRoot.zRotation = 0
        motionRoot.xScale = 1
        motionRoot.yScale = 1
        groundShadow.update(lift: 0)
    }
}

// MARK: - Helpers

/// A hired lumberjack that chops on its own and sells at the pad — the
/// automation beat every one of these ads builds to.
final class HelperNode: SKNode {
    enum Task {
        case pickTree
        case walkToTree(TreeNode)
        case chopping(TreeNode, progress: TimeInterval)
        case walkToSell
        case selling(progress: TimeInterval)
    }

    var task: Task = .pickTree
    private let facingRoot = SKNode()
    private let motionRoot = SKNode()
    private let sprite: SKSpriteNode
    private let groundShadow: CharacterGroundShadow
    private var carried: [SKNode] = []
    var carriedCount: Int { carried.count }
    private var walkPhase: CGFloat = 0
    private var idlePhase: CGFloat = .random(in: 0...(2 * .pi))
    /// A15 (art-drop-01): `chr_lumberjack` idle/walk/chop when B's frames ship.
    private var artAnimator: SpriteAnimator?
    /// Carried planks stack above the head: 52 pt for the legacy 78-pt
    /// worker, 112 pt for the 1.8 m spec-scale lumberjack.
    private var carryBaseY: CGFloat = 52

    override init() {
        // Use the transparent base worker and articulate it with node
        // transforms; the baked walk frames intentionally stay unused.
        sprite = ArtCatalog.sprite(ArtSpec.stillFrame("chr_lumberjack"), fallback: "worker")
        sprite.size = CGSize(width: 78, height: 78)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.2)
        sprite.texture?.filteringMode = .linear
        groundShadow = CharacterGroundShadow(size: CGSize(width: 58, height: 17), strength: 0.9)
        super.init()

        groundShadow.position = CGPoint(x: 0, y: -4)
        addChild(groundShadow)
        motionRoot.addChild(sprite)
        facingRoot.addChild(motionRoot)
        addChild(facingRoot)
        if ArtCatalog.applySpecGeometry(sprite, id: ArtSpec.stillFrame("chr_lumberjack"), category: .character) {
            let animator = SpriteAnimator(sprite: sprite, asset: "chr_lumberjack")
            artAnimator = animator.isAvailable ? animator : nil
            carryBaseY = 112
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func animateWalk(dt: TimeInterval, velocity: CGVector) {
        let speed = hypot(velocity.dx, velocity.dy)
        let moving = speed > 5
        var lift: CGFloat = 0
        if let artAnimator, !artAnimator.isPlayingOneShot {
            artAnimator.update(velocity: CGVector(dx: abs(velocity.dx), dy: velocity.dy))
        }
        defer {
            // B's frames carry the stride; keep only a trace of the procedural bob.
            if artAnimator != nil {
                motionRoot.position = CGPoint(x: motionRoot.position.x * 0.25, y: motionRoot.position.y * 0.25)
                motionRoot.zRotation *= 0.25
                motionRoot.xScale = 1 + (motionRoot.xScale - 1) * 0.25
                motionRoot.yScale = 1 + (motionRoot.yScale - 1) * 0.25
            }
        }
        if moving {
            walkPhase += CGFloat(dt) * (10.5 + min(5, speed * 0.03))
            let stride = sin(walkPhase)
            lift = abs(stride) * 5
            let footfall = 1 - abs(stride)
            let horizontalTravel = abs(velocity.dx) / max(1, speed)
            motionRoot.position = CGPoint(x: stride * 0.65, y: lift)
            motionRoot.zRotation = -horizontalTravel * 0.045 + stride * 0.014
            motionRoot.xScale = 1 + footfall * 0.022
            motionRoot.yScale = 1 - footfall * 0.034
            if abs(velocity.dx) > 8 {
                facingRoot.xScale = velocity.dx < 0 ? -1 : 1
            }
            groundShadow.update(lift: lift, lateralOffset: -stride * 0.3)
        } else {
            idlePhase += CGFloat(dt) * 2
            let breath = (sin(idlePhase) + 1) * 0.5
            lift = breath * 0.45
            motionRoot.position = CGPoint(x: 0, y: lift)
            motionRoot.zRotation = 0
            motionRoot.xScale = 1 + breath * 0.003
            motionRoot.yScale = 1 - breath * 0.002
            groundShadow.update(lift: lift)
        }
        // Mini stack rides along stiffly (helpers don't get the fancy sway).
        for (index, item) in carried.enumerated() {
            item.position = CGPoint(x: 0, y: carryBaseY + lift * 0.6 + CGFloat(index) * 12)
        }
    }

    func addPlank() {
        let plank = CarryItemNode.makeVisual(kind: .plank)
        plank.setScale(0.8)
        plank.zPosition = 5
        carried.append(plank)
        addChild(plank)
    }

    /// Preserve the configured capacity for inspection without pinning a
    /// permanent label above every worker in a mature, crowded settlement.
    func setCarryCapacity(_ capacity: Int) {
        name = "lumberHelper.capacity.\(max(1, capacity))"
    }

    func dropAllPlanks() -> Int {
        let count = carried.count
        carried.forEach { $0.removeFromParent() }
        carried.removeAll()
        return count
    }

    func chopBounce() {
        if let artAnimator {
            artAnimator.playOnce("chop")
            return
        }
        // Scale the whole node (`facingRoot` carries the independent flip).
        let bounce = SKAction.sequence([
            SKAction.scale(to: 1.08, duration: 0.07),
            SKAction.scale(to: 1.0, duration: 0.09)
        ])
        run(bounce)
    }
}
