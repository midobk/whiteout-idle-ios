//
//  UpgradePanel.swift
//  whiteout Idle
//

import SpriteKit

final class UpgradePanel: SKNode {
    enum Action {
        case buyNextUnlock
        case upgrade(UUID)
    }

    private let bg: SKShapeNode
    private var rows: [UUID: SKNode] = [:]
    private var unlockRow: SKNode?
    private let panelSize: CGSize

    init(size: CGSize) {
        panelSize = CGSize(width: min(size.width - 40, 480), height: min(size.height - 200, 560))
        bg = SKShapeNode(rectOf: panelSize, cornerRadius: 22)
        bg.fillColor = SKColor(red: 0.10, green: 0.14, blue: 0.22, alpha: 0.97)
        bg.strokeColor = SKColor(red: 0.95, green: 0.78, blue: 0.20, alpha: 1)
        bg.lineWidth = 2
        super.init()
        addChild(bg)

        let titleBg = SKShapeNode(rectOf: CGSize(width: panelSize.width, height: 50), cornerRadius: 22)
        titleBg.fillColor = SKColor(red: 0.95, green: 0.55, blue: 0.15, alpha: 1)
        titleBg.strokeColor = .clear
        titleBg.position = CGPoint(x: 0, y: panelSize.height / 2 - 25)
        addChild(titleBg)

        let title = SKLabelNode(text: "CAMP PLAN")
        title.fontName = "AvenirNext-Heavy"
        title.fontSize = 18
        title.fontColor = .white
        title.verticalAlignmentMode = .center
        title.position = titleBg.position
        addChild(title)

        let close = SKLabelNode(text: "tap anywhere to close")
        close.fontName = "AvenirNext-Regular"
        close.fontSize = 11
        close.fontColor = SKColor(white: 0.7, alpha: 1)
        close.verticalAlignmentMode = .center
        close.position = CGPoint(x: 0, y: -panelSize.height / 2 + 18)
        addChild(close)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func refresh(state: GameState) {
        rows.values.forEach { $0.removeFromParent() }
        rows.removeAll()
        unlockRow?.removeFromParent()
        unlockRow = nil

        let rowHeight: CGFloat = 64
        let startY = panelSize.height / 2 - 80
        var index = 0
        if let offer = state.nextUnlock {
            let row = makeUnlockRow(offer: offer, state: state)
            row.position = CGPoint(x: 0, y: startY)
            addChild(row)
            unlockRow = row
            index += 1
        }

        let ordered: [BuildingType] = [.lumberMill, .huntersHut, .cookhouse, .coalMine, .furnace]
        for type in ordered {
            guard state.isUnlocked(type),
                  let instance = state.buildings.values.first(where: { $0.type == type }) else { continue }
            let row = makeBuildingRow(instance: instance, state: state)
            row.position = CGPoint(x: 0, y: startY - CGFloat(index) * (rowHeight + 8))
            addChild(row)
            rows[instance.id] = row
            index += 1
        }
    }

    private func makeUnlockRow(offer: CampUnlockOffer, state: GameState) -> SKNode {
        let row = SKNode()
        let width = panelSize.width - 24
        let bg = SKShapeNode(rectOf: CGSize(width: width, height: 64), cornerRadius: 12)
        bg.fillColor = SKColor(red: 0.22, green: 0.31, blue: 0.20, alpha: 0.94)
        bg.strokeColor = SKColor(red: 0.95, green: 0.78, blue: 0.20, alpha: 0.9)
        bg.lineWidth = 1.5
        row.addChild(bg)

        let kicker = SKLabelNode(text: "NEXT UNLOCK")
        kicker.fontName = "AvenirNext-Heavy"
        kicker.fontSize = 9
        kicker.fontColor = SKColor(red: 0.95, green: 0.78, blue: 0.20, alpha: 1)
        kicker.horizontalAlignmentMode = .left
        kicker.verticalAlignmentMode = .top
        kicker.position = CGPoint(x: -width / 2 + 14, y: 23)
        row.addChild(kicker)

        let title = SKLabelNode(text: offer.title)
        title.fontName = "AvenirNext-Bold"
        title.fontSize = 13
        title.fontColor = .white
        title.horizontalAlignmentMode = .left
        title.verticalAlignmentMode = .top
        title.position = CGPoint(x: -width / 2 + 14, y: 8)
        row.addChild(title)

        let affordable = (state.resources[.coins] ?? 0) >= offer.cost
        let button = buttonNode(name: "buy_next_unlock", affordable: affordable, cost: offer.cost)
        button.position = CGPoint(x: width / 2 - 58, y: 0)
        row.addChild(button)
        return row
    }

    private func makeBuildingRow(instance: BuildingInstance, state: GameState) -> SKNode {
        let row = SKNode()
        let width = panelSize.width - 24
        let bg = SKShapeNode(rectOf: CGSize(width: width, height: 64), cornerRadius: 12)
        bg.fillColor = SKColor(white: 1, alpha: 0.07)
        bg.strokeColor = SKColor(white: 1, alpha: 0.15)
        bg.lineWidth = 1
        row.addChild(bg)

        let icon = SKSpriteNode(imageNamed: instance.type.spriteName)
        icon.size = CGSize(width: 48, height: 48)
        icon.position = CGPoint(x: -width / 2 + 32, y: 0)
        row.addChild(icon)

        let name = SKLabelNode(text: instance.type.displayName)
        name.fontName = "AvenirNext-Bold"
        name.fontSize = 14
        name.fontColor = .white
        name.horizontalAlignmentMode = .left
        name.verticalAlignmentMode = .top
        name.position = CGPoint(x: -width / 2 + 64, y: 12)
        row.addChild(name)

        let subtitle = SKLabelNode(text: description(for: instance, state: state))
        subtitle.fontName = "AvenirNext-Regular"
        subtitle.fontSize = 11
        subtitle.fontColor = SKColor(white: 0.8, alpha: 1)
        subtitle.horizontalAlignmentMode = .left
        subtitle.verticalAlignmentMode = .top
        subtitle.position = CGPoint(x: -width / 2 + 64, y: -8)
        row.addChild(subtitle)

        let cost = instance.type.upgradeCost(toLevel: instance.level + 1)
        let button = buttonNode(name: "upgrade_\(instance.id.uuidString)",
                                affordable: (state.resources[.coins] ?? 0) >= cost,
                                cost: cost, title: "UPGRADE")
        button.position = CGPoint(x: width / 2 - 58, y: 0)
        row.addChild(button)
        return row
    }

    private func description(for instance: BuildingInstance, state: GameState) -> String {
        if let (resource, amount) = instance.type.production(atLevel: instance.level) {
            let status = state.isAutomated(instance.type) ? "AUTO" : "WAITING"
            return "\(status) • \(amount) \(resource.displayName) / \(Int(instance.type.cycleSeconds(atLevel: instance.level)))s"
        }
        return "Warmth +\(state.potentialWarmthOutputBonusPercent)% when hot"
    }

    private func buttonNode(name: String, affordable: Bool, cost: Int, title: String = "UNLOCK") -> SKNode {
        let container = SKNode()
        let button = SKShapeNode(rectOf: CGSize(width: 90, height: 40), cornerRadius: 10)
        button.fillColor = affordable ? SKColor(red: 0.95, green: 0.78, blue: 0.20, alpha: 1) : SKColor(white: 0.35, alpha: 1)
        button.strokeColor = SKColor(white: 0, alpha: 0.2)
        button.lineWidth = 1
        button.name = name
        container.addChild(button)

        let action = SKLabelNode(text: title)
        action.fontName = "AvenirNext-Heavy"
        action.fontSize = 9
        action.fontColor = affordable ? .black : SKColor(white: 0.82, alpha: 1)
        action.verticalAlignmentMode = .center
        action.position = CGPoint(x: 0, y: 12)
        container.addChild(action)

        let price = SKLabelNode(text: "$\(cost)")
        price.fontName = "AvenirNext-Bold"
        price.fontSize = 13
        price.fontColor = affordable ? .black : SKColor(white: 0.82, alpha: 1)
        price.verticalAlignmentMode = .center
        price.position = CGPoint(x: 0, y: -4)
        container.addChild(price)
        return container
    }

    func hitTest(point: CGPoint) -> Action? {
        if let row = unlockRow, let button = row.childNode(withName: "//buy_next_unlock") {
            let local = button.convert(point, from: self)
            if abs(local.x) < 45 && abs(local.y) < 20 { return .buyNextUnlock }
        }
        for (id, row) in rows {
            let buttonName = "//upgrade_\(id.uuidString)"
            if let button = row.childNode(withName: buttonName) {
                let local = button.convert(point, from: self)
                if abs(local.x) < 45 && abs(local.y) < 20 { return .upgrade(id) }
            }
        }
        return nil
    }
}
