//
//  GameState.swift
//  whiteout Idle
//
//  The camp economy and its deliberately paced unlock path. A fresh camp
//  starts with one worker; every new station, worker, automation, and land
//  expansion is bought with coins the player earns in the world.
//

import Foundation

extension Notification.Name {
    static let gameStateDidChange = Notification.Name("whiteoutIdle.gameStateDidChange")
}

struct CampUnlockOffer {
    let title: String
    let subtitle: String
    let cost: Int
}

final class GameState {
    static let shared = GameState()

    // MARK: - Public state

    private(set) var resources: [ResourceType: Int] = [
        .wood: 10,
        .meatRaw: 0,
        .meatCooked: 0,
        .coal: 0,
        .coins: 0,
        .gems: 0
    ]

    /// Buildings are seeded once so an unlocked structure can be placed
    /// cleanly; `visibleBuildings` decides which ones exist in the camp.
    private(set) var buildings: [UUID: BuildingInstance] = [:]
    private(set) var furnaceHeat: Double = 0.72
    private(set) var lastSavedAt: Date = Date()

    /// Each step is a paid, visible camp decision. It intentionally never
    /// advances because of elapsed time or a hidden resource threshold.
    private(set) var campaignStep: Int = 0

    var hasShownWelcome: Bool = false

    // MARK: - Progression

    private static let unlockPath: [CampUnlockOffer] = [
        CampUnlockOffer(title: "BUILD HUNTER HUT", subtitle: "Unlock a place for the chief's food runs.", cost: 35),
        CampUnlockOffer(title: "RECRUIT HUNTER", subtitle: "Worker #2 begins hunting automatically.", cost: 55),
        CampUnlockOffer(title: "OPEN NEW LAND", subtitle: "Push the fence outward and reveal more wilderness.", cost: 80),
        CampUnlockOffer(title: "BUILD COOKHOUSE", subtitle: "Turn raw meat into cooked meals.", cost: 110),
        CampUnlockOffer(title: "AUTOMATE COOKHOUSE", subtitle: "Worker #3 keeps the cookhouse running.", cost: 140),
        CampUnlockOffer(title: "OPEN COAL MINE", subtitle: "Unlock a new fuel source on the frontier.", cost: 180),
        CampUnlockOffer(title: "RECRUIT MINER", subtitle: "Worker #4 automates coal production.", cost: 220),
        CampUnlockOffer(title: "FRONTIER EXPANSION", subtitle: "Open the camp into the endless snowfield.", cost: 280)
    ]

    var nextUnlock: CampUnlockOffer? {
        guard campaignStep < Self.unlockPath.count else { return nil }
        return Self.unlockPath[campaignStep]
    }

    var totalWorkers: Int {
        switch campaignStep {
        case 0...1: return 1
        case 2...4: return 2
        case 5...6: return 3
        default: return 4
        }
    }

    var landTier: Int {
        if campaignStep >= 8 { return 3 }
        if campaignStep >= 3 { return 2 }
        return 1
    }

    func isUnlocked(_ type: BuildingType) -> Bool {
        switch type {
        case .furnace, .cabin, .lumberMill: return true
        case .huntersHut: return campaignStep >= 1
        case .cookhouse: return campaignStep >= 4
        case .coalMine: return campaignStep >= 6
        }
    }

    func isAutomated(_ type: BuildingType) -> Bool {
        switch type {
        case .lumberMill: return true
        case .huntersHut: return campaignStep >= 2
        case .cookhouse: return campaignStep >= 5
        case .coalMine: return campaignStep >= 7
        case .furnace, .cabin: return false
        }
    }

    var visibleBuildings: [BuildingInstance] {
        buildings.values.filter { isUnlocked($0.type) }
    }

    /// Kept for UI compatibility. Worker count is intentionally a hard cap,
    /// rather than the sum of every building's theoretical slots.
    var totalWorkerSlots: Int { totalWorkers }

    var nextObjective: String {
        if furnaceHeat < 0.25 { return "STOKE THE FIRE" }
        if let offer = nextUnlock {
            let compact = offer.title
                .replacingOccurrences(of: "BUILD ", with: "")
                .replacingOccurrences(of: "OPEN ", with: "")
                .replacingOccurrences(of: "AUTOMATE ", with: "AUTO ")
                .replacingOccurrences(of: "RECRUIT ", with: "HIRE ")
            return "NEXT: \(compact) • $\(offer.cost)"
        }
        return "CAMP ESTABLISHED"
    }

    // MARK: - Economy events

    struct ProductionEvent {
        let buildingId: UUID
        let buildingType: BuildingType
        let resource: ResourceType
        let amount: Int
        let coins: Int
    }

    struct FurnaceFuel {
        let resource: ResourceType
        let amount: Int
        let heat: Double

        var label: String {
            switch resource {
            case .coal: return "1 coal"
            case .wood: return "2 wood"
            case .meatCooked: return "1 cooked meal"
            default: return "fuel"
            }
        }
    }

    struct HuntReward {
        let meat: Int
        let coins: Int
    }

    private var furnaceLevel: Int {
        buildings.values.first(where: { $0.type == .furnace })?.level ?? 1
    }

    var potentialWarmthOutputBonusPercent: Int {
        12 + max(0, furnaceLevel - 1) * 4
    }

    var warmthOutputBonusPercent: Int {
        furnaceHeat > 0.75 ? potentialWarmthOutputBonusPercent : 0
    }

    // MARK: - Init and layout

    private init() {
        load()
        if buildings.isEmpty {
            seedInitialLayout()
        } else {
            applyCampLayout()
        }
        save()
    }

    private func seedInitialLayout() {
        for type in BuildingType.allCases {
            let building = BuildingInstance(type: type, level: 1, position: campPosition(for: type))
            buildings[building.id] = building
        }
    }

    private func applyCampLayout() {
        for (id, original) in buildings {
            var building = original
            building.position = campPosition(for: building.type)
            buildings[id] = building
        }
    }

    private func campPosition(for type: BuildingType) -> CGPoint {
        switch type {
        case .furnace: return CGPoint(x: 10, y: 105)
        case .cabin: return CGPoint(x: -220, y: 135)
        case .huntersHut: return CGPoint(x: -255, y: -125)
        case .lumberMill: return CGPoint(x: 235, y: -140)
        case .cookhouse: return CGPoint(x: -18, y: -210)
        case .coalMine: return CGPoint(x: 270, y: 85)
        }
    }

    // MARK: - Paid camp expansion

    /// Spends earned coins on exactly one visible next step. Returning the
    /// offer lets the scene show a clear confirmation instead of silently
    /// changing the camp.
    @discardableResult
    func purchaseNextUnlock() -> CampUnlockOffer? {
        guard let offer = nextUnlock, spend(.coins, amount: offer.cost) else { return nil }
        campaignStep += 1
        notify()
        return offer
    }

    /// The chief's manual expedition. Meat is the main return; the small coin
    /// reward represents valuables/supplies found beyond the gate and keeps
    /// active play meaningfully connected to camp upgrades.
    func completeChiefHunt() -> HuntReward {
        let reward = HuntReward(meat: 4, coins: 4)
        resources[.meatRaw, default: 0] += reward.meat
        resources[.coins, default: 0] += reward.coins
        notify()
        return reward
    }

    // MARK: - Common mutations

    func addResource(_ type: ResourceType, amount: Int) {
        resources[type, default: 0] += amount
        notify()
    }

    func canAfford(_ type: ResourceType, amount: Int) -> Bool {
        (resources[type] ?? 0) >= amount
    }

    func spend(_ type: ResourceType, amount: Int) -> Bool {
        guard canAfford(type, amount: amount) else { return false }
        resources[type, default: 0] -= amount
        notify()
        return true
    }

    func upgradeBuilding(id: UUID) -> BuildingInstance? {
        guard var building = buildings[id], isUnlocked(building.type) else { return nil }
        let nextLevel = building.level + 1
        let cost = building.type.upgradeCost(toLevel: nextLevel)
        guard spend(.coins, amount: cost) else { return nil }
        building.level = nextLevel
        buildings[id] = building
        notify()
        return building
    }

    // MARK: - Production

    func tick(elapsed: TimeInterval) -> [ProductionEvent] {
        let productionMultiplier: Double
        if furnaceHeat < 0.15 {
            productionMultiplier = 0.45
        } else if furnaceHeat > 0.75 {
            productionMultiplier = 1.0 + Double(warmthOutputBonusPercent) / 100.0
        } else {
            productionMultiplier = 1.0
        }

        var events: [ProductionEvent] = []
        for (id, original) in buildings {
            guard isAutomated(original.type),
                  let (resource, amount) = original.type.production(atLevel: original.level) else { continue }
            let cycle = original.type.cycleSeconds(atLevel: original.level)
            guard cycle > 0 else { continue }

            var building = original
            building.progress += elapsed / cycle * productionMultiplier
            while building.progress >= 1.0 {
                if let (input, inputAmount) = original.type.inputRequirement(atLevel: original.level),
                   (resources[input] ?? 0) < inputAmount {
                    building.progress = 0.99
                    break
                }
                building.progress -= 1.0
                if let (input, inputAmount) = original.type.inputRequirement(atLevel: original.level) {
                    resources[input, default: 0] -= inputAmount
                }
                resources[resource, default: 0] += amount
                let coinReward = max(1, amount)
                resources[.coins, default: 0] += coinReward
                events.append(ProductionEvent(buildingId: id, buildingType: original.type,
                                              resource: resource, amount: amount, coins: coinReward))
            }
            buildings[id] = building
        }

        let decayMultiplier = max(0.55, 1.0 - Double(furnaceLevel - 1) * 0.08)
        furnaceHeat = max(0, furnaceHeat - elapsed * 0.01 * decayMultiplier)
        if !events.isEmpty { notify() }
        return events
    }

    var availableFurnaceFuel: FurnaceFuel? {
        if (resources[.coal] ?? 0) >= 1 { return FurnaceFuel(resource: .coal, amount: 1, heat: 0.42) }
        if (resources[.wood] ?? 0) >= 2 { return FurnaceFuel(resource: .wood, amount: 2, heat: 0.24) }
        if (resources[.meatCooked] ?? 0) >= 1 { return FurnaceFuel(resource: .meatCooked, amount: 1, heat: 0.14) }
        return nil
    }

    @discardableResult
    func feedFurnace() -> FurnaceFuel? {
        guard let fuel = availableFurnaceFuel else { return nil }
        resources[fuel.resource, default: 0] -= fuel.amount
        let feedBonus = 1.0 + Double(max(0, furnaceLevel - 1)) * 0.06
        furnaceHeat = min(1.0, furnaceHeat + fuel.heat * feedBonus)
        notify()
        return fuel
    }

    // MARK: - Offline earnings

    struct OfflineEarnings {
        let duration: TimeInterval
        let wood: Int
        let meat: Int
        let coins: Int
    }

    func claimOfflineEarnings() -> OfflineEarnings? {
        let elapsed = Date().timeIntervalSince(lastSavedAt)
        guard elapsed > 30 else { return nil }
        let capped = min(elapsed, 8 * 3600)

        func rate(for type: BuildingType) -> Double {
            guard isAutomated(type),
                  let building = buildings.values.first(where: { $0.type == type }),
                  let (_, amount) = type.production(atLevel: building.level) else { return 0 }
            return Double(amount) / type.cycleSeconds(atLevel: building.level)
        }

        let wood = Int(rate(for: .lumberMill) * 0.5 * capped)
        let meat = Int(rate(for: .huntersHut) * 0.5 * capped)
        let coins = max(1, Int(Double(wood + meat) * 0.5))
        resources[.wood, default: 0] += wood
        resources[.meatRaw, default: 0] += meat
        resources[.coins, default: 0] += coins
        return OfflineEarnings(duration: capped, wood: wood, meat: meat, coins: coins)
    }

    // MARK: - Save / load

    func save() {
        lastSavedAt = Date()
        SaveManager.save(state: self)
    }

    private func load() {
        guard let snapshot = SaveManager.load() else { return }
        resources = snapshot.resources
        buildings = snapshot.buildings
        furnaceHeat = snapshot.furnaceHeat
        lastSavedAt = snapshot.lastSavedAt
        campaignStep = min(max(snapshot.campaignStep, 0), Self.unlockPath.count)
    }

    private func notify() {
        NotificationCenter.default.post(name: .gameStateDidChange, object: self)
    }
}

struct BuildingInstance: Codable, Equatable {
    let id: UUID
    let type: BuildingType
    var level: Int
    var position: CGPoint
    var progress: Double = 0

    var workerSlots: Int { min(level, 3) }

    init(type: BuildingType, level: Int, position: CGPoint) {
        self.id = UUID()
        self.type = type
        self.level = level
        self.position = position
    }
}
