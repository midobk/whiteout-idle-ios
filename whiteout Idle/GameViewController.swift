//
//  GameViewController.swift
//  whiteout Idle
//
//  Hosts the SpriteKit view. Builds the GameScene programmatically (we
//  don't use GameScene.sks / Actions.sks from the template).
//
//  Subagent C (issue #2) added the rewarded-ad bridge. The view
//  controller is the only place that holds a `UIViewController` to
//  present the AdMob rewarded ad from, so the scene drives the
//  presentation via the `rewardedAdPresenter` closure rather than
//  reaching for the ad service directly. The closure is the seam
//  between SpriteKit and UIKit; the scene owns the rules of "should
//  the player be allowed to press the horn right now?" and the view
//  controller owns "what does it mean to present a rewarded ad on
//  iOS in this build?".
//

import UIKit
import SpriteKit

class GameViewController: UIViewController {

    // MARK: - Rewarded-ad bridge (subagent C)
    //
    // The closure the scene calls when the player taps an eligible
    // horn. The two parameters are:
    //   - reward: a no-arg closure the view controller fires after the
    //     AdMob `userDidEarnRewardHandler` lands.
    //   - failure: an `(Error) -> Void` the view controller fires when
    //     AdMob reports `didFailToPresentFullScreenContentWithError`,
    //     the ad is not ready, or another presentation is already in
    //     flight.
    //
    // The scene uses `reward` to (eventually) post the
    // `bearRushRewardEarned` notification; the view controller itself
    // does NOT touch the bear-rush controller. The scene keeps the
    // `requestRushPresentation` path on its side so the canUseHorn
    // gate and the toast-side-effects stay where the rest of the
    // gameplay logic lives.
    //
    // Set to nil by default. `GameScene.didMove(to:)` assigns the real
    // closure; the view controller reads `RewardedAdProvidingBox.shared`
    // to do the actual AdMob work.
    var rewardedAdPresenter: ((@escaping () -> Void, @escaping (Error) -> Void) -> Void)?

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        guard let view = self.view as? SKView else { return }
        view.ignoresSiblingOrder = true
        // Performance counters are useful during development but they read as
        // an unfinished build on-device and cover the primary action button.
        view.showsFPS = false
        view.showsNodeCount = false

        let scene = GameScene(size: view.bounds.size)
        scene.scaleMode = .resizeFill
        // Subagent C: keep a back-reference so the ad bridge can fire
        // a `reward` callback that includes the view controller as the
        // presentation source. The scene uses a `weak` reference, so
        // we don't need to null this on `viewWillDisappear` — the
        // closure the scene installs also captures self weakly.
        scene.viewController = self
        view.presentScene(scene)

        // Subagent C: belt-and-braces preload. `AppDelegate` already
        // preloads at launch, but the first scene's `didMove` runs
        // before the AppDelegate preload's `preload()` is observable
        // to the horn CTA — calling `preload()` here ensures the
        // service's load is in flight by the time the CTA is first
        // refreshed. The service is idempotent so the second call
        // is a no-op if the first already started a load.
        RewardedAdProvidingBox.shared.preload()
        // A2: warm whichever ASSET_SPEC atlases ship (none until art lands).
        ArtCatalog.preloadAvailableAtlases()
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    override var prefersStatusBarHidden: Bool {
        return true
    }
}
