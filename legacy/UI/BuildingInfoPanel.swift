//
//  BuildingInfoPanel.swift
//  whiteout Idle
//
//  A popover that appears when the player taps a building. Shows the
//  building's name, level, production stats, and either an Upgrade or a
//  Feed (for the furnace) action.
//

import SpriteKit

final class BuildingInfoPanel: SKNode {
    let buildingId: UUID
    private let bg: SKShapeNode
    private let titleLabel: SKLabelNode
    private let statsLabel: SKLabelNode
    private let actionButton: SKShapeNode
    private let actionCostLabel: SKLabelNode
    private let actionNameLabel: SKLabelNode
    private let closeButton: SKShapeNode
    private let closeLabel: SKLabelNode
    private let heatBar: SKShapeNode?
    private let heatFill: SKShapeNode?
    private let heatFillWidth: CGFloat?

    /// The rect (in the panel's local coordinates) that the close button
    /// covers. Taps in this rect close the panel.
    let closeButtonRect: CGRect

    /// The rect (in the panel's local coordinates) for the action button.
    let actionButtonRect: CGRect

    init(building: BuildingInstance, state: GameState) {
        self.buildingId = building.id

        let panelSize = CGSize(width: 240, height: 150)
        bg = SKShapeNode(rectOf: panelSize, cornerRadius: 16)
        bg.fillColor = SKColor(red: 0.10, green: 0.14, blue: 0.22, alpha: 0.96)
        bg.strokeColor = SKColor(red: 0.95, green: 0.78, blue: 0.20, alpha: 1.0)
        bg.lineWidth = 2
        bg.position = .zero

        titleLabel = SKLabelNode(text: building.type.displayName)
        titleLabel.fontName = "AvenirNext-Heavy"
        titleLabel.fontSize = 16
        titleLabel.fontColor = .white
        titleLabel.verticalAlignmentMode = .center
        titleLabel.position = CGPoint(x: 0, y: 50)

        statsLabel = SKLabelNode(text: "")
        statsLabel.fontName = "AvenirNext-Regular"
        statsLabel.fontSize = 12
        statsLabel.fontColor = SKColor(white: 0.85, alpha: 1)
        statsLabel.verticalAlignmentMode = .center
        statsLabel.numberOfLines = 2
        statsLabel.preferredMaxLayoutWidth = 200
        statsLabel.position = CGPoint(x: 0, y: 18)

        // For the furnace we render a small heat bar instead of a stats line.
        if building.type == .furnace {
            heatBar = SKShapeNode(rectOf: CGSize(width: 200, height: 14), cornerRadius: 4)
            heatBar!.fillColor = SKColor(white: 0, alpha: 0.35)
            heatBar!.strokeColor = SKColor(white: 1, alpha: 0.2)
            heatBar!.lineWidth = 1
            heatBar!.position = CGPoint(x: 0, y: 18)
            heatFill = SKShapeNode(rectOf: CGSize(width: 196, height: 10), cornerRadius: 3)
            heatFill!.fillColor = SKColor(red: 1.0, green: 0.55, blue: 0.18, alpha: 1.0)
            heatFill!.strokeColor = .clear
            heatFill!.position = CGPoint(x: 0, y: 0)
            heatBar!.addChild(heatFill!)
            heatFillWidth = 196
        } else {
            heatBar = nil
            heatFill = nil
            heatFillWidth = nil
        }

        let actionPos = CGPoint(x: 0, y: -36)
        actionButton = SKShapeNode(rectOf: CGSize(width: 200, height: 40), cornerRadius: 10)
        actionButton.strokeColor = SKColor(white: 0, alpha: 0.2)
        actionButton.lineWidth = 1
        actionButton.position = actionPos

        actionNameLabel = SKLabelNode(text: "")
        actionNameLabel.fontName = "AvenirNext-Heavy"
        actionNameLabel.fontSize = 10
        actionNameLabel.verticalAlignmentMode = .center
        actionNameLabel.position = CGPoint(x: 0, y: actionPos.y + 12)

        actionCostLabel = SKLabelNode(text: "")
        actionCostLabel.fontName = "AvenirNext-Bold"
        actionCostLabel.fontSize = 14
        actionCostLabel.verticalAlignmentMode = .center
        actionCostLabel.position = CGPoint(x: 0, y: actionPos.y - 4)

        let closePos = CGPoint(x: panelSize.width / 2 - 14, y: panelSize.height / 2 - 14)
        closeButton = SKShapeNode(circleOfRadius: 12)
        closeButton.fillColor = SKColor(red: 0.95, green: 0.40, blue: 0.40, alpha: 1.0)
        closeButton.strokeColor = .white
        closeButton.lineWidth = 1.5
        closeButton.position = closePos

        closeLabel = SKLabelNode(text: "×")
        closeLabel.fontName = "AvenirNext-Bold"
        closeLabel.fontSize = 18
        closeLabel.fontColor = .white
        closeLabel.verticalAlignmentMode = .center
        closeLabel.position = closePos

        // Compute the hit-test rects BEFORE super.init() so the let
        // properties are fully initialized.
        closeButtonRect = CGRect(
            x: closePos.x - 12, y: closePos.y - 12,
            width: 24, height: 24
        )
        actionButtonRect = CGRect(
            x: actionPos.x - 100, y: actionPos.y - 20,
            width: 200, height: 40
        )

        super.init()

        addChild(bg)
        addChild(titleLabel)
        if let heatBar = heatBar {
            addChild(heatBar)
        } else {
            addChild(statsLabel)
        }
        addChild(actionButton)
        addChild(actionNameLabel)
        addChild(actionCostLabel)
        addChild(closeButton)
        addChild(closeLabel)

        refresh(state: state)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Update the displayed stats / affordability for the current state.
    func refresh(state: GameState) {
        guard let instance = state.buildings[buildingId] else { return }

        if instance.type == .furnace {
            statsLabel.text = "Heat \(Int(state.furnaceHeat * 100))% — feed to keep survivors warm"
            let heat = state.furnaceHeat
            heatFill?.xScale = max(0, CGFloat(heat))
            if let width = heatFillWidth {
                heatFill?.position.x = -(width * (1 - CGFloat(heat))) / 2
            }
            let cold = heat < 0.1
            heatFill?.fillColor = cold
                ? SKColor(red: 0.5, green: 0.5, blue: 0.6, alpha: 1.0)
                : SKColor(red: 1.0, green: 0.55, blue: 0.18, alpha: 1.0)

            let fuel = state.availableFurnaceFuel
            let canFeed = fuel != nil
            actionButton.fillColor = canFeed
                ? SKColor(red: 0.95, green: 0.55, blue: 0.18, alpha: 1.0)
                : SKColor(white: 0.35, alpha: 1.0)
            actionNameLabel.text = canFeed ? "STOKE FIRE" : "OUT OF FUEL"
            actionCostLabel.text = fuel?.label.uppercased() ?? "NEED COAL, WOOD, OR FOOD"
            actionCostLabel.fontColor = canFeed ? .white : SKColor(white: 0.75, alpha: 1)
        } else if instance.type == .cabin {
            statsLabel.text = "Your home. Tap a building to interact."
            actionButton.fillColor = SKColor(white: 0.25, alpha: 0.6)
            actionNameLabel.text = ""
            actionCostLabel.text = "—"
        } else {
            if let (res, amount) = instance.type.production(atLevel: instance.level) {
                let cycle = instance.type.cycleSeconds(atLevel: instance.level)
                if !state.isAutomated(instance.type) {
                    statsLabel.text = "Waiting for a worker. Recruit through CAMP PLAN."
                } else if let (input, inputAmount) = instance.type.inputRequirement(atLevel: instance.level) {
                    statsLabel.text = "Lv \(instance.level) — \(inputAmount) \(input.displayName) → \(amount) \(res.displayName) / \(Int(cycle))s"
                } else {
                    statsLabel.text = "Lv \(instance.level) — \(amount) \(res.displayName) per \(Int(cycle))s"
                }
            } else {
                statsLabel.text = "Lv \(instance.level)"
            }
            let nextLevel = instance.level + 1
            let cost = instance.type.upgradeCost(toLevel: nextLevel)
            let canUpgrade = (state.resources[.coins] ?? 0) >= cost
            actionButton.fillColor = canUpgrade
                ? SKColor(red: 0.95, green: 0.78, blue: 0.20, alpha: 1.0)
                : SKColor(white: 0.35, alpha: 1.0)
            actionNameLabel.text = "UPGRADE TO LV \(nextLevel)"
            actionCostLabel.text = "$\(cost)"
            actionCostLabel.fontColor = canUpgrade ? .black : SKColor(white: 0.85, alpha: 1)
        }
    }
}
