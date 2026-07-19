//
//  BuildingType.swift
//  whiteout Idle
//
//  Static configuration for every building kind in the game.
//  Per-level state (production, count, last-collected) lives in GameState.
//

import Foundation

enum BuildingType: String, CaseIterable, Codable {
    case cabin           // Chief's home — produces nothing, just decorative
    case huntersHut      // produces raw meat
    case lumberMill      // produces wood
    case cookhouse       // raw meat → cooked meat
    case furnace         // consumes wood + coal + cooked meat, keeps survivors warm
    case coalMine        // produces coal

    var spriteName: String {
        switch self {
        case .cabin: return "cabin"
        case .huntersHut: return "hunters_hut"
        case .lumberMill: return "lumber_mill"
        case .cookhouse: return "cookhouse"
        case .furnace: return "furnace"
        case .coalMine: return "rock"
        }
    }

    var displayName: String {
        switch self {
        case .cabin: return "Chief's Cabin"
        case .huntersHut: return "Hunter's Hut"
        case .lumberMill: return "Lumber Mill"
        case .cookhouse: return "Cookhouse"
        case .furnace: return "Furnace"
        case .coalMine: return "Coal Pile"
        }
    }

    /// What this building produces per cycle, at the given level. nil = no production.
    /// Returned as (resource, amount per completed production cycle).
    func production(atLevel level: Int) -> (ResourceType, Int)? {
        let lvl = max(level, 1)
        switch self {
        case .cabin, .furnace: return nil
        case .huntersHut: return (.meatRaw, 1 + lvl / 2)
        case .lumberMill: return (.wood, 2 + lvl)
        case .cookhouse: return (.meatCooked, 1 + lvl / 2)
        case .coalMine: return (.coal, 1 + lvl / 2)
        }
    }

    /// Inputs consumed when one production cycle completes. This makes the
    /// cookhouse a useful link in the food chain instead of a second free
    /// resource generator.
    func inputRequirement(atLevel level: Int) -> (ResourceType, Int)? {
        switch self {
        case .cookhouse: return (.meatRaw, max(1, level / 3))
        default: return nil
        }
    }

    /// Seconds per production cycle at the given level.
    func cycleSeconds(atLevel level: Int) -> TimeInterval {
        let lvl = max(level, 1)
        switch self {
        case .huntersHut: return max(2.0, 6.0 - Double(lvl) * 0.4)
        case .lumberMill: return max(2.5, 5.0 - Double(lvl) * 0.3)
        case .cookhouse: return max(3.0, 8.0 - Double(lvl) * 0.4)
        case .coalMine: return max(4.0, 10.0 - Double(lvl) * 0.5)
        default: return 0
        }
    }

    /// Coin cost to upgrade to the next level.
    func upgradeCost(toLevel nextLevel: Int) -> Int {
        switch self {
        case .huntersHut: return 80 * nextLevel
        case .lumberMill: return 60 * nextLevel
        case .cookhouse: return 100 * nextLevel
        case .coalMine: return 120 * nextLevel
        case .furnace: return 200 * nextLevel
        case .cabin: return 0
        }
    }

    /// Footprint in tile units. Each tile = 128pt. Used for layout + tap hit area.
    var footprintTiles: CGFloat {
        switch self {
        case .furnace: return 1.4
        case .cabin, .huntersHut, .lumberMill, .cookhouse, .coalMine: return 1.6
        }
    }
}
