//
//  BuildingNode.swift
//  whiteout Idle
//
//  One building in the world. Owns its sprite, level badge, and progress
//  ring. Tappable to collect / upgrade — the scene translates taps into
//  building IDs and asks us to bounce / show a popup.
//

import SpriteKit

final class BuildingNode: SKNode {
    let id: UUID
    let type: BuildingType
    private(set) var level: Int

    private let sprite: SKSpriteNode
    private let levelBadge: SKLabelNode
    private let progressRing: SKShapeNode
    private var production: Double = 0  // 0...<1, animated via tick

    init(instance: BuildingInstance) {
        self.id = instance.id
        self.type = instance.type
        self.level = instance.level

        let tex = SKTexture(imageNamed: instance.type.spriteName)
        tex.filteringMode = .linear
        self.sprite = SKSpriteNode(texture: tex)

        // A dominant furnace and compact workstations match the close, busy
        // survival-camp framing. Uniform 200pt buildings made every object
        // compete equally and forced the camera too far away.
        let targetHeight: CGFloat
        switch instance.type {
        case .furnace: targetHeight = 230
        case .cabin: targetHeight = 155
        case .huntersHut, .lumberMill, .cookhouse, .coalMine: targetHeight = 135
        }
        let aspect = tex.size().height > 0 ? tex.size().width / tex.size().height : 1
        sprite.size = CGSize(width: targetHeight * aspect, height: targetHeight)

        // Level badge (small "1" / "2" / etc. above the building)
        let badge = SKLabelNode(text: "Lv \(instance.level)")
        badge.fontName = "AvenirNext-Bold"
        badge.fontSize = 16
        badge.fontColor = .white
        badge.verticalAlignmentMode = .center
        badge.horizontalAlignmentMode = .center
        badge.position = CGPoint(x: 0, y: sprite.size.height / 2 + 14)
        badge.zPosition = 2
        // Background pill behind the badge
        let pill = SKShapeNode(rectOf: CGSize(width: 38, height: 20), cornerRadius: 10)
        pill.fillColor = SKColor(red: 0.10, green: 0.18, blue: 0.32, alpha: 0.85)
        pill.strokeColor = SKColor(white: 1, alpha: 0.9)
        pill.lineWidth = 1.5
        pill.position = badge.position
        pill.zPosition = 1
        // Upgrade levels remain available in the detail panel. Hiding the
        // floating badges removes visual noise from the working camp.
        pill.isHidden = true
        badge.isHidden = true
        self.levelBadge = badge

        // Progress ring around the base — fills as the next unit is produced.
        let ringRadius: CGFloat = sprite.size.width * 0.42
        let ring = SKShapeNode(circleOfRadius: ringRadius)
        ring.strokeColor = .clear
        ring.fillColor = .clear
        ring.zPosition = -1
        self.progressRing = ring

        super.init()

        self.position = instance.position
        let stationPad = SKShapeNode(
            rectOf: CGSize(width: max(106, sprite.size.width * 0.88), height: type == .furnace ? 72 : 54),
            cornerRadius: 12
        )
        stationPad.fillColor = SKColor(red: 0.17, green: 0.13, blue: 0.11, alpha: 0.66)
        stationPad.strokeColor = SKColor(white: 1, alpha: 0.25)
        stationPad.lineWidth = 2
        stationPad.position = CGPoint(x: 0, y: -sprite.size.height * 0.38)
        stationPad.zPosition = -3
        self.addChild(stationPad)
        self.addChild(sprite)
        if type == .coalMine {
            // The mine uses the large snowy rock as its base; adding a coal
            // cache makes it read as a working quarry instead of scenery.
            let coalCache = SKSpriteNode(imageNamed: "coal_pile")
            coalCache.size = CGSize(width: 76, height: 76)
            coalCache.position = CGPoint(x: -42, y: -48)
            coalCache.zPosition = 1
            self.addChild(coalCache)
        }
        self.addChild(pill)
        self.addChild(badge)
        self.addChild(ring)

        // Slight idle bob for life
        let bob = SKAction.repeatForever(
            SKAction.sequence([
                SKAction.moveBy(x: 0, y: 3, duration: 1.6),
                SKAction.moveBy(x: 0, y: -3, duration: 1.6)
            ])
        )
        sprite.run(bob, withKey: "bob")

        // Furnace gets a flicker on the sprite
        if type == .furnace {
            let flicker = SKAction.repeatForever(
                SKAction.sequence([
                    SKAction.colorize(with: SKColor(red: 1.0, green: 0.95, blue: 0.85, alpha: 1.0), colorBlendFactor: 0.15, duration: 0.4),
                    SKAction.colorize(with: .white, colorBlendFactor: 0.0, duration: 0.4)
                ])
            )
            sprite.run(flicker, withKey: "flicker")
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Update the level badge and progress ring. Called by GameScene when state changes.
    func refresh(level: Int, progress: Double) {
        if level != self.level {
            self.level = level
            levelBadge.text = "Lv \(level)"
        }
        self.production = progress
        drawProgressRing()
    }

    private func drawProgressRing() {
        progressRing.removeAllChildren()
        guard production > 0.01 else { return }
        let radius: CGFloat = sprite.size.width * 0.42
        let path = CGMutablePath()
        let startAngle: CGFloat = -.pi / 2
        let endAngle = startAngle + CGFloat(production) * 2 * .pi
        path.addArc(center: .zero, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        let arc = SKShapeNode(path: path, centered: false)
        arc.strokeColor = SKColor(red: 0.95, green: 0.78, blue: 0.20, alpha: 0.9)
        arc.lineWidth = 4
        arc.lineCap = .round
        progressRing.addChild(arc)
    }

    /// Brief pop animation when the player taps the building.
    func pop() {
        let squish = SKAction.sequence([
            SKAction.scale(to: 1.10, duration: 0.08),
            SKAction.scale(to: 1.0, duration: 0.12)
        ])
        sprite.run(squish)
    }

    /// Returns the hit-test radius for taps. Slightly bigger than the sprite
    /// so small fingers still hit it.
    var tapRadius: CGFloat {
        return max(sprite.size.width, sprite.size.height) * 0.5
    }
}
