//
//  BearRushTuning.swift
//  whiteout Idle
//
//  Central tuning constants for the Hunting Horn bear rush. Values were
//  signed off by midobk after empirical playtesting on the iPhone 14 —
//  the cadence, cap, and cooldown were the playtested feel, not a
//  math-derived target.
//
//  Do NOT add per-call magic numbers to `BearRushController` or
//  `GameScene.spawnRushWave`. All rush-shape constants live here so the
//  next tuning pass is a one-file edit.
//

import Foundation

/// Tuning constants for the Hunting Horn bear rush feature. Subagent B
/// (issue #2) owns the rush state machine and the spawn helper, and
/// subagents C / D / E read the values declared here.
enum BearRushTuning {

    /// Total bears spawned across all waves of one rush. 6 == 2 per wave ×
    /// 3 waves; the controller never spawns more than this.
    static let bearsPerRush: Int = 6

    /// Number of waves fired during one rush. The controller schedules the
    /// next wave `secondsBetweenWaves` after the previous one fires.
    static let waveCount: Int = 3

    /// Bears spawned per wave. With `waveCount` = 3 and `bearsPerWave` = 2
    /// each rush adds 6 bears to the hunting ground.
    static let bearsPerWave: Int = 2

    /// Gap between consecutive waves inside a single rush.
    static let secondsBetweenWaves: TimeInterval = 7

    /// Length of the pre-rush warning beat. While the controller is in
    /// `.warning`, no bears have spawned yet — the UI just shows the horn
    /// blast overlay so the player has a moment to reposition.
    static let preRushWarningSeconds: TimeInterval = 2

    /// Post-rush cooldown. The horn is disabled while the controller is in
    /// `.cooldown`; the UI shows "Horn ready in M:SS".
    static let cooldownSeconds: TimeInterval = 90

    /// Max number of rushes a player can fire per frontier trial. The
    /// economy's `canUseHorn` consults this against `hornUsesThisTrial`.
    static let maxRushesPerTrial: Int = 2

    /// Hard cap on live bears during a rush. Matches `Economy.maxBears`
    /// (which is at most 5 in any current chapter) so the rush can NEVER
    /// exceed it: the spawn helper skips individual spawns in a wave if
    /// the cap is already reached. Decoupled from `Economy.maxBears` so
    /// a future economy change can grow the camp cap without silently
    /// also raising the rush density.
    static let safeLiveEnemyLimit: Int = 5
}
