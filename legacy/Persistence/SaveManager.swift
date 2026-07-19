//
//  SaveManager.swift
//  whiteout Idle
//

import Foundation

struct SavedGame: Codable {
    let resources: [ResourceType: Int]
    let buildings: [UUID: BuildingInstance]
    let furnaceHeat: Double
    let lastSavedAt: Date
    let campaignStep: Int

    init(from state: GameState) {
        resources = state.resources
        buildings = state.buildings
        furnaceHeat = state.furnaceHeat
        lastSavedAt = state.lastSavedAt
        campaignStep = state.campaignStep
    }
}

enum SaveManager {
    // A new progression schema deliberately starts a fresh, one-worker camp.
    // The old v1 snapshot is left untouched, so this upgrade never deletes it.
    private static let key = "whiteoutIdle.snapshot.v2"

    static func save(state: GameState) {
        guard let data = try? JSONEncoder().encode(SavedGame(from: state)) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func load() -> SavedGame? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SavedGame.self, from: data)
    }
}
