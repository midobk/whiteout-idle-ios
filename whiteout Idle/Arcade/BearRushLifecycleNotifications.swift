//
//  BearRushLifecycleNotifications.swift
//  whiteout Idle
//
//  Cross-scene notification bus for the Hunting Horn bear rush lifecycle.
//  Issue #2 subagent D (this file) needs to cancel an in-flight rush on
//  app backgrounding, on the chief being defeated, on the frontier
//  trial completing mid-rush, and on a stray rewarded-ad callback
//  arriving after the rush has already been cancelled.
//
//  The `BearRushController` is owned by `GameScene` and is therefore
//  main-thread + scene-scoped. But the trigger for several of these
//  events lives in `AppDelegate` (`UIApplication.willResignActive`,
//  `UIApplication.didEnterBackground`) — we cannot couple AppDelegate
//  to the SpriteKit scene. The cleanest decoupling is a
//  `NotificationCenter` event AppDelegate posts and the scene observes.
//
//  All three notifications are posted on the main thread (UIKit's
//  lifecycle hooks are main-only), and the scene's observers are
//  registered on `didMove(to:)` / torn down in `willMove(from:)` so a
//  scene that's been deallocated never responds to a stray event.
//

import Foundation

extension Notification.Name {
    /// Posted by `AppDelegate` when the OS signals the app is about to
    /// lose foreground status (`UIApplication.willResignActiveNotification`
    /// OR `UIApplication.didEnterBackgroundNotification`). The scene
    /// observes this and calls `bearRushController.cancelRush(reason:
    /// .appBackgrounded)` if a rush is in flight. Spawned camp bears
    /// are left in place — the rush has been cancelled, not the bears.
    ///
    /// We deliberately do NOT separate the "resign active" and
    /// "background" hooks into two notifications. The scene's response
    /// is the same in both cases (cancel the rush), so one event
    /// keeps the scene's observer count small and the comment load
    /// honest.
    static let bearRushAppBackgrounded = Notification.Name("whiteoutIdle.bearRushAppBackgrounded")

    /// Posted by `GameViewController` (subagent C's code) immediately
    /// after a rewarded ad fires its `onReward` callback. Subagent D
    /// listens to this and applies the high-level "don't double-reward"
    /// guard: only arm the per-trial counter (`Economy.recordHornUse`)
    /// and start a fresh rush if the controller is currently `.inactive`.
    /// A late callback after a cancel does nothing.
    ///
    /// The `object` payload is unused — the notification is purely a
    /// signal. The scene reads the controller's state directly.
    static let bearRushRewardEarned = Notification.Name("whiteoutIdle.bearRushRewardEarned")
}

// MARK: - Reward handler
//
// The high-level "apply a rewarded-ad result" logic. Pulled out of
// GameScene's notification observer so it is unit-testable without
// instantiating a SpriteKit scene. The scene calls
// `applyReward(recordHornUse: economy.shared.recordHornUse)` from its
// `.bearRushRewardEarned` observer; the test file calls it directly
// with a closure that bumps a local counter.

@MainActor
enum BearRushRewardHandler {

    /// Apply a rewarded-ad reward to the bear rush system. Returns
    /// `true` if a rush was actually started.
    ///
    /// The double-callback guard lives here: if the controller is NOT
    /// in `.inactive` state at the moment of the reward callback (a
    /// stray late callback after the rush was cancelled, a user who
    /// double-tapped the horn, or a rare AdMob iOS 18 quirk where the
    /// earn-reward fires more than once), this function returns
    /// `false` WITHOUT calling `recordHornUse` or `startRush`. Without
    /// this guard, a stray callback would double-increment
    /// `hornUsesThisTrial` and silently push the player over the
    /// 2-rush-per-trial cap.
    ///
    /// The order matters: state check FIRST, then `recordHornUse`,
    /// then `startRush`. `recordHornUse` itself has its own internal
    /// preconditions (trial must be active, cooldown must not be
    /// armed, etc.), and a `false` from it is treated as
    /// "the world changed during the ad" — same end result, no rush
    /// started, no extra counter increment.
    ///
    /// - Parameters:
    ///   - controller: The scene-owned `BearRushController`. The
    ///     function reads `state` and calls `startRush` on it.
    ///   - now: The current scene time (`currentTime` from the
    ///     SpriteKit update loop, or any monotonic time). Forwarded
    ///     to `recordHornUse` so the cooldown arming is consistent
    ///     with the on-screen timer.
    ///   - recordHornUse: A closure that performs the
    ///     `Economy.recordHornUse(now:)` call. Production code passes
    ///     `{ economy.recordHornUse(now: $0) }`; tests pass a closure
    ///     that bumps a local counter so they can assert on the
    ///     double-call guard without polluting `UserDefaults`.
    /// - Returns: `true` if the rush was started, `false` otherwise.
    @discardableResult
    static func applyReward(
        controller: BearRushController,
        now: TimeInterval,
        recordHornUse: (TimeInterval) -> Bool
    ) -> Bool {
        // Double-callback guard. A rush is only allowed to start from
        // the .inactive state. If the controller is anywhere else
        // (warning / active / cooldown), the reward is treated as a
        // stray callback and silently dropped.
        guard controller.state == .inactive else { return false }
        guard recordHornUse(now) else { return false }
        controller.startRush(currentTime: now)
        return true
    }
}
