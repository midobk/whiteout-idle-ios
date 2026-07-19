//
//  ResourceType.swift
//  whiteout Idle
//
//  All resource kinds in the game. Each one has a sprite, display name,
//  and a color used for the HUD counter chip.
//

import UIKit

enum ResourceType: String, CaseIterable, Codable {
    case wood
    case meatRaw
    case meatCooked
    case coal
    case coins
    case gems

    var displayName: String {
        switch self {
        case .wood: return "Wood"
        case .meatRaw: return "Raw Meat"
        case .meatCooked: return "Cooked Meat"
        case .coal: return "Coal"
        case .coins: return "Coins"
        case .gems: return "Gems"
        }
    }

    /// Sprite file name (without extension) for the resource icon.
    var iconName: String {
        switch self {
        case .wood: return "wood_bundle"
        case .meatRaw: return "meat_raw"
        case .meatCooked: return "meat_cooked"
        case .coal: return "coal_pile"
        case .coins: return "coin"
        case .gems: return "gem"
        }
    }

    /// Whether this resource is shown in the top HUD bar.
    var shownInHud: Bool {
        switch self {
        case .wood, .meatRaw, .meatCooked, .coal, .coins: return true
        case .gems: return false // gems are premium — shown in a separate modal
        }
    }
}
