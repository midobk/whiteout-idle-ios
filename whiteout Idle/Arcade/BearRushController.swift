//
//  BearRushController.swift
//  whiteout Idle
//
//  The state machine that drives a single Hunting Horn bear rush. The
//  controller owns the rush lifecycle (warning beat → waves → cooldown)
//  and emits callbacks when the scene needs to react.
//
//  Concurrency: `@MainActor` because `GameScene` is a SpriteKit scene and
//  every callback runs on the main thread. The controller is meant to be
//  driven from `GameScene.update(_:currentTime:)` — there is no internal
//  clock or CADisplayLink.
//
//  Idempotency: every callback is fired at most once per (callback,
//  rushID) pair, even if `update(currentTime:)` is called repeatedly with
//  the same time. This matters because the game loop calls `update` on
//  every frame, and a frame that lands exactly on a transition boundary
//  can be advanced through twice in a row by a layout pass.
//

import Foundation

/// State of the bear rush. Read by GameScene / horn UI to decide what to
/// render and whether the horn is tappable.
enum BearRushState: Equatable {
    case inactive
    /// 2-second pre-rush warning beat. No bears spawn yet, UI shows the
    /// "BEAR RUSH INCOMING!" horn blast overlay.
    case warning(rushID: UUID, startedAt: TimeInterval, endsAt: TimeInterval)
    /// Active rush. `currentWave` is the index of the wave that has just
    /// been triggered (0-based, so 0..<BearRushTuning.waveCount).
    case active(rushID: UUID, currentWave: Int, nextWaveAt: TimeInterval)
    /// Post-rush cooldown. Horn is disabled and shows "Horn ready in M:SS".
    case cooldown(endsAt: TimeInterval)
}

/// Reason a rush was cancelled. Used by subagent D (lifecycle hooks) to
/// decide whether to surface a "rush aborted" UI toast or simply log.
/// `manuallyCancelled` and `hornUnavailable` are future-proofing: the
/// current wave fires only the four "organic" reasons but the enum is
/// open so a manual cancel button or a "ad no longer available" path can
/// be added without breaking downstream match statements.
enum BearRushCancelReason: String {
    case appBackgrounded
    case expeditionEntered
    case chiefDefeated
    case trialCompleted
    case manuallyCancelled
    case hornUnavailable
}

/// Owns the bear rush state machine. Single instance per GameScene
/// lifetime. Thread-confined to main (the game loop is main-thread).
@MainActor
final class BearRushController {

    // MARK: - Public read-only state

    /// Current state, updated by `update(currentTime:)`.
    private(set) var state: BearRushState = .inactive

    /// True when the player can press the horn. Reads the live state.
    /// Subagent C (horn UI) should grey the button out when this is false.
    var isHornTappable: Bool { state == .inactive }

    /// Fires the moment a wave should spawn. `waveIndex` is 0-based.
    /// GameScene should call `spawnRushWave(count:)` when this fires.
    /// Never fires more than once per (waveIndex, rushID) pair.
    var onWaveStarted: ((Int) -> Void)?

    /// Fires once when the rush completes all waves. Cooldown begins here.
    /// Subagent D (lifecycle) will hook the "rush complete" toast here.
    var onRushCompleted: (() -> Void)?

    /// Fires once if the rush is cancelled. State resets to .inactive
    /// (NOT cooldown — cooldown only follows a fully-completed rush).
    /// Already-spawned bears are left on screen; the caller decides
    /// whether to remove them.
    var onRushCancelled: ((BearRushCancelReason) -> Void)?

    // MARK: - Private state
    //
    // These properties back the public `state` enum so the controller can
    // decide "did I already fire this callback?" without growing the
    // public surface. They are reset by `startRush` and cleared by
    // `cancelRush` / completion.

    /// ID of the rush currently in flight. Set by `startRush`; cleared
    /// when the rush reaches `.cooldown` or is cancelled back to
    /// `.inactive`. The warning / active state payloads also carry a copy.
    private var activeRushID: UUID?

    /// Index of the next wave that should fire on a wave boundary.
    /// 0 == first wave. Increments after each fire; bounded by
    /// `BearRushTuning.waveCount` (asserted in `update`).
    private var nextWaveIndex: Int = 0

    /// Total waves fired during the current rush. Sanity check — the
    /// controller asserts this never exceeds `BearRushTuning.waveCount`.
    private var totalWavesFired: Int = 0

    /// One-shot guards so the completion / cancellation callbacks each
    /// fire at most once per rush. Cleared on the next `startRush`.
    private var didFireOnRushCompleted: Bool = false
    private var didFireOnRushCancelled: Bool = false

    // MARK: - Rush lifecycle

    /// Begin a new rush. Caller must verify `isHornTappable` first
    /// (this method does NOT re-check eligibility — that's a separate
    /// concern of `Economy.canUseHorn`). Starting while the controller
    /// is already in `.warning` or `.active` is a no-op; starting during
    /// `.cooldown` is a no-op.
    ///
    /// Safe live-enemy cap (subagent D documentation): the controller
    /// does NOT enforce a per-frame spawn cap on the camp. That cap
    /// lives in `GameScene.spawnRushWave`, which uses
    /// `min(economy.maxBears, BearRushTuning.safeLiveEnemyLimit)`.
    /// The rationale is here so a future tuning pass sees the
    /// reasoning: the cap is a scene-side guard because the scene is
    /// the only place that knows how many bears are currently alive;
    /// a controller-side cap would either duplicate that knowledge
    /// or require passing the live bear count into every `update`
    /// call. The controller therefore fires `onWaveStarted` exactly
    /// once per scheduled wave (idempotency contract above) and trusts
    /// the scene to honor the cap. The cap value lives in
    /// `BearRushTuning.safeLiveEnemyLimit`; do NOT raise it without
    /// also raising `Economy.maxBears` or the hunting ground will
    /// visibly overflow on a chapter where the camp cap is lower
    /// than the rush cap.
    func startRush(currentTime: TimeInterval) {
        switch state {
        case .inactive:
            break
        case .warning, .active, .cooldown:
            return
        }

        let rushID = UUID()
        activeRushID = rushID
        nextWaveIndex = 0
        totalWavesFired = 0
        didFireOnRushCompleted = false
        didFireOnRushCancelled = false

        state = .warning(
            rushID: rushID,
            startedAt: currentTime,
            endsAt: currentTime + BearRushTuning.preRushWarningSeconds
        )
    }

    /// Advance the state machine. Call from GameScene's update loop
    /// (after `addChild` etc.). Fires the appropriate callback when a
    /// wave becomes due, when the rush completes, or when transitions
    /// happen. Idempotent: a second call with the same `currentTime`
    /// will not double-fire a callback.
    func update(currentTime: TimeInterval) {
        switch state {
        case .inactive:
            return

        case let .warning(rushID, _, endsAt):
            guard currentTime >= endsAt else { return }
            // The warning beat is over — kick off the first wave.
            activeRushID = rushID
            nextWaveIndex = 0
            state = .active(
                rushID: rushID,
                currentWave: 0,
                nextWaveAt: currentTime + BearRushTuning.secondsBetweenWaves
            )
            // Fire wave 0 immediately on the warning→active boundary so
            // the player sees a wave drop at the same instant the
            // warning overlay clears. (`currentWave` on the state is the
            // wave that was just fired, not the next one.)
            fireWaveStarted(waveIndex: 0)
            // Schedule the next-wave tick.
            nextWaveIndex = 1
            return

        case let .active(rushID, _, nextWaveAt):
            guard currentTime >= nextWaveAt else { return }
            // Fire the next wave.
            let fired = nextWaveIndex
            fireWaveStarted(waveIndex: fired)
            // Either start cooldown (last wave just fired) or queue up
            // the next tick.
            if fired >= BearRushTuning.waveCount - 1 {
                state = .cooldown(endsAt: currentTime + BearRushTuning.cooldownSeconds)
                if !didFireOnRushCompleted {
                    didFireOnRushCompleted = true
                    onRushCompleted?()
                }
                // Clear per-rush bookkeeping now that the rush is done.
                activeRushID = nil
                nextWaveIndex = 0
                totalWavesFired = 0
            } else {
                nextWaveIndex = fired + 1
                state = .active(
                    rushID: rushID,
                    currentWave: fired,
                    nextWaveAt: currentTime + BearRushTuning.secondsBetweenWaves
                )
            }
            return

        case let .cooldown(endsAt):
            guard currentTime >= endsAt else { return }
            state = .inactive
            return
        }
    }

    /// Cancel the current rush. If no rush is active, no-op. If a rush
    /// is active (warning or active), fires `onRushCancelled` and
    /// returns to `.inactive`. Does NOT trigger cooldown.
    func cancelRush(reason: BearRushCancelReason) {
        switch state {
        case .inactive, .cooldown:
            return
        case .warning, .active:
            if !didFireOnRushCancelled {
                didFireOnRushCancelled = true
                onRushCancelled?(reason)
            }
            state = .inactive
            activeRushID = nil
            nextWaveIndex = 0
            totalWavesFired = 0
            // Leave `didFireOnRushCompleted` as-is: a future `startRush`
            // clears it. We deliberately do NOT fire `onRushCompleted`
            // on cancellation — a cancelled rush never completed.
        }
    }

    // MARK: - Private helpers

    /// Emit `onWaveStarted` exactly once per (waveIndex, rushID). The
    /// per-rush `totalWavesFired` count is the single source of truth
    /// for the idempotency guard: any second fire attempt for the same
    /// wave index lands while `totalWavesFired` already includes that
    /// wave, and we drop it.
    private func fireWaveStarted(waveIndex: Int) {
        guard waveIndex >= 0, waveIndex < BearRushTuning.waveCount else {
            assertionFailure("BearRushController: fireWaveStarted called with out-of-range waveIndex \(waveIndex)")
            return
        }
        guard waveIndex == totalWavesFired else {
            // The same wave was already fired; a duplicate `update` call
            // raced with the previous one. Drop silently.
            return
        }
        totalWavesFired += 1
        onWaveStarted?(waveIndex)
    }
}
