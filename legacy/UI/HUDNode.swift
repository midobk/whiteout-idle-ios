//
//  HUDNode.swift
//  whiteout Idle
//
//  Top bar with resource counters. The HUD lives in screen space (not the
//  world camera) so it stays pinned to the top of the screen.
//

import SpriteKit

final class HUDNode: SKNode {
    private var chipNodes: [ResourceType: SKNode] = [:]
    private var countLabels: [ResourceType: SKLabelNode] = [:]
    private let topBar: SKShapeNode
    private let furnaceBar: SKShapeNode
    private let furnaceFill: SKShapeNode
    private let furnaceFillWidth: CGFloat
    private let furnaceLabel: SKLabelNode
    private let titleLabel: SKLabelNode
    private let upgradeButton: SKShapeNode
    private let upgradeLabel: SKLabelNode
    private let objectivePill: SKShapeNode
    private let objectiveLabel: SKLabelNode
    var onUpgradeTapped: (() -> Void)?

    init(size: CGSize) {
        // Top bar background
        let bar = SKShapeNode(rectOf: CGSize(width: size.width - 20, height: 62), cornerRadius: 16)
        bar.fillColor = SKColor(red: 0.08, green: 0.12, blue: 0.22, alpha: 0.92)
        bar.strokeColor = SKColor(white: 1, alpha: 0.18)
        bar.lineWidth = 1
        self.topBar = bar

        // Furnace warmth bar
        let fbar = SKShapeNode(rectOf: CGSize(width: size.width - 20, height: 10), cornerRadius: 5)
        fbar.fillColor = SKColor(white: 0, alpha: 0.35)
        fbar.strokeColor = SKColor(white: 1, alpha: 0.2)
        fbar.lineWidth = 1
        self.furnaceBar = fbar

        // Furnace fill (a child of furnaceBar that scales with heat)
        let fillWidth = size.width - 24
        self.furnaceFillWidth = fillWidth
        let ffill = SKShapeNode(rectOf: CGSize(width: fillWidth, height: 6), cornerRadius: 3)
        ffill.fillColor = SKColor(red: 1.0, green: 0.55, blue: 0.18, alpha: 1.0)
        ffill.strokeColor = .clear
        ffill.position = CGPoint(x: 0, y: 0)
        self.furnaceFill = ffill
        fbar.addChild(ffill)

        let flabel = SKLabelNode(text: "Furnace")
        flabel.fontName = "AvenirNext-DemiBold"
        flabel.fontSize = 10
        flabel.fontColor = SKColor(white: 0.9, alpha: 1)
        flabel.verticalAlignmentMode = .center
        flabel.horizontalAlignmentMode = .left
        flabel.position = CGPoint(x: -(size.width - 20) / 2 + 8, y: 0)
        self.furnaceLabel = flabel
        fbar.addChild(flabel)

        // Title
        let title = SKLabelNode(text: "DAY 01")
        title.fontName = "AvenirNext-Heavy"
        title.fontSize = 16
        title.fontColor = .white
        title.verticalAlignmentMode = .center
        self.titleLabel = title

        // Upgrade button (bottom right) — opens the upgrade panel.
        let btn = SKShapeNode(rectOf: CGSize(width: 130, height: 50), cornerRadius: 14)
        btn.fillColor = SKColor(red: 0.95, green: 0.55, blue: 0.15, alpha: 1.0)
        btn.strokeColor = SKColor(white: 1, alpha: 0.5)
        btn.lineWidth = 1.5
        self.upgradeButton = btn

        let blabel = SKLabelNode(text: "CAMP PLAN")
        blabel.fontName = "AvenirNext-Bold"
        blabel.fontSize = 14
        blabel.fontColor = .white
        blabel.verticalAlignmentMode = .center
        self.upgradeLabel = blabel

        // A compact, always-visible next-step prompt gives the idle loop a
        // purpose without covering the playfield with another modal.
        let objective = SKShapeNode(rectOf: CGSize(width: 208, height: 48), cornerRadius: 14)
        objective.fillColor = SKColor(red: 0.08, green: 0.14, blue: 0.24, alpha: 0.88)
        objective.strokeColor = SKColor(white: 1, alpha: 0.20)
        objective.lineWidth = 1
        self.objectivePill = objective

        let objectiveText = SKLabelNode(text: "KEEP THE CAMP WARM")
        objectiveText.fontName = "AvenirNext-DemiBold"
        objectiveText.fontSize = 11
        objectiveText.fontColor = SKColor(white: 0.94, alpha: 1)
        objectiveText.verticalAlignmentMode = .center
        self.objectiveLabel = objectiveText

        super.init()

        // Reference-style HUD: one dense resource row, not a title card that
        // consumes a quarter of the visible playfield.
        let barY = size.height / 2 - 45
        bar.position = CGPoint(x: 0, y: barY)
        addChild(bar)

        title.position = CGPoint(x: 0, y: barY + 23)
        addChild(title)

        fbar.position = CGPoint(x: 0, y: barY - 42)
        addChild(fbar)

        // Build resource chips in a single row, sized to fit the bar.
        let shown: [ResourceType] = [.wood, .meatRaw, .meatCooked, .coal, .coins]
        let barInnerWidth = size.width - 20 - 16 // account for inner padding
        let spacing: CGFloat = 6
        let chipWidth = (barInnerWidth - CGFloat(shown.count - 1) * spacing) / CGFloat(shown.count)
        let chipHeight: CGFloat = 34
        let totalRowWidth = CGFloat(shown.count) * chipWidth + CGFloat(shown.count - 1) * spacing
        var x: CGFloat = -totalRowWidth / 2 + chipWidth / 2
        let y: CGFloat = barY - 3
        for type in shown {
            let chip = makeChip(type: type, size: CGSize(width: chipWidth, height: chipHeight))
            chip.position = CGPoint(x: x, y: y)
            addChild(chip)
            chipNodes[type] = chip
            x += chipWidth + spacing
        }

        // Upgrade button at bottom right
        btn.position = CGPoint(x: size.width / 2 - 80, y: -size.height / 2 + 40)
        addChild(btn)
        blabel.position = btn.position
        addChild(blabel)

        objective.position = CGPoint(x: -size.width / 2 + 118, y: -size.height / 2 + 40)
        addChild(objective)
        objectiveText.position = objective.position
        addChild(objectiveText)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    private func makeChip(type: ResourceType, size: CGSize) -> SKNode {
        let container = SKNode()
        let bg = SKShapeNode(rectOf: size, cornerRadius: 10)
        bg.fillColor = SKColor(white: 1, alpha: 0.10)
        bg.strokeColor = SKColor(white: 1, alpha: 0.25)
        bg.lineWidth = 1
        container.addChild(bg)

        // Icon on the left, count text fills the rest. Scale icon and font
        // to the chip width so small chips still look balanced.
        let iconSize: CGFloat = min(26, size.height - 10)
        let icon: SKNode
        if type == .coins {
            // The original cash sprite has a baked white square, which reads
            // like a broken image in the HUD. A drawn coin stays crisp at this
            // tiny scale and works against both light and dark backgrounds.
            let coin = SKShapeNode(circleOfRadius: iconSize / 2)
            coin.fillColor = SKColor(red: 0.97, green: 0.73, blue: 0.18, alpha: 1)
            coin.strokeColor = SKColor(red: 1.0, green: 0.90, blue: 0.45, alpha: 1)
            coin.lineWidth = 1.5
            let mark = SKLabelNode(text: "$")
            mark.fontName = "AvenirNext-Heavy"
            mark.fontSize = iconSize * 0.62
            mark.fontColor = SKColor(red: 0.35, green: 0.19, blue: 0.05, alpha: 1)
            mark.verticalAlignmentMode = .center
            mark.horizontalAlignmentMode = .center
            coin.addChild(mark)
            icon = coin
        } else {
            let sprite = SKSpriteNode(imageNamed: type.iconName)
            sprite.size = CGSize(width: iconSize, height: iconSize)
            icon = sprite
        }
        let iconX = -size.width / 2 + iconSize / 2 + 4
        icon.position = CGPoint(x: iconX, y: 0)
        container.addChild(icon)

        let count = SKLabelNode(text: "0")
        count.fontName = "AvenirNext-Bold"
        count.fontSize = max(11, min(14, size.width / 6))
        count.fontColor = .white
        count.verticalAlignmentMode = .center
        count.horizontalAlignmentMode = .left
        let textX = iconX + iconSize / 2 + 2
        count.position = CGPoint(x: textX, y: 0)
        container.addChild(count)
        countLabels[type] = count
        return container
    }

    /// Refresh all visible counters + furnace bar from current game state.
    func refresh(state: GameState) {
        for (type, label) in countLabels {
            let value = state.resources[type] ?? 0
            label.text = formatBigNumber(value)
        }
        // Furnace fill — scale the X of the fill node from 0 to 1.
        let heat = state.furnaceHeat
        furnaceFill.xScale = max(0, CGFloat(heat))
        furnaceFill.position.x = -(furnaceFillWidth * (1 - CGFloat(heat))) / 2
        let cold = heat < 0.1
        furnaceFill.fillColor = cold
            ? SKColor(red: 0.5, green: 0.5, blue: 0.6, alpha: 1.0)
            : SKColor(red: 1.0, green: 0.55, blue: 0.18, alpha: 1.0)
        furnaceLabel.text = cold
            ? "Furnace cold • 45% output"
            : heat > 0.75 ? "Warmth bonus • +\(state.warmthOutputBonusPercent)% output" : "Furnace stable"
        objectiveLabel.text = state.nextObjective
        titleLabel.text = "DAY 01  •  \(state.totalWorkers) WORKER\(state.totalWorkers == 1 ? "" : "S")"
        objectivePill.fillColor = state.furnaceHeat < 0.25
            ? SKColor(red: 0.42, green: 0.18, blue: 0.14, alpha: 0.94)
            : SKColor(red: 0.08, green: 0.14, blue: 0.24, alpha: 0.88)
    }

    /// Show a transient toast at the top of the screen, e.g. offline earnings.
    func showToast(text: String, duration: TimeInterval = 4) {
        let toast = SKShapeNode(rectOf: CGSize(width: 320, height: 80), cornerRadius: 16)
        toast.fillColor = SKColor(red: 0.10, green: 0.18, blue: 0.32, alpha: 0.95)
        toast.strokeColor = SKColor(red: 0.95, green: 0.78, blue: 0.20, alpha: 1.0)
        toast.lineWidth = 2
        toast.position = CGPoint(x: 0, y: -120)
        toast.zPosition = 100

        let title = SKLabelNode(text: "Welcome back!")
        title.fontName = "AvenirNext-Heavy"
        title.fontSize = 16
        title.fontColor = .white
        title.position = CGPoint(x: 0, y: 16)
        toast.addChild(title)

        let body = SKLabelNode(text: text)
        body.fontName = "AvenirNext-Regular"
        body.fontSize = 13
        body.fontColor = SKColor(white: 0.9, alpha: 1)
        body.position = CGPoint(x: 0, y: -10)
        body.numberOfLines = 2
        body.preferredMaxLayoutWidth = 280
        toast.addChild(body)

        toast.alpha = 0
        addChild(toast)
        toast.run(SKAction.sequence([
            SKAction.fadeIn(withDuration: 0.3),
            SKAction.wait(forDuration: duration),
            SKAction.group([
                SKAction.fadeOut(withDuration: 0.3),
                SKAction.moveBy(x: 0, y: -30, duration: 0.3)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    /// Returns the upgrade button's rect in scene coordinates, so the scene
    /// can hit-test taps against it.
    var upgradeButtonRect: CGRect {
        let center = upgradeButton.position
        let size = CGSize(width: 130, height: 50)
        return CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                      width: size.width, height: size.height)
    }

    /// Called by the scene on touchesEnded when the touch is inside upgradeButtonRect.
    func handleUpgradeTap() {
        // Bounce feedback
        let s = SKAction.sequence([
            SKAction.scale(to: 0.92, duration: 0.05),
            SKAction.scale(to: 1.0, duration: 0.10)
        ])
        upgradeButton.run(s)
        upgradeLabel.run(s)
        onUpgradeTapped?()
    }
}

private func formatBigNumber(_ n: Int) -> String {
    if n < 1000 { return "\(n)" }
    if n < 1_000_000 { return String(format: "%.1fK", Double(n) / 1000) }
    return String(format: "%.1fM", Double(n) / 1_000_000)
}
