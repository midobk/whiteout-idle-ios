//
//  ExpeditionNodes.swift
//  whiteout Idle
//
//  SpriteKit nodes that belong only to the expedition world: the trailhead
//  arch, the return gate, supply caches, obstacles, and biome prop
//  builders.  No scene-level state, no references to GameScene, no
//  UserDefaults access — that all lives in ExpeditionModels + Economy.
//
//  Collision rectangles are deliberately smaller than the visual bases so
//  the chief can stand close to walls/rocks/gates without intersecting
//  them (per section 6.3 of the plan).
//

import SpriteKit

// MARK: - Trailhead

/// The camp-world arch beyond the existing outdoor trail.  Visual only —
/// the entry trigger lives in `GameScene.updateChief` and the persistent
/// state lives in `Economy`.  The caption is filled in by the scene.
// MARK: - Expedition art (A15, art-drop-07)

/// Hides a legacy shape-built node's drawing (keeping `keep`) and adds B's
/// sprite with its ground contact at `contactY`. Returns nil without the art.
@MainActor
@discardableResult
func replaceExpeditionShapes(in node: SKNode, artID: String, category: ArtCategory,
                             artWidth: CGFloat, contactY: CGFloat, keep: [SKNode]) -> SKSpriteNode? {
    guard ArtCatalog.has(artID) else { return nil }
    for child in node.children where !keep.contains(where: { $0 === child }) {
        child.isHidden = true
    }
    let sprite = ArtCatalog.specSprite(artID, category: category, fallback: artID,
                                       legacySize: category.cell, artWidth: artWidth)
    sprite.position = CGPoint(x: 0, y: contactY)
    sprite.zPosition = 4
    node.addChild(sprite)
    return sprite
}

final class ExpeditionTrailheadNode: SKNode {
    let collisionLeftX: CGFloat
    let collisionRightX: CGFloat
    let collisionLineY: CGFloat

    init(caption: String) {
        collisionLeftX = -68
        collisionRightX = 68
        collisionLineY = -28

        super.init()

        let wood = SKColor(red: 0.46, green: 0.26, blue: 0.12, alpha: 1)
        let woodDark = SKColor(red: 0.22, green: 0.12, blue: 0.05, alpha: 1)
        let woodLight = SKColor(red: 0.66, green: 0.40, blue: 0.18, alpha: 1)

        // Two stout posts on either side of the trail.
        for x: CGFloat in [collisionLeftX - 4, collisionRightX + 4] {
            let postShadow = makeSoftShadow(size: CGSize(width: 38, height: 18))
            postShadow.alpha = 0.7
            postShadow.position = CGPoint(x: x, y: -44)
            addChild(postShadow)

            let post = SKShapeNode(rectOf: CGSize(width: 30, height: 110), cornerRadius: 8)
            post.fillColor = wood
            post.strokeColor = woodDark
            post.lineWidth = 3
            post.position = CGPoint(x: x, y: 8)
            post.zPosition = 4
            addChild(post)

            let highlight = SKShapeNode(rectOf: CGSize(width: 3, height: 70), cornerRadius: 1.5)
            highlight.fillColor = woodLight.withAlphaComponent(0.32)
            highlight.strokeColor = .clear
            highlight.position = CGPoint(x: x - 8, y: 6)
            highlight.zPosition = 4.4
            addChild(highlight)

            let cap = SKShapeNode(rectOf: CGSize(width: 34, height: 9), cornerRadius: 2)
            cap.fillColor = woodDark
            cap.strokeColor = .clear
            cap.position = CGPoint(x: x, y: 67)
            cap.zPosition = 5
            addChild(cap)

            let snow = SKShapeNode(ellipseOf: CGSize(width: 36, height: 10))
            snow.fillColor = SKColor(white: 0.97, alpha: 0.96)
            snow.strokeColor = SKColor(red: 0.72, green: 0.82, blue: 0.92, alpha: 0.7)
            snow.lineWidth = 1.2
            snow.position = CGPoint(x: x, y: 73)
            snow.zPosition = 5.4
            addChild(snow)
        }

        // Crossbeam that ties the two posts together.
        let beamWidth = collisionRightX - collisionLeftX + 110
        let beam = SKShapeNode(rectOf: CGSize(width: beamWidth, height: 18), cornerRadius: 6)
        beam.fillColor = wood
        beam.strokeColor = woodDark
        beam.lineWidth = 3
        beam.position = CGPoint(x: 0, y: 65)
        beam.zPosition = 6
        addChild(beam)

        let beamHighlight = SKShapeNode(rectOf: CGSize(width: beamWidth - 22, height: 2.5),
                                        cornerRadius: 1.25)
        beamHighlight.fillColor = woodLight.withAlphaComponent(0.42)
        beamHighlight.strokeColor = .clear
        beamHighlight.position = CGPoint(x: 0, y: 68)
        beamHighlight.zPosition = 6.4
        addChild(beamHighlight)

        let beamSnow = SKShapeNode(rectOf: CGSize(width: beamWidth - 12, height: 6), cornerRadius: 3)
        beamSnow.fillColor = SKColor(white: 0.97, alpha: 0.96)
        beamSnow.strokeColor = SKColor(red: 0.73, green: 0.84, blue: 0.91, alpha: 0.5)
        beamSnow.lineWidth = 1
        beamSnow.position = CGPoint(x: 0, y: 74)
        beamSnow.zPosition = 7
        addChild(beamSnow)

        // Two lanterns flank the entrance.  They pulse gently so the
        // trailhead reads as the inviting path instead of an empty gate.
        for x: CGFloat in [collisionLeftX + 14, collisionRightX - 14] {
            let lantern = SKNode()
            let hanger = SKSpriteNode(color: woodDark, size: CGSize(width: 4, height: 14))
            hanger.position = CGPoint(x: 0, y: 50)
            lantern.addChild(hanger)
            let frame = SKShapeNode(rectOf: CGSize(width: 13, height: 18), cornerRadius: 3)
            frame.fillColor = SKColor(red: 0.22, green: 0.13, blue: 0.06, alpha: 1)
            frame.strokeColor = woodLight.withAlphaComponent(0.4)
            frame.lineWidth = 1.5
            frame.position = CGPoint(x: 0, y: 34)
            lantern.addChild(frame)
            let glow = SKShapeNode(circleOfRadius: 7)
            glow.fillColor = SKColor(red: 1.0, green: 0.62, blue: 0.18, alpha: 0.92)
            glow.strokeColor = SKColor(white: 1, alpha: 0.6)
            glow.glowWidth = 9
            glow.position = CGPoint(x: 0, y: 36)
            lantern.addChild(glow)
            lantern.position = CGPoint(x: x, y: -2)
            lantern.zPosition = 8
            addChild(lantern)

            let pulse = SKAction.sequence([
                SKAction.fadeAlpha(to: 0.78, duration: 0.95),
                SKAction.fadeAlpha(to: 0.38, duration: 0.95)
            ])
            glow.run(SKAction.repeatForever(pulse), withKey: "lanternPulse")
        }

        // Region caption hanging from the beam.
        let plate = SKShapeNode(rectOf: CGSize(width: 184, height: 28), cornerRadius: 8)
        plate.fillColor = SKColor(red: 0.16, green: 0.13, blue: 0.10, alpha: 0.96)
        plate.strokeColor = SKColor(red: 0.80, green: 0.89, blue: 0.94, alpha: 0.55)
        plate.lineWidth = 2
        plate.position = CGPoint(x: 0, y: 44)
        plate.zPosition = 9
        addChild(plate)
        let plateInset = SKShapeNode(rectOf: CGSize(width: 172, height: 19), cornerRadius: 6)
        plateInset.fillColor = .clear
        plateInset.strokeColor = woodLight.withAlphaComponent(0.40)
        plateInset.lineWidth = 1
        plateInset.position = plate.position
        plateInset.zPosition = 9.2
        addChild(plateInset)
        let label = SKLabelNode(text: caption)
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 13
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.position = plate.position
        label.zPosition = 10
        // Long region names ("WHITEOUT RIDGE EXPEDITION") must stay inside
        // the hanging plate.
        if label.frame.width > 168 {
            label.setScale(168 / label.frame.width)
        }
        addChild(label)
        // B's gate: posts at ±0.216 of the cell, so the cell is scaled to keep
        // them on the legacy post centres (±72 pt); contact on the post base.
        replaceExpeditionShapes(in: self, artID: "exp_trailhead", category: .expeditionStructure,
                                artWidth: 144 / 0.432, contactY: -47,
                                keep: [plate, plateInset, label])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Returns true if a chief moving from `old` to `proposed` (both in the
    /// parent layer's coordinates) has crossed the trailhead's line going
    /// south.  The collision line/posts are stored in local space, so the
    /// node's own position anchors them into the world.
    func didCross(old: CGPoint, proposed: CGPoint) -> Bool {
        let lineY = position.y + collisionLineY
        let oldAbove = old.y > lineY
        let proposedAbove = proposed.y > lineY
        guard oldAbove, !proposedAbove else { return false }
        // Chief must be roughly centred under the arch to enter.
        let midX = (old.x + proposed.x) * 0.5 - position.x
        return midX >= collisionLeftX - 6 && midX <= collisionRightX + 6
    }
}

// MARK: - Return gate

/// The exit arch the player walks through to return to camp and (if the
/// run is ready) collect the cache reward.  Section 6.3 demands a readable
/// RETURN TO CAMP caption.
final class ExpeditionReturnGateNode: SKNode {
    let collisionLeftX: CGFloat
    let collisionRightX: CGFloat
    let collisionLineY: CGFloat
    private(set) var secured = false
    private let securedGlow = SKShapeNode(ellipseOf: CGSize(width: 150, height: 46))

    init(caption: String = "RETURN TO CAMP") {
        collisionLeftX = -56
        collisionRightX = 56
        collisionLineY = -22
        super.init()

        let wood = SKColor(red: 0.43, green: 0.24, blue: 0.10, alpha: 1)
        let woodDark = SKColor(red: 0.20, green: 0.10, blue: 0.04, alpha: 1)
        let woodLight = SKColor(red: 0.62, green: 0.36, blue: 0.16, alpha: 1)

        for x: CGFloat in [collisionLeftX - 4, collisionRightX + 4] {
            let post = SKShapeNode(rectOf: CGSize(width: 26, height: 96), cornerRadius: 7)
            post.fillColor = wood
            post.strokeColor = woodDark
            post.lineWidth = 3
            post.position = CGPoint(x: x, y: 8)
            post.zPosition = 4
            addChild(post)

            let snow = SKShapeNode(ellipseOf: CGSize(width: 32, height: 9))
            snow.fillColor = SKColor(white: 0.97, alpha: 0.96)
            snow.strokeColor = SKColor(red: 0.72, green: 0.82, blue: 0.92, alpha: 0.6)
            snow.lineWidth = 1
            snow.position = CGPoint(x: x, y: 60)
            snow.zPosition = 4.5
            addChild(snow)
        }

        let beamWidth = collisionRightX - collisionLeftX + 100
        let beam = SKShapeNode(rectOf: CGSize(width: beamWidth, height: 16), cornerRadius: 6)
        beam.fillColor = wood
        beam.strokeColor = woodDark
        beam.lineWidth = 3
        beam.position = CGPoint(x: 0, y: 60)
        beam.zPosition = 5
        addChild(beam)
        let beamHighlight = SKShapeNode(rectOf: CGSize(width: beamWidth - 18, height: 2.5),
                                        cornerRadius: 1.25)
        beamHighlight.fillColor = woodLight.withAlphaComponent(0.40)
        beamHighlight.strokeColor = .clear
        beamHighlight.position = CGPoint(x: 0, y: 63)
        beamHighlight.zPosition = 5.4
        addChild(beamHighlight)

        let plate = SKShapeNode(rectOf: CGSize(width: 138, height: 24), cornerRadius: 7)
        plate.fillColor = SKColor(red: 0.16, green: 0.14, blue: 0.10, alpha: 0.96)
        plate.strokeColor = SKColor(red: 0.80, green: 0.89, blue: 0.94, alpha: 0.55)
        plate.lineWidth = 2
        plate.position = CGPoint(x: 0, y: 40)
        plate.zPosition = 6
        addChild(plate)
        let label = SKLabelNode(text: caption)
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 11
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.position = plate.position
        label.zPosition = 7
        addChild(label)

        // Green "ready to claim" pool under the arch; hidden until the run
        // is secured so the exit reads as the payout spot.
        securedGlow.fillColor = SKColor(red: 0.36, green: 0.86, blue: 0.44, alpha: 0.22)
        securedGlow.strokeColor = SKColor(red: 0.36, green: 0.86, blue: 0.44, alpha: 0.55)
        securedGlow.lineWidth = 2
        securedGlow.position = CGPoint(x: 0, y: -14)
        securedGlow.zPosition = 1
        securedGlow.alpha = 0
        addChild(securedGlow)
        // B's arch: posts on the legacy ±60 pt centres; the green secured pool,
        // the caption plate and its label stay.
        replaceExpeditionShapes(in: self, artID: "exp_returngate", category: .expeditionStructure,
                                artWidth: 120 / 0.432, contactY: -40,
                                keep: [securedGlow, plate, label])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func setSecured(_ secured: Bool) {
        guard self.secured != secured else { return }
        self.secured = secured
        securedGlow.removeAllActions()
        if secured {
            let pulse = SKAction.sequence([
                SKAction.fadeAlpha(to: 1.0, duration: 0.8),
                SKAction.fadeAlpha(to: 0.45, duration: 0.8)
            ])
            securedGlow.run(SKAction.repeatForever(pulse))
        } else {
            securedGlow.run(SKAction.fadeOut(withDuration: 0.2))
        }
    }

    /// Segment-crossing check in the parent layer's coordinates — same
    /// contract as the trailhead: the local line is anchored by the node's
    /// own position, and only a north→south walk through the opening fires.
    func didCross(old: CGPoint, proposed: CGPoint) -> Bool {
        let lineY = position.y + collisionLineY
        let oldAbove = old.y > lineY
        let proposedAbove = proposed.y > lineY
        guard oldAbove, !proposedAbove else { return false }
        let midX = (old.x + proposed.x) * 0.5 - position.x
        return midX >= collisionLeftX - 6 && midX <= collisionRightX + 6
    }
}

// MARK: - Cache

/// A locked supply cache.  Section 6.3: distinct silhouette, small pulse
/// glow, and a `setSecured` presentation change so the player can read
/// progress at a glance.
final class ExpeditionCacheNode: SKNode {
    let cacheID: String
    let collisionRect: CGRect
    private let body: SKShapeNode
    private let lock: SKShapeNode
    private let glow: SKShapeNode
    private let openRing = SKShapeNode()
    private(set) var secured = false
    /// A15 (art-drop-07): locked / open_00..05 / secured frames.
    private var artSprite: SKSpriteNode?
    private var openFrames: [SKTexture] = []

    init(id: String) {
        self.cacheID = id
        // The visual base is wider than the collision rectangle, so the
        // chief can stand close to the prop without crossing the lock.
        self.collisionRect = CGRect(x: -22, y: -18, width: 44, height: 32)
        body = SKShapeNode(rectOf: CGSize(width: 64, height: 44), cornerRadius: 9)
        lock = SKShapeNode(circleOfRadius: 9)
        glow = SKShapeNode(ellipseOf: CGSize(width: 86, height: 60))
        super.init()

        body.fillColor = SKColor(red: 0.32, green: 0.18, blue: 0.08, alpha: 1)
        body.strokeColor = SKColor(red: 0.16, green: 0.09, blue: 0.04, alpha: 1)
        body.lineWidth = 3
        body.zPosition = 4
        addChild(body)

        // A horizontal band wraps the chest so the lock reads as centred.
        let band = SKShapeNode(rectOf: CGSize(width: 64, height: 6), cornerRadius: 2)
        band.fillColor = SKColor(red: 0.62, green: 0.36, blue: 0.16, alpha: 1)
        band.strokeColor = .clear
        band.position = CGPoint(x: 0, y: 4)
        band.zPosition = 4.4
        addChild(band)

        lock.fillColor = SKColor(red: 0.85, green: 0.66, blue: 0.22, alpha: 1)
        lock.strokeColor = SKColor(red: 0.40, green: 0.26, blue: 0.10, alpha: 1)
        lock.lineWidth = 2
        lock.position = CGPoint(x: 0, y: 4)
        lock.zPosition = 5
        addChild(lock)

        let stud = SKShapeNode(circleOfRadius: 2.5)
        stud.fillColor = SKColor(red: 0.20, green: 0.12, blue: 0.05, alpha: 1)
        stud.strokeColor = .clear
        stud.position = lock.position
        stud.zPosition = 5.2
        addChild(stud)

        // Soft gold halo announces the cache's presence.  Faded when
        // secured so the cleared cache does not distract from the
        // remaining ones.
        glow.fillColor = SKColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 0.20)
        glow.strokeColor = SKColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 0.50)
        glow.lineWidth = 2
        glow.alpha = 0
        glow.zPosition = 1
        addChild(glow)

        let pulse = SKAction.sequence([
            SKAction.group([
                SKAction.fadeAlpha(to: 0.65, duration: 0.9),
                SKAction.scale(to: 1.08, duration: 0.9)
            ]),
            SKAction.group([
                SKAction.fadeAlpha(to: 0.18, duration: 0.9),
                SKAction.scale(to: 0.96, duration: 0.9)
            ])
        ])
        glow.run(SKAction.repeatForever(pulse), withKey: "cachePulse")

        // Pry-open progress ring: fills clockwise while the chief works the
        // lock, so the "hold your ground" moment is readable at a glance.
        openRing.strokeColor = SKColor(red: 1.0, green: 0.85, blue: 0.35, alpha: 0.95)
        openRing.lineWidth = 5
        openRing.lineCap = .round
        openRing.fillColor = .clear
        openRing.glowWidth = 3
        openRing.position = CGPoint(x: 0, y: 4)
        openRing.zPosition = 6
        addChild(openRing)

        // Spec scale: the 128-pt cell's chest is 67 pt wide (legacy 64).
        artSprite = replaceExpeditionShapes(in: self, artID: "exp_cache_locked", category: .cache,
                                            artWidth: 128, contactY: -22, keep: [glow, openRing])
        if artSprite != nil {
            openFrames = ArtCatalog.frames(asset: "exp_cache_open", anim: "", dir: nil)
            openRing.position = CGPoint(x: 0, y: 14)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// 0…1 pry-open progress.  Zero hides the ring entirely.
    func setOpeningProgress(_ fraction: CGFloat) {
        let clamped = max(0, min(1, fraction))
        if let artSprite, !secured {
            // The lid creaks open with the pry progress (6 frames).
            if clamped > 0, !openFrames.isEmpty {
                artSprite.texture = openFrames[min(openFrames.count - 1, Int(clamped * CGFloat(openFrames.count)))]
            } else {
                artSprite.texture = ArtCatalog.texture("exp_cache_locked", fallback: "exp_cache_locked")
            }
        }
        guard clamped > 0 else {
            openRing.path = nil
            return
        }
        let path = CGMutablePath()
        path.addArc(center: .zero, radius: 36,
                    startAngle: .pi / 2,
                    endAngle: .pi / 2 - clamped * .pi * 2,
                    clockwise: true)
        openRing.path = path
    }

    func setSecured(_ secured: Bool) {
        self.secured = secured
        artSprite?.texture = ArtCatalog.texture(secured ? "exp_cache_secured" : "exp_cache_locked",
                                                fallback: "exp_cache_locked")
        body.fillColor = secured
            ? SKColor(red: 0.20, green: 0.32, blue: 0.18, alpha: 1)
            : SKColor(red: 0.32, green: 0.18, blue: 0.08, alpha: 1)
        body.strokeColor = secured
            ? SKColor(red: 0.10, green: 0.18, blue: 0.10, alpha: 1)
            : SKColor(red: 0.16, green: 0.09, blue: 0.04, alpha: 1)
        lock.fillColor = secured
            ? SKColor(red: 0.42, green: 0.72, blue: 0.42, alpha: 1)
            : SKColor(red: 0.85, green: 0.66, blue: 0.22, alpha: 1)
        lock.strokeColor = secured
            ? SKColor(red: 0.10, green: 0.30, blue: 0.10, alpha: 1)
            : SKColor(red: 0.40, green: 0.26, blue: 0.10, alpha: 1)
        if secured {
            glow.removeAction(forKey: "cachePulse")
            glow.removeAllActions()
            glow.run(SKAction.fadeOut(withDuration: 0.2), withKey: "cacheFade")
        }
    }
}

// MARK: - Obstacle

/// A solid prop the chief and expedition bears cannot walk through.  The
/// visual sprite is drawn inside the collision rectangle — never larger —
/// so the chief can stand at the edge without intersecting wood or rock.
final class ExpeditionObstacleNode: SKNode {
    let obstacleID: String
    /// The full footprint the scene treats as solid.  Section 6.1 requires
    /// every cached `ExpeditionObstacleRect` to live inside the layout
    /// bounds; the scene trusts this when resolving collisions.
    let collisionRect: CGRect

    init(obstacle: ExpeditionObstacleRect, regionID: String? = nil) {
        self.obstacleID = obstacle.id
        self.collisionRect = obstacle.rect
        super.init()

        let visualInset: CGFloat = 6
        let visualRect = obstacle.rect.insetBy(dx: visualInset, dy: visualInset)
        guard visualRect.width > 0, visualRect.height > 0 else { return }

        // The visual centre is the centre of the collision rectangle
        // (the prop sits visually inside its own footprint).
        let center = CGPoint(x: obstacle.rect.midX, y: obstacle.rect.midY)
        position = .zero

        let shape: SKShapeNode
        if visualRect.width > visualRect.height * 1.4 {
            shape = SKShapeNode(rectOf: visualRect.size, cornerRadius: 6)
        } else if visualRect.height > visualRect.width * 1.2 {
            shape = SKShapeNode(rectOf: visualRect.size, cornerRadius: 6)
        } else {
            shape = SKShapeNode(rectOf: visualRect.size, cornerRadius: 8)
        }
        shape.fillColor = ExpeditionObstacleNode.fillColor(for: obstacle.id)
        shape.strokeColor = ExpeditionObstacleNode.strokeColor(for: obstacle.id)
        shape.lineWidth = 2.4
        shape.position = center
        shape.zPosition = 3
        addChild(shape)

        // Decorative highlights so the obstacle reads as physical matter
        // (rock, snow wall, log) rather than a flat collision box.
        let highlight = SKShapeNode(rectOf: CGSize(width: visualRect.width * 0.18,
                                                    height: visualRect.height * 0.18),
                                     cornerRadius: 2)
        highlight.fillColor = SKColor(white: 1, alpha: 0.18)
        highlight.strokeColor = .clear
        highlight.position = CGPoint(x: center.x - visualRect.width * 0.22,
                                      y: center.y + visualRect.height * 0.22)
        highlight.zPosition = 3.4
        addChild(highlight)

        // Soft contact shadow on the ground beneath the prop.
        let shadow = makeSoftShadow(size: CGSize(width: visualRect.width + 14,
                                                  height: visualRect.height * 0.28))
        shadow.alpha = 0.55
        shadow.position = CGPoint(x: center.x, y: center.y - visualRect.height * 0.55)
        shadow.zPosition = 2.4
        addChild(shadow)

        if let regionID, let artID = ArtSpec.expeditionObstacleArt(regionID: regionID, obstacleID: obstacle.id) {
            addArt(artID, in: visualRect)
        }
    }

    /// A15 (art-drop-07): B's region prop, repeated along wide footprints.
    /// Each copy's solid body (about 0.53 of the cell) spans its share of the
    /// footprint, capped at 1.2× the 192-pt spec cell; the ground contact
    /// sits 8 pt inside the footprint's front edge (D-012).
    private func addArt(_ artID: String, in rect: CGRect) {
        guard ArtCatalog.has(artID) else { return }
        children.forEach { $0.isHidden = true }
        let copies = max(1, Int((rect.width / (rect.height * 1.6)).rounded()))
        let share = rect.width / CGFloat(copies)
        let cellWidth = min(ArtCategory.expeditionObstacle.cell.width * 1.2, share / 0.53)
        for index in 0..<copies {
            let sprite = ArtCatalog.specSprite(artID, category: .expeditionObstacle, fallback: artID,
                                               legacySize: ArtCategory.expeditionObstacle.cell,
                                               artWidth: cellWidth)
            let jitter: CGFloat = index % 2 == 0 ? 0 : 6
            sprite.position = CGPoint(x: rect.minX + share * (CGFloat(index) + 0.5), y: rect.minY + 8 + jitter)
            sprite.zPosition = 3 - CGFloat(index % 2) * 0.05
            addChild(sprite)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    private static func fillColor(for id: String) -> SKColor {
        switch id {
        case let s where s.hasPrefix("rock"):
            return SKColor(red: 0.46, green: 0.50, blue: 0.55, alpha: 1)
        case let s where s.hasPrefix("tree"), let s where s.hasPrefix("pine"):
            return SKColor(red: 0.30, green: 0.20, blue: 0.12, alpha: 1)
        case let s where s.hasPrefix("log"):
            return SKColor(red: 0.46, green: 0.30, blue: 0.16, alpha: 1)
        case let s where s.hasPrefix("shelf"), let s where s.hasPrefix("ice"),
             let s where s.hasPrefix("snowwall"), let s where s.hasPrefix("drift"):
            return SKColor(red: 0.84, green: 0.91, blue: 0.96, alpha: 1)
        case let s where s.hasPrefix("crystal"):
            return SKColor(red: 0.62, green: 0.84, blue: 0.96, alpha: 1)
        case let s where s.hasPrefix("barrier"), let s where s.hasPrefix("crown"),
             let s where s.hasPrefix("ridge"), let s where s.hasPrefix("island"),
             let s where s.hasPrefix("arch"), let s where s.hasPrefix("flag"):
            return SKColor(red: 0.55, green: 0.62, blue: 0.70, alpha: 1)
        default:
            return SKColor(red: 0.52, green: 0.58, blue: 0.65, alpha: 1)
        }
    }

    private static func strokeColor(for id: String) -> SKColor {
        switch id {
        case let s where s.hasPrefix("rock"):
            return SKColor(red: 0.22, green: 0.26, blue: 0.30, alpha: 1)
        case let s where s.hasPrefix("tree"), let s where s.hasPrefix("pine"),
             let s where s.hasPrefix("log"):
            return SKColor(red: 0.12, green: 0.08, blue: 0.04, alpha: 1)
        case let s where s.hasPrefix("shelf"), let s where s.hasPrefix("ice"),
             let s where s.hasPrefix("snowwall"), let s where s.hasPrefix("drift"):
            return SKColor(red: 0.55, green: 0.70, blue: 0.82, alpha: 1)
        case let s where s.hasPrefix("crystal"):
            return SKColor(red: 0.30, green: 0.55, blue: 0.78, alpha: 1)
        case let s where s.hasPrefix("barrier"), let s where s.hasPrefix("crown"),
             let s where s.hasPrefix("ridge"), let s where s.hasPrefix("island"),
             let s where s.hasPrefix("arch"), let s where s.hasPrefix("flag"):
            return SKColor(red: 0.30, green: 0.34, blue: 0.40, alpha: 1)
        default:
            return SKColor(red: 0.32, green: 0.36, blue: 0.42, alpha: 1)
        }
    }
}

// MARK: - Biome prop builder

/// Builds the small biome signature for an expedition map.  Per section
/// 6.3: a few decorative props per cluster, close ground shadows only,
/// no broad lifted-building shadows.  The scene owns the layout and calls
/// `BiomePropBuilder.buildProps(in: layer, descriptor:)` after the layout
/// obstacles are placed.
enum BiomePropBuilder {
    /// Add a handful of decorative props around each descriptor cluster.
    /// The number of props per cluster is capped (3 to 5) so the map
    /// reads as biome-tinted without obscuring the playable corridor.
    static func buildProps(in layer: SKNode, descriptor: ExpeditionLayoutDescriptor) {
        for (clusterIndex, center) in descriptor.biomeClusters.enumerated() {
            let propCount = 3 + (clusterIndex % 3)
            for propIndex in 0..<propCount {
                let angle = (CGFloat(propIndex) / CGFloat(propCount)) * .pi * 2
                let radius: CGFloat = 56 + CGFloat((propIndex * 13) % 36)
                let offset = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
                let prop = artProp(for: descriptor, index: clusterIndex + propIndex)
                    ?? makeProp(for: descriptor, index: clusterIndex + propIndex)
                prop.position = CGPoint(x: center.x + offset.x, y: center.y + offset.y)
                prop.zPosition = 2 + CGFloat(propIndex % 3) * 0.1
                layer.addChild(prop)
            }
        }
    }

    /// A15 (art-drop-07): decorations reuse the region's three props at 0.6×
    /// the spec cell. Footprint decals (variant 3) and frostwood's pines keep
    /// their existing visuals.
    private static func artProp(for descriptor: ExpeditionLayoutDescriptor, index: Int) -> SKNode? {
        let variant = index % 5
        if variant == 3 { return nil }
        if descriptor.regionID == "frostwood", variant == 0 || variant == 2 { return nil }
        let probe = ["a", "b", "c"][index % 3]
        guard let artID = ArtSpec.expeditionObstacleArt(regionID: descriptor.regionID,
                                                        obstacleID: "decor.\(probe)"),
              ArtCatalog.has(artID) else { return nil }
        return ArtCatalog.specSprite(artID, category: .expeditionObstacle, fallback: artID,
                                     legacySize: ArtCategory.expeditionObstacle.cell,
                                     artWidth: ArtCategory.expeditionObstacle.cell.width * 0.6)
    }

    private static func makeProp(for descriptor: ExpeditionLayoutDescriptor, index: Int) -> SKNode {
        let variant = index % 5
        switch descriptor.regionID {
        case "frostwood":
            return frostwoodProp(variant: variant, accent: descriptor.accentColor)
        case "icefall_pass":
            return icefallProp(variant: variant, accent: descriptor.accentColor)
        case "aurora_basin":
            return auroraBasinProp(variant: variant, accent: descriptor.accentColor)
        case "whiteout_ridge":
            return whiteoutRidgeProp(variant: variant, accent: descriptor.accentColor)
        case "glacial_crown":
            return glacialCrownProp(variant: variant, accent: descriptor.accentColor)
        case "polar_night":
            return polarNightProp(variant: variant, accent: descriptor.accentColor)
        default:
            return frostwoodProp(variant: variant, accent: descriptor.accentColor)
        }
    }

    // MARK: Biome-specific builders

    private static func frostwoodProp(variant: Int, accent: SIMDColorComponents) -> SKNode {
        switch variant {
        case 0, 2:
            let tree = ArtCatalog.specSprite(ArtSpec.pineVariant(variant), category: .tree, fallback: "pine_tree",
                                             legacySize: CGSize(width: 64 + CGFloat(variant * 6), height: 76 + CGFloat(variant * 6)),
                                             legacyAnchor: CGPoint(x: 0.5, y: 0.08),
                                             artWidth: (64 + CGFloat(variant * 6)) * 1.33)
            tree.alpha = 0.86
            return tree
        case 1:
            let lantern = SKNode()
            let post = SKSpriteNode(color: SKColor(red: 0.34, green: 0.20, blue: 0.10, alpha: 1),
                                    size: CGSize(width: 5, height: 38))
            post.position = CGPoint(x: 0, y: 18)
            lantern.addChild(post)
            let glow = SKShapeNode(circleOfRadius: 6)
            glow.fillColor = SKColor(red: accent.red, green: accent.green, blue: accent.blue, alpha: 0.92)
            glow.strokeColor = SKColor(white: 1, alpha: 0.6)
            glow.glowWidth = 7
            glow.position = CGPoint(x: 0, y: 40)
            lantern.addChild(glow)
            return lantern
        case 3:
            let track = SKShapeNode(ellipseOf: CGSize(width: 14, height: 20))
            track.fillColor = SKColor(red: 0.35, green: 0.42, blue: 0.52, alpha: 0.32)
            track.strokeColor = .clear
            return track
        default:
            let rock = ArtCatalog.specSprite(ArtSpec.smallRockVariants[1 % 2], category: .smallProp, fallback: "rock",
                                             legacySize: CGSize(width: 38, height: 32),
                                             legacyAnchor: CGPoint(x: 0.5, y: 0.10), artWidth: 38 * 1.4)
            rock.alpha = 0.85
            return rock
        }
    }

    private static func icefallProp(variant: Int, accent: SIMDColorComponents) -> SKNode {
        switch variant {
        case 0, 1:
            let shard = SKShapeNode()
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -16, y: -22))
            path.addLine(to: CGPoint(x: 8, y: -8))
            path.addLine(to: CGPoint(x: 12, y: 18))
            path.addLine(to: CGPoint(x: -10, y: 24))
            path.addLine(to: CGPoint(x: -18, y: 4))
            path.closeSubpath()
            shard.path = path
            shard.fillColor = SKColor(red: accent.red, green: accent.green,
                                       blue: accent.blue, alpha: 0.78)
            shard.strokeColor = SKColor(white: 1, alpha: 0.5)
            shard.lineWidth = 1.6
            return shard
        case 2:
            let rock = ArtCatalog.specSprite(ArtSpec.smallRockVariants[2 % 2], category: .smallProp, fallback: "rock",
                                             legacySize: CGSize(width: 44, height: 36),
                                             legacyAnchor: CGPoint(x: 0.5, y: 0.10), artWidth: 44 * 1.4)
            rock.alpha = 0.82
            return rock
        case 3:
            let crack = SKShapeNode()
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -22, y: 0))
            path.addLine(to: CGPoint(x: -6, y: 6))
            path.addLine(to: CGPoint(x: 4, y: -4))
            path.addLine(to: CGPoint(x: 18, y: 2))
            crack.path = path
            crack.strokeColor = SKColor(white: 1, alpha: 0.55)
            crack.lineWidth = 1.6
            return crack
        default:
            let drift = SKShapeNode(ellipseOf: CGSize(width: 60, height: 24))
            drift.fillColor = SKColor(red: 0.84, green: 0.91, blue: 0.96, alpha: 0.65)
            drift.strokeColor = SKColor(red: 0.55, green: 0.70, blue: 0.82, alpha: 0.45)
            drift.lineWidth = 1
            return drift
        }
    }

    private static func auroraBasinProp(variant: Int, accent: SIMDColorComponents) -> SKNode {
        switch variant {
        case 0, 1:
            let flag = SKNode()
            let pole = SKSpriteNode(color: SKColor(red: 0.40, green: 0.24, blue: 0.10, alpha: 1),
                                    size: CGSize(width: 3, height: 56))
            pole.position = CGPoint(x: 0, y: 26)
            flag.addChild(pole)
            let banner = SKShapeNode(rectOf: CGSize(width: 22, height: 14), cornerRadius: 2)
            banner.fillColor = SKColor(red: accent.red, green: accent.green, blue: accent.blue, alpha: 0.92)
            banner.strokeColor = SKColor(white: 1, alpha: 0.5)
            banner.lineWidth = 1
            banner.position = CGPoint(x: 11, y: 44)
            flag.addChild(banner)
            return flag
        case 2:
            let crystal = SKShapeNode()
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -10, y: -14))
            path.addLine(to: CGPoint(x: 6, y: -4))
            path.addLine(to: CGPoint(x: 10, y: 12))
            path.addLine(to: CGPoint(x: -6, y: 18))
            path.closeSubpath()
            crystal.path = path
            crystal.fillColor = SKColor(red: 0.62, green: 0.84, blue: 0.96, alpha: 0.7)
            crystal.strokeColor = SKColor(white: 1, alpha: 0.5)
            crystal.lineWidth = 1.4
            return crystal
        case 3:
            let glow = SKShapeNode(circleOfRadius: 14)
            glow.fillColor = SKColor(red: accent.red, green: accent.green,
                                      blue: accent.blue, alpha: 0.18)
            glow.strokeColor = .clear
            return glow
        default:
            let rock = ArtCatalog.specSprite(ArtSpec.smallRockVariants[3 % 2], category: .smallProp, fallback: "rock",
                                             legacySize: CGSize(width: 36, height: 30),
                                             legacyAnchor: CGPoint(x: 0.5, y: 0.10), artWidth: 36 * 1.4)
            rock.alpha = 0.78
            return rock
        }
    }

    private static func whiteoutRidgeProp(variant: Int, accent: SIMDColorComponents) -> SKNode {
        switch variant {
        case 0, 1, 2:
            let tree = ArtCatalog.specSprite(ArtSpec.pineVariant(variant), category: .tree, fallback: "pine_tree",
                                             legacySize: CGSize(width: 56 + CGFloat(variant * 5), height: 70 + CGFloat(variant * 5)),
                                             legacyAnchor: CGPoint(x: 0.5, y: 0.08),
                                             artWidth: (56 + CGFloat(variant * 5)) * 1.33)
            tree.color = SKColor(red: accent.red, green: accent.green, blue: accent.blue, alpha: 1)
            tree.colorBlendFactor = 0.65
            tree.alpha = 0.78
            return tree
        case 3:
            let drift = SKShapeNode(ellipseOf: CGSize(width: 80, height: 28))
            drift.fillColor = SKColor(white: 0.95, alpha: 0.7)
            drift.strokeColor = SKColor(red: 0.55, green: 0.70, blue: 0.82, alpha: 0.4)
            drift.lineWidth = 1
            return drift
        default:
            let rock = ArtCatalog.specSprite(ArtSpec.smallRockVariants[4 % 2], category: .smallProp, fallback: "rock",
                                             legacySize: CGSize(width: 32, height: 26),
                                             legacyAnchor: CGPoint(x: 0.5, y: 0.10), artWidth: 32 * 1.4)
            rock.alpha = 0.72
            return rock
        }
    }

    private static func glacialCrownProp(variant: Int, accent: SIMDColorComponents) -> SKNode {
        switch variant {
        case 0, 1:
            let arch = SKShapeNode()
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -22, y: -10))
            path.addLine(to: CGPoint(x: -22, y: 18))
            path.addQuadCurve(to: CGPoint(x: 22, y: 18), control: CGPoint(x: 0, y: 36))
            path.addLine(to: CGPoint(x: 22, y: -10))
            arch.path = path
            arch.strokeColor = SKColor(red: accent.red, green: accent.green, blue: accent.blue, alpha: 0.78)
            arch.lineWidth = 4
            arch.lineCap = .round
            arch.fillColor = .clear
            return arch
        case 2:
            let crystal = SKShapeNode()
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -8, y: -12))
            path.addLine(to: CGPoint(x: 6, y: -2))
            path.addLine(to: CGPoint(x: 10, y: 12))
            path.addLine(to: CGPoint(x: -6, y: 16))
            path.closeSubpath()
            crystal.path = path
            crystal.fillColor = SKColor(red: 0.74, green: 0.86, blue: 0.96, alpha: 0.72)
            crystal.strokeColor = SKColor(white: 1, alpha: 0.55)
            crystal.lineWidth = 1.2
            return crystal
        case 3:
            let rock = ArtCatalog.specSprite(ArtSpec.smallRockVariants[5 % 2], category: .smallProp, fallback: "rock",
                                             legacySize: CGSize(width: 38, height: 32),
                                             legacyAnchor: CGPoint(x: 0.5, y: 0.10), artWidth: 38 * 1.4)
            rock.alpha = 0.78
            return rock
        default:
            let glow = SKShapeNode(circleOfRadius: 12)
            glow.fillColor = SKColor(red: accent.red, green: accent.green,
                                      blue: accent.blue, alpha: 0.18)
            glow.strokeColor = .clear
            return glow
        }
    }

    private static func polarNightProp(variant: Int, accent: SIMDColorComponents) -> SKNode {
        switch variant {
        case 0, 1:
            let lantern = SKNode()
            let post = SKSpriteNode(color: SKColor(red: 0.30, green: 0.18, blue: 0.08, alpha: 1),
                                    size: CGSize(width: 5, height: 42))
            post.position = CGPoint(x: 0, y: 18)
            lantern.addChild(post)
            let glow = SKShapeNode(circleOfRadius: 6)
            glow.fillColor = SKColor(red: accent.red, green: accent.green, blue: accent.blue, alpha: 0.95)
            glow.strokeColor = SKColor(white: 1, alpha: 0.7)
            glow.glowWidth = 9
            glow.position = CGPoint(x: 0, y: 42)
            lantern.addChild(glow)
            return lantern
        case 2:
            let star = SKShapeNode()
            let path = CGMutablePath()
            let outer: CGFloat = 6
            let inner: CGFloat = 2.4
            for index in 0..<5 {
                let outerAngle = (CGFloat(index) * 2 - 1) * .pi / 5 - .pi / 2
                let innerAngle = outerAngle + .pi / 5
                let outerPoint = CGPoint(x: cos(outerAngle) * outer, y: sin(outerAngle) * outer)
                let innerPoint = CGPoint(x: cos(innerAngle) * inner, y: sin(innerAngle) * inner)
                if index == 0 { path.move(to: outerPoint) } else { path.addLine(to: outerPoint) }
                path.addLine(to: innerPoint)
            }
            path.closeSubpath()
            star.path = path
            star.fillColor = SKColor(red: accent.red, green: accent.green, blue: accent.blue, alpha: 0.85)
            star.strokeColor = SKColor(white: 1, alpha: 0.6)
            star.lineWidth = 0.8
            return star
        case 3:
            let rock = ArtCatalog.specSprite(ArtSpec.smallRockVariants[6 % 2], category: .smallProp, fallback: "rock",
                                             legacySize: CGSize(width: 38, height: 30),
                                             legacyAnchor: CGPoint(x: 0.5, y: 0.10), artWidth: 38 * 1.4)
            rock.alpha = 0.7
            return rock
        default:
            let glow = SKShapeNode(circleOfRadius: 10)
            glow.fillColor = SKColor(red: accent.red, green: accent.green,
                                      blue: accent.blue, alpha: 0.16)
            glow.strokeColor = .clear
            return glow
        }
    }
}
