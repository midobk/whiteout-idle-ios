//
//  ArcadeState.swift
//  whiteout Idle
//
//  Persistent economy and the long-running frontier progression. The first
//  eight pads teach the ad-inspired loop; Frontier projects deliberately keep
//  generating after the Grand Cabin so the camp has no artificial endpoint.
//

import CoreGraphics
import Foundation

enum CarryKind {
    case plank
    case rawMeat
    case cookedMeat
    case rawFish
    case cookedFish

    var stackHeight: CGFloat {
        switch self {
        case .plank: return 13
        case .rawMeat, .cookedMeat, .rawFish, .cookedFish: return 20
        }
    }

    var cookedVersion: CarryKind? {
        switch self {
        case .rawMeat: return .cookedMeat
        case .rawFish: return .cookedFish
        default: return nil
        }
    }

    var isCookedFood: Bool {
        self == .cookedMeat || self == .cookedFish
    }
}

/// The repeatable, meaningful upgrades unlocked after the tutorial camp.
/// Each cycle grows the camp and improves a different part of the loop.
/// A repeatable frontier investment. The original six projects remain a
/// stable legacy cycle; newer chapters add the three focused combat/worker
/// upgrades below without changing already-saved project indices.
enum FrontierProject: CaseIterable, Equatable, Hashable {
    case lumberDepot
    case huntersLodge
    case fieldKitchen
    case supplyDepot
    case lumberCrew
    case weaponForge
    case workerPacks
    case hunterPatrol
    case counterRacks
    case waitingShelter
    case townCrier
    case iceFishery
    case secondCounter
    case secondServer
    case auroraBeacon
    case openFrontier

    var title: String {
        switch self {
        case .lumberDepot: return "LUMBER DEPOT"
        case .huntersLodge: return "HUNTER LODGE"
        case .fieldKitchen: return "FIELD KITCHEN"
        case .supplyDepot: return "SUPPLY DEPOT"
        case .lumberCrew: return "LUMBER CREW"
        case .weaponForge: return "WEAPON FORGE"
        case .workerPacks: return "LUMBER PACKS"
        case .hunterPatrol: return "HUNTER PATROL"
        case .counterRacks: return "COUNTER RACKS"
        case .waitingShelter: return "WAITING SHELTER"
        case .townCrier: return "HEATED TRAIL"
        case .iceFishery: return "ICE FISHERY"
        case .secondCounter: return "SERVICE ANNEX"
        case .secondServer: return "SERVICE CREW"
        case .auroraBeacon: return "AURORA BEACON"
        case .openFrontier: return "OPEN FRONTIER"
        }
    }

    var basePrice: Int {
        switch self {
        case .lumberDepot: return 900
        case .huntersLodge: return 1_150
        case .fieldKitchen: return 1_450
        case .supplyDepot: return 1_800
        case .lumberCrew: return 2_250
        case .weaponForge: return 2_650
        case .workerPacks: return 2_250
        case .hunterPatrol: return 3_150
        case .counterRacks: return 1_650
        case .waitingShelter: return 2_200
        case .townCrier: return 1_950
        case .iceFishery: return 3_250
        case .secondCounter: return 2_800
        case .secondServer: return 3_600
        case .auroraBeacon: return 4_800
        case .openFrontier: return 2_800
        }
    }

    var benefit: String {
        switch self {
        case .lumberDepot: return "Planks sell for more."
        case .huntersLodge: return "More bears and bigger hunting rewards."
        case .fieldKitchen: return "Meals cook faster and sell for more."
        case .supplyDepot: return "Backpack capacity increased."
        case .lumberCrew: return "A new lumberjack works automatically."
        case .weaponForge: return "Weapon damage increased."
        case .workerPacks: return "Lumberjacks carry more planks."
        case .hunterPatrol: return "Hunters hunt faster and hit harder."
        case .counterRacks: return "Each counter holds more cooked food."
        case .waitingShelter: return "The settlement can support a longer line."
        case .townCrier: return "Hungry customers arrive faster."
        case .iceFishery: return "Smoke premium arctic fish straight to the counter."
        case .secondCounter: return "A second counter doubles service potential."
        case .secondServer: return "The second counter serves automatically."
        case .auroraBeacon: return "Restores the beacon and unlocks regional expeditions."
        case .openFrontier: return "The fence moves out and new land opens."
        }
    }

    var spriteName: String {
        switch self {
        case .lumberDepot: return "lumber_mill"
        case .huntersLodge: return "hunters_hut"
        case .fieldKitchen: return "cookhouse"
        case .hunterPatrol: return "hunters_hut"
        case .weaponForge: return "lumber_mill"
        case .iceFishery: return "hunters_hut"
        case .counterRacks, .waitingShelter, .townCrier, .secondCounter,
             .secondServer, .auroraBeacon, .supplyDepot, .lumberCrew, .workerPacks,
             .openFrontier: return "cabin"
        }
    }

    var upgradeKind: FrontierUpgradeKind? {
        switch self {
        case .weaponForge: return .weapon
        case .workerPacks: return .workerCarry
        case .hunterPatrol: return .huntingAutomation
        case .counterRacks, .waitingShelter, .townCrier, .iceFishery,
             .secondCounter, .secondServer, .auroraBeacon: return nil
        default: return nil
        }
    }

    var isServiceProject: Bool {
        switch self {
        case .counterRacks, .waitingShelter, .townCrier, .iceFishery,
             .secondCounter, .secondServer, .auroraBeacon:
            return true
        default:
            return false
        }
    }
}

enum FrontierUpgradeKind: Equatable {
    case weapon
    case workerCarry
    case huntingAutomation
}

/// Regions rotate forever, while each chapter continues to increase its
/// difficulty and rewards at a gentler late-game rate.
enum FrontierRegion: CaseIterable, Equatable {
    case frostwood
    case icefallPass
    case auroraBasin
    case whiteoutRidge
    case glacialCrown
    case polarNight

    var title: String {
        switch self {
        case .frostwood: return "FROSTWOOD"
        case .icefallPass: return "ICEFALL PASS"
        case .auroraBasin: return "AURORA BASIN"
        case .whiteoutRidge: return "WHITEOUT RIDGE"
        case .glacialCrown: return "GLACIAL CROWN"
        case .polarNight: return "POLAR NIGHT"
        }
    }

    /// Stable string ID used for expedition persistence.  Never persist an
    /// enum ordinal, title, or hashValue: section 5.2 of the implementation
    /// plan requires a permanent string identity so a force-quit save still
    /// resolves the same region on relaunch.
    var id: String {
        switch self {
        case .frostwood: return "frostwood"
        case .icefallPass: return "icefall_pass"
        case .auroraBasin: return "aurora_basin"
        case .whiteoutRidge: return "whiteout_ridge"
        case .glacialCrown: return "glacial_crown"
        case .polarNight: return "polar_night"
        }
    }

    /// Look up a region by its stable string ID.  Returns nil for unknown
    /// IDs so callers can fall back to a safe default.
    static func from(id: String) -> FrontierRegion? {
        switch id {
        case "frostwood": return .frostwood
        case "icefall_pass": return .icefallPass
        case "aurora_basin": return .auroraBasin
        case "whiteout_ridge": return .whiteoutRidge
        case "glacial_crown": return .glacialCrown
        case "polar_night": return .polarNight
        default: return nil
        }
    }
}

/// A deterministic chapter descriptor that UI and gameplay can share.
struct RegionalChapter: Equatable {
    let number: Int
    let region: FrontierRegion
    let projectCount: Int
    let priceMultiplier: Double
    let workerIncomeMultiplier: Double
    let bearHealthMultiplier: Double
    let playerHealthBonus: Int

    var title: String { "\(region.title) • CHAPTER \(number)" }
}

struct WeaponUpgradeOffer: Equatable {
    let currentLevel: Int
    let nextLevel: Int
    let cost: Int
    let currentDamage: Int
    let nextDamage: Int
    let isCurrentFrontierProject: Bool
}

struct WorkerCarryUpgradeOffer: Equatable {
    let currentLevel: Int
    let nextLevel: Int
    let cost: Int
    let currentCapacity: Int
    let nextCapacity: Int
    let isCurrentFrontierProject: Bool
}

struct HuntingAutomationStats: Equatable {
    let count: Int
    let isUnlocked: Bool
    let interval: TimeInterval
    let attackDamage: Int
    let bounty: Int
    let meatPerCycle: Int
}

/// Saved progress toward the finale of an advanced regional chapter. The
/// three requirements deliberately exercise hunting, service, and automation
/// so the late game cannot collapse into standing on purchase pads.
struct FrontierTrialProgress: Equatable {
    let bears: Int
    let bearTarget: Int
    let meals: Int
    let mealTarget: Int
    let lumberShipments: Int
    let lumberTarget: Int

    var isReady: Bool {
        bears >= bearTarget && meals >= mealTarget && lumberShipments >= lumberTarget
    }
}

/// One paid station on the camp floor. Pads appear one at a time, in order.
struct BuildStep {
    let key: String
    let title: String
    let price: Int
    let position: CGPoint
    let frontierProject: FrontierProject?
    let frontierLevel: Int
    let regionalChapter: RegionalChapter?
    let chapterProjectNumber: Int
    let chapterProjectCount: Int

    init(key: String, title: String, price: Int, position: CGPoint,
         frontierProject: FrontierProject? = nil, frontierLevel: Int = 0,
         regionalChapter: RegionalChapter? = nil,
         chapterProjectNumber: Int = 0, chapterProjectCount: Int = 0) {
        self.key = key
        self.title = title
        self.price = price
        self.position = position
        self.frontierProject = frontierProject
        self.frontierLevel = frontierLevel
        self.regionalChapter = regionalChapter
        self.chapterProjectNumber = chapterProjectNumber
        self.chapterProjectCount = chapterProjectCount
    }
}

enum Tuning {
    static let chiefSpeed: CGFloat = 205
    static let helperSpeed: CGFloat = 95
    static let baseCapacity = 8
    static let baseWorkerCarryCapacity = 4
    static let workerCarryCapacityPerUpgrade = 2
    /// Extra planks per lumberjack trip once the camp buys Bigger Pack.
    static let biggerPackWorkerBonus = 4
    /// Seconds between Tuk's hunts after Expand camp, before Hunter Patrol
    /// (whose first level hunts every 13.9 s).
    static let campHunterInterval: TimeInterval = 18
    static let plankValue = 2
    static let mealValue = 10
    static let bearBounty = 6
    static let chopInterval: TimeInterval = 0.36
    static let treeHits = 3
    /// Phase 3.3 experiment, off until playtests pick a curve. The
    /// front-loaded mill pays double for two hours, less after, and the same
    /// total over a full shift. Debug builds can try it with `-offlineFront`.
    static let frontLoadedOffline = false
    static let cookSeconds: TimeInterval = 3.2
    static let cookSlots = 4
    static let cookedPileMax = 6
    static let baseCounterCapacity = 10
    static let baseQueueSlots = 5
    static let fishValue = 22
    static let bearHP = 5
    static let baseWeaponDamage = 1
    static let weaponDamagePerUpgrade = 1
    static let basePlayerMaxHealth = 10
    static let playerHealthPerChapter = 2
    static let baseBearAttackDamage = 1
    static let bearMeatDrop = 3
    static let bearRespawn: TimeInterval = 14
    static let villagerSpawnEvery: TimeInterval = 7.5

    /// The bottom edge remains stable so learned movement through the gate
    /// still works as the frontier expands outward and northward.
    static func campRect(tier: Int) -> CGRect {
        let extraTier = CGFloat(max(0, tier - 1))
        return CGRect(x: -440 - extraTier * 170,
                      y: -210,
                      width: 880 + extraTier * 340,
                      height: 650 + extraTier * 175)
    }

    static let gateHalfWidth: CGFloat = 110
    static let firePos = CGPoint(x: 0, y: 190)
    static let sellPos = CGPoint(x: -150, y: -128)
    // Offset from the gate so the counter reads as its own service window
    // instead of merging into the right-hand gate post on a portrait screen.
    static let tablePos = CGPoint(x: 225, y: -212)

    static let steps: [BuildStep] = [
        BuildStep(key: "fire", title: "FIRE PIT", price: 25, position: firePos),
        BuildStep(key: "hunt", title: "HUNT BEARS", price: 60, position: CGPoint(x: -170, y: 40)),
        BuildStep(key: "serve", title: "SERVE MEALS", price: 100, position: tablePos),
        BuildStep(key: "helper1", title: "HIRE LUMBERJACK", price: 150, position: CGPoint(x: 170, y: 40)),
        BuildStep(key: "expand", title: "EXPAND CAMP", price: 220, position: CGPoint(x: 0, y: -60)),
        // Prices after Lumberjack 1 were cut on Dec 16 from 300/420/600 to bring
        // the Grand Cabin closer to minute 15. A pad already funded past its
        // new price finishes on the next visit.
        BuildStep(key: "helper2", title: "HIRE LUMBERJACK", price: 275, position: CGPoint(x: 170, y: -60)),
        BuildStep(key: "mega", title: "BIGGER PACK", price: 380, position: CGPoint(x: -170, y: -60)),
        BuildStep(key: "hall", title: "GRAND CABIN", price: 550, position: CGPoint(x: -190, y: 320)),
        // Appended after "hall" on purpose: saves that already finished the
        // old 8-step camp (step == 8) pick this up as their next objective
        // without disturbing their frontier index.
        BuildStep(key: "server", title: "HIRE SERVER", price: 800, position: CGPoint(x: 0, y: -150)),
        BuildStep(key: "runner", title: "HIRE COOK", price: 1_000, position: CGPoint(x: 0, y: 90))
    ]

    /// Do not reorder this legacy cycle. Existing saves store only a numeric
    /// frontier index, so this preserves every already-completed project and
    /// the price of an in-progress paid pad.
    static let frontierCycle: [FrontierProject] = [
        .lumberDepot,
        .huntersLodge,
        .fieldKitchen,
        .supplyDepot,
        .lumberCrew,
        .openFrontier
    ]

    /// New regional chapters add focused upgrade pads after a player has
    /// finished their first frontier chapter. Keeping OPEN FRONTIER last
    /// makes the visual expansion the chapter finale.
    static let regionalFrontierCycle: [FrontierProject] = [
        .lumberDepot,
        .huntersLodge,
        .fieldKitchen,
        .supplyDepot,
        .lumberCrew,
        .weaponForge,
        .workerPacks,
        .hunterPatrol,
        .openFrontier
    ]

    /// Schedule v3 grows each later region into a fuller 16-project chapter.
    /// Service upgrades are interleaved with production/combat so demand never
    /// jumps several times before the player can buy the capacity to answer it.
    static let serviceFrontierCycle: [FrontierProject] = [
        .lumberDepot,
        .huntersLodge,
        .fieldKitchen,
        .counterRacks,
        .supplyDepot,
        .townCrier,
        .waitingShelter,
        .lumberCrew,
        .weaponForge,
        .workerPacks,
        .hunterPatrol,
        .secondCounter,
        .iceFishery,
        .secondServer,
        .auroraBeacon,
        .openFrontier
    ]

    /// Deterministic so a partially paid project has the same identity and
    /// price when the app is reopened. Costs rise by camp chapter, not by a
    /// hidden timer, and the sequence never runs out.
    static func frontierStep(at index: Int) -> BuildStep {
        let project = frontierCycle[index % frontierCycle.count]
        let level = index / frontierCycle.count + 1
        let chapterMultiplier = pow(1.62, Double(level - 1))
        let roundedPrice = Int((Double(project.basePrice) * chapterMultiplier / 25.0).rounded() * 25.0)
        return BuildStep(key: "frontier.\(index)",
                         title: "\(project.title) \(roman(level))",
                         price: roundedPrice,
                         position: frontierPosition(index: index),
                         frontierProject: project,
                         frontierLevel: level,
                         regionalChapter: regionalChapter(number: level,
                                                          projectCount: frontierCycle.count),
                         chapterProjectNumber: index % frontierCycle.count + 1,
                         chapterProjectCount: frontierCycle.count)
    }

    /// The first regional chapter intentionally uses the original six pads;
    /// weapon, worker-pack, and hunter automation investments arrive in the
    /// next chapter after the player has advanced the frontier once.
    static func regionalFrontierStep(at index: Int,
                                     startingChapter: Int = 1,
                                     keyIndex: Int? = nil) -> BuildStep {
        let coordinate = regionalCoordinate(at: index, startingChapter: startingChapter)
        let chapter = regionalChapter(number: coordinate.chapter,
                                      projectCount: coordinate.projects.count)
        let project = coordinate.projects[coordinate.slot]
        let roundedPrice = Int((Double(project.basePrice) * chapter.priceMultiplier / 25.0)
            .rounded() * 25.0)

        return BuildStep(key: "frontier.\(max(0, keyIndex ?? index))",
                         title: "\(project.title) \(roman(coordinate.chapter))",
                         price: roundedPrice,
                         position: regionalFrontierPosition(chapter: coordinate.chapter,
                                                            slot: coordinate.slot,
                                                            slotCount: coordinate.projects.count),
                         frontierProject: project,
                         frontierLevel: coordinate.chapter,
                         regionalChapter: chapter,
                         chapterProjectNumber: coordinate.slot + 1,
                         chapterProjectCount: coordinate.projects.count)
    }

    /// Versioned continuation used only after the migration boundary stored
    /// by Economy. Absolute frontier keys remain unchanged for save safety.
    static func serviceFrontierStep(at index: Int,
                                    startingChapter: Int,
                                    keyIndex: Int) -> BuildStep {
        let safeIndex = max(0, index)
        let projects = serviceFrontierCycle
        let chapterNumber = max(1, startingChapter) + safeIndex / projects.count
        let slot = safeIndex % projects.count
        let chapter = regionalChapter(number: chapterNumber, projectCount: projects.count)
        let project = projects[slot]
        let roundedPrice = Int((Double(project.basePrice) * chapter.priceMultiplier / 25.0)
            .rounded() * 25.0)

        return BuildStep(key: "frontier.\(max(0, keyIndex))",
                         title: "\(project.title) \(roman(chapterNumber))",
                         price: roundedPrice,
                         position: regionalFrontierPosition(chapter: chapterNumber,
                                                            slot: slot,
                                                            slotCount: projects.count),
                         frontierProject: project,
                         frontierLevel: chapterNumber,
                         regionalChapter: chapter,
                         chapterProjectNumber: slot + 1,
                         chapterProjectCount: projects.count)
    }

    static func regionalChapter(number: Int, projectCount: Int? = nil) -> RegionalChapter {
        let chapter = max(1, number)
        let regions = FrontierRegion.allCases
        let region = regions[(chapter - 1) % regions.count]
        let progress = chapter - 1

        // Front-load enough price growth to make each region feel earned,
        // then soften the endless tail so a long-running save never hits an
        // exponential wall. Worker earnings grow with the same chapters.
        let earlyGrowth = min(progress, 10)
        let lateGrowth = max(0, progress - 10)
        let priceMultiplier = pow(1.24, Double(earlyGrowth)) * pow(1.08, Double(lateGrowth))
        // Worker income compounds slightly below price growth: each chapter
        // takes a bit longer than the last, but progress never stalls into a
        // wall the way a linear income against exponential prices would.
        let incomeMultiplier = pow(1.19, Double(earlyGrowth)) * pow(1.065, Double(lateGrowth))
        let bearHealthMultiplier = 1 + Double(progress) * 0.17

        let count = projectCount ?? (chapter == 1 ? frontierCycle.count : regionalFrontierCycle.count)
        return RegionalChapter(number: chapter,
                               region: region,
                               projectCount: count,
                               priceMultiplier: priceMultiplier,
                               workerIncomeMultiplier: incomeMultiplier,
                               bearHealthMultiplier: bearHealthMultiplier,
                               playerHealthBonus: progress * playerHealthPerChapter)
    }

    /// Frontier pads rotate through open spots around the camp — clear of
    /// buildings, the road props, and the fence — so each project pops up
    /// somewhere new and the objective arrow leads a little walk to it.
    static let frontierPadSites: [CGPoint] = [
        CGPoint(x: 0, y: -60),
        CGPoint(x: -170, y: 40),
        CGPoint(x: 170, y: -60),
        CGPoint(x: 0, y: 90),
        CGPoint(x: -170, y: -60),
        CGPoint(x: 170, y: 40)
    ]

    private static func frontierPosition(index: Int) -> CGPoint {
        frontierPadSites[max(0, index) % frontierPadSites.count]
    }

    private static func regionalCoordinate(at index: Int,
                                           startingChapter: Int) -> (chapter: Int, slot: Int, projects: [FrontierProject]) {
        let safeIndex = max(0, index)
        let firstChapter = max(1, startingChapter)

        if firstChapter == 1 {
            if safeIndex < frontierCycle.count {
                return (chapter: 1, slot: safeIndex, projects: frontierCycle)
            }
            let afterFirstChapter = safeIndex - frontierCycle.count
            let chapter = 2 + afterFirstChapter / regionalFrontierCycle.count
            return (chapter: chapter,
                    slot: afterFirstChapter % regionalFrontierCycle.count,
                    projects: regionalFrontierCycle)
        }

        let chapter = firstChapter + safeIndex / regionalFrontierCycle.count
        return (chapter: chapter,
                slot: safeIndex % regionalFrontierCycle.count,
                projects: regionalFrontierCycle)
    }

    private static func regionalFrontierPosition(chapter: Int, slot: Int, slotCount: Int) -> CGPoint {
        frontierPadSites[(max(1, chapter) * 3 + max(0, slot)) % frontierPadSites.count]
    }

    static func roman(_ value: Int) -> String {
        guard value > 0 else { return "0" }
        guard value <= 39 else { return "\(value)" }
        let numerals: [(Int, String)] = [(10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]
        var remaining = max(1, value)
        var result = ""
        for (number, symbol) in numerals {
            while remaining >= number {
                result += symbol
                remaining -= number
            }
        }
        return result
    }
}

struct OfflineLumberReceipt: Codable, Equatable {
    let id: String
    let cash: Int
}

struct HuntingHornStatus: Equatable {
    let isUnlocked: Bool
    let isAttracting: Bool
    let brassMarksRemaining: Int
    let marksRemaining: Int
    /// The first call is free, then one free call each calendar day.
    let freeCallAvailable: Bool
    let lockedBounty: Int
    let currentBounty: Int
    let activationID: String?
}

struct CampRewardsStatus: Equatable {
    let sledReadyAt: Date?
    let sledIsReady: Bool
    let sledClaimed: Bool
    let orenHuntCompleted: Bool
    let orenMealsServed: Int
    let orenSignEarned: Bool
    let orenHired: Bool
    let offlineReceipt: OfflineLumberReceipt?
    let offlineRatePerMinute: Double
    let offlineCapHours: Int
    let horn: HuntingHornStatus
}

struct ChiefHuntReward: Equatable {
    let totalCash: Int
    let bonusCash: Int
    let bonusMeat: Int
    let inventory: CampInventory
    let marksRemaining: Int
}

private struct MarkedHunts: Codable {
    let activationID: String
    let bounty: Int
    var marksRemaining: Int
    // Absent on v1 saves. Their existing marks still pay without drawing bears.
    let attractsBears: Bool?
}

private struct CampRewards: Codable {
    static let sledTripDuration: TimeInterval = 20 * 60
    static let sledCash = 12
    static let orenMealTarget = 3
    static let brassMarks = 3
    static let dailyBrassBonuses = 2
    static let offlineCapHours = 8
    static let offlineFrontHours = 2

    var sledReadyAt: Date?
    var sledClaimed = false
    var chiefHuntRecorded = false
    var orenMealsServed = 0
    var offlineReceipt: OfflineLumberReceipt?
    var takings: [String: Int]?
    var markedHunts: MarkedHunts?
    var hornDay = 0
    // Older saves only have the active batch. Preserve its locked payout
    // and whether it attracts bears when an ad adds a new hunt.
    var bankedHunts: [MarkedHunts]?
    var totalMarks: Int {
        (markedHunts?.marksRemaining ?? 0) + (bankedHunts?.reduce(0) { $0 + $1.marksRemaining } ?? 0)
    }
    var brassBonusesUsed: Int?
    /// Asked once: nil until then, true if the player wants Oren's reminder.
    var reminderChoice: Bool?
    var appliedHornTokens: Set<String> = []
    // Absent on older saves: their first free call is still waiting.
    var freeHornDay: Int?
    /// Timed builds: which pad is being built ("s8", "f3") and when it opens.
    var buildPadID: String?
    var buildReadyAt: Date?
    /// Calendar day the free rush was last used; nil means today's is waiting.
    var freeRushDay: Int?

    mutating func advanceHornDay(to day: Int) {
        guard day > hornDay else { return }
        hornDay = day
        brassBonusesUsed = 0
    }
}

/// Each group holds three decimal digits, least significant first. Payouts
/// and prices are still Int-sized, but their running total has no such limit.
struct CampBalance: Equatable {
    private(set) var groups: [Int] = []

    init(_ amount: Int = 0, savedGroups: [Int]? = nil) {
        if amount == Int.max, let savedGroups, savedGroups.last ?? 0 > 0,
           savedGroups.allSatisfy({ (0..<1000).contains($0) }) {
            groups = savedGroups
        } else {
            add(amount)
        }
    }

    /// Existing price checks and the original save field only need to know
    /// how much of a single Int-sized price the player can afford.
    var spendable: Int {
        var total = 0
        for group in groups.reversed() {
            if total > (Int.max - group) / 1000 { return Int.max }
            total = total * 1000 + group
        }
        return total
    }

    func digits(separator: String = "") -> String {
        guard let first = groups.last else { return "0" }
        return groups.dropLast().reversed().reduce(into: String(first)) { result, group in
            result += separator + String(String(group + 1000).dropFirst())
        }
    }

    mutating func add(_ amount: Int) {
        var carry = amount
        var i = 0
        while carry > 0 {
            if i == groups.count { groups.append(0) }
            let sum = groups[i] + carry % 1000
            groups[i] = sum % 1000
            carry = carry / 1000 + sum / 1000
            i += 1
        }
    }

    /// A negative difference is a payment, never an income animation.
    func subtracting(_ other: Self) -> Self? {
        guard groups.count >= other.groups.count else { return nil }
        var result = self
        var borrow = 0
        for i in groups.indices {
            let sub = i < other.groups.count ? other.groups[i] : 0
            let remaining = groups[i] - sub - borrow
            borrow = remaining < 0 ? 1 : 0
            result.groups[i] = remaining + 1000 * borrow
        }
        guard borrow == 0 else { return nil }
        while result.groups.last == 0 { result.groups.removeLast() }
        return result
    }
}

/// Cash, stock, trial objectives and camp rewards are recovered from the
/// same versioned snapshot. Earlier save keys are read during migration.
private struct CampSave: Codable {
    let money: Int
    var extendedMoney: [Int]? = nil
    let step: Int
    let frontierStep: Int
    let paidIntoCurrentPad: Int
    let regionalScheduleStartIndex: Int
    let serviceScheduleStartIndex: Int
    let lastActiveAt: Date
    let trialBearHunts: Int
    let trialMealsServed: Int
    let trialLumberShipments: Int
    let expedition: ExpeditionPersistentState
    let inventory: CampInventory?
    let rewards: CampRewards
    // Optional so existing snapshots decode without falling back to stale migration keys.
    let retirements: Int?
    let trailblazer: Bool?
    let bonusQuarters: Int?
}

final class Economy {
    static let shared = Economy()

    private static let regionalScheduleVersion = 3

    private let moneyKey = "arcade.money"
    private let stepKey = "arcade.step"
    private let paidKey = "arcade.padPaid"
    private let frontierStepKey = "arcade.frontierStep"
    private let lastActiveKey = "arcade.lastActive"
    private let frontierScheduleVersionKey = "arcade.frontierScheduleVersion"
    private let coreScheduleVersionKey = "arcade.coreScheduleVersion"
    private let regionalScheduleStartKey = "arcade.regionalScheduleStart"
    private let serviceScheduleStartKey = "arcade.serviceScheduleStart"
    private let trialBearsKey = "arcade.frontierTrial.bears"
    private let trialMealsKey = "arcade.frontierTrial.meals"
    private let trialLumberKey = "arcade.frontierTrial.lumber"
    private let expeditionStateKey = "arcade.expedition.state.v1"
    private let campSaveKey = "arcade.camp.v1"

    private(set) var retirements: Int
    private(set) var trailblazer: Bool
    private var bonusQuarters: Int
    private(set) var wallet: CampBalance
    var money: Int { wallet.spendable }
    private(set) var step: Int
    private(set) var frontierStep: Int
    private(set) var paidIntoCurrentPad: Int
    /// Index at which an older save switches from the immutable six-project
    /// sequence to regional chapters. Zero means it started on the new path.
    private(set) var regionalScheduleStartIndex: Int
    /// Absolute frontier index where the 16-project food-service schedule
    /// begins. Everything before it replays with the exact v2 mapping.
    private(set) var serviceScheduleStartIndex: Int
    private var lastActiveAt: Date
    private var completedFrontierLevels: [FrontierProject: Int]
    private(set) var trialBearHunts: Int
    private(set) var trialMealsServed: Int
    private(set) var trialLumberShipments: Int

    private var expeditionState: ExpeditionPersistentState
    private var campRewards: CampRewards
    private var inventory: CampInventory?
    // An in-flight offer can be retried after relaunch. The earned callback
    // writes the durable activation and its deduplication token together.
    private var hornRewardReservation: String?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, now: Date = Date()) {
        self.defaults = defaults
        let savedCamp = defaults.data(forKey: campSaveKey)
            .flatMap { try? JSONDecoder().decode(CampSave.self, from: $0) }
        retirements = min(Int.max / 25, max(0, savedCamp?.retirements ?? 0))
        trailblazer = retirements > 0 && savedCamp?.trailblazer == true
        bonusQuarters = min(3, max(0, savedCamp?.bonusQuarters ?? 0))
        wallet = CampBalance(savedCamp?.money ?? defaults.integer(forKey: moneyKey),
                             savedGroups: savedCamp?.extendedMoney)
        let storedStep = min(max(0, savedCamp?.step ?? defaults.integer(forKey: stepKey)), Tuning.steps.count)
        let storedPaid = max(0, savedCamp?.paidIntoCurrentPad ?? defaults.integer(forKey: paidKey))
        frontierStep = max(0, savedCamp?.frontierStep ?? defaults.integer(forKey: frontierStepKey))
        // Server and runner were appended after the original eight-step camp.
        // A player already inside the Frontier at step 8 has paid-pad money
        // belonging to that Frontier offer, not to the newly inserted server.
        // Grandfather the two helpers and preserve the payment on its true pad.
        let hasCoreScheduleMarker = savedCamp != nil || defaults.object(forKey: coreScheduleVersionKey) != nil
        if !hasCoreScheduleMarker, storedStep == 8,
           frontierStep > 0 || storedPaid > 0 {
            step = Tuning.steps.count
        } else {
            step = storedStep
        }
        paidIntoCurrentPad = storedPaid
        lastActiveAt = savedCamp?.lastActiveAt ?? (defaults.object(forKey: lastActiveKey) as? Date ?? now)
        trialBearHunts = max(0, savedCamp?.trialBearHunts ?? defaults.integer(forKey: trialBearsKey))
        trialMealsServed = max(0, savedCamp?.trialMealsServed ?? defaults.integer(forKey: trialMealsKey))
        trialLumberShipments = max(0, savedCamp?.trialLumberShipments ?? defaults.integer(forKey: trialLumberKey))

        let storedScheduleVersion = defaults.object(forKey: frontierScheduleVersionKey) == nil
            ? 0
            : defaults.integer(forKey: frontierScheduleVersionKey)

        if let savedCamp {
            regionalScheduleStartIndex = max(0, savedCamp.regionalScheduleStartIndex)
        } else if storedScheduleVersion >= 2 {
            regionalScheduleStartIndex = max(0, defaults.integer(forKey: regionalScheduleStartKey))
        } else {
            // Protect old saves through the end of their active six-project
            // chapter, including a pad that already has money paid into it.
            regionalScheduleStartIndex = Self.legacyScheduleBoundary(step: step,
                                                                      frontierStep: frontierStep)
        }

        if let savedCamp {
            serviceScheduleStartIndex = max(0, savedCamp.serviceScheduleStartIndex)
        } else if storedScheduleVersion >= Self.regionalScheduleVersion,
                  defaults.object(forKey: serviceScheduleStartKey) != nil {
            serviceScheduleStartIndex = max(0, defaults.integer(forKey: serviceScheduleStartKey))
        } else {
            // Keep the active v2 offer and the remainder of its chapter
            // byte-for-byte stable. New service pads begin next chapter.
            serviceScheduleStartIndex = Self.serviceScheduleBoundary(
                frontierStep: frontierStep,
                regionalScheduleStartIndex: regionalScheduleStartIndex
            )
        }

        completedFrontierLevels = [:]
        expeditionState = .campOnly
        campRewards = savedCamp?.rewards ?? CampRewards()
        if let savedCamp {
            inventory = savedCamp.inventory
        } else {
            inventory = defaults.data(forKey: "arcade.inventory.v1")
                .flatMap { try? JSONDecoder().decode(CampInventory.self, from: $0) }
        }
        rebuildCompletedFrontierLevels()
        expeditionState = loadOrMigrateExpeditionState(savedCamp: savedCamp)
        if savedCamp == nil {
            if isBuilt("fire") {
                campRewards.sledReadyAt = min(lastActiveAt, now).addingTimeInterval(CampRewards.sledTripDuration)
                campRewards.chiefHuntRecorded = trialBearHunts > 0
                campRewards.orenMealsServed = min(CampRewards.orenMealTarget, trialMealsServed)
            }
            persistCamp()
        }
    }

    /// Decode the expedition blob, run the migration rule, or reset to a
    /// safe camp-only state on any decode failure.  Never throws — every
    /// corrupt-data path lands the player at camp with a sensible fresh
    /// run seeded so advanced saves still get a real region.
    private func loadOrMigrateExpeditionState(savedCamp: CampSave?) -> ExpeditionPersistentState {
        let storedExpedition = savedCamp?.expedition ?? defaults.data(forKey: expeditionStateKey)
            .flatMap { try? JSONDecoder().decode(ExpeditionPersistentState.self, from: $0) }
        if let storedExpedition, let sanitized = sanitizeExpeditionState(storedExpedition) {
            return sanitized
        }

        // Migration rule (section 5.6):
        //  1. If no Aurora Beacon, start at camp with no real region.
        //  2. If a Beacon exists, seed a fresh active run so advanced
        //     players get a real destination right now.
        guard expeditionUnlocked else { return .campOnly }

        let chosenChapter: Int
        if frontierTrialActive {
            chosenChapter = max(1, frontierChapter - 1)
        } else {
            chosenChapter = max(1, frontierChapter)
        }
        let region = Tuning.regionalChapter(number: chosenChapter).region
        let run = makeExpeditionRun(chapter: chosenChapter, region: region, price: 0)
        return ExpeditionPersistentState(
            version: ExpeditionPersistentState.currentVersion,
            location: .camp,
            unlockedChapter: chosenChapter,
            run: run
        )
    }

    /// Validate a loaded expedition blob.  Returns nil when the blob has a
    /// negative chapter, an unknown version, a region ID that does not
    /// resolve, IDs outside the allowed set, a chapter/region mismatch, or
    /// a combination of location/run that cannot be honest.  The fallback
    /// migration handles the nil case.
    private func sanitizeExpeditionState(_ state: ExpeditionPersistentState) -> ExpeditionPersistentState? {
        guard state.version == ExpeditionPersistentState.currentVersion else { return nil }
        guard state.unlockedChapter >= 0 else { return nil }
        guard let run = state.run else {
            // Camp state is fine even with no run.
            if state.location == .camp { return state }
            return nil
        }
        guard run.version == ExpeditionRun.currentVersion else { return nil }
        guard run.chapter >= 0 else { return nil }
        guard FrontierRegion.from(id: run.regionID) != nil else { return nil }
        guard run.layoutSeed == run.chapter * 7_919 + 41 else { return nil }
        guard run.claimedCacheIDs.allSatisfy({ ExpeditionRun.allowedCacheIDs.contains($0) }) else { return nil }
        guard run.defeatedGuardIDs.allSatisfy({ ExpeditionRun.allowedGuardIDs.contains($0) }) else { return nil }
        // De-duplicate and sort so the persisted arrays are always canonical.
        let cache = Array(Set(run.claimedCacheIDs)).sorted()
        let guardList = Array(Set(run.defeatedGuardIDs)).sorted()
        let hasAllCaches = ExpeditionRun.allowedCacheIDs.allSatisfy { cache.contains($0) }
        let hasAllGuards = ExpeditionRun.allowedGuardIDs.allSatisfy { guardList.contains($0) }

        var phase = run.phase
        if phase == .active, hasAllCaches, hasAllGuards {
            phase = .readyToClaim
        }
        if phase == .readyToClaim, !(hasAllCaches && hasAllGuards) {
            phase = .active
        }
        if phase == .rewarded, !(hasAllCaches && hasAllGuards) {
            phase = .active
        }

        // The chapter/region relationship must be consistent with the
        // canonical regional chapter mapping.
        let canonicalRegion = Tuning.regionalChapter(number: run.chapter).region
        guard canonicalRegion.id == run.regionID else { return nil }

        // Location must be camp unless we have a live active / readyToClaim
        // run to actually be inside.
        let legalLocation: ExpeditionLocation
        switch phase {
        case .active, .readyToClaim:
            legalLocation = state.location
        case .rewarded:
            legalLocation = .camp
        }
        if state.location != legalLocation { return nil }

        let sanitizedRun = ExpeditionRun(
            version: run.version,
            runID: run.runID,
            chapter: run.chapter,
            regionID: run.regionID,
            layoutSeed: run.layoutSeed,
            reward: max(250, run.reward),
            claimedCacheIDs: cache,
            defeatedGuardIDs: guardList,
            phase: phase
        )
        return ExpeditionPersistentState(
            version: state.version,
            location: state.location,
            unlockedChapter: state.unlockedChapter,
            run: sanitizedRun
        )
    }

    /// Build a new expedition run record for a given chapter / region.  The
    /// reward is `max(250, 20% of the just-completed OPEN FRONTIER price)`
    /// per section 5.5.4; pass `price: 0` to default to 250 during migration.
    private func makeExpeditionRun(chapter: Int, region: FrontierRegion, price: Int) -> ExpeditionRun {
        let safeChapter = max(1, chapter)
        let seed = safeChapter * 7_919 + 41
        let reward = max(250, Int((Double(price) * 0.20).rounded()))
        return ExpeditionRun(
            version: ExpeditionRun.currentVersion,
            runID: "chapter-\(safeChapter)-\(region.id)",
            chapter: safeChapter,
            regionID: region.id,
            layoutSeed: seed,
            reward: reward,
            claimedCacheIDs: [],
            defeatedGuardIDs: [],
            phase: .active
        )
    }

    var currentStep: BuildStep? {
        if step < Tuning.steps.count { return Tuning.steps[step] }
        return frontierBuildStep(at: frontierStep)
    }

    var completedSteps: [BuildStep] {
        let core = Array(Tuning.steps.prefix(step))
        let frontier = (0..<frontierStep).map { frontierBuildStep(at: $0) }
        return core + frontier
    }

    func isBuilt(_ key: String) -> Bool {
        Tuning.steps.prefix(step).contains { $0.key == key }
    }

    var canRetire: Bool {
        step == Tuning.steps.count && frontierLevel(for: .openFrontier) > 0
    }
    var incomeBonusPercent: Int { retirements * 25 }

    /// Commit the fresh camp and its bonus in one snapshot before replacing live state.
    @discardableResult
    func retireCamp(trailblazer: Bool = false) -> Bool {
        guard canRetire, retirements < Int.max / 25 else { return false }
        var rewards = campRewards
        rewards.offlineReceipt = nil
        rewards.takings = nil
        rewards.buildPadID = nil
        rewards.buildReadyAt = nil
        let fresh = CampSave(
            money: 0, step: 0, frontierStep: 0, paidIntoCurrentPad: 0,
            regionalScheduleStartIndex: 0,
            serviceScheduleStartIndex: Self.serviceScheduleBoundary(frontierStep: 0, regionalScheduleStartIndex: 0),
            lastActiveAt: Date(), trialBearHunts: 0, trialMealsServed: 0, trialLumberShipments: 0,
            expedition: .campOnly, inventory: nil, rewards: rewards,
            retirements: retirements + 1, trailblazer: trailblazer, bonusQuarters: 0
        )
        guard writeCamp(fresh, flush: true) else { return false }
        retirements += 1
        self.trailblazer = trailblazer
        bonusQuarters = 0
        wallet = CampBalance(fresh.money)
        step = fresh.step
        frontierStep = fresh.frontierStep
        paidIntoCurrentPad = fresh.paidIntoCurrentPad
        regionalScheduleStartIndex = fresh.regionalScheduleStartIndex
        serviceScheduleStartIndex = fresh.serviceScheduleStartIndex
        lastActiveAt = fresh.lastActiveAt
        completedFrontierLevels.removeAll()
        trialBearHunts = fresh.trialBearHunts
        trialMealsServed = fresh.trialMealsServed
        trialLumberShipments = fresh.trialLumberShipments
        expeditionState = fresh.expedition
        inventory = fresh.inventory
        campRewards = fresh.rewards
        hornRewardReservation = nil
        return true
    }

    /// Calculate in quarter-coins to keep single-plank sales as profitable
    /// as bulk sales. Quoting a sale never consumes the saved remainder.
    func incomeQuote(_ amount: Int) -> Int {
        guard amount > 0 else { return 0 }
        let room = Int.max
        let (whole, overflow) = (amount / 4).multipliedReportingOverflow(by: retirements)
        let fractional = ((amount % 4) * retirements + bonusQuarters) / 4
        guard !overflow, amount < room, whole < room - amount,
              fractional < room - amount - whole else { return room }
        return amount + whole + fractional
    }

    enum Till: String, CaseIterable { case lumber, meals }

    func waiting(_ till: Till) -> Int { campRewards.takings?[till.rawValue] ?? 0 }

    @discardableResult
    func collect(_ till: Till) -> Int {
        let paid = waiting(till)
        guard paid > 0 else { return 0 }
        campRewards.takings?[till.rawValue] = 0
        wallet.add(paid)
        save()
        return paid
    }

    @discardableResult
    func depositLumber(_ amount: Int) -> Int {
        let paid = creditIncome(amount, at: .lumber)
        save()
        return paid
    }

    private func creditIncome(_ amount: Int, at till: Till? = nil) -> Int {
        let credited = incomeQuote(amount)
        if amount > 0 {
            bonusQuarters = (bonusQuarters + (amount % 4) * retirements) % 4
        }
        if let till {
            let prior = waiting(till)
            if campRewards.takings == nil { campRewards.takings = [:] }
            let added = min(credited, Int.max - prior)
            campRewards.takings?[till.rawValue] = prior + added
            return added
        }
        wallet.add(credited)
        return credited
    }

    @discardableResult
    func earn(_ amount: Int) -> Int {
        let credited = creditIncome(amount)
        save()
        return credited
    }

    /// Fixed gifts and one-time grants bypass the retirement multiplier.
    func grantCash(_ amount: Int) {
        guard amount > 0 else { return }
        wallet.add(amount)
        save()
    }

    func drainTowardPad(chunk: Int) -> Int {
        guard let offer = currentStep else { return 0 }
        guard !frontierTrialActive || frontierTrialProgress.isReady else { return 0 }
        let remaining = offer.price - paidIntoCurrentPad
        let take = min(chunk, remaining, money)
        guard take > 0, let balance = wallet.subtracting(CampBalance(take)) else { return 0 }
        wallet = balance
        paidIntoCurrentPad += take
        save()
        return take
    }

    var padIsPaidOff: Bool {
        guard let offer = currentStep else { return false }
        let trialCleared = !frontierTrialActive || frontierTrialProgress.isReady
        return paidIntoCurrentPad >= offer.price && trialCleared
    }

    /// Same as `padIsPaidOff`, but the projected chapter/region requirement
    /// for a later OPEN FRONTIER must also be satisfied (the previous run
    /// must be in `rewarded` state, or the player has never opened a
    /// region at all).  Section 5.5 + 7.4 of the plan.
    var currentPadHasAllRequirements: Bool {
        guard padIsPaidOff else { return false }
        guard let offer = currentStep, offer.frontierProject == .openFrontier,
              step >= Tuning.steps.count else {
            // Non-OPEN-FRONTIER pads don't need the additional gate.
            return true
        }
        // The first OPEN FRONTIER after the beacon creates the first run.
        if expeditionState.unlockedChapter == 0 { return true }
        // All later OPEN FRONTIERs require the previous run to be rewarded.
        if let run = expeditionState.run, run.phase == .rewarded { return true }
        return false
    }

    func completeCurrentPad(now: Date = Date()) {
        guard let completedStep = currentStep, currentPadHasAllRequirements else { return }
        // Capture whether this completion is the OPEN FRONTIER finale that
        // creates a new expedition run.  Only the first such completion
        // after the beacon advances the expedition state.
        let isOpenFrontier = completedStep.frontierProject == .openFrontier
        let beaconUnlocked = expeditionUnlocked
        let openingExpedition = isOpenFrontier && beaconUnlocked

        if step < Tuning.steps.count {
            step += 1
        } else {
            if let project = completedStep.frontierProject {
                completedFrontierLevels[project, default: 0] += 1
            }
            frontierStep += 1
        }
        paidIntoCurrentPad = 0
        campRewards.buildPadID = nil
        campRewards.buildReadyAt = nil
        if isOpenFrontier {
            trialBearHunts = 0
            trialMealsServed = 0
            trialLumberShipments = 0
        }
        if openingExpedition {
            createNewExpeditionRunFromCurrentChapter(price: completedStep.price)
        }
        if completedStep.key == "fire", campRewards.sledReadyAt == nil {
            campRewards.sledReadyAt = now.addingTimeInterval(CampRewards.sledTripDuration)
        }
        save(now: now, flush: completedStep.key == "fire")
    }

    // MARK: Timed builds

    /// One rewarded video takes this much off a build that is under way.
    static let rushSeconds: TimeInterval = 15 * 60
    #if DEBUG
    /// UI tests and fixtures that need builds to finish at once.
    static let instantBuilds = ProcessInfo.processInfo.arguments.contains("-instantBuilds")
    #else
    static let instantBuilds = false
    #endif

    /// Real time a paid build takes before it opens. The first fifteen
    /// minutes stay instant; from the Grand Cabin on, a paid project is
    /// raised over minutes, so a session ends on a visible timer that
    /// brings the player back. It always finishes on its own.
    static func buildSeconds(key: String, frontierIndex: Int?) -> TimeInterval {
        if instantBuilds { return 0 }
        if let i = frontierIndex {
            let early: [TimeInterval] = [5, 8, 12, 16, 20, 30]
            let minutes = i < early.count ? early[i] : min(120, 30 + 6 * TimeInterval(i - early.count + 1))
            return minutes * 60
        }
        switch key {
        case "hall": return 60
        case "server": return 2 * 60
        case "runner": return 3 * 60
        default: return 0
        }
    }

    private var currentPadID: String { step < Tuning.steps.count ? "s\(step)" : "f\(frontierStep)" }

    /// Seconds the current pad takes once paid (0 for an instant build).
    var currentBuildSeconds: TimeInterval {
        guard let s = currentStep else { return 0 }
        // Open Frontier starts an expedition: never make the player wait for it.
        if s.frontierProject == .openFrontier { return 0 }
        return Self.buildSeconds(key: s.key, frontierIndex: step < Tuning.steps.count ? nil : frontierStep)
    }

    /// When the paid current pad opens, or nil if it is not under way.
    var buildReadyAt: Date? {
        guard campRewards.buildPadID == currentPadID else { return nil }
        return campRewards.buildReadyAt
    }

    /// True once a paid pad may open. The first call for a timed pad starts
    /// its clock and saves it, so the wait survives a relaunch.
    func buildIsReady(now: Date = Date()) -> Bool {
        guard currentPadHasAllRequirements else { return false }
        let seconds = currentBuildSeconds
        guard seconds > 0 else { return true }
        if let ready = buildReadyAt { return now >= ready }
        campRewards.buildPadID = currentPadID
        campRewards.buildReadyAt = now.addingTimeInterval(seconds)
        save(now: now, flush: true)
        return false
    }

    /// Takes time off the build under way. Returns false if none is.
    @discardableResult
    func rushBuild(seconds: TimeInterval = Economy.rushSeconds, now: Date = Date()) -> Bool {
        guard let ready = buildReadyAt, ready > now else { return false }
        campRewards.buildReadyAt = max(now, ready.addingTimeInterval(-seconds))
        save(now: now, flush: true)
        return true
    }

    /// One free rush a calendar day, before any video is offered.
    func freeRushAvailable(now: Date = Date()) -> Bool {
        campRewards.freeRushDay != Self.hornDay(at: now)
    }

    func claimFreeRush(now: Date = Date()) -> Bool {
        guard buildReadyAt.map({ $0 > now }) == true, freeRushAvailable(now: now) else { return false }
        campRewards.freeRushDay = Self.hornDay(at: now)
        return rushBuild(now: now)
    }

    /// Build and store a brand-new expedition run for the chapter the
    /// player is now inside.  Called by `completeCurrentPad` after the
    /// frontier schedule has advanced.
    private func createNewExpeditionRunFromCurrentChapter(price: Int) {
        let chapter = max(1, frontierChapter)
        let region = Tuning.regionalChapter(number: chapter).region
        let run = makeExpeditionRun(chapter: chapter, region: region, price: price)
        expeditionState = ExpeditionPersistentState(
            version: ExpeditionPersistentState.currentVersion,
            location: .camp,
            unlockedChapter: chapter,
            run: run
        )
    }

    func frontierLevel(for project: FrontierProject) -> Int {
        completedFrontierLevels[project, default: 0]
    }

    var frontierChapter: Int {
        guard step >= Tuning.steps.count else { return 1 }
        return frontierBuildStep(at: frontierStep).frontierLevel
    }
    var frontierProjectNumber: Int {
        guard step >= Tuning.steps.count else { return step + 1 }
        return frontierBuildStep(at: frontierStep).chapterProjectNumber
    }
    var frontierProjectCount: Int {
        guard step >= Tuning.steps.count else { return Tuning.steps.count }
        return frontierBuildStep(at: frontierStep).chapterProjectCount
    }
    var regionalChapter: RegionalChapter {
        if let chapter = currentStep?.regionalChapter { return chapter }
        return Tuning.regionalChapter(number: frontierChapter)
    }
    var region: FrontierRegion { regionalChapter.region }
    var regionTitle: String { region.title }
    var chapterTitle: String { regionalChapter.title }
    var frontierStatus: String {
        if step < Tuning.steps.count { return "CAMP \(step + 1)/\(Tuning.steps.count)" }
        return "\(chapterTitle) • \(frontierProjectNumber)/\(frontierProjectCount)"
    }

    /// Credit lumber once and leave a receipt until the player opens it.
    @discardableResult
    func claimOfflineLumberCash(now: Date = Date()) -> Int {
        let secondsAway = now.timeIntervalSince(lastActiveAt)
        let cappedMinutes = min(secondsAway, Double(CampRewards.offlineCapHours * 3_600)) / 60
        let paid = Self.offlinePaidMinutes(cappedMinutes, frontLoaded: frontLoadedOffline)
        let base = secondsAway >= 90 ? Int(paid * offlineLumberRatePerMinute) : 0
        let reward = creditIncome(base)
        if reward > 0 {
            let unreadCash = (campRewards.offlineReceipt?.cash ?? 0) + reward
            campRewards.offlineReceipt = OfflineLumberReceipt(id: UUID().uuidString, cash: unreadCash)
        }
        save(now: now, flush: reward > 0)
        return reward
    }

    func acknowledgeOfflineReceipt(id: String) {
        guard campRewards.offlineReceipt?.id == id else { return }
        campRewards.offlineReceipt = nil
        persistCamp(flush: true)
    }

    private var offlineLumberRatePerMinute: Double {
        Double(lumberjackCount * workerPlankValue) * 0.35
    }

    /// What a minute away pays once legacy income is applied.
    private var offlinePayRatePerMinute: Double {
        offlineLumberRatePerMinute * (1 + Double(retirements) / 4)
    }

    var frontLoadedOffline: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-offlineFront") { return true }
        #endif
        return Tuning.frontLoadedOffline
    }

    /// Minutes of pay for `minutes` away, already capped at a full shift.
    static func offlinePaidMinutes(_ minutes: Double, frontLoaded: Bool) -> Double {
        let m = max(0, minutes)
        guard frontLoaded else { return m }
        let front = Double(CampRewards.offlineFrontHours * 60)
        let cap = Double(CampRewards.offlineCapHours * 60)
        return min(m, front) * 2 + max(0, m - front) * (cap - 2 * front) / (cap - front)
    }

    /// The inverse: minutes away to earn `paid` minutes of pay, or nil past a full shift.
    static func offlineAwayMinutes(forPaidMinutes paid: Double, frontLoaded: Bool) -> Double? {
        let cap = Double(CampRewards.offlineCapHours * 60)
        guard paid <= cap else { return nil }
        guard frontLoaded else { return max(0, paid) }
        let front = Double(CampRewards.offlineFrontHours * 60)
        if paid <= 2 * front { return max(0, paid) / 2 }
        return front + (paid - 2 * front) * (cap - front) / (cap - 2 * front)
    }

    /// Cash the current build still needs beyond what's on hand.
    var nextBuildShortfall: Int? {
        guard let s = currentStep else { return nil }
        return max(0, s.price - paidIntoCurrentPad - money)
    }

    /// Minutes away for Oren's mill to earn `cash`: nil with no mill or
    /// past a full shift.
    func awayMinutes(toEarn cash: Int) -> Double? {
        let rate = offlinePayRatePerMinute
        guard rate > 0 else { return nil }
        return Self.offlineAwayMinutes(forPaidMinutes: Double(max(0, cash)) / rate, frontLoaded: frontLoadedOffline)
    }

    /// What a full shift away pays.
    var fullShiftEarnings: Int {
        Int(Self.offlinePaidMinutes(Double(CampRewards.offlineCapHours * 60), frontLoaded: frontLoadedOffline)
            * offlinePayRatePerMinute)
    }

    var reminderChoice: Bool? { campRewards.reminderChoice }

    func setReminderChoice(_ wanted: Bool) {
        campRewards.reminderChoice = wanted
        save(flush: true)
    }

    func campRewardsStatus(now: Date = Date()) -> CampRewardsStatus {
        let hornDay = Self.hornDay(at: now)
        let todayUsesStoredAllowance = hornDay <= campRewards.hornDay
        let brassUsed = todayUsesStoredAllowance ? (campRewards.brassBonusesUsed ?? 0) : 0
        let markedHunts = campRewards.markedHunts
        let horn = HuntingHornStatus(
            isUnlocked: hornUnlocked,
            isAttracting: hornUnlocked && markedHunts?.attractsBears == true,
            brassMarksRemaining: max(0, CampRewards.dailyBrassBonuses - brassUsed),
            marksRemaining: campRewards.totalMarks,
            freeCallAvailable: hornUnlocked && (campRewards.freeHornDay ?? 0) < hornDay,
            lockedBounty: markedHunts?.bounty ?? 0,
            currentBounty: bearBounty,
            activationID: markedHunts?.activationID
        )
        let sledIsReady = campRewards.sledReadyAt.map { now >= $0 } ?? false
        let routeCompleted = campRewards.sledClaimed && campRewards.chiefHuntRecorded &&
            campRewards.orenMealsServed >= CampRewards.orenMealTarget
        return CampRewardsStatus(
            sledReadyAt: campRewards.sledReadyAt,
            sledIsReady: sledIsReady && !campRewards.sledClaimed,
            sledClaimed: campRewards.sledClaimed,
            orenHuntCompleted: campRewards.chiefHuntRecorded,
            orenMealsServed: campRewards.orenMealsServed,
            orenSignEarned: routeCompleted,
            orenHired: isBuilt("helper1"),
            offlineReceipt: campRewards.offlineReceipt,
            offlineRatePerMinute: offlinePayRatePerMinute,
            offlineCapHours: CampRewards.offlineCapHours,
            horn: horn
        )
    }

    @discardableResult
    func claimSled(now: Date = Date()) -> Int {
        guard let readyAt = campRewards.sledReadyAt, now >= readyAt, !campRewards.sledClaimed else { return 0 }
        campRewards.sledClaimed = true
        wallet.add(CampRewards.sledCash)
        save(now: now, flush: true)
        return CampRewards.sledCash
    }

    /// The horn waits until the player has a stove for the extra meat and has
    /// won one hunt by hand. Camps past the first hire, and anyone who has
    /// already used the horn, keep access.
    private var hornUnlocked: Bool {
        guard isBuilt("hunt") else { return false }
        if campRewards.totalMarks > 0 || !campRewards.appliedHornTokens.isEmpty
            || campRewards.freeHornDay != nil || (campRewards.brassBonusesUsed ?? 0) > 0 { return true }
        return isBuilt("helper1") || (isBuilt("serve") && campRewards.chiefHuntRecorded)
    }

    /// True once the Chief has won a hunt in this camp since the fire.
    var chiefHasHunted: Bool { campRewards.chiefHuntRecorded }

    #if DEBUG
    /// UI tests: the Chief has hunted and today's free horn call is spent.
    func debugSpendFreeHorn(now: Date = Date()) {
        campRewards.chiefHuntRecorded = true
        campRewards.freeHornDay = Self.hornDay(at: now)
        save(now: now, flush: true)
    }
    #endif

    /// Grants the same single marked hunt as a completed ad, once per day.
    @discardableResult
    func claimFreeHornCall(now: Date = Date()) -> Bool {
        let day = Self.hornDay(at: now)
        guard hornRewardReservation == nil, hornUnlocked, expeditionLocation == .camp,
              (campRewards.freeHornDay ?? 0) < day else { return false }
        if let existing = campRewards.markedHunts {
            if campRewards.bankedHunts == nil { campRewards.bankedHunts = [] }
            campRewards.bankedHunts?.append(existing)
        }
        campRewards.freeHornDay = day
        grantHuntMarks(token: UUID().uuidString, attractsBears: true, now: now)
        return true
    }

    private static func hornDay(at date: Date) -> Int {
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return (day.year ?? 0) * 10_000 + (day.month ?? 0) * 100 + (day.day ?? 0)
    }

    @discardableResult
    func reserveHornReward(token: String, now: Date = Date()) -> Bool {
        guard !token.isEmpty, hornRewardReservation == nil, hornUnlocked,
              expeditionLocation == .camp, !campRewards.appliedHornTokens.contains(token) else { return false }
        hornRewardReservation = token
        return true
    }

    func cancelHornReward(token: String) {
        guard hornRewardReservation == token else { return }
        hornRewardReservation = nil
    }

    @discardableResult
    func earnHornReward(token: String, now: Date = Date()) -> Bool {
        guard hornRewardReservation == token else { return false }
        hornRewardReservation = nil
        if let existing = campRewards.markedHunts {
            if campRewards.bankedHunts == nil { campRewards.bankedHunts = [] }
            campRewards.bankedHunts?.append(existing)
        }
        campRewards.appliedHornTokens.insert(token)
        grantHuntMarks(token: token, attractsBears: true, now: now)
        return true
    }

    /// Existing Brass owners retain their marked-hunt bonuses without calling bears.
    func claimBrassMarks(now: Date = Date()) -> Bool {
        guard hornRewardReservation == nil, hornUnlocked, expeditionLocation == .camp, campRewards.markedHunts == nil else { return false }
        campRewards.advanceHornDay(to: Self.hornDay(at: now))
        let used = campRewards.brassBonusesUsed ?? 0
        guard used < CampRewards.dailyBrassBonuses else { return false }
        campRewards.brassBonusesUsed = used + 1
        grantHuntMarks(token: UUID().uuidString, attractsBears: false, now: now)
        return true
    }

    private func grantHuntMarks(token: String, attractsBears: Bool, now: Date) {
        campRewards.markedHunts = MarkedHunts(
            activationID: token,
            bounty: bearBounty,
            marksRemaining: attractsBears ? 1 : CampRewards.brassMarks,
            attractsBears: attractsBears
        )
        save(now: now, flush: true)
    }

    /// The caller includes the ordinary kill's loot in `inventory`.
    /// Marked meat goes directly into the larder even when the pack is full.
    @discardableResult
    func recordChiefHuntWin(cash: Int, inventory: CampInventory, now: Date = Date()) -> ChiefHuntReward {
        guard expeditionLocation == .camp else {
            return ChiefHuntReward(totalCash: 0, bonusCash: 0, bonusMeat: 0, inventory: inventory,
                                   marksRemaining: campRewards.totalMarks)
        }
        if isBuilt("fire") { campRewards.chiefHuntRecorded = true }
        if frontierTrialActive { trialBearHunts += 1 }
        var bonusCash = 0
        var bonusMeat = 0
        if var markedHunts = campRewards.markedHunts {
            bonusCash = markedHunts.bounty
            bonusMeat = 1
            markedHunts.marksRemaining -= 1
            if markedHunts.marksRemaining == 0 {
                campRewards.markedHunts = campRewards.bankedHunts?.popLast()
            } else {
                campRewards.markedHunts = markedHunts
            }
        }
        let creditedInventory = CampInventory(
            planks: inventory.planks, meat: inventory.meat, larder: inventory.larder + bonusMeat,
            oven: inventory.oven, counter: inventory.counter, fish: inventory.fish, health: inventory.health
        )
        let ordinaryCash = creditIncome(cash)
        bonusCash = creditIncome(bonusCash)
        self.inventory = creditedInventory
        save(now: now, flush: true)
        return ChiefHuntReward(totalCash: ordinaryCash + bonusCash, bonusCash: bonusCash,
                               bonusMeat: bonusMeat, inventory: creditedInventory,
                               marksRemaining: campRewards.totalMarks)
    }

    @discardableResult
    func recordCampMealServed(cash: Int, inventory: CampInventory, leaveAtCounter: Bool = false, now: Date = Date()) -> Int {
        var completedRouteMeals = false
        if campRewards.sledReadyAt != nil && campRewards.orenMealsServed < CampRewards.orenMealTarget {
            campRewards.orenMealsServed += 1
            completedRouteMeals = campRewards.orenMealsServed == CampRewards.orenMealTarget
        }
        if frontierTrialActive { trialMealsServed += 1 }
        let credited = creditIncome(cash, at: leaveAtCounter ? .meals : nil)
        self.inventory = inventory
        save(now: now, flush: completedRouteMeals)
        return credited
    }

    var plankValue: Int { Tuning.plankValue + frontierLevel(for: .lumberDepot) }
    var lumberjackCount: Int {
        (isBuilt("helper1") ? 1 : 0) +
        (isBuilt("helper2") ? 1 : 0) +
        frontierLevel(for: .lumberCrew)
    }
    /// Applies only to worker sales. Player hand-ins keep their direct value.
    /// Every secured expedition region adds a permanent +4% — the campaign
    /// out in the wild feeds the camp back home.
    var workerIncomeMultiplier: Double {
        let depotBonus = 1 + Double(frontierLevel(for: .lumberDepot)) * 0.10
        let carryBonus = 1 + Double(workerCarryLevel) * 0.05
        let expeditionBonus = 1 + Double(securedRegionCount) * 0.04
        return regionalChapter.workerIncomeMultiplier * depotBonus * carryBonus * expeditionBonus
    }
    var workerPlankValue: Int {
        max(1, Int((Double(plankValue) * workerIncomeMultiplier).rounded()))
    }
    func workerIncome(forPlanks planks: Int) -> Int {
        guard planks > 0 else { return 0 }
        return max(1, Int((Double(planks * plankValue) * workerIncomeMultiplier).rounded()))
    }

    // MARK: Focused progression upgrades

    var weaponLevel: Int { frontierLevel(for: .weaponForge) }
    var weaponDamage: Int { weaponDamage(at: weaponLevel) }
    var weaponUpgradeCost: Int { nextFrontierOffer(for: .weaponForge).price }
    var nextWeaponUpgrade: WeaponUpgradeOffer {
        let next = nextFrontierOffer(for: .weaponForge)
        return WeaponUpgradeOffer(currentLevel: weaponLevel,
                                  nextLevel: weaponLevel + 1,
                                  cost: next.price,
                                  currentDamage: weaponDamage,
                                  nextDamage: weaponDamage(at: weaponLevel + 1),
                                  isCurrentFrontierProject: currentStep?.key == next.key)
    }

    var workerCarryLevel: Int { frontierLevel(for: .workerPacks) }
    var workerCarryCapacity: Int { workerCarryCapacity(atLevel: workerCarryLevel) }
    /// The camp's Bigger Pack fits the lumberjacks too: twice the planks a
    /// trip, so fewer walks to the market. Lumber Packs add to that later.
    private func workerCarryCapacity(atLevel level: Int) -> Int {
        Tuning.baseWorkerCarryCapacity + (isBuilt("mega") ? Tuning.biggerPackWorkerBonus : 0) +
            level * Tuning.workerCarryCapacityPerUpgrade
    }
    var workerLumberCarryCapacity: Int { workerCarryCapacity }
    var workerCarryUpgradeCost: Int { nextFrontierOffer(for: .workerPacks).price }
    var nextWorkerCarryUpgrade: WorkerCarryUpgradeOffer {
        let next = nextFrontierOffer(for: .workerPacks)
        return WorkerCarryUpgradeOffer(currentLevel: workerCarryLevel,
                                       nextLevel: workerCarryLevel + 1,
                                       cost: next.price,
                                       currentCapacity: workerCarryCapacity,
                                       nextCapacity: workerCarryCapacity(atLevel: workerCarryLevel + 1),
                                       isCurrentFrontierProject: currentStep?.key == next.key)
    }

    var hunterAutomationCount: Int { frontierLevel(for: .hunterPatrol) }
    var hunterAutomationUnlocked: Bool { hunterAutomationCount > 0 }
    var hunterAutomationInterval: TimeInterval {
        guard hunterAutomationUnlocked else { return .infinity }
        return max(4.5, 15 - TimeInterval(hunterAutomationCount) * 1.1)
    }
    var hunterAutomationAttackDamage: Int {
        guard hunterAutomationUnlocked else { return 0 }
        return weaponDamage + max(0, hunterAutomationCount - 1) / 2
    }
    var hunterAutomationBounty: Int {
        guard hunterAutomationUnlocked else { return 0 }
        let efficiency = 0.62 + Double(hunterAutomationCount) * 0.08
        return max(1, Int((Double(bearBounty) * efficiency).rounded()))
    }
    var hunterAutomationMeatPerCycle: Int {
        guard hunterAutomationUnlocked else { return 0 }
        return max(1, bearMeatDrop / 2 + (hunterAutomationCount - 1) / 2)
    }
    var hunterAutomationUpgradeCost: Int { nextFrontierOffer(for: .hunterPatrol).price }

    // MARK: Tuk, the camp hunter (3D)

    /// From Expand camp, Tuk hunts the second bear himself and carries its
    /// meat to the stove, so the camp's extra ground pays. Hunter Patrol
    /// later makes him faster and stronger; until then he is deliberately
    /// slower than its first level and always leaves the Chief a bear.
    var campHunterActive: Bool { hunterAutomationUnlocked || isBuilt("expand") }
    var campHunterLeavesChiefABear: Bool { !hunterAutomationUnlocked }
    var campHunterInterval: TimeInterval {
        hunterAutomationUnlocked ? hunterAutomationInterval : Tuning.campHunterInterval
    }
    var campHunterAttackDamage: Int {
        hunterAutomationUnlocked ? hunterAutomationAttackDamage : weaponDamage
    }
    var campHunterBounty: Int {
        hunterAutomationUnlocked ? hunterAutomationBounty : max(1, bearBounty / 2)
    }
    var campHunterMeat: Int {
        hunterAutomationUnlocked ? hunterAutomationMeatPerCycle : 1
    }
    var huntingAutomationStats: HuntingAutomationStats {
        HuntingAutomationStats(count: hunterAutomationCount,
                               isUnlocked: hunterAutomationUnlocked,
                               interval: hunterAutomationInterval,
                               attackDamage: hunterAutomationAttackDamage,
                               bounty: hunterAutomationBounty,
                               meatPerCycle: hunterAutomationMeatPerCycle)
    }

    // MARK: Regional survival tuning

    var playerMaxHealth: Int { Tuning.basePlayerMaxHealth + regionalChapter.playerHealthBonus }
    var bearMaxHealth: Int {
        max(Tuning.bearHP, Int((Double(Tuning.bearHP) * regionalChapter.bearHealthMultiplier).rounded(.up)))
    }
    var bearAttackDamage: Int {
        Tuning.baseBearAttackDamage + max(0, frontierChapter - 1) / 2
    }

    /// Expedition guards are elite wildlife: noticeably tougher and harder
    /// hitting than camp bears, so securing a region is a real fight and
    /// not a walk-by errand.
    var expeditionGuardMaxHealth: Int {
        max(bearMaxHealth + 2, Int((Double(bearMaxHealth) * 1.5).rounded(.up)))
    }
    var expeditionGuardDamage: Int { bearAttackDamage + 1 }

    /// Regions fully secured and claimed.  Later OPEN FRONTIERs require the
    /// previous run rewarded, so the count is derivable from the unlocked
    /// chapter — no extra save key needed.
    var securedRegionCount: Int {
        guard expeditionState.unlockedChapter > 0 else { return 0 }
        let pendingCurrent = (expeditionState.run?.phase == .rewarded) ? 0 : 1
        return max(0, expeditionState.unlockedChapter - pendingCurrent)
    }

    var bearBounty: Int { Tuning.bearBounty + frontierLevel(for: .huntersLodge) * 3 }
    var bearMeatDrop: Int { Tuning.bearMeatDrop + frontierLevel(for: .huntersLodge) / 2 }
    var bearRespawnSeconds: TimeInterval {
        max(6, Tuning.bearRespawn - TimeInterval(frontierLevel(for: .huntersLodge)) * 1.1)
    }
    var maxBears: Int {
        min(5, (isBuilt("expand") ? 2 : 1) + frontierLevel(for: .huntersLodge) / 2)
    }
    var cookSeconds: TimeInterval {
        max(1.4, Tuning.cookSeconds * pow(0.90, Double(frontierLevel(for: .fieldKitchen))))
    }
    /// The oven's visible plate pile is the game's cooked-food buffer —
    /// meals wait there (not in the pack) until the player hauls them.
    /// Field Kitchen investment grows how much can wait.
    var cookedPileCapacity: Int {
        min(14, Tuning.cookedPileMax + frontierLevel(for: .fieldKitchen) * 2)
    }
    var carryCapacity: Int {
        var capacity = Tuning.baseCapacity
        if isBuilt("expand") { capacity += 4 }
        if isBuilt("mega") { capacity += 8 }
        capacity += frontierLevel(for: .supplyDepot) * 4
        return capacity
    }
    var chiefSpeed: CGFloat {
        Tuning.chiefSpeed * (isBuilt("mega") ? 1.12 : 1.0)
    }

    /// Seconds between the Chief's axe swings. The Bigger Pack step also
    /// brings a sharper axe: about 17% faster chopping.
    var chopInterval: TimeInterval { isBuilt("mega") ? 0.30 : Tuning.chopInterval }
    var helperSpeed: CGFloat {
        Tuning.helperSpeed * (1 + CGFloat(frontierLevel(for: .lumberDepot)) * 0.06)
    }
    var mealPrice: Int {
        let base = Tuning.mealValue + frontierLevel(for: .fieldKitchen) * 5
        // Active play must stay relevant against chapter-scaled prices, so
        // meals also appreciate with the frontier chapter.
        let chapterBoost = 1 + Double(max(0, frontierChapter - 1)) * 0.10
        let boosted = max(base, Int((Double(base) * chapterBoost).rounded()))
        return boosted * (isBuilt("hall") ? 2 : 1)
    }

    // MARK: Food-service progression

    /// Starts deliberately small, then grows two ways: every camp chapter
    /// adds standing room, and paid Counter Racks / annex expansions add
    /// more on top — service throughput keeps scaling all game long.
    var counterCapacity: Int {
        let racks = frontierLevel(for: .counterRacks)
        let annexExpansion = max(0, frontierLevel(for: .secondCounter) - 1)
        let chapterGrowth = min(12, max(0, frontierChapter - 1) * 2)
        return min(48, Tuning.baseCounterCapacity + chapterGrowth + racks * 4 + annexExpansion * 2)
    }

    /// The line lengthens with chapters and Waiting Shelter levels. The
    /// Service Annex doubles the queue frontage (two columns), so its cap
    /// is higher; single-counter lines stay short enough to read on a
    /// portrait screen.
    var queueCapacity: Int {
        let chapterGrowth = max(0, frontierChapter - 1) / 2
        let cap = secondCounterUnlocked ? 16 : 9
        return min(cap, Tuning.baseQueueSlots + chapterGrowth + frontierLevel(for: .waitingShelter) * 2)
    }

    /// Customers arrive faster with every Heated Trail level *and* every
    /// chapter, so late-game demand keeps pace with late-game capacity.
    var villagerSpawnSeconds: TimeInterval {
        let crierBoost = pow(0.88, Double(frontierLevel(for: .townCrier)))
        let chapterBoost = pow(0.95, Double(max(0, frontierChapter - 1)))
        return max(2.0, Tuning.villagerSpawnEvery * crierBoost * chapterBoost)
    }

    /// Customers also walk faster in later chapters (and along a Heated
    /// Trail) so longer lines cycle briskly instead of shuffling.
    var villagerWalkSpeed: CGFloat {
        let chapterBoost = 1 + CGFloat(max(0, frontierChapter - 1)) * 0.04
        let crierBoost = 1 + CGFloat(frontierLevel(for: .townCrier)) * 0.05
        return min(195, 120 * chapterBoost * crierBoost)
    }

    var fisheryUnlocked: Bool { frontierLevel(for: .iceFishery) > 0 }
    var secondCounterUnlocked: Bool { frontierLevel(for: .secondCounter) > 0 }
    var secondServerUnlocked: Bool { frontierLevel(for: .secondServer) > 0 }
    var beaconLevel: Int { frontierLevel(for: .auroraBeacon) }
    var expeditionUnlocked: Bool { beaconLevel > 0 }
    var counterCount: Int { 1 + min(1, frontierLevel(for: .secondCounter)) }
    var automaticServerCount: Int {
        (isBuilt("server") ? 1 : 0) + min(1, frontierLevel(for: .secondServer))
    }
    var serviceInterval: TimeInterval {
        let annexSpeed = pow(0.92, Double(max(0, frontierLevel(for: .secondCounter) - 1)))
        let crewSpeed = pow(0.90, Double(max(0, frontierLevel(for: .secondServer) - 1)))
        return max(0.24, 0.50 * annexSpeed * crewSpeed)
    }
    var fishCatchSeconds: TimeInterval {
        max(1.05, 2.55 * pow(0.90, Double(max(0, frontierLevel(for: .iceFishery) - 1))))
    }
    var fishCustomerChance: Double {
        fisheryUnlocked ? min(0.48, 0.28 + Double(frontierLevel(for: .fieldKitchen)) * 0.025) : 0
    }
    var fishPrice: Int {
        let base = Tuning.fishValue + frontierLevel(for: .fieldKitchen) * 5
            + frontierLevel(for: .iceFishery) * 7
        let chapterBoost = 1 + Double(max(0, frontierChapter - 1)) * 0.12
        let boosted = max(base, Int((Double(base) * chapterBoost).rounded()))
        return boosted * (isBuilt("hall") ? 2 : 1)
    }

    /// The finale is active only on v3 OPEN FRONTIER pads. Older, partially
    /// paid saves never gain a surprise non-cash requirement.
    var frontierTrialActive: Bool {
        expeditionUnlocked && step >= Tuning.steps.count &&
            frontierStep >= serviceScheduleStartIndex &&
            currentStep?.frontierProject == .openFrontier
    }

    var frontierTrialProgress: FrontierTrialProgress {
        let chapter = max(1, frontierChapter)
        return FrontierTrialProgress(
            bears: trialBearHunts,
            bearTarget: min(18, 4 + chapter / 2),
            meals: trialMealsServed,
            mealTarget: min(36, 8 + chapter),
            lumberShipments: trialLumberShipments,
            lumberTarget: min(22, 5 + chapter / 2)
        )
    }

    var frontierTrialReward: Int {
        guard frontierTrialActive, let price = currentStep?.price else { return 0 }
        let beaconBonus = 1 + Double(max(0, beaconLevel - 1)) * 0.08
        return max(250, Int((Double(price) * 0.30 * beaconBonus).rounded()))
    }

    func recordTrialBearHunt() {
        guard frontierTrialActive else { return }
        trialBearHunts += 1
        save()
    }

    func recordTrialMealServed() {
        guard frontierTrialActive else { return }
        trialMealsServed += 1
        save()
    }

    func recordTrialLumberShipment() {
        guard frontierTrialActive else { return }
        trialLumberShipments += 1
        save()
    }

    // MARK: Expedition API

    /// The chapter whose expedition is currently active.  `nil` until the
    /// first OPEN FRONTIER after the Aurora Beacon has been paid off.
    var unlockedExpeditionChapter: RegionalChapter? {
        guard expeditionState.unlockedChapter > 0 else { return nil }
        return Tuning.regionalChapter(number: expeditionState.unlockedChapter)
    }

    /// The player's live expedition run, if any.  The run survives a
    /// `rewarded` phase so the HUD can still show "FRONTIER OPENED" copy.
    var currentExpeditionRun: ExpeditionRun? {
        expeditionState.run
    }

    /// The current persistent location (camp or expedition).  Used by
    /// the scene on relaunch to decide whether to rebuild the saved
    /// expedition or stay in camp.  Read-only.
    var expeditionLocation: ExpeditionLocation {
        expeditionState.location
    }

    /// True when the player is in camp, has a live run, and the chief is
    /// allowed to enter the trailhead.  Section 4.3 / 7.3.
    var canEnterUnlockedExpedition: Bool {
        guard let run = expeditionState.run else { return false }
        guard expeditionState.location == .camp else { return false }
        // A rewarded run has already been claimed — no re-entry.
        guard run.phase != .rewarded else { return false }
        return true
    }

    /// True when the current run has all caches + guards collected.  This
    /// is the same condition that flips the phase to `readyToClaim` and is
    /// what the return gate checks before paying out.
    var currentExpeditionIsSecured: Bool {
        guard let run = expeditionState.run else { return false }
        return run.hasCollectedAllCaches() && run.hasDefeatedAllGuards()
    }

    /// Move the persistent state from camp to expedition.  Returns the
    /// live run on success, nil when no run is active or the run is
    /// already rewarded.  Idempotent: a repeat call is a no-op.
    @discardableResult
    func enterUnlockedExpedition() -> ExpeditionRun? {
        guard var run = expeditionState.run else { return nil }
        guard run.phase != .rewarded else { return nil }
        guard expeditionState.location == .camp else { return run }
        run = normalizeRunPhase(run)
        expeditionState.location = .expedition
        expeditionState.run = run
        save()
        return run
    }

    /// Always sets the persistent location back to camp.  The run record
    /// is preserved so progress and reward status are remembered.
    func returnToCampFromExpedition() {
        guard expeditionState.location != .camp else { return }
        expeditionState.location = .camp
        save()
    }

    /// Record collection of a single cache.  Only `cache.a` / `cache.b` /
    /// `cache.c` are accepted.  Duplicate calls and force-quit replays
    /// are no-ops.  Returns the updated run on success.
    @discardableResult
    func recordExpeditionCache(id: String) -> ExpeditionRun? {
        guard ExpeditionRun.allowedCacheIDs.contains(id) else { return nil }
        guard var run = expeditionState.run else { return nil }
        guard run.phase != .rewarded else { return run }
        if !run.claimedCacheIDs.contains(id) {
            run.claimedCacheIDs = (run.claimedCacheIDs + [id]).sorted()
        }
        run = normalizeRunPhase(run)
        expeditionState.run = run
        save()
        return run
    }

    /// Record defeat of a single bear guard.  Only `guard.a` / `guard.b`
    /// are accepted.  Duplicate calls and force-quit replays are no-ops.
    /// Returns the updated run on success.
    @discardableResult
    func recordExpeditionGuardDefeat(id: String) -> ExpeditionRun? {
        guard ExpeditionRun.allowedGuardIDs.contains(id) else { return nil }
        guard var run = expeditionState.run else { return nil }
        guard run.phase != .rewarded else { return run }
        if !run.defeatedGuardIDs.contains(id) {
            run.defeatedGuardIDs = (run.defeatedGuardIDs + [id]).sorted()
        }
        run = normalizeRunPhase(run)
        expeditionState.run = run
        save()
        return run
    }

    /// Pay the stored reward when (and only when) the run is in
    /// `readyToClaim`.  Adds money, flips phase to `rewarded`, and writes
    /// the blob.  Repeated calls return 0.
    @discardableResult
    func claimExpeditionRewardIfEligible() -> Int {
        guard var run = expeditionState.run else { return 0 }
        guard run.phase == .readyToClaim else { return 0 }
        let reward = creditIncome(run.reward)
        run.phase = .rewarded
        expeditionState.location = .camp
        expeditionState.run = run
        save()
        return reward
    }

    /// The phase bookkeeping is centralized so every mutation keeps the
    /// phase honest with the collected/defeated arrays.
    private func normalizeRunPhase(_ run: ExpeditionRun) -> ExpeditionRun {
        var copy = run
        if copy.phase == .rewarded { return copy }
        if copy.isSecured() {
            copy.phase = .readyToClaim
        } else if copy.phase == .readyToClaim {
            copy.phase = .active
        }
        return copy
    }
    var campTier: Int {
        guard isBuilt("expand") else { return 1 }
        return 2 + frontierLevel(for: .openFrontier)
    }

    private func weaponDamage(at level: Int) -> Int {
        Tuning.baseWeaponDamage + max(0, level) * Tuning.weaponDamagePerUpgrade
    }

    private func nextFrontierOffer(for project: FrontierProject) -> BuildStep {
        let startIndex = step < Tuning.steps.count ? 0 : frontierStep
        // The longest gap is the legacy chapter remainder plus one 9-pad
        // regional chapter, so this remains deterministic and allocation-free.
        let searchCount = max(64, serviceScheduleStartIndex - startIndex + 34)
        for index in startIndex..<(startIndex + searchCount) {
            let offer = frontierBuildStep(at: index)
            if offer.frontierProject == project { return offer }
        }

        // All focused projects are present in every regional chapter. This is
        // merely a defensive fallback for a corrupted persisted schedule.
        assertionFailure("Could not locate next \(project) frontier offer")
        return Tuning.regionalFrontierStep(at: Tuning.frontierCycle.count,
                                           startingChapter: 1,
                                           keyIndex: Tuning.frontierCycle.count)
    }

    private func frontierBuildStep(at index: Int) -> BuildStep {
        let safeIndex = max(0, index)
        guard safeIndex >= serviceScheduleStartIndex else {
            return Self.version2FrontierBuildStep(at: safeIndex,
                                                  regionalScheduleStartIndex: regionalScheduleStartIndex)
        }
        let startingChapter = Self.version2FrontierBuildStep(
            at: serviceScheduleStartIndex,
            regionalScheduleStartIndex: regionalScheduleStartIndex
        ).frontierLevel
        return Tuning.serviceFrontierStep(at: safeIndex - serviceScheduleStartIndex,
                                          startingChapter: startingChapter,
                                          keyIndex: safeIndex)
    }

    private func rebuildCompletedFrontierLevels() {
        guard frontierStep > 0 else { return }
        for index in 0..<frontierStep {
            if let project = frontierBuildStep(at: index).frontierProject {
                completedFrontierLevels[project, default: 0] += 1
            }
        }
    }

    private static func legacyScheduleBoundary(step: Int, frontierStep: Int) -> Int {
        guard frontierStep > 0 else { return 0 }
        let chapter = max(0, frontierStep) / Tuning.frontierCycle.count
        return (chapter + 1) * Tuning.frontierCycle.count
    }

    private static func version2FrontierBuildStep(at index: Int,
                                                  regionalScheduleStartIndex: Int) -> BuildStep {
        let safeIndex = max(0, index)
        guard safeIndex >= regionalScheduleStartIndex else {
            return Tuning.frontierStep(at: safeIndex)
        }
        let startingChapter = regionalScheduleStartIndex / Tuning.frontierCycle.count + 1
        return Tuning.regionalFrontierStep(at: safeIndex - regionalScheduleStartIndex,
                                           startingChapter: startingChapter,
                                           keyIndex: safeIndex)
    }

    private static func serviceScheduleBoundary(frontierStep: Int,
                                                regionalScheduleStartIndex: Int) -> Int {
        let activeIndex = max(0, frontierStep)
        let active = version2FrontierBuildStep(at: activeIndex,
                                               regionalScheduleStartIndex: regionalScheduleStartIndex)
        // New players still learn one complete nine-project regional chapter
        // before the more demanding service economy arrives in chapter III.
        // Existing players keep every remaining pad in their active chapter.
        let protectedChapter = max(2, active.frontierLevel)
        var cursor = activeIndex
        while version2FrontierBuildStep(at: cursor,
                                        regionalScheduleStartIndex: regionalScheduleStartIndex)
            .frontierLevel <= protectedChapter {
            cursor += 1
        }
        return cursor
    }

    private func save(now: Date = Date(), flush: Bool = false) {
        lastActiveAt = max(lastActiveAt, now)
        persistCamp(flush: flush)
    }

    private func persistCamp(flush: Bool = false) {
        let snapshot = CampSave(
            money: money, extendedMoney: money == Int.max ? wallet.groups : nil,
            step: step, frontierStep: frontierStep, paidIntoCurrentPad: paidIntoCurrentPad,
            regionalScheduleStartIndex: regionalScheduleStartIndex,
            serviceScheduleStartIndex: serviceScheduleStartIndex, lastActiveAt: lastActiveAt,
            trialBearHunts: trialBearHunts, trialMealsServed: trialMealsServed,
            trialLumberShipments: trialLumberShipments, expedition: expeditionState,
            inventory: inventory, rewards: campRewards, retirements: retirements, trailblazer: trailblazer, bonusQuarters: bonusQuarters
        )
        _ = writeCamp(snapshot, flush: flush)
    }

    private func writeCamp(_ snapshot: CampSave, flush: Bool) -> Bool {
        guard let encoded = try? JSONEncoder().encode(snapshot) else {
            assertionFailure("Could not encode the camp snapshot")
            return false
        }
        defaults.set(encoded, forKey: campSaveKey)
        if flush { defaults.synchronize() }
        return true
    }
}

extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        hypot(other.x - x, other.y - y)
    }

    func lerped(toward target: CGPoint, factor: CGFloat) -> CGPoint {
        CGPoint(x: x + (target.x - x) * factor, y: y + (target.y - y) * factor)
    }
}


/// Local stock is kept in the same defaults suite as the associated economy.
/// Old camps have no snapshot, so the original empty inventory still works.
struct CampInventory: Codable, Equatable {
    let planks, meat, larder, oven, counter, fish, health: Int
}

extension Economy {
    var campInventory: CampInventory? {
        get { inventory }
        set {
            inventory = newValue
            persistCamp()
        }
    }

    func markCampInactive() { save(flush: true) }
}
