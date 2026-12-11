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

/// Where a cash payout came from (income attribution for telemetry,
/// balancing and analytics).
enum IncomeSource {
    /// `meal` = served with the chief at the counter; `servedMeal` = served by a hired server.
    case plankSale, bearBounty, meal, servedMeal, workerLumber, hunterPatrol, reward
}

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

    /// A4 (plan/BALANCE.md): prices rise gently in cycle order so each pad
    /// costs about the same minutes of income as the camp grows inside a
    /// chapter. OPEN FRONTIER is the finale and may take up to 10 min.
    var basePrice: Int {
        switch self {
        case .lumberDepot: return 1_500
        case .huntersLodge: return 1_600
        case .fieldKitchen: return 1_700
        case .supplyDepot: return 1_950
        case .lumberCrew: return 2_250
        case .weaponForge: return 2_350
        case .workerPacks: return 2_450
        case .hunterPatrol: return 2_550
        case .counterRacks: return 1_800
        case .waitingShelter: return 2_150
        case .townCrier: return 2_050
        case .iceFishery: return 2_800
        case .secondCounter: return 2_700
        case .secondServer: return 2_900
        case .auroraBeacon: return 3_000
        case .openFrontier: return 4_500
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
        case .hunterPatrol: return "Hunters bring in automatic rewards."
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
    static let plankValue = 2
    static let mealValue = 10
    static let bearBounty = 6
    static let chopInterval: TimeInterval = 0.36
    static let treeHits = 3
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
        BuildStep(key: "helper2", title: "HIRE LUMBERJACK", price: 300, position: CGPoint(x: 170, y: -60)),
        BuildStep(key: "mega", title: "BIGGER PACK", price: 420, position: CGPoint(x: -170, y: -60)),
        BuildStep(key: "hall", title: "GRAND CABIN", price: 600, position: CGPoint(x: -190, y: 320)),
        // Appended after "hall" on purpose: saves that already finished the
        // old 8-step camp (step == 8) pick this up as their next objective
        // without disturbing their frontier index.
        BuildStep(key: "server", title: "HIRE SERVER", price: 800, position: CGPoint(x: 0, y: -150)),
        BuildStep(key: "runner", title: "HIRE RUNNER", price: 1_000, position: CGPoint(x: 0, y: 90))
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

    /// Chapter n's price multiplier, solved in A4 for Ch1-8 (index 0 = Ch1).
    /// Ch1-12 are solved against measured income (Ch10-11 interpolated).
    static let solvedChapterPriceMultipliers: [Double] = [
        1.431, 3.046, 6.012, 14.022, 30.429, 61.754,
        121.679, 239.853, 432.552, 719.951, 1_203.338, 1_856.523
    ]
    /// Past the table, prices follow how income actually compounds: the
    /// late worker growth (x1.065) times a structural term that fades as the
    /// crew grows (one more lumberjack, depot and carry level per chapter).
    /// Fitted to x1.46 at Ch12→13 (measured x1.42/x1.57) and to the iPhone
    /// telemetry at Ch57 (~4.1e9/min automated): ~5.6 min per pad there.
    static let chapterPriceTailWorkerGrowth = 1.065
    static let chapterPriceTailStructuralPower = 3.85

    static let workerIncomeBase = 1.6

    static func chapterPriceMultiplier(_ number: Int) -> Double {
        let chapter = max(1, number)
        let table = solvedChapterPriceMultipliers
        if chapter <= table.count { return table[chapter - 1] }
        let last = Double(table.count)
        return table[table.count - 1]
            * pow(chapterPriceTailWorkerGrowth, Double(chapter) - last)
            * pow(Double(chapter) / last, chapterPriceTailStructuralPower)
    }

    static func regionalChapter(number: Int, projectCount: Int? = nil) -> RegionalChapter {
        let chapter = max(1, number)
        let regions = FrontierRegion.allCases
        let region = regions[(chapter - 1) % regions.count]
        let progress = chapter - 1

        // A4 (plan/BALANCE.md): chapters 1-8 are solved against measured
        // income so the cumulative pacing hits its targets. Later chapters keep
        // prices growing in step with income, so endless chapters stay flat.
        let earlyGrowth = min(progress, 10)
        let lateGrowth = max(0, progress - 10)
        let priceMultiplier = chapterPriceMultiplier(chapter)
        // Worker income compounds slightly below price growth: each chapter
        // takes a bit longer than the last, but progress never stalls into a
        // wall the way a linear income against exponential prices would.
        // A4: x1.6 base and 1.33/chapter (was 1.0 and 1.19) so hands-free
        // income is about 25% at the end of the core camp, ≥ 50% by Ch3 and
        // ≥ 65% by Ch5. Offline earnings scale with it as well.
        let incomeMultiplier = workerIncomeBase * pow(1.33, Double(earlyGrowth)) * pow(1.065, Double(lateGrowth))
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

/// Persistent state. Core camp progress is kept compatible with the existing
/// save keys; `frontierStep` begins at zero for players who already built the
/// Grand Cabin, immediately giving them a meaningful next project.
final class Economy {
    static let shared = Economy(defaults: .standard)

    /// The store every read and write goes through. Tests pass an isolated
    /// `UserDefaults(suiteName:)`; the game uses `.standard` via `shared`.
    private let defaults: UserDefaults

    /// Nothing to tear down; skips the isolated-deinit hop whose iOS 18
    /// back-deploy shim crashes the XCTest host (DECISIONS D-005).
    nonisolated deinit {}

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
    /// One versioned JSON blob for the live expedition state.  Section 5.3
    /// of the implementation plan: this is the only UserDefaults key used
    /// for expedition persistence; everything else rides the existing
    /// frontier / schedule keys.
    private let expeditionStateKey = "arcade.expedition.state.v1"
    /// Hunting Horn: how many times the player has fired the bear rush
    /// during the *current* frontier chapter. Keyed by chapter so a save
    /// that has already cleared chapter 4 does not silently start
    /// chapter 5 with 2 uses banked against the 2-per-trial cap.
    private let hornUsesKeyTemplate = "arcade.hornUses.chapter%d"
    /// Hunting Horn: end of the post-rush cooldown (epoch seconds in the
    /// `Date.timeIntervalSince1970` sense). Shared across chapters — the
    /// horn is on a single global cooldown so swapping chapters mid-
    /// cooldown cannot bypass the wait. The legacy key (`…End`) is kept
    /// forever in case a v2 controller wants the existing schema.
    private let hornCooldownKey = "arcade.hornCooldownEnd"

    private(set) var money: Int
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
    /// How far the clock was behind the last save at the most recent offline
    /// claim (0 when it was not). Diagnostics and tests only.
    private(set) var lastClockRollbackSeconds: TimeInterval = 0
    /// Offline earnings stop accruing after this long away (A5 forward-jump cap).
    static let offlineCapSeconds: TimeInterval = 8 * 60 * 60
    /// Called after a pad completes and the save is written (SaveVault trigger).
    var onPadCompleted: (() -> Void)?
    private var completedFrontierLevels: [FrontierProject: Int]
    private(set) var trialBearHunts: Int
    private(set) var trialMealsServed: Int
    private(set) var trialLumberShipments: Int
    /// Number of bear rushes the player has fired during the current
    /// frontier chapter. Reset to 0 when a new frontier chapter begins
    /// (see `completeCurrentPad`). Persisted under `arcade.hornUses.chapter<number>`.
    private(set) var hornUsesThisTrial: Int = 0
    /// Epoch seconds (`Date.timeIntervalSince1970`) at which the post-rush
    /// cooldown ends. `nil` when the horn is ready. Shared across chapters
    /// so a chapter swap cannot accidentally grant an extra rush.
    private(set) var hornCooldownEndTime: TimeInterval?

    /// The live expedition blob.  All five new mutation APIs (record /
    /// enter / return / claim) write this synchronously and call `save()`.
    private var expeditionState: ExpeditionPersistentState

    init(defaults: UserDefaults) {
        self.defaults = defaults
        money = defaults.integer(forKey: moneyKey)
        let storedStep = min(max(0, defaults.integer(forKey: stepKey)), Tuning.steps.count)
        let storedPaid = max(0, defaults.integer(forKey: paidKey))
        frontierStep = max(0, defaults.integer(forKey: frontierStepKey))
        // Server and runner were appended after the original eight-step camp.
        // A player already inside the Frontier at step 8 has paid-pad money
        // belonging to that Frontier offer, not to the newly inserted server.
        // Grandfather the two helpers and preserve the payment on its true pad.
        let hasCoreScheduleMarker = defaults.object(forKey: coreScheduleVersionKey) != nil
        if !hasCoreScheduleMarker, storedStep == 8,
           frontierStep > 0 || storedPaid > 0 {
            step = Tuning.steps.count
            defaults.set(step, forKey: stepKey)
        } else {
            step = storedStep
        }
        defaults.set(1, forKey: coreScheduleVersionKey)
        paidIntoCurrentPad = storedPaid
        lastActiveAt = defaults.object(forKey: lastActiveKey) as? Date ?? Date()
        trialBearHunts = max(0, defaults.integer(forKey: trialBearsKey))
        trialMealsServed = max(0, defaults.integer(forKey: trialMealsKey))
        trialLumberShipments = max(0, defaults.integer(forKey: trialLumberKey))

        let storedScheduleVersion = defaults.object(forKey: frontierScheduleVersionKey) == nil
            ? 0
            : defaults.integer(forKey: frontierScheduleVersionKey)

        if storedScheduleVersion >= 2 {
            regionalScheduleStartIndex = max(0, defaults.integer(forKey: regionalScheduleStartKey))
        } else {
            // Protect old saves through the end of their active six-project
            // chapter, including a pad that already has money paid into it.
            regionalScheduleStartIndex = Self.legacyScheduleBoundary(step: step,
                                                                      frontierStep: frontierStep)
            defaults.set(regionalScheduleStartIndex, forKey: regionalScheduleStartKey)
        }

        if storedScheduleVersion >= Self.regionalScheduleVersion,
           defaults.object(forKey: serviceScheduleStartKey) != nil {
            serviceScheduleStartIndex = max(0, defaults.integer(forKey: serviceScheduleStartKey))
        } else {
            // Keep the active v2 offer and the remainder of its chapter
            // byte-for-byte stable. New service pads begin next chapter.
            serviceScheduleStartIndex = Self.serviceScheduleBoundary(
                frontierStep: frontierStep,
                regionalScheduleStartIndex: regionalScheduleStartIndex
            )
            defaults.set(serviceScheduleStartIndex, forKey: serviceScheduleStartKey)
        }
        defaults.set(Self.regionalScheduleVersion, forKey: frontierScheduleVersionKey)

        completedFrontierLevels = [:]
        // Initialize the persistent state with a safe default before any
        // helper method runs.  Swift requires every stored property to be
        // set before `self` can be used in another method call.
        expeditionState = .campOnly
        rebuildCompletedFrontierLevels()

        // Expedition blob: load or migrate.  Section 5.6 — a missing key on
        // an Aurora-Beacon save must seed a real run, and a corrupt blob
        // must reset safely without touching money, paid pads, frontier
        // step, schedule boundaries, or the trial counters.
        expeditionState = loadOrMigrateExpeditionState(defaults: defaults)

        // Hunting Horn: load per-chapter use count and global cooldown.
        // This runs LAST so the canonical `frontierChapter` (which reads
        // through `frontierBuildStep` and uses every schedule index) is
        // the same number the player sees in the HUD. Loading before
        // `completedFrontierLevels` and `expeditionState` are initialized
        // would trip Swift's strict init order — the `frontierChapter`
        // computed property transitively reads from those.
        let initialHornChapter = max(1, frontierChapter)
        let hornUsesKey = String(format: hornUsesKeyTemplate, initialHornChapter)
        hornUsesThisTrial = max(0, defaults.integer(forKey: hornUsesKey))
        let storedCooldownEnd = defaults.double(forKey: hornCooldownKey)
        if storedCooldownEnd > 0, storedCooldownEnd > Date().timeIntervalSince1970 {
            hornCooldownEndTime = storedCooldownEnd
        } else {
            hornCooldownEndTime = nil
        }
    }

    /// Decode the expedition blob, run the migration rule, or reset to a
    /// safe camp-only state on any decode failure.  Never throws — every
    /// corrupt-data path lands the player at camp with a sensible fresh
    /// run seeded so advanced saves still get a real region.
    private func loadOrMigrateExpeditionState(defaults: UserDefaults) -> ExpeditionPersistentState {
        let data = defaults.data(forKey: expeditionStateKey)
        if let data, let decoded = try? JSONDecoder().decode(ExpeditionPersistentState.self, from: data) {
            if let sanitized = sanitizeExpeditionState(decoded) {
                return sanitized
            }
            // Sanitization rejected the loaded blob — drop it and start fresh.
            defaults.removeObject(forKey: expeditionStateKey)
        } else if data != nil {
            // Decode failed entirely — drop the bad blob and start fresh.
            defaults.removeObject(forKey: expeditionStateKey)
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
        // If we just created a run during migration, persist it once.
        let state = ExpeditionPersistentState(
            version: ExpeditionPersistentState.currentVersion,
            location: .camp,
            unlockedChapter: chosenChapter,
            run: run
        )
        if let encoded = try? JSONEncoder().encode(state) {
            defaults.set(encoded, forKey: expeditionStateKey)
        }
        return state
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

    func earn(_ amount: Int) {
        money += amount
        save()
    }

    func drainTowardPad(chunk: Int) -> Int {
        guard let offer = currentStep else { return 0 }
        guard !frontierTrialActive || frontierTrialProgress.isReady else { return 0 }
        let remaining = offer.price - paidIntoCurrentPad
        let take = min(chunk, remaining, money)
        guard take > 0 else { return 0 }
        money -= take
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

    func completeCurrentPad() {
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
        if isOpenFrontier {
            trialBearHunts = 0
            trialMealsServed = 0
            trialLumberShipments = 0
            // Hunting Horn: a new frontier chapter (one whose OPEN FRONTIER
            // has just been paid off) gets a fresh 2-rush budget. The
            // previous chapter's saved use count is intentionally left in
            // UserDefaults so an undo / save-rollback could resurrect it;
            // the live `hornUsesThisTrial` counter is what the UI consults.
            hornUsesThisTrial = 0
            // Cooldown is global so a chapter swap cannot grant an extra
            // rush mid-cooldown. We do NOT clear it here — let it expire
            // naturally on the wall clock.
        }
        if openingExpedition {
            createNewExpeditionRunFromCurrentChapter(price: completedStep.price)
        }
        save()
        onPadCompleted?()
    }

    /// Writes every key now (app backgrounding, SaveVault timer).
    func persistNow() {
        save()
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

    /// Only lumber automation earns while away. Hunting, cooking, serving,
    /// and project spending remain active-play decisions. The small capped
    /// rate makes a next-day return helpful without skipping a Frontier tier.
    ///
    /// Clock guard (A5): if the device clock is behind the last save
    /// (`now < lastActive`) the player gets 0 offline credit and the horn
    /// cooldown keeps the time it had left at the last save instead of
    /// counting from the rolled-back clock. Forward jumps are capped at the
    /// offline cap.
    func claimOfflineLumberCash(now: Date = Date()) -> Int {
        let secondsAway = now.timeIntervalSince(lastActiveAt)
        defer { save() }
        if secondsAway < 0 {
            if let cooldownEnd = hornCooldownEndTime {
                let remainingAtSave = max(0, cooldownEnd - lastActiveAt.timeIntervalSince1970)
                hornCooldownEndTime = now.timeIntervalSince1970
                    + min(BearRushTuning.cooldownSeconds, remainingAtSave)
            }
            lastClockRollbackSeconds = -secondsAway
            Analytics.shared.track(event: "clock_rollback",
                                   properties: ["seconds": "\(Int(-secondsAway))"])
            return 0
        }
        guard secondsAway >= 90, lumberjackCount > 0 else { return 0 }
        let cappedMinutes = min(secondsAway, Self.offlineCapSeconds) / 60
        let ratePerMinute = Double(lumberjackCount * workerPlankValue) * 0.35
        let reward = Int(cappedMinutes * ratePerMinute)
        guard reward > 0 else { return 0 }
        money += reward
        return reward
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
    var workerCarryCapacity: Int {
        Tuning.baseWorkerCarryCapacity + workerCarryLevel * Tuning.workerCarryCapacityPerUpgrade
    }
    var workerLumberCarryCapacity: Int { workerCarryCapacity }
    var workerCarryUpgradeCost: Int { nextFrontierOffer(for: .workerPacks).price }
    var nextWorkerCarryUpgrade: WorkerCarryUpgradeOffer {
        let next = nextFrontierOffer(for: .workerPacks)
        return WorkerCarryUpgradeOffer(currentLevel: workerCarryLevel,
                                       nextLevel: workerCarryLevel + 1,
                                       cost: next.price,
                                       currentCapacity: workerCarryCapacity,
                                       nextCapacity: Tuning.baseWorkerCarryCapacity +
                                           (workerCarryLevel + 1) * Tuning.workerCarryCapacityPerUpgrade,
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

    // MARK: Hunting Horn API
    //
    // The horn is a rewarded-ad-backed bear rush. Three responsibilities
    // live here (the state machine itself lives in `BearRushController`):
    //   1. `canUseHorn(now:liveBearCount:hasReadyAd:)` — gate eligibility
    //      before the player is even allowed to see the horn UI's tappable
    //      state. Subagent C (horn UI) consults this once per frame.
    //   2. `recordHornUse(now:)` — called from GameViewController after
    //      the rewarded ad has fired its `onReward` callback. Bumps the
    //      per-trial counter and arms the cooldown.
    //   3. `resetHornUsesForNewTrial()` — called by `completeCurrentPad`
    //      when the frontier schedule crosses a chapter boundary (an
    //      OPEN FRONTIER pad pays off). Restores the 2-rush budget.

    /// Reset the per-trial horn-use budget. Called by `completeCurrentPad`
    /// when an OPEN FRONTIER pad completes and a new frontier chapter
    /// begins. Exposed publicly so a future "skip to next chapter" debug
    /// action can reuse the same reset path.
    func resetHornUsesForNewTrial() {
        hornUsesThisTrial = 0
        save()
    }

    /// True when the player is allowed to press the horn right now.
    /// All seven preconditions must hold:
    ///
    /// 1. A frontier trial is in flight (the OPEN FRONTIER finale is the
    ///    only pad the rush makes sense for — earlier pads have no
    ///    `trialBearHunts` budget to attack).
    /// 2. The bear-hunt target has not yet been hit. A late trial with 18
    ///    kills already does not need more bears.
    /// 3. The per-trial rush budget (`maxRushesPerTrial`) is not yet
    ///    exhausted.
    /// 4. The post-rush cooldown is not armed. The horn UI shows the
    ///    remaining "Horn ready in M:SS" timer from `hornCooldownEndTime`.
    /// 5. The hunting ground has fewer than 2 live bears. The empirical
    ///    lull right after a kill is the moment the player wants the
    ///    rush — mid-fight would just clutter the arena.
    /// 6. A rewarded ad is currently loaded. The ad provider is the
    ///    source of truth here so the horn button cannot enter a "tap,
    ///    fail, frustrated" loop.
    /// 7. The chief is at camp, not on an expedition. Firing the rush
    ///    while the chief is out on a run is meaningless (the bears
    ///    spawn at the camp fence, the chief is not there to fight
    ///    them).
    func canUseHorn(now: TimeInterval, liveBearCount: Int, hasReadyAd: Bool) -> Bool {
        guard frontierTrialActive else { return false }
        let progress = frontierTrialProgress
        guard progress.bears < progress.bearTarget else { return false }
        guard hornUsesThisTrial < BearRushTuning.maxRushesPerTrial else { return false }
        if let cooldownEnd = hornCooldownEndTime, now < cooldownEnd {
            return false
        }
        guard liveBearCount < 2 else { return false }
        guard hasReadyAd else { return false }
        guard expeditionState.location == .camp else { return false }
        return true
    }

    /// Record a successful horn use. Bumps the per-trial counter, arms
    /// the post-rush cooldown (`BearRushTuning.cooldownSeconds`), and
    /// persists. Returns `true` on success, `false` if any precondition
    /// has flipped between `canUseHorn` returning `true` and this call
    /// landing (in which case nothing is mutated).
    ///
    /// The caller (GameViewController, after the rewarded ad fires
    /// `onReward`) is responsible for actually presenting the ad — this
    /// method only commits the counter and the cooldown. We re-check
    /// the gate with the assumption that the ad is now `hasReadyAd:
    /// true` and that the live-bear count is `0` (the lowest, most
    /// permissive value — the precondition is `< 2`). The caller is
    /// expected to have just called `canUseHorn` and only fires the ad
    /// when that returned `true`, so a return of `false` here is
    /// strictly a defensive "the world changed during the ad" path.
    @discardableResult
    func recordHornUse(now: TimeInterval) -> Bool {
        guard canUseHorn(now: now, liveBearCount: 0, hasReadyAd: true) else {
            return false
        }
        hornUsesThisTrial += 1
        hornCooldownEndTime = now + BearRushTuning.cooldownSeconds
        save()
        return true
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
        let reward = max(0, run.reward)
        money += reward
        run.phase = .rewarded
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

    private func save() {
        lastActiveAt = Date()
        defaults.set(money, forKey: moneyKey)
        defaults.set(step, forKey: stepKey)
        defaults.set(frontierStep, forKey: frontierStepKey)
        defaults.set(paidIntoCurrentPad, forKey: paidKey)
        defaults.set(lastActiveAt, forKey: lastActiveKey)
        defaults.set(Self.regionalScheduleVersion, forKey: frontierScheduleVersionKey)
        defaults.set(regionalScheduleStartIndex, forKey: regionalScheduleStartKey)
        defaults.set(serviceScheduleStartIndex, forKey: serviceScheduleStartKey)
        defaults.set(trialBearHunts, forKey: trialBearsKey)
        defaults.set(trialMealsServed, forKey: trialMealsKey)
        defaults.set(trialLumberShipments, forKey: trialLumberKey)
        // Hunting Horn: per-chapter use count (keyed by the canonical
        // chapter the player is currently inside) and the global cooldown
        // timestamp. Writing under the live chapter key lets the next
        // `completeCurrentPad` reset land under the NEW chapter without
        // touching the previous chapter's history.
        let hornChapter = max(1, frontierChapter)
        let hornUsesKey = String(format: hornUsesKeyTemplate, hornChapter)
        defaults.set(hornUsesThisTrial, forKey: hornUsesKey)
        if let cooldownEnd = hornCooldownEndTime {
            defaults.set(cooldownEnd, forKey: hornCooldownKey)
        } else {
            defaults.removeObject(forKey: hornCooldownKey)
        }
        // One synchronous write for the expedition blob.  Section 5.3: this
        // is the only key allowed for expedition state, and every mutation
        // must be durable on return.
        if let encoded = try? JSONEncoder().encode(expeditionState) {
            defaults.set(encoded, forKey: expeditionStateKey)
        }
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
