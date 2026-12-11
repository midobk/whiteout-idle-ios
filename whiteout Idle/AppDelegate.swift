//
//  AppDelegate.swift
//  whiteout Idle
//
//  Created by Mehdi Bakkali Maassom on 2026-07-18.
//

import GoogleMobileAds
import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?
    private var snapshotTimer: Timer?

    /// A5: write the live save, then snapshot it to the vault.
    static func persistAndSnapshot(reason: String) {
        Economy.shared.persistNow()
        let snap = SaveVault.shared.snapshot()
        #if DEBUG
        print("WI_SAVE \(reason) money=\(Economy.shared.money) sequence=\(snap?.sequence ?? -1)")
        #endif
    }


    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        #if DEBUG
        // A1: must run before anything touches Economy.shared.
        DebugHarness.shared.applyAtLaunch()
        #endif
        // A5: restore from a snapshot only if the live save is missing or
        // invalid, before anything touches Economy.shared.
        SaveVault.shared.restoreIfNeeded()
        Economy.shared.onPadCompleted = { SaveVault.shared.snapshot() }
        #if DEBUG
        print("WI_SAVE launch money=\(Economy.shared.money) step=\(Economy.shared.step) "
              + "fstep=\(Economy.shared.frontierStep) slots=\(SaveVault.shared.readSlots().count)")
        #endif
        snapshotTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated { Self.persistAndSnapshot(reason: "timer") }
        }

        // Bootstrap Google Mobile Ads. This must run on the main thread and
        // BEFORE any `RewardedAd.load(...)` call. The completion handler
        // is for diagnostic logging only; it does NOT block ad loading —
        // the SDK will start serving requests as soon as initialization is
        // done in the background.
        MobileAds.shared.start { initializationStatus in
            // We log adapter count at boot; this is the only signal we get
            // for "did init succeed?" without having to attempt a load.
            let adapterCount = initializationStatus.adapterStatusesByClassName.count
            #if DEBUG
            print("🪙 AdMob initialization complete: \(adapterCount) adapter(s) ready")
            #endif
        }

        // Wire up the shared rewarded-ad service. We construct it after
        // `start()` (so the SDK is at least kicking off) and immediately
        // call `preload()` so the first Hunting Horn tap is instant.
        let adService = AdMobRewardedAdService()
        RewardedAdProvidingBox.shared = adService
        adService.preload()

        return true
    }

    func applicationWillResignActive(_ application: UIApplication) {
        // Sent when the application is about to move from active to inactive state. This can occur for certain types of temporary interruptions (such as an incoming phone call or SMS message) or when the user quits the application and it begins the transition to the background state.
        // Use this method to pause ongoing tasks, disable timers, and invalidate graphics rendering callbacks. Games should use this method to pause the game.
        // Hunting Horn (issue #2 subagent D): a rush in flight must be
        // cancelled the moment the app loses foreground, regardless of
        // whether it is briefly resigning (incoming call) or fully
        // backgrounding (user pressed home). The scene observes the
        // posted notification and decides whether the controller is
        // actually active — AppDelegate stays decoupled from SpriteKit.
        NotificationCenter.default.post(name: .bearRushAppBackgrounded, object: nil)
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
        // Hunting Horn: also fire on a full backgrounding — `willResignActive`
        // already posted for the resign path, but a fast app-switch that
        // skips resign (rare, but observed on some iOS 18 builds) will
        // only land here. The scene's observer is idempotent against
        // duplicate posts (the controller's `cancelRush` is a no-op when
        // the state is already `.inactive` or `.cooldown`).
        NotificationCenter.default.post(name: .bearRushAppBackgrounded, object: nil)
        // A5 step 4: explicit save on background, plus a vault snapshot.
        Self.persistAndSnapshot(reason: "background")
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Called as part of the transition from the background to the active state; here you can undo many of the changes made on entering the background.
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Restart any tasks that were paused (or not yet started) while the application was inactive. If the application was previously in the background, optionally refresh the user interface.
    }


}
