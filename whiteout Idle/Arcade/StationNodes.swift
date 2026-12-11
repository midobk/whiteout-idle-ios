//
//  StationNodes.swift
//  whiteout Idle
//
//  The interactive furniture of the arcade loop: the floating joystick,
//  the sell pad, the dashed "pay to build" pads, the cook fire, the serve
//  window, plus the cash HUD and flying-bill effects.
//

import Foundation
import SceneKit
import SpriteKit

enum ArcadeColor {
    static let ink = SKColor(red: 0.16, green: 0.22, blue: 0.30, alpha: 1)
    static let panel = SKColor(red: 0.10, green: 0.16, blue: 0.25, alpha: 1)
    static let panelLight = SKColor(red: 0.20, green: 0.28, blue: 0.40, alpha: 1)
    static let ice = SKColor(red: 0.82, green: 0.92, blue: 1.00, alpha: 1)
    static let bill = SKColor(red: 0.36, green: 0.78, blue: 0.42, alpha: 1)
    static let billDark = SKColor(red: 0.20, green: 0.52, blue: 0.28, alpha: 1)
    static let padYellow = SKColor(red: 0.99, green: 0.79, blue: 0.28, alpha: 1)
    static let warning = SKColor(red: 0.94, green: 0.35, blue: 0.25, alpha: 1)
}

/// Keeps long-running Frontier prices readable once values pass four digits.
func compactCash(_ value: Int) -> String {
    if value < 1_000 { return "\(value)" }
    if value < 1_000_000 { return String(format: "%.1fK", Double(value) / 1_000) }
    return String(format: "%.1fM", Double(value) / 1_000_000)
}

/// Soft ground shadow. (building_shadow.png has a baked checkerboard, so
/// shadows are drawn procedurally.)
func makeSoftShadow(size: CGSize) -> SKShapeNode {
    let shadow = SKShapeNode(ellipseOf: size)
    shadow.fillColor = SKColor(red: 0.09, green: 0.15, blue: 0.22, alpha: 0.20)
    shadow.strokeColor = .clear
    return shadow
}

/// A little green banknote. Used for every cash animation.
func makeBillNode() -> SKNode {
    // A15 (art-drop-02): B's bill; the 48-pt cell's note is about 34 pt wide,
    // matching the legacy 34 × 20 note.
    if ArtCatalog.has("res_cash_bill") {
        return ArtCatalog.specSprite("res_cash_bill", category: .carryItem, fallback: "res_cash_bill",
                                     legacySize: ArtCategory.carryItem.cell)
    }
    let group = SKNode()
    let rim = SKSpriteNode(color: ArcadeColor.billDark, size: CGSize(width: 34, height: 20))
    let body = SKSpriteNode(color: ArcadeColor.bill, size: CGSize(width: 30, height: 16))
    let inner = SKShapeNode(rectOf: CGSize(width: 20, height: 9), cornerRadius: 3)
    inner.strokeColor = ArcadeColor.billDark
    inner.lineWidth = 1.5
    inner.fillColor = .clear
    group.addChild(rim)
    group.addChild(body)
    group.addChild(inner)
    return group
}

// MARK: - Joystick

/// Floating joystick: appears wherever the thumb lands, vector output in
/// [-1, 1]. Lives in camera space.
final class JoystickNode: SKNode {
    private let base: SKShapeNode
    private let knob: SKShapeNode
    private let radius: CGFloat = 56
    private(set) var vector = CGVector(dx: 0, dy: 0)

    override init() {
        base = SKShapeNode(circleOfRadius: 56)
        base.fillColor = SKColor(white: 1, alpha: 0.16)
        base.strokeColor = SKColor(white: 1, alpha: 0.45)
        base.lineWidth = 3

        knob = SKShapeNode(circleOfRadius: 26)
        knob.fillColor = SKColor(white: 1, alpha: 0.55)
        knob.strokeColor = SKColor(white: 1, alpha: 0.8)
        knob.lineWidth = 2

        super.init()
        // A15 (art-drop-03): B's base/knob, sized to the legacy 112/52 pt
        // visible diameters (their visible discs fill 90% of the cells).
        if ArtCatalog.has("ui_joystick_base"), ArtCatalog.has("ui_joystick_knob") {
            base.isHidden = true
            knob.fillColor = .clear
            knob.strokeColor = .clear
            let baseArt = ArtCatalog.sprite("ui_joystick_base", fallback: "ui_joystick_base")
            baseArt.size = CGSize(width: 124, height: 124)
            addChild(baseArt)
            let knobArt = ArtCatalog.sprite("ui_joystick_knob", fallback: "ui_joystick_knob")
            knobArt.size = CGSize(width: 58, height: 58)
            knob.addChild(knobArt)
        }
        addChild(base)
        addChild(knob)
        alpha = 0
        isUserInteractionEnabled = false
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func begin(at point: CGPoint) {
        position = point
        knob.position = .zero
        vector = .zero
        removeAllActions()
        run(SKAction.fadeAlpha(to: 1, duration: 0.08))
    }

    func move(to point: CGPoint) {
        let dx = point.x - position.x
        let dy = point.y - position.y
        let distance = max(hypot(dx, dy), 0.001)
        let clamped = min(distance, radius)
        knob.position = CGPoint(x: dx / distance * clamped, y: dy / distance * clamped)
        vector = CGVector(dx: dx / distance * (clamped / radius),
                          dy: dy / distance * (clamped / radius))
    }

    func end() {
        vector = .zero
        removeAllActions()
        run(SKAction.fadeOut(withDuration: 0.15))
    }
}

// MARK: - Sell pad

final class SellPadNode: SKNode {
    override init() {
        super.init()

        // A15 (art-drop-02): B's sell table replaces the yellow pad; the
        // SELL label and bobbing arrow stay as the readable affordance.
        let hasArt = ArtCatalog.has("prp_sellpad")
        if hasArt {
            let table = ArtCatalog.specSprite("prp_sellpad", category: .station, fallback: "prp_sellpad",
                                              legacySize: ArtCategory.station.cell)
            table.position = CGPoint(x: 0, y: 6)
            addChild(table)
        } else {
            let pad = SKShapeNode(rectOf: CGSize(width: 104, height: 74), cornerRadius: 16)
            pad.fillColor = ArcadeColor.padYellow
            pad.strokeColor = SKColor(white: 1, alpha: 0.9)
            pad.lineWidth = 4
            addChild(pad)
        }

        let arrowPath = CGMutablePath()
        arrowPath.move(to: CGPoint(x: -12, y: -4))
        arrowPath.addLine(to: CGPoint(x: 0, y: 10))
        arrowPath.addLine(to: CGPoint(x: 12, y: -4))
        let arrow = SKShapeNode(path: arrowPath)
        arrow.strokeColor = ArcadeColor.ink
        arrow.lineWidth = 5
        arrow.lineCap = .round
        arrow.position = CGPoint(x: 0, y: hasArt ? 128 : 14)
        addChild(arrow)
        arrow.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.moveBy(x: 0, y: 5, duration: 0.4),
            SKAction.moveBy(x: 0, y: -5, duration: 0.4)
        ])))

        let label = SKLabelNode(text: "SELL")
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 17
        label.fontColor = hasArt ? .white : ArcadeColor.ink
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: 0, y: -14)
        if hasArt {
            let chip = SKShapeNode(rectOf: CGSize(width: 62, height: 26), cornerRadius: 9)
            chip.fillColor = ArcadeColor.ink.withAlphaComponent(0.82)
            chip.strokeColor = ArcadeColor.padYellow
            chip.lineWidth = 2
            // Left of centre so the camp gate's post never covers it.
            label.position = CGPoint(x: -18, y: -14)
            chip.position = label.position
            chip.zPosition = 1
            addChild(chip)
            label.zPosition = 2
        }
        addChild(label)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func pulse() {
        removeAllActions()
        run(SKAction.sequence([
            SKAction.scale(to: 1.06, duration: 0.06),
            SKAction.scale(to: 1.0, duration: 0.1)
        ]))
    }
}

// MARK: - Buy pad

/// The dashed square you stand on to pour money into the next unlock.
final class BuyPadNode: SKNode {
    let step: BuildStep
    private let fill: SKSpriteNode
    private let priceLabel: SKLabelNode
    private let buildLabel: SKLabelNode
    private let padSize = CGSize(width: 124, height: 124)
    private var shownFraction: CGFloat = 0
    private weak var padDecal: SKSpriteNode?
    private var isLocked = false

    /// A15 (art-drop-02): fully paid but still waiting on requirements (e.g.
    /// OPEN FRONTIER before the regional trial) shows B's locked decal.
    func setLocked(_ locked: Bool) {
        guard locked != isLocked, let padDecal else { return }
        isLocked = locked
        padDecal.texture = ArtCatalog.texture(locked ? "prp_buypad_locked" : "prp_buypad_active",
                                              fallback: "prp_buypad_active")
    }

    init(step: BuildStep, benefit _: String = "") {
        self.step = step

        fill = SKSpriteNode(color: ArcadeColor.bill.withAlphaComponent(0.42),
                            size: CGSize(width: 110, height: 112))
        fill.anchorPoint = CGPoint(x: 0.5, y: 0)
        fill.position = CGPoint(x: 0, y: -56)
        fill.yScale = 0

        priceLabel = SKLabelNode(text: "$\(compactCash(step.price))")
        priceLabel.fontName = "AvenirNext-Heavy"
        priceLabel.fontSize = 20
        priceLabel.fontColor = ArcadeColor.ink

        buildLabel = SKLabelNode(text: "BUILD")
        buildLabel.fontName = "AvenirNext-Heavy"
        buildLabel.fontSize = 10
        buildLabel.fontColor = .white

        super.init()

        // A15 (art-drop-02): B's pad decal replaces the dashed square; the
        // progress fill shrinks to the decal's plate (about 98 × 58 pt).
        let hasArt = ArtCatalog.has("prp_buypad_active")
        if hasArt {
            let decal = ArtCatalog.specSprite("prp_buypad_active", category: .station, fallback: "prp_buypad_active",
                                              legacySize: ArtCategory.station.cell)
            decal.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            decal.zPosition = -1
            addChild(decal)
            padDecal = decal
            fill.size = CGSize(width: 96, height: 56)
            fill.position = CGPoint(x: 0, y: -27)
        } else {
            let backdrop = SKShapeNode(rectOf: padSize, cornerRadius: 14)
            backdrop.fillColor = SKColor(white: 1, alpha: 0.20)
            backdrop.strokeColor = ArcadeColor.ink.withAlphaComponent(0.22)
            backdrop.lineWidth = 2
            addChild(backdrop)
        }
        addChild(fill)

        let border = CGPath(roundedRect: CGRect(x: -padSize.width / 2, y: -padSize.height / 2,
                                                width: padSize.width, height: padSize.height),
                            cornerWidth: 14, cornerHeight: 14, transform: nil)
        let dashed = SKShapeNode(path: border.copy(dashingWithPhase: 0, lengths: [10, 8]))
        dashed.strokeColor = SKColor(white: 1, alpha: 0.98)
        dashed.lineWidth = 4.5
        dashed.lineCap = .round
        if !hasArt { addChild(dashed) }

        buildLabel.verticalAlignmentMode = .center
        buildLabel.position = CGPoint(x: 0, y: 34)
        addChild(buildLabel)

        let arrowPath = CGMutablePath()
        arrowPath.move(to: CGPoint(x: -6, y: 4))
        arrowPath.addLine(to: CGPoint(x: 0, y: -2))
        arrowPath.addLine(to: CGPoint(x: 6, y: 4))
        let arrow = SKShapeNode(path: arrowPath)
        arrow.strokeColor = ArcadeColor.padYellow
        arrow.lineWidth = 3
        arrow.lineCap = .round
        arrow.position = CGPoint(x: 0, y: 18)
        addChild(arrow)

        let chip = SKShapeNode(rectOf: CGSize(width: 92, height: 38), cornerRadius: 12)
        chip.fillColor = SKColor(white: 1, alpha: 0.95)
        chip.strokeColor = ArcadeColor.ink.withAlphaComponent(0.7)
        chip.lineWidth = 2
        chip.position = CGPoint(x: 0, y: -18)
        addChild(chip)

        let bill = makeBillNode()
        bill.setScale(0.45)
        bill.position = CGPoint(x: -25, y: -18)
        addChild(bill)

        priceLabel.verticalAlignmentMode = .center
        priceLabel.horizontalAlignmentMode = .left
        priceLabel.position = CGPoint(x: -10, y: -18)
        addChild(priceLabel)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func setPaid(_ paid: Int) {
        let total = max(1, step.price)
        let clampedPaid = max(0, min(total, paid))
        let fraction = max(0, min(1, CGFloat(clampedPaid) / CGFloat(total)))
        fill.yScale = fraction

        let remaining = max(0, step.price - clampedPaid)
        priceLabel.text = "$\(compactCash(remaining))"
        priceLabel.fontColor = fraction >= 1 ? ArcadeColor.billDark : ArcadeColor.ink

        if fraction > shownFraction, fraction - shownFraction >= 0.20 {
            run(SKAction.sequence([
                SKAction.scale(to: 1.05, duration: 0.08),
                SKAction.scale(to: 1.0, duration: 0.14)
            ]))
        }
        shownFraction = fraction
    }

    /// Compatibility hook for scene update loops; visual progress is driven by
    /// `setPaid(_:)` so the pad stays quiet while idle.
    func update(dt: TimeInterval) {}
}

// MARK: - Cook station

/// The fire pit: feed it raw meat, cooked meals pop out onto a pile.
final class CookStation: SKNode {
    private struct Slot {
        var visual: SKNode?
        var rawKind: CarryKind?
        var remaining: TimeInterval = 0
    }

    private var slots: [Slot] = Array(repeating: Slot(), count: Tuning.cookSlots)
    private var cookedPile: [(visual: SKNode, kind: CarryKind)] = []
    private var cookDuration: TimeInterval = Tuning.cookSeconds
    private var cookedPileCapacity = Tuning.cookedPileMax
    private var slotOffsets: [CGPoint] = [
        CGPoint(x: -34, y: 52), CGPoint(x: -12, y: 62),
        CGPoint(x: 12, y: 62), CGPoint(x: 34, y: 52)
    ]
    private weak var furnaceSprite: SKSpriteNode?
    private weak var stoveSprite: SKSpriteNode?
    private var stoveAnimator: SpriteAnimator?
    private var pileOrigin = CGPoint(x: 74, y: 6)
    private var pileRowStep: CGFloat = 14
    private var furnaceAnimator: SpriteAnimator?
    private var smokeY: CGFloat = 120
    private var isLit = false

    /// Cold pit when every slot is empty, the lit loop while anything cooks.
    private func refreshFire() {
        guard let furnaceAnimator, let furnaceSprite else { return }
        let lit = slots.contains { $0.visual != nil }
        guard lit != isLit else { return }
        isLit = lit
        if lit {
            furnaceAnimator.playLoop("lit")
            stoveAnimator?.playLoop("cook")
        } else {
            furnaceSprite.removeAllActions()
            furnaceSprite.texture = ArtCatalog.texture("bld_furnace_cold", fallback: "furnace")
            stoveSprite?.removeAllActions()
            stoveSprite?.texture = ArtCatalog.texture("prp_cookstation_idle", fallback: "prp_cookstation_idle")
        }
    }

    var cookedCount: Int { cookedPile.count }

    override init() {
        super.init()

        let shadow = makeSoftShadow(size: CGSize(width: 150, height: 42))
        shadow.position = CGPoint(x: 0, y: -8)
        shadow.isHidden = ArtCatalog.has("bld_furnace_cold") // B's pit has a baked shadow
        addChild(shadow)

        let furnace = ArtCatalog.specSprite("bld_furnace_cold", category: .station, fallback: "furnace",
                                            legacySize: CGSize(width: 150, height: 150),
                                            legacyAnchor: CGPoint(x: 0.5, y: 0.12))
        addChild(furnace)
        // A15 (art-drop-02): B's fire pit is cold when empty and plays the
        // `lit` loop while anything cooks; food sits on the pit, not on top
        // of the legacy stove.
        if ArtCatalog.has("bld_furnace_cold") {
            furnaceSprite = furnace
            let animator = SpriteAnimator(sprite: furnace, asset: "bld_furnace")
            furnaceAnimator = ArtCatalog.frames(asset: "bld_furnace", anim: "lit", dir: nil).isEmpty ? nil : animator
            slotOffsets = [CGPoint(x: -30, y: 34), CGPoint(x: -10, y: 44),
                           CGPoint(x: 14, y: 44), CGPoint(x: 34, y: 34)]
            smokeY = 76
        }
        // B's stove stands beside the pit; cooked food is served from its top
        // (D-010). It runs its `cook` loop while the pit is lit.
        if ArtCatalog.has("prp_cookstation_idle") {
            let stove = ArtCatalog.specSprite("prp_cookstation_idle", category: .station,
                                              fallback: "prp_cookstation_idle",
                                              legacySize: ArtCategory.station.cell)
            stove.position = CGPoint(x: 112, y: -8)
            addChild(stove)
            stoveSprite = stove
            let animator = SpriteAnimator(sprite: stove, asset: "prp_cookstation")
            stoveAnimator = ArtCatalog.frames(asset: "prp_cookstation", anim: "cook", dir: nil).isEmpty ? nil : animator
            pileOrigin = CGPoint(x: 88, y: 60)
            pileRowStep = 11
        }

        let emitter = SKEmitterNode()
        emitter.particleTexture = ArtCatalog.texture("fx_smoke_puff", fallback: "smoke_puff")
        emitter.particleBirthRate = 0.8
        emitter.particleLifetime = 2.8
        emitter.particleSpeed = 26
        emitter.particleSpeedRange = 8
        emitter.emissionAngle = .pi / 2
        emitter.emissionAngleRange = .pi / 10
        emitter.particleAlpha = 0.4
        emitter.particleAlphaSpeed = -0.15
        emitter.particleScale = 0.09
        emitter.particleScaleSpeed = 0.09
        emitter.particleBlendMode = .add
        emitter.position = CGPoint(x: 0, y: smokeY)
        emitter.zPosition = 6
        addChild(emitter)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    var hasFreeSlot: Bool { slots.contains { $0.visual == nil } }

    func setCookDuration(_ duration: TimeInterval) {
        cookDuration = max(0.8, duration)
    }

    /// Field Kitchen levels grow the visible output pile, so the oven can
    /// stage more meals before the player hauls them to the counter.
    func setCookedPileCapacity(_ value: Int) {
        cookedPileCapacity = max(1, value)
    }

    /// Puts one raw food item on the grill. Caller checks `hasFreeSlot`.
    func startCooking(_ rawKind: CarryKind = .rawMeat) {
        guard rawKind.cookedVersion != nil,
              let index = slots.firstIndex(where: { $0.visual == nil }) else { return }
        let raw = CarryItemNode.makeVisual(kind: rawKind)
        raw.setScale(rawKind == .rawFish ? 0.78 : 0.94)
        raw.position = slotOffsets[index]
        raw.zPosition = 5
        addChild(raw)
        let finalScale = raw.xScale
        raw.setScale(0.2)
        raw.run(SKAction.scale(to: finalScale, duration: 0.15))
        slots[index] = Slot(visual: raw, rawKind: rawKind, remaining: cookDuration)
        refreshFire()
    }

    /// Ticks the grill; returns how many meals finished this frame.
    func update(dt: TimeInterval) -> Int {
        var finished = 0
        for index in slots.indices where slots[index].visual != nil {
            slots[index].remaining -= dt
            if slots[index].remaining <= 0, cookedPile.count < cookedPileCapacity,
               let cookedKind = slots[index].rawKind?.cookedVersion {
                let spot = slots[index].visual!
                spot.removeFromParent()
                slots[index] = Slot()
                addCookedToPile(kind: cookedKind)
                finished += 1
            }
        }
        if finished > 0 { refreshFire() }
        return finished
    }

    private func addCookedToPile(kind: CarryKind) {
        let cooked = CarryItemNode.makeVisual(kind: kind)
        cooked.position = pileOrigin
        cooked.zPosition = 5
        cooked.setScale(0.2)
        addChild(cooked)
        cooked.run(SKAction.scale(to: 1, duration: 0.16))
        cookedPile.append((cooked, kind))
        layoutCookedPile()
    }

    /// Removes a requested product when possible, otherwise the oldest meal.
    /// FIFO fallback prevents an early fish from remaining buried forever
    /// under continuous automated meat production.
    func takeCooked(kind preferredKind: CarryKind? = nil) -> CarryKind? {
        guard !cookedPile.isEmpty else { return nil }
        let index = preferredKind.flatMap { preferred in
            cookedPile.firstIndex(where: { $0.kind == preferred })
        } ?? cookedPile.startIndex
        let meal = cookedPile.remove(at: index)
        meal.visual.removeFromParent()
        layoutCookedPile()
        return meal.kind
    }

    private func layoutCookedPile() {
        // Two plate towers of up to seven meals each — a single 14-meal
        // column would climb past the chimney.
        for (index, meal) in cookedPile.enumerated() {
            let column = index / 7
            let row = index % 7
            meal.visual.position = CGPoint(x: pileOrigin.x + CGFloat(column) * 27,
                                           y: pileOrigin.y + CGFloat(row) * pileRowStep)
            meal.visual.zPosition = 5 + CGFloat(index) * 0.01
        }
    }
}

// MARK: - Serve window

final class ServeTable: SKNode {
    private var capacity: Int
    private var configuredCounterCount = 1
    private var fishServiceEnabled = false
    private var annexVisual: SKNode?
    private var stock: [(visual: SKNode, kind: CarryKind)] = []
    private let maxVisibleStockItems = 8
    var stockCount: Int { stock.count }
    var hasRoomForMeal: Bool { stock.count < capacity }

    func hasFood(_ kind: CarryKind) -> Bool {
        stock.contains { $0.kind == kind }
    }

    func setCapacity(_ value: Int) {
        capacity = max(stock.count, max(1, value))
    }

    func setCounterCount(_ value: Int) {
        let desired = max(1, min(2, value))
        guard desired != configuredCounterCount else { return }
        configuredCounterCount = desired
        if desired == 2 {
            let annex = makeAnnexVisual()
            annex.position = CGPoint(x: 145, y: 0)
            annex.alpha = 0
            annex.setScale(0.75)
            addChild(annex)
            annex.run(SKAction.group([
                SKAction.fadeIn(withDuration: 0.22),
                SKAction.scale(to: 1, duration: 0.22)
            ]))
            annexVisual = annex
        } else {
            annexVisual?.removeFromParent()
            annexVisual = nil
        }
        layoutStock()
    }

    /// Fish is prepared at the fishery and arrives independently from the
    /// meat kitchen. Keep a small premium-food allowance so a full meat rack
    /// can never lock fish customers out of service.
    func setFishServiceEnabled(_ enabled: Bool) {
        fishServiceEnabled = enabled
        layoutStock()
    }

    func hasRoomForMeal(kind: CarryKind) -> Bool {
        guard kind.isCookedFood else { return false }
        guard kind == .cookedFish, fishServiceEnabled else {
            return stock.count < capacity
        }

        let fishCount = stock.filter { $0.kind == .cookedFish }.count
        let fishLimit = configuredCounterCount == 2 ? 5 : 2
        guard fishCount < fishLimit else { return false }
        return stock.count < capacity || stock.contains { $0.kind == .cookedMeat }
    }

    /// Drops one cooked product onto the visible counter racks.
    func addMeal(kind: CarryKind = .cookedMeat) {
        guard hasRoomForMeal(kind: kind) else { return }
        if kind == .cookedFish, fishServiceEnabled, stock.count >= capacity,
           let displacedIndex = stock.firstIndex(where: { $0.kind == .cookedMeat }) {
            let displaced = stock.remove(at: displacedIndex)
            displaced.visual.removeFromParent()
        }
        let meal = CarryItemNode.makeVisual(kind: kind)
        meal.setScale(0.72)
        meal.zPosition = 3
        addChild(meal)
        let finalScale = meal.xScale
        meal.setScale(0.2)
        meal.run(SKAction.scale(to: finalScale, duration: 0.14))
        stock.append((meal, kind))
        layoutStock()
    }

    /// Takes the newest matching product off the counter.
    @discardableResult
    func takeMeal(kind: CarryKind = .cookedMeat) -> Bool {
        guard let index = stock.lastIndex(where: { $0.kind == kind }) else { return false }
        let top = stock.remove(at: index)
        top.visual.removeFromParent()
        layoutStock()
        return true
    }

    init(capacity: Int = Tuning.baseCounterCapacity, isAnnex: Bool = false) {
        self.capacity = max(1, capacity)
        super.init()

        if let art = Self.counterArt(isAnnex ? "prp_counter_t2" : "prp_counter_t1") {
            addChild(art)
        } else {
            let counter = SKShapeNode(rectOf: CGSize(width: 120, height: 40), cornerRadius: 8)
            counter.fillColor = isAnnex
                ? SKColor(red: 0.42, green: 0.34, blue: 0.24, alpha: 1)
                : SKColor(red: 0.55, green: 0.35, blue: 0.18, alpha: 1)
            counter.strokeColor = SKColor(red: 0.32, green: 0.19, blue: 0.10, alpha: 1)
            counter.lineWidth = 4
            addChild(counter)

            let top = SKShapeNode(rectOf: CGSize(width: 112, height: 14), cornerRadius: 6)
            top.fillColor = SKColor(red: 0.78, green: 0.56, blue: 0.32, alpha: 1)
            top.strokeColor = .clear
            top.position = CGPoint(x: 0, y: 14)
            addChild(top)
        }

        // Hanging sign with the meal icon.
        let post = SKSpriteNode(color: SKColor(red: 0.32, green: 0.19, blue: 0.10, alpha: 1),
                                size: CGSize(width: 7, height: 56))
        post.position = CGPoint(x: 52, y: 42)
        addChild(post)
        let sign = SKShapeNode(rectOf: CGSize(width: 46, height: 40), cornerRadius: 9)
        sign.fillColor = SKColor(white: 1, alpha: 0.95)
        sign.strokeColor = ArcadeColor.ink
        sign.lineWidth = 2.5
        sign.position = CGPoint(x: 52, y: 78)
        addChild(sign)
        let icon = isAnnex
            ? ArtCatalog.sprite("res_fish_smoked", fallback: "arctic_fish")
            : ArtCatalog.sprite("res_meat_cooked", fallback: "meat_cooked")
        icon.size = isAnnex ? CGSize(width: 34, height: 34) : CGSize(width: 30, height: 25)
        icon.position = sign.position
        addChild(icon)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// A15 (art-drop-02): B's counter, legs on the legacy counter's bottom
    /// edge (y −20) so the meal stack (y 30+) sits on its top face.
    private static func counterArt(_ id: String) -> SKSpriteNode? {
        guard ArtCatalog.has(id) else { return nil }
        let art = ArtCatalog.specSprite(id, category: .station, fallback: id, legacySize: ArtCategory.station.cell)
        art.position = CGPoint(x: 0, y: -20)
        art.zPosition = -1
        return art
    }

    private func layoutStock() {
        let firstVisibleIndex = max(0, stock.count - maxVisibleStockItems)
        var primaryCounterIndex = 0
        var fishCounterIndex = 0
        for (index, entry) in stock.enumerated() {
            guard index >= firstVisibleIndex else {
                entry.visual.isHidden = true
                continue
            }
            entry.visual.isHidden = false
            let counterIndex = configuredCounterCount == 2 && entry.kind == .cookedFish ? 1 : 0
            let localIndex: Int
            if counterIndex == 1 {
                localIndex = fishCounterIndex
                fishCounterIndex += 1
            } else {
                localIndex = primaryCounterIndex
                primaryCounterIndex += 1
            }
            let column = localIndex % 4
            let row = localIndex / 4
            entry.visual.position = CGPoint(x: CGFloat(counterIndex) * 145 - 42 + CGFloat(column) * 27,
                                             y: 30 + CGFloat(row) * 10)
            entry.visual.zPosition = 3 + CGFloat(row) * 0.1
        }
    }

    private func makeAnnexVisual() -> SKNode {
        let annex = SKNode()
        if let art = Self.counterArt("prp_counter_t2") {
            annex.addChild(art)
        } else {
            let counter = SKShapeNode(rectOf: CGSize(width: 120, height: 40), cornerRadius: 8)
            counter.fillColor = SKColor(red: 0.42, green: 0.34, blue: 0.24, alpha: 1)
            counter.strokeColor = SKColor(red: 0.25, green: 0.18, blue: 0.11, alpha: 1)
            counter.lineWidth = 4
            annex.addChild(counter)

            let top = SKShapeNode(rectOf: CGSize(width: 112, height: 14), cornerRadius: 6)
            top.fillColor = SKColor(red: 0.70, green: 0.52, blue: 0.31, alpha: 1)
            top.strokeColor = .clear
            top.position = CGPoint(x: 0, y: 14)
            annex.addChild(top)
        }

        let post = SKSpriteNode(color: SKColor(red: 0.27, green: 0.19, blue: 0.12, alpha: 1),
                                size: CGSize(width: 7, height: 56))
        post.position = CGPoint(x: 52, y: 42)
        annex.addChild(post)
        let sign = SKShapeNode(rectOf: CGSize(width: 46, height: 40), cornerRadius: 9)
        sign.fillColor = SKColor(white: 1, alpha: 0.95)
        sign.strokeColor = ArcadeColor.ink
        sign.lineWidth = 2.5
        sign.position = CGPoint(x: 52, y: 78)
        annex.addChild(sign)
        let fish = ArtCatalog.sprite("ico_fish", fallback: "arctic_fish")
        fish.size = CGSize(width: 34, height: 34)
        fish.position = sign.position
        fish.color = SKColor(red: 0.95, green: 0.52, blue: 0.18, alpha: 1)
        fish.colorBlendFactor = 0.24
        annex.addChild(fish)
        return annex
    }
}

// MARK: - Ice fishery

/// A compact harvesting spot outside the gate. Its attached smokehouse turns
/// catches into premium meals and sends them directly to the food counter.
final class IceFisheryNode: SKNode {
    init(level: Int) {
        super.init()

        let shadow = SKShapeNode(ellipseOf: CGSize(width: 142, height: 76))
        shadow.fillColor = SKColor(red: 0.07, green: 0.15, blue: 0.22, alpha: 0.22)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 3, y: -4)
        addChild(shadow)

        let rim = SKShapeNode(ellipseOf: CGSize(width: 142, height: 78))
        rim.fillColor = SKColor(red: 0.77, green: 0.90, blue: 0.96, alpha: 0.96)
        rim.strokeColor = SKColor(white: 1, alpha: 0.88)
        rim.lineWidth = 5
        addChild(rim)

        let water = SKShapeNode(ellipseOf: CGSize(width: 112, height: 55))
        water.fillColor = SKColor(red: 0.10, green: 0.42, blue: 0.58, alpha: 0.96)
        water.strokeColor = SKColor(red: 0.42, green: 0.80, blue: 0.91, alpha: 0.82)
        water.lineWidth = 3
        water.zPosition = 1
        addChild(water)

        let ripple = SKShapeNode(ellipseOf: CGSize(width: 52, height: 20))
        ripple.fillColor = .clear
        ripple.strokeColor = SKColor(white: 1, alpha: 0.56)
        ripple.lineWidth = 2
        ripple.zPosition = 2
        addChild(ripple)
        ripple.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 1.55, duration: 1.1),
                            SKAction.fadeOut(withDuration: 1.1)]),
            SKAction.group([SKAction.scale(to: 0.72, duration: 0),
                            SKAction.fadeAlpha(to: 0.7, duration: 0)])
        ])))

        let fish = ArtCatalog.sprite("res_fish_raw", fallback: "arctic_fish")
        fish.size = CGSize(width: 68, height: 68)
        fish.position = CGPoint(x: 4, y: 1)
        fish.zPosition = 3
        fish.texture?.filteringMode = .linear
        addChild(fish)

        // Fish has its own production chain, deliberately separate from the
        // bear-meat kitchen. The little smoker makes that readable at a glance.
        let smokehouse = SKNode()
        smokehouse.position = CGPoint(x: 76, y: -12)
        smokehouse.zPosition = 4
        addChild(smokehouse)

        let smokerBody = SKShapeNode(rectOf: CGSize(width: 42, height: 32), cornerRadius: 5)
        smokerBody.fillColor = SKColor(red: 0.33, green: 0.22, blue: 0.14, alpha: 1)
        smokerBody.strokeColor = SKColor(red: 0.17, green: 0.12, blue: 0.09, alpha: 1)
        smokerBody.lineWidth = 2
        smokehouse.addChild(smokerBody)
        let ember = SKShapeNode(ellipseOf: CGSize(width: 18, height: 8))
        ember.fillColor = SKColor(red: 1.0, green: 0.47, blue: 0.14, alpha: 0.92)
        ember.strokeColor = .clear
        ember.position = CGPoint(x: 0, y: -10)
        smokehouse.addChild(ember)
        let chimney = SKShapeNode(rectOf: CGSize(width: 10, height: 34), cornerRadius: 3)
        chimney.fillColor = SKColor(red: 0.22, green: 0.25, blue: 0.28, alpha: 1)
        chimney.strokeColor = .clear
        chimney.position = CGPoint(x: 11, y: 27)
        smokehouse.addChild(chimney)
        let smoke = SKShapeNode(circleOfRadius: 10)
        smoke.fillColor = SKColor(white: 1, alpha: 0.50)
        smoke.strokeColor = .clear
        smoke.position = CGPoint(x: 13, y: 48)
        smokehouse.addChild(smoke)
        smoke.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.group([SKAction.moveBy(x: 4, y: 16, duration: 1.1),
                            SKAction.fadeOut(withDuration: 1.1),
                            SKAction.scale(to: 1.45, duration: 1.1)]),
            SKAction.group([SKAction.move(to: CGPoint(x: 13, y: 48), duration: 0),
                            SKAction.fadeAlpha(to: 0.50, duration: 0),
                            SKAction.scale(to: 1, duration: 0)])
        ])))

        let sign = SKShapeNode(rectOf: CGSize(width: 105, height: 25), cornerRadius: 7)
        sign.fillColor = SKColor(red: 0.35, green: 0.22, blue: 0.12, alpha: 0.97)
        sign.strokeColor = SKColor(red: 0.72, green: 0.52, blue: 0.29, alpha: 1)
        sign.lineWidth = 2
        sign.position = CGPoint(x: 0, y: 58)
        sign.zPosition = 4
        addChild(sign)
        let label = SKLabelNode(text: "ICE FISHERY")
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 10
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.position = sign.position
        label.zPosition = 5
        addChild(label)

        let processLabel = SKLabelNode(text: "SMOKES & DELIVERS")
        processLabel.fontName = "AvenirNext-Heavy"
        processLabel.fontSize = 6.5
        processLabel.fontColor = SKColor(white: 1, alpha: 0.88)
        processLabel.verticalAlignmentMode = .center
        processLabel.position = CGPoint(x: 0, y: 43)
        processLabel.zPosition = 5
        addChild(processLabel)

        if level > 1 {
            for index in 0..<min(3, level - 1) {
                let basketFish = ArtCatalog.sprite("res_fish_raw", fallback: "arctic_fish")
                basketFish.size = CGSize(width: 31, height: 31)
                basketFish.position = CGPoint(x: -45 + CGFloat(index) * 28, y: -36)
                basketFish.zRotation = CGFloat(index - 1) * 0.12
                basketFish.zPosition = 4
                addChild(basketFish)
            }
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }
}

// MARK: - Aurora beacon

/// A single long-term landmark for the endless frontier. Upgrades intensify
/// the same beacon instead of adding another full cabin to the settlement.
final class AuroraBeaconNode: SKNode {
    init(level: Int) {
        super.init()

        let contact = SKShapeNode(ellipseOf: CGSize(width: 108, height: 22))
        contact.fillColor = SKColor(red: 0.06, green: 0.12, blue: 0.17, alpha: 0.20)
        contact.strokeColor = .clear
        contact.position = CGPoint(x: 0, y: -3)
        addChild(contact)

        for index in 0..<3 {
            let stone = SKShapeNode(rectOf: CGSize(width: 94 - CGFloat(index) * 17,
                                                    height: 25),
                                    cornerRadius: 7)
            stone.fillColor = SKColor(red: 0.31 + CGFloat(index) * 0.04,
                                      green: 0.39 + CGFloat(index) * 0.04,
                                      blue: 0.46 + CGFloat(index) * 0.04,
                                      alpha: 1)
            stone.strokeColor = SKColor(red: 0.16, green: 0.22, blue: 0.28, alpha: 1)
            stone.lineWidth = 2
            stone.position = CGPoint(x: 0, y: 8 + CGFloat(index) * 18)
            stone.zPosition = CGFloat(index) + 1
            addChild(stone)
        }

        let mast = SKShapeNode(rectOf: CGSize(width: 19, height: 114), cornerRadius: 7)
        mast.fillColor = SKColor(red: 0.24, green: 0.31, blue: 0.38, alpha: 1)
        mast.strokeColor = SKColor(red: 0.10, green: 0.17, blue: 0.23, alpha: 1)
        mast.lineWidth = 3
        mast.position = CGPoint(x: 0, y: 99)
        mast.zPosition = 5
        addChild(mast)

        // Soft halo behind the crystal keeps the beacon readable from afar.
        let core = SKShapeNode(circleOfRadius: 22)
        core.fillColor = SKColor(red: 0.24, green: 0.94, blue: 0.92, alpha: 0.42)
        core.strokeColor = .clear
        core.glowWidth = 13 + CGFloat(min(6, max(1, level))) * 2
        core.position = CGPoint(x: 0, y: 164)
        core.zPosition = 7
        addChild(core)

        // The beacon's heart is a real 3D gem (SK3DNode → SceneKit): a
        // slowly spinning low-poly crystal whose facets catch the light.
        // One 3D node in the whole scene keeps the render cost trivial.
        let crystal = SK3DNode(viewportSize: CGSize(width: 72, height: 72))
        crystal.scnScene = AuroraBeaconNode.makeCrystalScene()
        crystal.position = core.position
        crystal.zPosition = 7.5
        addChild(crystal)

        let ringCount = min(4, max(1, level))
        for index in 0..<ringCount {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 65 + CGFloat(index) * 15,
                                                     height: 22 + CGFloat(index) * 5))
            ring.fillColor = .clear
            ring.strokeColor = SKColor(red: 0.30, green: 1.0, blue: 0.92,
                                       alpha: 0.42 - CGFloat(index) * 0.06)
            ring.lineWidth = 3
            ring.position = core.position
            ring.zPosition = 6
            addChild(ring)
            ring.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.group([SKAction.scale(to: 1.26, duration: 1.2 + Double(index) * 0.12),
                                SKAction.fadeAlpha(to: 0.08, duration: 1.2 + Double(index) * 0.12)]),
                SKAction.group([SKAction.scale(to: 0.82, duration: 0),
                                SKAction.fadeAlpha(to: 0.62, duration: 0)])
            ])))
        }

        let beam = SKShapeNode(rectOf: CGSize(width: 25, height: 155), cornerRadius: 12)
        beam.fillColor = SKColor(red: 0.25, green: 0.94, blue: 0.91, alpha: 0.11)
        beam.strokeColor = .clear
        beam.blendMode = .add
        beam.position = CGPoint(x: 0, y: 250)
        beam.zPosition = 4
        addChild(beam)
        beam.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.22, duration: 1.4),
            SKAction.fadeAlpha(to: 0.08, duration: 1.4)
        ])))

        let plate = SKShapeNode(rectOf: CGSize(width: 104, height: 25), cornerRadius: 6)
        plate.fillColor = SKColor(red: 0.18, green: 0.24, blue: 0.29, alpha: 0.97)
        plate.strokeColor = SKColor(red: 0.34, green: 0.87, blue: 0.83, alpha: 0.88)
        plate.lineWidth = 2
        plate.position = CGPoint(x: 0, y: 42)
        plate.zPosition = 8
        addChild(plate)

        let label = SKLabelNode(text: "AURORA BEACON")
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 10
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.position = plate.position
        label.zPosition = 9
        addChild(label)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// A minimal SceneKit scene: an emissive low-poly octahedron (two
    /// four-sided cones) spinning on its axis, one dim omni light for the
    /// facet shading, and a fixed camera.  No assets, transparent backdrop.
    private static func makeCrystalScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 0.10, green: 0.55, blue: 0.60, alpha: 1)
        material.emission.contents = UIColor(red: 0.16, green: 0.78, blue: 0.76, alpha: 1)
        material.specular.contents = UIColor.white
        material.lightingModel = .blinn

        let gem = SCNNode()
        let top = SCNCone(topRadius: 0, bottomRadius: 0.62, height: 0.95)
        top.radialSegmentCount = 4
        top.firstMaterial = material
        let topNode = SCNNode(geometry: top)
        topNode.position = SCNVector3(0, 0.475, 0)
        gem.addChildNode(topNode)
        let bottom = SCNCone(topRadius: 0.62, bottomRadius: 0, height: 0.95)
        bottom.radialSegmentCount = 4
        bottom.firstMaterial = material
        let bottomNode = SCNNode(geometry: bottom)
        bottomNode.position = SCNVector3(0, -0.475, 0)
        gem.addChildNode(bottomNode)
        gem.runAction(SCNAction.repeatForever(
            SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 6)
        ))
        // A slow bob keeps the gem alive even when the spin faces flat-on.
        gem.runAction(SCNAction.repeatForever(SCNAction.sequence([
            SCNAction.moveBy(x: 0, y: 0.12, z: 0, duration: 1.4),
            SCNAction.moveBy(x: 0, y: -0.12, z: 0, duration: 1.4)
        ])))
        scene.rootNode.addChildNode(gem)

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.intensity = 700
        light.position = SCNVector3(1.4, 2.0, 2.2)
        scene.rootNode.addChildNode(light)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 250
        scene.rootNode.addChildNode(ambient)

        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.position = SCNVector3(0, 0, 3.1)
        scene.rootNode.addChildNode(cameraNode)
        return scene
    }
}

// MARK: - Compact status UI

/// A small, reusable callout for a building's activity or nearby goal.
/// It deliberately has a single visual weight, so several stations can use
/// it without turning the camp into a wall of UI.
final class StationStatusNode: SKNode {
    private let titleLabel: SKLabelNode
    private let detailLabel: SKLabelNode
    private let progressTrack: SKShapeNode
    private let progressFill: SKSpriteNode
    private var lastProgress: CGFloat = 0

    init(title: String, status: String = "", accent: SKColor = ArcadeColor.padYellow) {
        titleLabel = SKLabelNode(text: title.uppercased())
        titleLabel.fontName = "AvenirNext-Heavy"
        titleLabel.fontSize = 11
        titleLabel.fontColor = .white
        titleLabel.verticalAlignmentMode = .center
        titleLabel.horizontalAlignmentMode = .left

        detailLabel = SKLabelNode(text: status)
        detailLabel.fontName = "AvenirNext-DemiBold"
        detailLabel.fontSize = 10
        detailLabel.fontColor = ArcadeColor.ice
        detailLabel.verticalAlignmentMode = .center
        detailLabel.horizontalAlignmentMode = .left

        progressTrack = SKShapeNode(rectOf: CGSize(width: 124, height: 6), cornerRadius: 3)
        progressFill = SKSpriteNode(color: accent, size: CGSize(width: 120, height: 4))
        progressFill.anchorPoint = CGPoint(x: 0, y: 0.5)

        super.init()

        let card = SKShapeNode(rectOf: CGSize(width: 144, height: 48), cornerRadius: 13)
        card.fillColor = ArcadeColor.panel.withAlphaComponent(0.92)
        card.strokeColor = SKColor(white: 1, alpha: 0.28)
        card.lineWidth = 1.5
        addChild(ArtCatalog.skin(card, with: "ui_panel_9", size: CGSize(width: 144, height: 48)))

        let accentDot = SKShapeNode(circleOfRadius: 4)
        accentDot.fillColor = accent
        accentDot.strokeColor = .clear
        accentDot.position = CGPoint(x: -58, y: 11)
        addChild(accentDot)

        titleLabel.position = CGPoint(x: -49, y: 11)
        addChild(titleLabel)
        detailLabel.position = CGPoint(x: -58, y: -4)
        addChild(detailLabel)

        progressTrack.fillColor = SKColor(white: 1, alpha: 0.20)
        progressTrack.strokeColor = .clear
        progressTrack.position = CGPoint(x: 0, y: -16)
        addChild(progressTrack)
        progressFill.position = CGPoint(x: -60, y: -16)
        addChild(progressFill)
        clearProgress()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func setStatus(_ status: String) {
        detailLabel.text = status
    }

    /// Updates the prominent line and optional supporting detail together.
    func setGoal(_ goal: String, detail: String = "") {
        titleLabel.text = goal.uppercased()
        detailLabel.text = detail
    }

    func setProgress(_ fraction: CGFloat) {
        let clamped = max(0, min(1, fraction))
        progressTrack.isHidden = false
        progressFill.isHidden = false
        progressFill.xScale = clamped
        if clamped > lastProgress, clamped - lastProgress >= 0.25 {
            run(SKAction.sequence([
                SKAction.scale(to: 1.06, duration: 0.08),
                SKAction.scale(to: 1.0, duration: 0.14)
            ]))
        }
        lastProgress = clamped
    }

    func setProgress(current: Int, total: Int) {
        setProgress(total > 0 ? CGFloat(current) / CGFloat(total) : 0)
    }

    func clearProgress() {
        progressTrack.isHidden = true
        progressFill.isHidden = true
        lastProgress = 0
    }
}

private final class ResourcePillNode: SKNode {
    private let valueLabel: SKLabelNode
    private let icon: SKSpriteNode

    init(imageName: String) {
        valueLabel = SKLabelNode(text: "0")
        valueLabel.fontName = "AvenirNext-Heavy"
        valueLabel.fontSize = 10
        valueLabel.fontColor = .white
        valueLabel.verticalAlignmentMode = .center
        valueLabel.horizontalAlignmentMode = .left

        icon = ArtCatalog.sprite(ArtSpec.hudIconIDs[imageName] ?? imageName, fallback: imageName)

        super.init()

        let card = SKShapeNode(rectOf: CGSize(width: 39, height: 20), cornerRadius: 7)
        card.fillColor = ArcadeColor.panelLight.withAlphaComponent(0.96)
        card.strokeColor = SKColor(white: 1, alpha: 0.18)
        card.lineWidth = 1
        addChild(ArtCatalog.skin(card, with: "ui_pill_9", size: CGSize(width: 39, height: 20)))

        icon.size = Self.iconSize(imageName, square: false)
        icon.position = CGPoint(x: -9, y: 0)
        addChild(icon)

        valueLabel.position = CGPoint(x: 2, y: 0)
        addChild(valueLabel)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    func setValue(_ value: Int) {
        valueLabel.text = compactCash(max(0, value))
    }

    func setIcon(_ imageName: String, square: Bool = false) {
        icon.texture = ArtCatalog.texture(ArtSpec.hudIconIDs[imageName] ?? imageName, fallback: imageName)
        icon.texture?.filteringMode = .linear
        icon.size = Self.iconSize(imageName, square: square)
    }

    /// B's ico_* fill about 75% of a 64-pt cell; 22 pt shows a ~16 pt glyph.
    private static func iconSize(_ imageName: String, square: Bool) -> CGSize {
        if let id = ArtSpec.hudIconIDs[imageName], ArtCatalog.has(id) { return CGSize(width: 22, height: 22) }
        return square ? CGSize(width: 18, height: 18) : CGSize(width: 17, height: 15)
    }
}

// MARK: - Cash HUD

/// Top-left cash, pack, and next-goal presentation. It keeps the money total
/// visually dominant, while optional pack and health rows stay out of the way
/// until a scene has data to put in them.
final class CashHUD: SKNode {
    private let label: SKLabelNode
    private let frontierLabel: SKLabelNode
    private let objectiveTitleLabel: SKLabelNode
    private let objectiveProgressTrack: SKShapeNode
    private let objectiveProgressFill: SKSpriteNode
    private let resourceTray: SKNode
    private let resourceTitleLabel: SKLabelNode
    private let capacityLabel: SKLabelNode
    private let plankPill: ResourcePillNode
    private let rawMeatPill: ResourcePillNode
    private let cookedMealPill: ResourcePillNode
    private let healthTray: SKNode
    private let healthLabel: SKLabelNode
    private let healthFill: SKSpriteNode
    private var shownValue: Int
    private var targetValue: Int
    private var resourcesAreVisible = false

    override init() {
        // GameScene anchors this node using the centre of the original wide
        // cards. Keep the compact cards shifted left so their leading edge
        // remains in the same safe top-left margin on portrait iPhones.
        let cardCenterX: CGFloat = -27

        shownValue = Economy.shared.money
        targetValue = shownValue

        label = SKLabelNode(text: "$\(compactCash(shownValue))")
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 20
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .left

        frontierLabel = SKLabelNode(text: Economy.shared.frontierStatus)
        frontierLabel.fontName = "AvenirNext-Heavy"
        frontierLabel.fontSize = 8
        frontierLabel.fontColor = .white
        frontierLabel.verticalAlignmentMode = .center
        frontierLabel.horizontalAlignmentMode = .left

        objectiveTitleLabel = SKLabelNode(text: "NEXT OBJECTIVE")
        objectiveTitleLabel.fontName = "AvenirNext-DemiBold"
        objectiveTitleLabel.fontSize = 7
        objectiveTitleLabel.fontColor = ArcadeColor.ice.withAlphaComponent(0.86)
        objectiveTitleLabel.verticalAlignmentMode = .center
        objectiveTitleLabel.horizontalAlignmentMode = .left

        objectiveProgressTrack = SKShapeNode(rectOf: CGSize(width: 102, height: 3), cornerRadius: 1.5)
        objectiveProgressFill = SKSpriteNode(color: ArcadeColor.padYellow, size: CGSize(width: 98, height: 2))
        objectiveProgressFill.anchorPoint = CGPoint(x: 0, y: 0.5)

        resourceTray = SKNode()
        resourceTitleLabel = SKLabelNode(text: "PACK")
        resourceTitleLabel.fontName = "AvenirNext-Heavy"
        resourceTitleLabel.fontSize = 7
        resourceTitleLabel.fontColor = ArcadeColor.ice.withAlphaComponent(0.88)
        resourceTitleLabel.verticalAlignmentMode = .center
        resourceTitleLabel.horizontalAlignmentMode = .left

        capacityLabel = SKLabelNode(text: "")
        capacityLabel.fontName = "AvenirNext-Heavy"
        capacityLabel.fontSize = 7
        capacityLabel.fontColor = ArcadeColor.ice
        capacityLabel.verticalAlignmentMode = .center
        capacityLabel.horizontalAlignmentMode = .right

        plankPill = ResourcePillNode(imageName: "wood_bundle")
        rawMeatPill = ResourcePillNode(imageName: "meat_raw")
        cookedMealPill = ResourcePillNode(imageName: "meat_cooked")

        healthTray = SKNode()
        healthLabel = SKLabelNode(text: "HEALTH")
        healthLabel.fontName = "AvenirNext-Heavy"
        healthLabel.fontSize = 7
        healthLabel.fontColor = .white
        healthLabel.verticalAlignmentMode = .center
        healthLabel.horizontalAlignmentMode = .left
        healthFill = SKSpriteNode(color: ArcadeColor.bill, size: CGSize(width: 58, height: 4))
        healthFill.anchorPoint = CGPoint(x: 0, y: 0.5)

        super.init()

        let cashCard = SKShapeNode(rectOf: CGSize(width: 130, height: 38), cornerRadius: 13)
        cashCard.fillColor = ArcadeColor.panel.withAlphaComponent(0.96)
        cashCard.strokeColor = SKColor(white: 1, alpha: 0.36)
        cashCard.lineWidth = 1
        cashCard.position.x = cardCenterX
        addChild(ArtCatalog.skin(cashCard, with: "ui_pill_9", size: CGSize(width: 130, height: 38)))

        let cashKicker = SKLabelNode(text: "CASH")
        cashKicker.fontName = "AvenirNext-Heavy"
        cashKicker.fontSize = 7
        cashKicker.fontColor = ArcadeColor.ice.withAlphaComponent(0.85)
        cashKicker.verticalAlignmentMode = .center
        cashKicker.horizontalAlignmentMode = .left
        cashKicker.position = CGPoint(x: cardCenterX - 36, y: 10)
        addChild(cashKicker)

        let bill: SKNode
        if ArtCatalog.has("ico_cash") {
            let cashIcon = ArtCatalog.sprite("ico_cash", fallback: "ico_cash")
            cashIcon.size = CGSize(width: 26, height: 26)
            bill = cashIcon
        } else {
            bill = makeBillNode()
            bill.setScale(0.55)
        }
        bill.position = CGPoint(x: cardCenterX - 50, y: -4)
        addChild(bill)

        label.position = CGPoint(x: cardCenterX - 36, y: -5)
        addChild(label)

        let objectiveCard = SKShapeNode(rectOf: CGSize(width: 130, height: 30), cornerRadius: 10)
        objectiveCard.fillColor = ArcadeColor.panel.withAlphaComponent(0.91)
        objectiveCard.strokeColor = SKColor(white: 1, alpha: 0.20)
        objectiveCard.lineWidth = 1
        objectiveCard.position = CGPoint(x: cardCenterX, y: -36)
        addChild(ArtCatalog.skin(objectiveCard, with: "ui_pill_9", size: CGSize(width: 130, height: 30)))

        let objectiveDot = SKShapeNode(circleOfRadius: 2.5)
        objectiveDot.fillColor = ArcadeColor.padYellow
        objectiveDot.strokeColor = .clear
        objectiveDot.position = CGPoint(x: cardCenterX - 55, y: -30)
        addChild(objectiveDot)

        objectiveTitleLabel.position = CGPoint(x: cardCenterX - 48, y: -30)
        addChild(objectiveTitleLabel)
        frontierLabel.position = CGPoint(x: cardCenterX - 55, y: -40)
        addChild(frontierLabel)

        objectiveProgressTrack.fillColor = SKColor(white: 1, alpha: 0.18)
        objectiveProgressTrack.strokeColor = .clear
        objectiveProgressTrack.position = CGPoint(x: cardCenterX + 4, y: -48)
        addChild(objectiveProgressTrack)
        objectiveProgressFill.position = CGPoint(x: cardCenterX - 45, y: -48)
        addChild(objectiveProgressFill)
        clearObjectiveProgress()

        let resourcesCard = SKShapeNode(rectOf: CGSize(width: 130, height: 30), cornerRadius: 10)
        resourcesCard.fillColor = ArcadeColor.panel.withAlphaComponent(0.91)
        resourcesCard.strokeColor = SKColor(white: 1, alpha: 0.20)
        resourcesCard.lineWidth = 1
        resourceTray.addChild(ArtCatalog.skin(resourcesCard, with: "ui_pill_9", size: CGSize(width: 130, height: 30)))
        resourceTitleLabel.position = CGPoint(x: -55, y: 9)
        resourceTray.addChild(resourceTitleLabel)
        capacityLabel.position = CGPoint(x: 55, y: 9)
        resourceTray.addChild(capacityLabel)
        plankPill.position = CGPoint(x: -42, y: -5)
        rawMeatPill.position = CGPoint(x: 0, y: -5)
        cookedMealPill.position = CGPoint(x: 42, y: -5)
        resourceTray.addChild(plankPill)
        resourceTray.addChild(rawMeatPill)
        resourceTray.addChild(cookedMealPill)
        resourceTray.position = CGPoint(x: cardCenterX, y: -71)
        resourceTray.isHidden = true
        addChild(resourceTray)

        let healthCard = SKShapeNode(rectOf: CGSize(width: 130, height: 18), cornerRadius: 9)
        healthCard.fillColor = ArcadeColor.panel.withAlphaComponent(0.91)
        healthCard.strokeColor = SKColor(white: 1, alpha: 0.20)
        healthCard.lineWidth = 1
        healthTray.addChild(ArtCatalog.skin(healthCard, with: "ui_pill_9", size: CGSize(width: 130, height: 18)))
        healthLabel.position = CGPoint(x: -56, y: 0)
        healthTray.addChild(healthLabel)

        let healthTrack = SKShapeNode(rectOf: CGSize(width: 62, height: 8), cornerRadius: 4)
        healthTrack.fillColor = SKColor(white: 1, alpha: 0.18)
        healthTrack.strokeColor = .clear
        healthTrack.position = CGPoint(x: 27, y: 0)
        healthTray.addChild(healthTrack)
        healthFill.position = CGPoint(x: -2, y: 0)
        healthTray.addChild(healthFill)
        healthTray.position = CGPoint(x: cardCenterX, y: -96)
        healthTray.isHidden = true
        addChild(healthTray)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    /// Compact HUD name used by newer callers.
    func setCash(_ value: Int) {
        targetValue = max(0, value)
    }

    /// Compatibility entry point used by the current game scene.
    func setMoney(_ value: Int) {
        setCash(value)
    }

    /// Compatibility entry point for the existing Frontier label.
    func setFrontier(_ status: String) {
        objectiveTitleLabel.text = "NEXT OBJECTIVE"
        frontierLabel.text = status
        clearObjectiveProgress()
    }

    /// Replaces the small goal line with a named, optionally measurable goal.
    /// Pass `progress` in the 0...1 range when the goal is fundable or timed.
    func setObjective(title: String, detail: String = "", progress: CGFloat? = nil) {
        objectiveTitleLabel.text = title.uppercased()
        frontierLabel.text = detail.isEmpty ? "IN PROGRESS" : detail
        if let progress {
            setObjectiveProgress(progress)
        } else {
            clearObjectiveProgress()
        }
    }

    /// Shows the three carried resource types. The row is hidden until this
    /// method is called, keeping the HUD lean for scenes without inventory.
    func setResources(planks: Int, rawMeat: Int, cookedMeals: Int,
                      rawFish: Int = 0, cookedFish: Int = 0,
                      capacity: Int? = nil) {
        let safePlanks = max(0, planks)
        let safeRawFish = max(0, rawFish)
        let safeCookedFish = max(0, cookedFish)
        let safeRawMeat = max(0, rawMeat) + safeRawFish
        let safeCookedMeals = max(0, cookedMeals) + safeCookedFish
        plankPill.setValue(safePlanks)
        rawMeatPill.setValue(safeRawMeat)
        cookedMealPill.setValue(safeCookedMeals)
        rawMeatPill.setIcon(safeRawFish > 0 ? "arctic_fish" : "meat_raw",
                            square: safeRawFish > 0)
        cookedMealPill.setIcon(safeCookedFish > 0 ? "arctic_fish" : "meat_cooked",
                               square: safeCookedFish > 0)

        let total = safePlanks + safeRawMeat + safeCookedMeals
        if let capacity {
            capacityLabel.text = "\(total)/\(max(0, capacity))"
        } else {
            capacityLabel.text = ""
        }

        if !resourcesAreVisible {
            resourcesAreVisible = true
            resourceTray.isHidden = false
            resourceTray.alpha = 0
            resourceTray.run(SKAction.fadeIn(withDuration: 0.16))
        }
    }

    func hideResources() {
        resourcesAreVisible = false
        resourceTray.removeAllActions()
        resourceTray.isHidden = true
    }

    /// Optional generic health/heat bar for a player, furnace, or settlement.
    func setHealth(current: Int, maximum: Int) {
        let safeMaximum = max(1, maximum)
        let safeCurrent = max(0, min(safeMaximum, current))
        let fraction = CGFloat(safeCurrent) / CGFloat(safeMaximum)
        healthLabel.text = "HP \(safeCurrent)/\(safeMaximum)"
        healthFill.color = fraction > 0.45 ? ArcadeColor.bill : (fraction > 0.22 ? ArcadeColor.padYellow : ArcadeColor.warning)
        healthFill.xScale = fraction
        healthTray.isHidden = false
    }

    func hideHealth() {
        healthTray.isHidden = true
    }

    /// Rolls the displayed number toward the real value.
    func update(dt: TimeInterval) {
        guard shownValue != targetValue else { return }
        let delta = targetValue - shownValue
        let stepSize = max(1, abs(delta) / 8)
        shownValue += delta > 0 ? stepSize : -stepSize
        if abs(targetValue - shownValue) < stepSize { shownValue = targetValue }
        label.text = "$\(compactCash(shownValue))"
    }

    func pop() {
        removeAllActions()
        setScale(1)
        run(SKAction.sequence([
            SKAction.scale(to: 1.10, duration: 0.07),
            SKAction.scale(to: 1.0, duration: 0.12)
        ]))
    }

    private func setObjectiveProgress(_ progress: CGFloat) {
        let fraction = max(0, min(1, progress))
        objectiveProgressTrack.isHidden = false
        objectiveProgressFill.isHidden = false
        objectiveProgressFill.xScale = fraction
    }

    private func clearObjectiveProgress() {
        objectiveProgressTrack.isHidden = true
        objectiveProgressFill.isHidden = true
    }
}
