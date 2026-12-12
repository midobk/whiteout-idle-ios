//
//  GameScene.swift
//  whiteout Idle
//
//  Arcade-idle rebuild, modeled directly on the Whiteout Survival ads:
//  drag a joystick to run the chief around a frozen camp, chop trees into
//  a swaying tower of planks, sell them on a floor pad for cash, pour the
//  cash into dashed build pads, cook bear meat, and feed the line of
//  frozen survivors waiting at the fence.
//

import SpriteKit

final class GameScene: SKScene {
    // MARK: - Layers

    private let world = SKNode()
    private let groundLayer = SKNode()
    private let regionLayer = SKNode()     // biome accents beyond the gate
    private let floorLayer = SKNode()      // camp dirt + fence
    private let padLayer = SKNode()        // floor pads (always underfoot)
    private let actorLayer = SKNode()      // y-sorted: chief, NPCs, trees, buildings
    private let effectLayer = SKNode()     // flying items, chips, bursts
    private let camOverlay = SKNode()      // HUD space

    // Expedition world: a sibling root that is hidden at startup and only
    // ever populated while the chief is on a real expedition.  Section 4.1.
    private let expeditionWorld = SKNode()
    private let expeditionGroundLayer = SKNode()
    private let expeditionPropLayer = SKNode()
    private let expeditionActorLayer = SKNode()
    private let expeditionEffectLayer = SKNode()

    /// The player's current world.  Section 4.1 — `camp` is the home
    /// settlement, `expedition` is the live expedition run map.
    private enum WorldMode { case camp, expedition }
    private var worldMode: WorldMode = .camp {
        didSet { if worldMode != oldValue { AudioDirector.shared.setAmbience(expedition: worldMode == .expedition) } }
    }
    /// True while a fade is running or the chief is being reparented.
    /// Re-entry checks consult this to ignore duplicate transitions.
    private var isWorldTransitioning = false
    /// After a return, entry is locked until the chief has walked far
    /// enough away from the trailhead.  Section 4.3.
    private var expeditionPortalRequiresExit = false

    /// Spawn point for the new expedition trailhead (section 4.3).  This
    /// is deliberately *not* the camp gate — the camp gate is a separate
    /// visual built by `buildCampFloor` that continues to serve the
    /// existing outdoor hunting and worker route.
    private let expeditionTrailheadPosition = CGPoint(x: 0, y: -860)

    private let snowfall = SnowfallNode()
    private let joystick = JoystickNode()
    private let cashHUD = CashHUD()
    private var joystickTouch: UITouch?

    // MARK: - Actors & stations

    private let chief = ChiefNode()
    private let sellPad = SellPadNode()
    private var buyPad: BuyPadNode?

    private var trees: [TreeNode] = []
    private var cookStation: CookStation?
    private var serveTable: ServeTable?
    private var iceFishery: IceFisheryNode?

    private struct QueuedVillager {
        let node: VillagerNode
        let requestedFood: CarryKind
        var settled = false
        var paying = false
    }
    private var queue: [QueuedVillager] = []
    private var campGuests: [VillagerNode] = []
    private var villagerTimer: TimeInterval = 3

    private struct BearAgent {
        let node: BearNode
        var target: CGPoint
        var menacing = false
        var attackCooldown: TimeInterval = 0
    }
    private var bears: [BearAgent] = []
    private var bearRespawnTimer: TimeInterval = 2

    private var helpers: [HelperNode] = []
    private let maxVisibleLumberjacks = 10
    /// Later patrol upgrades improve the same compact crew instead of filling
    /// the hunting ground with dozens of overlapping character sprites.
    private let maxVisibleHunters = 4
    private var serverWorker: ServerWorkerNode?
    private var secondServerWorker: ServerWorkerNode?
    private var runnerWorker: RunnerWorkerNode?
    private enum RunnerTask {
        case toFire
        case working(TimeInterval)     // at the oven: loading meals
        case toCounter
        case depositing(TimeInterval)  // at the counter: unloading
    }
    private var runnerTask: RunnerTask = .toFire
    private struct HunterAgent {
        let node: HunterWorkerNode
        var target: BearNode?
        var attackCooldown: TimeInterval = 0
    }
    private var hunterHelpers: [HunterAgent] = []
    private var facilities: [String: WorkingBuildingNode] = [:]
    private var serviceProps: [FrontierProject: SKNode] = [:]
    /// Tutorial-era bear sign; replaced by the real lodge in the frontier.
    private var hunterSign: SKNode?
    private weak var campGate: FrontierGateNode?

    // MARK: - Expedition state

    /// The trailhead arch in the camp world.  Only exists when the player
    /// can legally enter an expedition.  Visual only; entry is decided in
    /// `updateChief` via a segment-crossing check.
    private var trailhead: ExpeditionTrailheadNode?
    /// Live expedition run while the chief is on the map.
    private var activeExpeditionRun: ExpeditionRun?
    /// Current deterministic layout for the active run.  Recomputed every
    /// time the chief enters an expedition so the chapter's seed produces
    /// the same obstacle / cache / guard positions.
    private var activeExpeditionLayout: ExpeditionLayout?
    private var activeExpeditionDescriptor: ExpeditionLayoutDescriptor?
    private var expeditionReturnGate: ExpeditionReturnGateNode?
    /// Caches and guards the scene is currently rendering.  These are not
    /// the persisted arrays — they're the visible node wrappers, kept so
    /// we can hide/remove them and detect collisions.
    private var expeditionCaches: [String: ExpeditionCacheNode] = [:]
    private struct ExpeditionBearAgent {
        let node: BearNode
        let id: String            // "guard.a" / "guard.b"
        var home: CGPoint
        var attackCooldown: TimeInterval = 0
        /// Once a guard notices the chief prying a cache, it stays hostile
        /// for the rest of the run — guards defend, they don't forget.
        var alerted = false
        var patrolPhase: TimeInterval = 0
    }
    private var expeditionBears: [ExpeditionBearAgent] = []
    private var expeditionObstacles: [ExpeditionObstacleNode] = []
    private var expeditionChiefHitCooldown: TimeInterval = 0
    private var expeditionChiefRespawnCooldown: TimeInterval = 0
    private var expeditionBubblesShown = false
    /// Caches take a held pry-open, not a walk-by touch.  Guards interrupt.
    private var cacheOpeningID: String?
    private var cacheOpenProgress: TimeInterval = 0
    private let cacheOpenSeconds: TimeInterval = 3.2

    private struct GroundPickup {
        let node: SKNode
        let kind: CarryKind
    }
    private var pickups: [GroundPickup] = []

    // MARK: - Hunting Horn (bear rush)
    //
    // The horn is a rewarded-ad-backed bear rush. Subagent B owns the
    // state machine (`BearRushController`) and the spawn discipline
    // (`spawnRushWave` below); subagent C owns the horn button + horn
    // blast overlay; subagent D owns the lifecycle hooks
    // (cancel-on-background, cancel-on-expedition-enter,
    // cancel-on-chief-defeated, cancel-on-trial-completed); subagent E
    // owns the analytics events. This scene just wires the controller
    // into the update loop and exposes the spawn helper.

    private let bearRushController = BearRushController()

    // Subagent C: the top-right horn CTA + the 1-second blast overlay.
    // Both live in `camOverlay` (HUD space) so they follow the camera
    // and ignore the scene's `isPaused` flag — the blast pauses the
    // scene BELOW, not the overlay itself.
    private let hornNode = HuntingHornNode()
    private let hornBlast = HornBlastOverlay()

    /// The view controller that presented this scene. The horn CTA's
    /// tap path needs a `UIViewController` to present the AdMob
    /// rewarded ad from; the view controller sets this on
    /// `viewDidLoad` so the scene can call back into it via the
    /// `rewardedAdPresenter` closure. Weak so a scene deallocated by
    /// the view controller doesn't pin the controller in memory.
    weak var viewController: GameViewController?

    /// Tracks the controller's rush state at the end of the last
    /// update tick. The scene uses this to fire the
    /// `bear_rush_started` analytics and play the blast overlay on
    /// the inactive → warning edge (rather than a fragile hook into
    /// the controller's internal lifecycle). A `weak` observer that
    /// listens to `bearRushRewardEarned` could also work, but the
    /// edge-detect approach is robust against D's notification
    /// observer not being installed yet (D is shipping in parallel).
    private var previousRushState: BearRushState = .inactive

    // MARK: - Subagent E — analytics bookkeeping
    //
    // Per-rush state used to populate the `bear_rush_completed`
    // event. Reset to nil / zero on the .inactive → .warning edge
    // (the rush start) and read in the `onRushCompleted` callback
    // (the rush end). The three values are:
    //   - startTime: the scene clock at the .inactive → .warning
    //     edge, used to compute rushDurationSeconds.
    //   - wavesFired: incremented from the `onWaveStarted`
    //     callback. Always equals BearRushTuning.waveCount on a
    //     full-completion rush, but recorded as a property so a
    //     future tuning change shows up in the analytics trail.
    //   - bearsPlaced: incremented from `spawnRushWave` after the
    //     live-cap clamp. May be less than `wavesFired *
    //     bearsPerWave` if the hunting ground was already saturated
    //     when a wave fired (a future economy / tuning signal).
    private var rushAnalyticsStartTime: TimeInterval?
    private var rushAnalyticsWavesFired: Int = 0
    private var rushAnalyticsBearsPlaced: Int = 0

    // MARK: - Timers / bookkeeping

    private let economy = Economy.shared
    private var lastTime: TimeInterval = 0
    private var sellTimer: TimeInterval = 0
    private var drainTimer: TimeInterval = 0
    private var feedFireTimer: TimeInterval = 0
    private var collectTimer: TimeInterval = 0
    private var serveTimer: TimeInterval = 0
    private var stockTimer: TimeInterval = 0
    private var autoCookTimer: TimeInterval = 0
    private var hunterMeatReserve = 0
    private var fishingTimer: TimeInterval = 0
    private var legacyFishReleaseTimer: TimeInterval = 0
    private var shownFishToast = false
    private var queueFullTimer: TimeInterval = 0
    private var serviceStreak = 0
    private var forestMaintenanceTimer: TimeInterval = 0
    private var trialToastCooldown: TimeInterval = 0
    private var sellSoundGate = 0
    private var shownFullChip = false
    private var toastShownForFirstPlank = false
    private var shownOvenPileToast = false
    private let objectiveArrow = SKNode()
    private var objectiveArrowShown = false
    private let fullChip = SKNode()
    private var chiefHitCooldown: TimeInterval = 0
    private var combatToastCooldown: TimeInterval = 0
    private var hudRefreshTimer: TimeInterval = 0
    #if DEBUG
    private var debugAutoplayVector: CGVector?
    private var debugLaunchApplied = false
    private var debugSnapshotsTaken = 0
    #endif

    // MARK: - Scene lifecycle

    override init(size: CGSize) {
        super.init(size: size)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    override func didMove(to view: SKView) {
        backgroundColor = SKColor(red: 0.88, green: 0.93, blue: 0.98, alpha: 1.0)
        AudioDirector.shared.setAmbience(expedition: false)

        let cam = SKCameraNode()
        // Keep the chief and nearby work readable on a portrait phone while
        // still leaving enough room to see the next destination.
        cam.setScale(1.24)
        camera = cam
        addChild(cam)

        world.addChild(groundLayer)
        world.addChild(regionLayer)
        world.addChild(floorLayer)
        world.addChild(padLayer)
        world.addChild(actorLayer)
        world.addChild(effectLayer)
        addChild(world)

        // Expedition world: a separate sibling root.  Hidden at startup;
        // only populated while the chief is in an expedition (section 4.1).
        expeditionWorld.addChild(expeditionGroundLayer)
        expeditionWorld.addChild(expeditionPropLayer)
        expeditionWorld.addChild(expeditionActorLayer)
        expeditionWorld.addChild(expeditionEffectLayer)
        expeditionWorld.isHidden = true
        addChild(expeditionWorld)

        camOverlay.zPosition = 5000
        cam.addChild(camOverlay)
        camOverlay.addChild(snowfall)
        snowfall.zPosition = 5
        snowfall.makeSnow()
        camOverlay.addChild(joystick)
        joystick.zPosition = 40
        // Keep the HUD in a single, compact corner. Status trays only appear
        // while there is something useful to show.
        // Keep the HUD clear of the notch / rounded corner on real phones.
        let safeTop = max(view.safeAreaInsets.top, 54)
        let safeLeft = view.safeAreaInsets.left
        cashHUD.position = CGPoint(x: -size.width / 2 + safeLeft + 104,
                                   y: size.height / 2 - safeTop - 26)
        cashHUD.setScale(0.88)
        cashHUD.zPosition = 30
        camOverlay.addChild(cashHUD)
        buildObjectiveArrow()
        buildDistanceHaze()

        // Hunting Horn CTA + blast overlay. Both live in camOverlay so
        // they follow the camera through the world. The horn is
        // hidden by default (alpha 0) — its first `refresh` call from
        // the update loop will surface it if the player is on a
        // frontier trial with a bear objective.
        let safeRightForHorn = view.safeAreaInsets.right
        hornNode.layout(in: size, safeTop: safeTop, safeRight: safeRightForHorn)
        hornNode.gameScene = self
        hornNode.onTapped = { [weak self] in
            self?.requestRushPresentation()
        }
        camOverlay.addChild(hornNode)
        hornBlast.isHidden = true
        camOverlay.addChild(hornBlast)

        // Ad-bridge closure. The view controller sets `self` (the
        // scene) on its `viewController` property in `viewDidLoad`;
        // we read that back here so the closure captures both sides
        // weakly. If the view controller went away for any reason
        // (rotation, scene teardown), the closure is a no-op.
        viewController?.rewardedAdPresenter = { [weak self] reward, failure in
            guard let self, let viewController = self.viewController else { return }
            // Subagent E: fire `rewarded_ad_started` immediately
            // before the present call so the analytics trail has a
            // "user pressed the horn → ad started" entry independent
            // of the eventual outcome. Synchronous-failure callbacks
            // (notReady / alreadyPresenting) are caught in the
            // `onFailure` path below — this event captures the
            // moment the present was *dispatched*, not the moment
            // the ad UI appears.
            Analytics.shared.track(
                .rewardedAdStarted,
                properties: [
                    .chapter: String(self.economy.frontierChapter)
                ]
            )
            RewardedAdProvidingBox.shared.presentRewardedAd(
                from: viewController,
                onReward: {
                    Analytics.shared.track(
                        .rewardedAdCompleted,
                        properties: [
                            .chapter: String(self.economy.frontierChapter)
                        ]
                    )
                    // D's notification-based reward handler picks the
                    // rush up from here. Posting is the contract
                    // documented in `BearRushLifecycleNotifications`.
                    NotificationCenter.default.post(
                        name: .bearRushRewardEarned,
                        object: nil
                    )
                    reward()
                },
                onDismiss: {
                    // Per spec: "nothing — the ad lifecycle is over".
                },
                onFailure: { error in
                    let category: String
                    if let rewarded = error as? RewardedAdError {
                        switch rewarded {
                        case .notReady: category = "not_ready"
                        case .alreadyPresenting: category = "already_presenting"
                        case .noRootViewController: category = "no_root_vc"
                        case .presentationFailed: category = "presentation_failed"
                        }
                    } else {
                        category = "unknown"
                    }
                    Analytics.shared.track(
                        .rewardedAdFailed,
                        properties: [
                            .chapter: String(self.economy.frontierChapter),
                            .failureCategory: category
                        ]
                    )
                    failure(error)
                }
            )
        }

        buildGround()
        buildRegionScenery()
        buildCampFloor(animated: false)
        plantForest()
        plantChoppableTrees()

        sellPad.position = Tuning.sellPos
        sellPad.zPosition = -16
        padLayer.addChild(sellPad)

        chief.position = CGPoint(x: 0, y: 20)
        chief.configureHealth(maximum: economy.playerMaxHealth)
        chief.setWeaponLevel(economy.weaponLevel)
        actorLayer.addChild(chief)
        buildFullChip()

        // Replay the full persistent camp, including any completed Frontier
        // projects, then place the next endless objective pad.
        for step in economy.completedSteps {
            applyBuild(step: step, animated: false)
        }
        // Some late unlocks widen the service opening. Rebuilding only the
        // floor after replay keeps the fence consistent with the final save.
        buildCampFloor(animated: false)
        syncLumberHelperCapacity()
        syncHunterHelpers()
        ensureForestSupply(animated: false)
        presentNextBuyPad()
        // The Trailhead is a separate arch from the camp gate (section 4.3).
        // It is purely visual at this stage: the entry trigger lives in
        // `updateChief` and only fires when `canEnterUnlockedExpedition`.
        rebuildExpeditionTrailhead()

        cam.position = CGPoint(x: chief.position.x, y: chief.position.y + 40)
        let offlineCash = economy.claimOfflineLumberCash()
        refreshHUD(force: true)

        if offlineCash > 0 {
            showToast("Your lumber crew earned $\(compactCash(offlineCash)) while you were away.", duration: 3.4)
        } else {
            showToast("Drag anywhere to run.\nChop trees for planks!", duration: 3.2)
        }

        // Section 5.6: restore the saved expedition only after offline
        // lumber is claimed, so the relaunch never pays both.  The
        // expedition is rebuilt against the same deterministic layout
        // the player left, with the chief placed at the layout spawn
        // (a force-quit on the expedition map returns the chief to the
        // expedition world, not to camp).
        restoreExpeditionIfNeeded()

        // Hunting Horn: wire the controller's callbacks. The spawn
        // helper is the only side-effect from the rush; the completion
        // and cancellation callbacks just log for now (subagents C / D
        // will hook the lifecycle and the toast UI).
        wireBearRushControllerCallbacks()
        wireBearRushLifecycleHooks()
    }

    override func willMove(from view: SKView) {
        AudioDirector.shared.stopAmbience()
        // Tear down lifecycle observers so a deallocated scene never
        // responds to a stray `.bearRushAppBackgrounded` or
        // `.bearRushRewardEarned` notification. The controller itself
        // is owned by `self` and is deallocated with us, but a stale
        // observer on `NotificationCenter.default` would still fire
        // the closure (capturing the now-dead `self` weakly) — for
        // cleanliness we explicitly remove them.
        for observer in bearRushNotificationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        bearRushNotificationObservers.removeAll()
        super.willMove(from: view)
    }

    // MARK: - Subagent D — bear rush lifecycle hooks
    //
    // Subagent D (issue #2) owns everything in this MARK block. It
    // owns the cross-scene plumbing for the four "organic" cancel
    // reasons listed in `BearRushCancelReason`:
    //
    //   • .appBackgrounded — posted by AppDelegate when the app
    //     resigns or backgrounds. We observe the notification and
    //     cancel the rush if one is in flight.
    //   • .expeditionEntered — fires inside `beginEnterExpedition`
    //     and `restoreExpeditionIfNeeded`. The rush lives in the
    //     camp world; an expedition entry wipes it.
    //   • .chiefDefeated — fires inside the two `if downed` branches
    //     in the camp / expedition combat paths.
    //   • .trialCompleted — checked every frame in `update(_:currentTime:)`
    //     against `economy.frontierTrialProgress`. When the
    //     bear-hunt target is hit mid-rush, the rush is cancelled
    //     (NOT completed) and already-spawned bears remain on screen.
    //
    // Coordination with subagent C: C owns the horn CTA, the blast
    // overlay, and the GameViewController → reward-ad bridge. None
    // of those touch this region. C is expected to post
    // `.bearRushRewardEarned` from the view controller's `onReward`
    // callback; we listen here and apply the double-callback guard.

    /// Notification observers registered in `didMove(to:)`. Stored so
    /// `willMove(from:)` can tear them down — leaving observers on
    /// a deallocated scene is a leak, not a crash, but a clean teardown
    /// is cheap and correct.
    private var bearRushNotificationObservers: [NSObjectProtocol] = []

    /// Wire the cross-scene notification observers. Called once from
    /// `didMove(to:)`, after `wireBearRushControllerCallbacks()`.
    private func wireBearRushLifecycleHooks() {
        // Safety: if the scene is reattached (rare in this app, but
        // possible in a future multi-window build), strip any stale
        // observers before re-registering.
        for observer in bearRushNotificationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        bearRushNotificationObservers.removeAll()

        let backgroundedObserver = NotificationCenter.default.addObserver(
            forName: .bearRushAppBackgrounded,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // AppDelegate already guaranteed main thread, but `queue:
            // .main` is belt-and-suspenders.
            self?.cancelRushForLifecycle(reason: .appBackgrounded)
        }
        bearRushNotificationObservers.append(backgroundedObserver)

        let rewardObserver = NotificationCenter.default.addObserver(
            forName: .bearRushRewardEarned,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // The double-callback guard lives inside
            // `BearRushRewardHandler.applyReward`. If the controller
            // is not in `.inactive` (a stray callback), the handler
            // returns false and nothing happens. If the controller
            // IS inactive and the economy accepts the horn use, the
            // rush starts on the next frame.
            self?.handleRewardEarned()
        }
        bearRushNotificationObservers.append(rewardObserver)
    }

    /// Cancel the in-flight rush for a lifecycle reason. Centralised so
    /// every cancel site (backgrounding, expedition entry, chief
    /// defeat, trial completion) routes through the same code path
    /// and the same toast UX. A no-op if the controller is already
    /// `.inactive` or `.cooldown` (the controller's `cancelRush`
    /// handles that internally).
    private func cancelRushForLifecycle(reason: BearRushCancelReason) {
        // Cheap pre-check so we don't fire the controller's
        // `onRushCancelled` callback when no rush is in flight
        // (the controller is itself idempotent, but skipping here
        // keeps the toast UX consistent — a cancel toast should
        // never appear when nothing happened).
        switch bearRushController.state {
        case .inactive, .cooldown:
            return
        case .warning, .active:
            break
        }
        bearRushController.cancelRush(reason: reason)
        // The toast is shown from the controller's `onRushCancelled`
        // callback (see `wireBearRushControllerCallbacks`); we don't
        // show one here to avoid a double-toast.
    }

    /// Apply a rewarded-ad result. Routes through
    /// `BearRushRewardHandler.applyReward` so the double-callback
    /// guard is unit-testable. Called from the
    /// `.bearRushRewardEarned` notification observer.
    private func handleRewardEarned() {
        let now = lastTime > 0 ? lastTime : CACurrentMediaTime()
        _ = BearRushRewardHandler.applyReward(
            controller: bearRushController,
            now: now,
            recordHornUse: { [economy] now in
                economy.recordHornUse(now: now)
            }
        )
    }

    /// Surface a "rush cancelled" toast for the user-initiated cancel
    /// reasons. Backgrounding does NOT get a toast (the user is leaving
    /// anyway). Trial completion has its own richer toast (the trial
    /// just finished, the player wants the celebration). All other
    /// reasons get a short "RUSH CANCELLED" toast.
    private func showRushCancelledToast(reason: BearRushCancelReason) {
        switch reason {
        case .appBackgrounded:
            // No toast — the user backgrounded the app. Showing one
            // would be invisible and a waste of the toast budget.
            return
        case .trialCompleted:
            // The trial-completion toast is fired by the scene's
            // `update` loop, not here — it's a different copy ("TRIAL
            // COMPLETE — bear objective done mid-rush.") with its own
            // 2.5s duration.
            return
        case .expeditionEntered:
            showToast("RUSH CANCELLED\nExpedition started — camp bears stand down.", duration: 2.5)
        case .chiefDefeated:
            showToast("RUSH CANCELLED\nWarm up at the kitchen and try again.", duration: 2.5)
        case .manuallyCancelled, .hornUnavailable:
            showToast("RUSH CANCELLED", duration: 1.8)
        }
    }

    // MARK: - Ground / camp construction

    private func buildGround() {
        let base = SKSpriteNode(color: SKColor(red: 0.78, green: 0.87, blue: 0.93, alpha: 1),
                                size: CGSize(width: 8000, height: 8000))
        base.zPosition = -40
        groundLayer.addChild(base)

        // A shared hand-painted tile replaces the old flat blue sheet. Slight
        // overlap prevents bright seams when the camera moves across tiles.
        let snowTexture = ArtCatalog.texture("gnd_camp", fallback: "snow_ground_v2")
        snowTexture.filteringMode = .linear
        let tileSpacing: CGFloat = 768
        for row in -5...5 {
            for column in -5...5 {
                let tile = SKSpriteNode(texture: snowTexture,
                                        size: CGSize(width: tileSpacing + 4, height: tileSpacing + 4))
                tile.position = CGPoint(x: CGFloat(column) * tileSpacing,
                                        y: CGFloat(row) * tileSpacing)
                tile.alpha = 0.82
                tile.zPosition = -39
                groundLayer.addChild(tile)
            }
        }

        // Broad low-contrast snowbanks add scale without competing with
        // actors, pads, or the edge of the settlement.
        for index in 0..<24 {
            let width = CGFloat(230 + (index * 47) % 280)
            let height = CGFloat(54 + (index * 29) % 62)
            let drift = SKShapeNode(ellipseOf: CGSize(width: width, height: height))
            drift.fillColor = SKColor(red: 0.46, green: 0.63, blue: 0.77, alpha: 0.075)
            drift.strokeColor = .clear
            drift.position = CGPoint(x: CGFloat((index * 257) % 2700) - 1350,
                                     y: CGFloat((index * 419) % 2700) - 1350)
            drift.zRotation = CGFloat((index % 7) - 3) * 0.075
            drift.zPosition = -38
            groundLayer.addChild(drift)
        }

        // Tiny icy catches of light keep empty land from feeling unfinished.
        for index in 0..<34 {
            let sparkle = SKShapeNode(circleOfRadius: CGFloat(index.isMultiple(of: 4) ? 2.2 : 1.2))
            sparkle.fillColor = SKColor(white: 1, alpha: index.isMultiple(of: 4) ? 0.36 : 0.22)
            sparkle.strokeColor = .clear
            sparkle.position = CGPoint(x: CGFloat((index * 181) % 2500) - 1250,
                                       y: CGFloat((index * 313) % 2500) - 1250)
            sparkle.zPosition = -37
            groundLayer.addChild(sparkle)
        }

        // Trodden path up to the serve window, so the meal-queue corridor
        // reads as a deliberate walkway.
        let pathCurve = CGMutablePath()
        pathCurve.move(to: CGPoint(x: Tuning.tablePos.x + 60, y: -660))
        pathCurve.addQuadCurve(to: CGPoint(x: Tuning.tablePos.x, y: Tuning.tablePos.y - 40),
                               control: CGPoint(x: Tuning.tablePos.x + 15, y: -420))
        let trail = SKShapeNode(path: pathCurve)
        trail.strokeColor = SKColor(red: 0.45, green: 0.58, blue: 0.69, alpha: 0.22)
        trail.lineWidth = 62
        trail.lineCap = .round
        trail.zPosition = -37
        groundLayer.addChild(trail)
        let trailHighlight = SKShapeNode(path: pathCurve)
        trailHighlight.strokeColor = SKColor(white: 1, alpha: 0.24)
        trailHighlight.lineWidth = 30
        trailHighlight.lineCap = .round
        trailHighlight.zPosition = -36
        groundLayer.addChild(trailHighlight)
    }

    /// Each frontier chapter receives a visibly different edge of world beyond
    /// the gate. It is intentionally light-weight (no scene swap) so the
    /// player keeps the satisfying continuous camp expansion while still
    /// feeling that a new territory has opened.
    private func buildRegionScenery() {
        regionLayer.removeAllChildren()
        // (The region's name lives on the gate sign — no floating field label.)

        switch economy.region {
        case .frostwood:
            let huntingClearing = SKShapeNode(ellipseOf: CGSize(width: 820, height: 470))
            huntingClearing.fillColor = SKColor(red: 0.68, green: 0.76, blue: 0.84, alpha: 0.30)
            huntingClearing.strokeColor = SKColor(red: 0.48, green: 0.59, blue: 0.70, alpha: 0.26)
            huntingClearing.lineWidth = 6
            huntingClearing.position = CGPoint(x: 0, y: -540)
            huntingClearing.zPosition = -34
            regionLayer.addChild(huntingClearing)
            for x: CGFloat in stride(from: -220, through: 220, by: 72) {
                let track = SKShapeNode(ellipseOf: CGSize(width: 16, height: 24))
                track.fillColor = SKColor(red: 0.35, green: 0.44, blue: 0.54, alpha: 0.23)
                track.strokeColor = .clear
                track.position = CGPoint(x: x, y: -430 - abs(x) * 0.14)
                track.zRotation = x * 0.005
                track.zPosition = -30
                regionLayer.addChild(track)
            }

        case .icefallPass:
            let lake = SKShapeNode(ellipseOf: CGSize(width: 720, height: 430))
            lake.fillColor = SKColor(red: 0.22, green: 0.67, blue: 0.89, alpha: 0.48)
            lake.strokeColor = SKColor(red: 0.75, green: 0.94, blue: 1.0, alpha: 0.7)
            lake.lineWidth = 8
            lake.position = CGPoint(x: 440, y: -460)
            lake.zPosition = -34
            regionLayer.addChild(lake)
            for offset in [-110, -25, 65, 145] {
                let crack = SKShapeNode()
                let path = CGMutablePath()
                path.move(to: CGPoint(x: -95, y: 0))
                path.addLine(to: CGPoint(x: -25, y: 20))
                path.addLine(to: CGPoint(x: 22, y: -16))
                path.addLine(to: CGPoint(x: 110, y: 12))
                crack.path = path
                crack.strokeColor = SKColor(white: 1, alpha: 0.45)
                crack.lineWidth = 4
                crack.position = CGPoint(x: 440, y: CGFloat(-460 + offset))
                crack.zPosition = -30
                regionLayer.addChild(crack)
            }

        case .whiteoutRidge:
            for side: CGFloat in [-1, 1] {
                for index in 0..<7 {
                    let deadTree = ArtCatalog.sprite("prp_pine_dead", fallback: "pine_tree")
                    deadTree.size = CGSize(width: 100, height: 124)
                    deadTree.color = SKColor(red: 0.20, green: 0.28, blue: 0.33, alpha: 1)
                    deadTree.colorBlendFactor = 0.58
                    deadTree.alpha = 0.78
                    deadTree.anchorPoint = CGPoint(x: 0.5, y: 0.08)
                    deadTree.position = CGPoint(x: side * CGFloat(440 + index * 74), y: CGFloat(-360 - index * 68))
                    deadTree.zPosition = -28
                    regionLayer.addChild(deadTree)
                }
            }

        case .auroraBasin, .glacialCrown, .polarNight:
            for index in 0..<14 {
                let glow = SKShapeNode(circleOfRadius: CGFloat.random(in: 8...20))
                glow.fillColor = index.isMultiple(of: 2)
                    ? SKColor(red: 0.30, green: 0.92, blue: 0.69, alpha: 0.18)
                    : SKColor(red: 0.42, green: 0.47, blue: 1.0, alpha: 0.17)
                glow.strokeColor = .clear
                glow.position = CGPoint(x: CGFloat.random(in: -900...900), y: CGFloat.random(in: 100...700))
                glow.zPosition = -32
                regionLayer.addChild(glow)
                glow.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.55, duration: .random(in: 1.2...2.1)),
                    SKAction.fadeAlpha(to: 0.10, duration: .random(in: 1.1...1.9))
                ])))
            }
        }
    }

    /// The warm dirt yard + palisade fence. Rebuilt when the camp expands.
    private func buildCampFloor(animated: Bool) {
        floorLayer.removeAllChildren()
        let rect = Tuning.campRect(tier: economy.campTier)

        let yard = SKShapeNode(rect: rect, cornerRadius: 40)
        yard.fillTexture = ArtCatalog.texture("gnd_camp", fallback: "snow_ground_v2")
        yard.fillColor = SKColor(red: 0.88, green: 0.91, blue: 0.91, alpha: 1)
        yard.strokeColor = SKColor(red: 0.36, green: 0.25, blue: 0.17, alpha: 1)
        yard.lineWidth = 10
        yard.zPosition = -24
        floorLayer.addChild(yard)

        // A cool packed-snow wash distinguishes the lived-in settlement from
        // untouched powder without turning the whole map into an orange slab.
        let packedSnow = SKShapeNode(rect: rect.insetBy(dx: 16, dy: 16), cornerRadius: 32)
        packedSnow.fillColor = SKColor(red: 0.55, green: 0.61, blue: 0.64, alpha: 0.16)
        packedSnow.strokeColor = SKColor(white: 1, alpha: 0.22)
        packedSnow.lineWidth = 2
        packedSnow.zPosition = -23.5
        floorLayer.addChild(packedSnow)

        func addTrack(path: CGPath, width: CGFloat, alpha: CGFloat, z: CGFloat) {
            let track = SKShapeNode(path: path)
            track.strokeColor = SKColor(red: 0.35, green: 0.43, blue: 0.48, alpha: alpha)
            track.lineWidth = width
            track.lineCap = .round
            track.lineJoin = .round
            track.zPosition = z
            floorLayer.addChild(track)

            let snowyCenter = SKShapeNode(path: path)
            snowyCenter.strokeColor = SKColor(red: 0.90, green: 0.94, blue: 0.96, alpha: alpha * 0.82)
            snowyCenter.lineWidth = width * 0.52
            snowyCenter.lineCap = .round
            snowyCenter.lineJoin = .round
            snowyCenter.zPosition = z + 0.1
            floorLayer.addChild(snowyCenter)
        }

        // One strong vertical spine plus short cross streets makes the village
        // layout legible at a glance and guides the player from the gate.
        let spine = CGMutablePath()
        spine.move(to: CGPoint(x: 0, y: rect.minY + 46))
        spine.addLine(to: CGPoint(x: 0, y: min(rect.maxY - 74, rect.minY + 1_010)))
        addTrack(path: spine, width: 96, alpha: 0.20, z: -22.8)

        let branchHalfWidth = min(455, rect.width / 2 - 82)
        for offset in [245, 490, 735] {
            let y = rect.minY + CGFloat(offset)
            guard y < rect.maxY - 72 else { continue }
            let branch = CGMutablePath()
            branch.move(to: CGPoint(x: -branchHalfWidth, y: y))
            branch.addLine(to: CGPoint(x: branchHalfWidth, y: y))
            addTrack(path: branch, width: 58, alpha: 0.16, z: -22.6)
        }

        // A small warm halo makes the fire the visual heart of the camp.
        let fireGlow = SKShapeNode(circleOfRadius: 116)
        fireGlow.fillColor = SKColor(red: 1.0, green: 0.55, blue: 0.19, alpha: 0.075)
        fireGlow.strokeColor = .clear
        fireGlow.position = Tuning.firePos
        fireGlow.zPosition = -22.3
        floorLayer.addChild(fireGlow)

        // Snow-dusted plank threshold at the gate gives the fence opening a
        // physical transition instead of an empty gap in the posts.
        for index in 0..<6 {
            let plank = SKShapeNode(rectOf: CGSize(width: 142 - CGFloat(index % 2) * 8, height: 14),
                                    cornerRadius: 4)
            plank.fillColor = SKColor(red: 0.49, green: 0.31, blue: 0.17, alpha: 0.92)
            plank.strokeColor = SKColor(red: 0.27, green: 0.17, blue: 0.10, alpha: 0.86)
            plank.lineWidth = 1.5
            plank.position = CGPoint(x: CGFloat(index.isMultiple(of: 2) ? -3 : 3),
                                     y: rect.minY + 18 + CGFloat(index) * 13)
            plank.zRotation = CGFloat(index - 3) * 0.008
            plank.zPosition = -21.8
            floorLayer.addChild(plank)
        }

        buildFence(rect: rect)

        let gate = FrontierGateNode(regionTitle: currentRegionTitle(), open: true)
        gate.position = CGPoint(x: 0, y: rect.minY + 39)
        gate.setScale(0.78)
        gate.zPosition = zFor(y: rect.minY) + 8
        floorLayer.addChild(gate)
        campGate = gate

        if animated {
            yard.alpha = 0
            yard.run(SKAction.fadeIn(withDuration: 0.35))
            for corner in [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                           CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)] {
                spawnPoof(at: corner, count: 6)
            }
        }
    }

    private func currentRegionTitle() -> String {
        economy.regionTitle
    }

    /// Build (or remove) the Expedition Trailhead.  The trailhead is a
    /// *separate* arch from the camp gate (section 2): the camp gate is
    /// the south palisade opening for hunting, chopping, and worker
    /// routes.  The trailhead is a brand-new arch at
    /// `expeditionTrailheadPosition` that is only placed when the player
    /// is allowed to enter a real expedition.
    private func rebuildExpeditionTrailhead() {
        trailhead?.removeFromParent()
        trailhead = nil
        if economy.canEnterUnlockedExpedition {
            let region = economy.unlockedExpeditionChapter?.region.title
                ?? economy.regionTitle
            let caption = "\(region) EXPEDITION"
            let head = ExpeditionTrailheadNode(caption: caption)
            head.position = expeditionTrailheadPosition
            head.zPosition = zFor(y: expeditionTrailheadPosition.y) + 1
            actorLayer.addChild(head)
            trailhead = head
            clearTrailCorridorDecoTrees()
        }
        rebuildExpeditionTrailPath()
    }

    /// A trodden wilderness trail from the camp gate down to the arch, so
    /// the route reads as a deliberate walk instead of empty snow.  Drawn
    /// only while the trailhead stands; removed together with it.
    private func rebuildExpeditionTrailPath() {
        groundLayer.childNode(withName: "expeditionTrailPath")?.removeFromParent()
        guard trailhead != nil else { return }
        let container = SKNode()
        container.name = "expeditionTrailPath"
        let fenceY = Tuning.campRect(tier: economy.campTier).minY
        let curve = CGMutablePath()
        curve.move(to: CGPoint(x: 0, y: fenceY - 20))
        curve.addQuadCurve(to: CGPoint(x: 0, y: expeditionTrailheadPosition.y - 30),
                           control: CGPoint(x: 40, y: (fenceY + expeditionTrailheadPosition.y) / 2))
        let trail = SKShapeNode(path: curve)
        trail.strokeColor = SKColor(red: 0.45, green: 0.58, blue: 0.69, alpha: 0.22)
        trail.lineWidth = 62
        trail.lineCap = .round
        trail.zPosition = -37
        container.addChild(trail)
        let highlight = SKShapeNode(path: curve)
        highlight.strokeColor = SKColor(white: 1, alpha: 0.24)
        highlight.lineWidth = 30
        highlight.lineCap = .round
        highlight.zPosition = -36
        container.addChild(highlight)
        groundLayer.addChild(container)
    }

    /// Remove decorative forest from the central trail corridor so the
    /// trailhead is visible and approachable.  We deliberately never
    /// touch choppable trees, camp bears, fishery, rocks, helper
    /// targets, buildings, or buy pads (section 4.3).
    private func clearTrailCorridorDecoTrees() {
        let rect = CGRect(x: -110, y: expeditionTrailheadPosition.y - 200,
                          width: 220, height: 600)
        for nodeName in ["decoTree", "decoRock"] {
            actorLayer.enumerateChildNodes(withName: nodeName) { node, _ in
                guard rect.contains(node.position) else { return }
                node.removeFromParent()
            }
        }
    }

    /// Pointy palisade posts around the yard, skipping the gate and the
    /// serve window on the bottom edge.
    private func buildFence(rect: CGRect) {
        let fill = SKColor(red: 0.62, green: 0.38, blue: 0.18, alpha: 1)
        let stroke = SKColor(red: 0.36, green: 0.21, blue: 0.10, alpha: 1)
        let spacing: CGFloat = 27

        func post(at point: CGPoint) {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -7, y: -16))
            path.addLine(to: CGPoint(x: -7, y: 16))
            path.addLine(to: CGPoint(x: 0, y: 27))
            path.addLine(to: CGPoint(x: 7, y: 16))
            path.addLine(to: CGPoint(x: 7, y: -16))
            path.closeSubpath()

            let shadow = SKShapeNode(path: path)
            shadow.fillColor = SKColor(red: 0.12, green: 0.16, blue: 0.20, alpha: 0.20)
            shadow.strokeColor = .clear
            shadow.position = CGPoint(x: point.x + 4, y: point.y - 5)
            shadow.zPosition = zFor(y: point.y) - 0.5
            floorLayer.addChild(shadow)

            let node = SKShapeNode(path: path)
            node.fillColor = fill
            node.strokeColor = stroke
            node.lineWidth = 2.5
            node.position = point
            node.zPosition = zFor(y: point.y)
            floorLayer.addChild(node)

            let snowCap = SKShapeNode(ellipseOf: CGSize(width: 17, height: 8))
            snowCap.fillColor = SKColor(red: 0.92, green: 0.97, blue: 1, alpha: 0.96)
            snowCap.strokeColor = SKColor(red: 0.66, green: 0.78, blue: 0.87, alpha: 0.72)
            snowCap.lineWidth = 1
            snowCap.position = CGPoint(x: point.x, y: point.y + 19)
            snowCap.zPosition = node.zPosition + 0.4
            floorLayer.addChild(snowCap)
        }

        let gateRange = (-Tuning.gateHalfWidth - 8)...(Tuning.gateHalfWidth + 8)
        // Derive the service opening from the actual counter position; this
        // keeps fence posts clear when the portrait composition is tuned.
        let annexWidth: CGFloat = economy.secondCounterUnlocked ? 145 : 0
        let windowRange: ClosedRange<CGFloat> =
            (Tuning.tablePos.x - 80)...(Tuning.tablePos.x + annexWidth + 80)

        var x = rect.minX + 12
        while x <= rect.maxX - 12 {
            post(at: CGPoint(x: x, y: rect.maxY))
            if !gateRange.contains(x) && !windowRange.contains(x) {
                post(at: CGPoint(x: x, y: rect.minY))
            }
            x += spacing
        }
        var y = rect.minY + spacing
        while y <= rect.maxY - spacing / 2 {
            post(at: CGPoint(x: rect.minX, y: y))
            post(at: CGPoint(x: rect.maxX, y: y))
            y += spacing
        }

        // FrontierGateNode owns the two entrance posts. Keeping the fence
        // builder out of that opening avoids doubled, muddy silhouettes.
    }

    /// Dense decorative forest well beyond the playable band.
    private func plantForest() {
        for row in -8...8 {
            for column in -8...8 {
                let x = CGFloat(column) * 190 + CGFloat((row * 47) % 90) - 40
                let y = CGFloat(row) * 175 + CGFloat((column * 31) % 70) - 30
                guard abs(x) > 720 || y > 640 || y < -700 else { continue }
                let variation = CGFloat((abs(row * 7 + column * 11) % 5)) * 9
                let tree = ArtCatalog.specSprite(ArtSpec.pineVariant(row * 3 + column), category: .tree,
                                                 fallback: "pine_tree",
                                                 legacySize: CGSize(width: 88 + variation, height: 102 + variation),
                                                 legacyAnchor: CGPoint(x: 0.5, y: 0.08))
                tree.position = CGPoint(x: x, y: y)
                tree.zPosition = zFor(y: y)
                tree.name = "decoTree"
                actorLayer.addChild(tree)
            }
        }
        clearDecoTreesInsideCamp(animated: false)
    }

    /// The decorative forest is planted once, but the camp keeps growing —
    /// without this, tall camps end up with pines standing on the dirt floor.
    private func clearDecoTreesInsideCamp(animated: Bool) {
        let rect = Tuning.campRect(tier: economy.campTier).insetBy(dx: -20, dy: -20)
        for nodeName in ["decoTree", "decoRock"] {
            actorLayer.enumerateChildNodes(withName: nodeName) { node, _ in
                guard rect.contains(node.position) else { return }
                if animated {
                    self.spawnPoof(at: node.position, count: 3)
                    node.run(SKAction.sequence([
                        SKAction.group([SKAction.fadeOut(withDuration: 0.3),
                                        SKAction.scale(to: 0.4, duration: 0.3)]),
                        SKAction.removeFromParent()
                    ]))
                } else {
                    node.removeFromParent()
                }
            }
        }
    }

    /// Kept free of trees so the meal queue outside the serve window stays
    /// visible instead of hiding behind the forest.
    private let queueCorridor = CGRect(x: 110, y: -690, width: 240, height: 460)

    /// The near band of trees the chief can actually chop.
    private func plantChoppableTrees() {
        var positions: [CGPoint] = []
        let fenceY = Tuning.campRect(tier: economy.campTier).minY

        // Irregular side clusters keep a clear hunting lane beyond the gate;
        // the former three perfect rows looked like a tree inventory screen.
        let rows: [(CGFloat, [CGFloat])] = [
            (fenceY - 105, [-430, -275, 270, 430]),
            (fenceY - 225, [-390, -220, 230, 405]),
            (fenceY - 350, [-445, -285, 285, 440]),
            (fenceY - 480, [-370, -195, 205, 385])
        ]
        for (rowIndex, rowSpec) in rows.enumerated() {
            let y = rowSpec.0
            let xs = rowSpec.1
            for (column, x) in xs.enumerated() {
                let nudgeX = CGFloat(((rowIndex + 1) * (column + 3) * 13) % 27) - 13
                let nudgeY = CGFloat(((rowIndex + 2) * (column + 5) * 11) % 25) - 12
                positions.append(CGPoint(x: x + nudgeX, y: y + nudgeY))
            }
        }
        // Flanks just outside the starting fence (cleared by the expansion).
        for side: CGFloat in [-1, 1] {
            for i in 0..<4 {
                positions.append(CGPoint(x: side * .random(in: 370...460),
                                         y: -140 + CGFloat(i) * 130 + .random(in: -20...20)))
            }
        }
        positions.removeAll { queueCorridor.contains($0) }
        for position in positions {
            let tree = TreeNode()
            tree.position = position
            tree.zPosition = zFor(y: position.y)
            actorLayer.addChild(tree)
            trees.append(tree)
        }

        // Sparse stones break up the tree silhouettes and reinforce the icy
        // wilderness without blocking the center combat lane.
        let rockPositions = [
            CGPoint(x: -470, y: fenceY - 168), CGPoint(x: -178, y: fenceY - 270),
            CGPoint(x: 72, y: fenceY - 374), CGPoint(x: 432, y: fenceY - 286),
            CGPoint(x: -330, y: fenceY - 520), CGPoint(x: 310, y: fenceY - 520)
        ]
        for (index, position) in rockPositions.enumerated() where !queueCorridor.contains(position) {
            let size = CGFloat(50 + (index * 9) % 27)
            let rock = ArtCatalog.specSprite(ArtSpec.smallRockVariants[index % 2], category: .smallProp,
                                             fallback: "rock",
                                             legacySize: CGSize(width: size, height: size * 0.82),
                                             legacyAnchor: CGPoint(x: 0.5, y: 0.12))
            rock.position = position
            rock.alpha = 0.84
            rock.zPosition = zFor(y: position.y)
            rock.name = "decoRock"
            actorLayer.addChild(rock)
        }
    }

    /// Screen-edge chevron that points at the active build pad whenever the
    /// pad itself is out of view — the player always knows where the next
    /// upgrade is waiting.
    private func buildObjectiveArrow() {
        // A15 (art-drop-03): B's arrow points down in its neutral rotation;
        // +90° makes it point along +x like the chevron the code aims.
        if ArtCatalog.has("ui_arrow_objective") {
            let arrow = ArtCatalog.sprite("ui_arrow_objective", fallback: "ui_arrow_objective")
            arrow.size = CGSize(width: 44, height: 44)
            arrow.zRotation = .pi / 2
            objectiveArrow.addChild(arrow)
            objectiveArrow.zPosition = 45
            objectiveArrow.alpha = 0
            objectiveArrow.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.scale(to: 1.16, duration: 0.42),
                SKAction.scale(to: 1.0, duration: 0.42)
            ])))
            camOverlay.addChild(objectiveArrow)
            return
        }
        let disc = SKShapeNode(circleOfRadius: 21)
        disc.fillColor = ArcadeColor.ink.withAlphaComponent(0.85)
        disc.strokeColor = SKColor(white: 1, alpha: 0.55)
        disc.lineWidth = 2
        objectiveArrow.addChild(disc)

        // Chevron drawn pointing along +x; zRotation aims it.
        let chevron = CGMutablePath()
        chevron.move(to: CGPoint(x: -4, y: 10))
        chevron.addLine(to: CGPoint(x: 10, y: 0))
        chevron.addLine(to: CGPoint(x: -4, y: -10))
        let point = SKShapeNode(path: chevron)
        point.strokeColor = ArcadeColor.padYellow
        point.lineWidth = 6
        point.lineCap = .round
        point.lineJoin = .round
        objectiveArrow.addChild(point)

        objectiveArrow.zPosition = 45
        objectiveArrow.alpha = 0
        objectiveArrow.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.scale(to: 1.16, duration: 0.42),
            SKAction.scale(to: 1.0, duration: 0.42)
        ])))
        camOverlay.addChild(objectiveArrow)
    }

    private func updateObjectiveArrow() {
        guard let cam = camera else { hideObjectiveArrow(); return }
        let targetPoint: CGPoint
        let sourceNode: SKNode
        switch worldMode {
        case .camp:
            guard let pad = buyPad else { hideObjectiveArrow(); return }
            targetPoint = pad.position
            sourceNode = world
        case .expedition:
            guard let target = expeditionObjectiveTarget() else { hideObjectiveArrow(); return }
            targetPoint = target
            sourceNode = expeditionWorld
        }
        let onScreen = cam.convert(targetPoint, from: sourceNode)
        let horizontalLimit = size.width / 2 - 44
        let topLimit = size.height / 2 - 150
        let bottomLimit = -(size.height / 2 - 120)
        let visible = abs(onScreen.x) < horizontalLimit
            && onScreen.y < topLimit && onScreen.y > bottomLimit
        if visible {
            hideObjectiveArrow()
            return
        }
        if !objectiveArrowShown {
            objectiveArrowShown = true
            objectiveArrow.removeAction(forKey: "fade")
            objectiveArrow.run(SKAction.fadeIn(withDuration: 0.2), withKey: "fade")
        }
        objectiveArrow.position = CGPoint(
            x: max(-horizontalLimit, min(horizontalLimit, onScreen.x)),
            y: max(bottomLimit, min(topLimit, onScreen.y))
        )
        objectiveArrow.zRotation = atan2(onScreen.y, onScreen.x)
    }

    /// A screen-space atmosphere band across the top of the viewport.  The
    /// world "up" direction reads as distance, so fading it toward the sky
    /// color gives the flat map a cheap sense of depth in every biome.
    private func buildDistanceHaze() {
        let hazeHeight = size.height * 0.30
        let sky = UIColor(red: 0.88, green: 0.93, blue: 0.98, alpha: 1)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 128))
        let image = renderer.image { context in
            let colors = [sky.withAlphaComponent(0.85).cgColor,
                          sky.withAlphaComponent(0).cgColor]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                            colors: colors as CFArray,
                                            locations: [0, 1]) else { return }
            context.cgContext.drawLinearGradient(gradient,
                                                 start: .zero,
                                                 end: CGPoint(x: 0, y: 128),
                                                 options: [])
        }
        let haze = SKSpriteNode(texture: SKTexture(image: image))
        haze.size = CGSize(width: size.width + 4, height: hazeHeight)
        haze.position = CGPoint(x: 0, y: size.height / 2 - hazeHeight / 2)
        haze.zPosition = 3
        camOverlay.addChild(haze)
    }

    private func hideObjectiveArrow() {
        guard objectiveArrowShown else { return }
        objectiveArrowShown = false
        objectiveArrow.removeAction(forKey: "fade")
        objectiveArrow.run(SKAction.fadeOut(withDuration: 0.2), withKey: "fade")
    }

    private func buildFullChip() {
        let chip = SKShapeNode(rectOf: CGSize(width: 62, height: 26), cornerRadius: 13)
        chip.fillColor = SKColor(red: 0.86, green: 0.24, blue: 0.22, alpha: 0.95)
        chip.strokeColor = .white
        chip.lineWidth = 2
        let label = SKLabelNode(text: "FULL!")
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 14
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        fullChip.addChild(chip)
        fullChip.addChild(label)
        // Chest height — the stack owns the space above the hat now.
        fullChip.position = CGPoint(x: 0, y: 52)
        fullChip.alpha = 0
        fullChip.zPosition = 60
        chief.addChild(fullChip)
    }

    // MARK: - Progression

    private func presentNextBuyPad() {
        buyPad?.removeFromParent()
        buyPad = nil
        guard let step = economy.currentStep else { return }
        let pad = BuyPadNode(step: step, benefit: shortObjectiveDetail(for: step))
        pad.position = resolvedBuyPadPosition(for: step)
        pad.zPosition = -15
        pad.setPaid(economy.paidIntoCurrentPad)
        pad.setLocked(economy.paidIntoCurrentPad >= (economy.currentStep?.price ?? .max)
                      && !economy.currentPadHasAllRequirements)
        pad.alpha = 0
        pad.setScale(0.6)
        padLayer.addChild(pad)
        pad.run(SKAction.group([
            SKAction.fadeIn(withDuration: 0.3),
            SKAction.scale(to: 1.0, duration: 0.3)
        ]))
        buyPad = pad
        refreshHUD(force: true)
    }

    /// Frontier offers reuse a deterministic list of walkable town sites, but
    /// the mature settlement can put a real building on one of those sites.
    /// Resolve only the visual pad at runtime; its saved key, price, and paid
    /// amount stay untouched.
    private func resolvedBuyPadPosition(for step: BuildStep) -> CGPoint {
        guard step.frontierProject != nil else { return step.position }

        let rect = Tuning.campRect(tier: economy.campTier).insetBy(dx: 84, dy: 82)
        let lower = rect.minY + 120
        // Frontier land can grow for thousands of points, but paid pads stay
        // within the readable town footprint instead of becoming a long hike.
        let upper = min(rect.maxY - 70, lower + 930)
        var candidates: [CGPoint] = [step.position]
        let verticalSites: [(CGFloat, CGFloat)] = [
            (0.00, 0), (0.13, -92), (0.25, 94), (0.39, 0),
            (0.53, -96), (0.67, 96), (0.81, 0), (0.94, -88)
        ]
        for site in verticalSites {
            candidates.append(CGPoint(x: site.1,
                                      y: lower + (upper - lower) * site.0))
        }
        candidates.append(contentsOf: [
            CGPoint(x: -155, y: lower + (upper - lower) * 0.21),
            CGPoint(x: 155, y: lower + (upper - lower) * 0.32),
            CGPoint(x: -155, y: lower + (upper - lower) * 0.73),
            CGPoint(x: 155, y: lower + (upper - lower) * 0.84)
        ])

        let padHalf: CGFloat = 70
        func padRect(_ point: CGPoint) -> CGRect {
            CGRect(x: point.x - padHalf, y: point.y - padHalf,
                   width: padHalf * 2, height: padHalf * 2)
        }
        func facilityRect(_ facility: WorkingBuildingNode) -> CGRect {
            CGRect(x: facility.position.x - facility.collisionHalfWidth - 22,
                   y: facility.position.y + facility.collisionBottom - 22,
                   width: facility.collisionHalfWidth * 2 + 44,
                   height: facility.collisionTop - facility.collisionBottom + 44)
        }
        let blockerRects: [CGRect] = [
            CGRect(x: Tuning.firePos.x - 100, y: Tuning.firePos.y - 80,
                   width: 200, height: 190),
            CGRect(x: Tuning.sellPos.x - 88, y: Tuning.sellPos.y - 72,
                   width: 176, height: 144),
            CGRect(x: Tuning.tablePos.x - 92, y: Tuning.tablePos.y - 78,
                   width: economy.secondCounterUnlocked ? 330 : 184, height: 190)
        ]
        var occupied = facilities.values.map(facilityRect) + blockerRects
        if let beacon = serviceProps[.auroraBeacon] {
            occupied.append(CGRect(x: beacon.position.x - 72, y: beacon.position.y - 35,
                                   width: 144, height: 220))
        }

        // Rotate the search so successive projects do not feel like the same
        // three squares, while the preferred authored site still participates.
        if candidates.count > 1 {
            let preferred = candidates.removeFirst()
            candidates.append(preferred)
            let rotation = economy.frontierStep % candidates.count
            candidates = Array(candidates[rotation...]) + Array(candidates[..<rotation])
        }

        if let clear = candidates.first(where: { point in
            rect.contains(point) && !occupied.contains(where: { $0.intersects(padRect(point)) })
        }) {
            return clear
        }

        // Extremely mature layouts still get the least-obstructed reachable
        // point instead of a square drawn through a cabin.
        return candidates.filter(rect.contains).max { lhs, rhs in
            func clearance(_ point: CGPoint) -> CGFloat {
                occupied.map { obstacle in
                    let dx = max(obstacle.minX - point.x, 0, point.x - obstacle.maxX)
                    let dy = max(obstacle.minY - point.y, 0, point.y - obstacle.maxY)
                    return hypot(dx, dy)
                }.min() ?? .greatestFiniteMagnitude
            }
            return clearance(lhs) < clearance(rhs)
        } ?? step.position
    }

    private func completeCurrentPad() {
        guard let step = economy.currentStep else { return }
        // Economy refuses completion while a later OPEN FRONTIER's previous
        // region is unsecured; never play the completion presentation for a
        // pad that did not actually advance.
        guard economy.currentPadHasAllRequirements else { return }
        let expeditionReward = economy.frontierTrialReward
        let wasOpenFrontier = step.frontierProject == .openFrontier
        let regionTitleBefore = economy.regionTitle
        economy.completeCurrentPad()
        chief.configureHealth(maximum: economy.playerMaxHealth)
        chief.setWeaponLevel(economy.weaponLevel)
        // Counter room also grows per chapter, so every completion (not just
        // service pads) refreshes the table's live capacity.
        serveTable?.setCapacity(economy.counterCapacity)
        cashHUD.setFrontier(economy.frontierStatus)
        buyPad?.removeFromParent()
        buyPad = nil
        run(SoundManager.shared.action(for: .upgrade))
        applyBuild(step: step, animated: true)
        syncLumberHelperCapacity()
        syncHunterHelpers()
        presentNextBuyPad()
        // A new run may have just been created; rebuild the trailhead so
        // the new region arch appears at the end of the trail.
        rebuildExpeditionTrailhead()
        refreshHUD(force: true)
        if economy.frontierTrialActive, !economy.frontierTrialProgress.isReady {
            showToast("REGION TRIAL\n\(frontierTrialInstructions())\nComplete all three to open the next region.", duration: 4.2)
        } else if wasOpenFrontier, economy.canEnterUnlockedExpedition {
            // New run created: "FRONTIER OPENED" copy replaces the old
            // "EXPEDITION COMPLETE!" wording (section 7.4 / 8).
            let regionTitle = economy.unlockedExpeditionChapter?.region.title ?? regionTitleBefore
            showToast("FRONTIER OPENED\n\(regionTitle) expedition trail is ready.", duration: 3.6)
        } else if let next = economy.currentStep, next.frontierProject == .openFrontier,
                  let run = economy.currentExpeditionRun, run.phase != .rewarded {
            // The upcoming finale needs the previously opened region secured —
            // give the player the heads-up while they still have projects left.
            let regionTitle = economy.unlockedExpeditionChapter?.region.title ?? regionTitleBefore
            showToast("SECURE \(regionTitle)\nCaches \(run.claimedCacheIDs.count)/3 • Guards \(run.defeatedGuardIDs.count)/2",
                      duration: 3.6)
        } else if expeditionReward > 0 {
            earn(expeditionReward, from: chief.position, bills: 6, source: .reward)
            run(SKAction.sequence([
                SKAction.wait(forDuration: 0.45),
                SKAction.run { [weak self] in
                    self?.showToast("FRONTIER OPENED\nMilestone bonus +$\(compactCash(expeditionReward))", duration: 3.0)
                }
            ]))
        }
    }

    private func applyBuild(step: BuildStep, animated: Bool) {
        if let project = step.frontierProject {
            applyFrontierProject(project, level: step.frontierLevel,
                                 at: step.position, animated: animated)
            return
        }
        switch step.key {
        case "fire":
            let station = CookStation()
            station.position = Tuning.firePos
            station.setScale(1.06)
            station.zPosition = zFor(y: station.position.y) + 3
            actorLayer.addChild(station)
            cookStation = station
            if animated {
                popIn(station)
                showToast("Fire pit built!\nBear meat cooks into meals.", duration: 2.6)
            }
        case "hunt":
            // The starting camp is too small for the real lodge — a compact
            // bear-sign stand marks the trade until the frontier builds it.
            if economy.frontierLevel(for: .huntersLodge) == 0 {
                let sign = makeBearSign()
                sign.position = CGPoint(x: -270, y: -100)
                sign.zPosition = zFor(y: sign.position.y)
                actorLayer.addChild(sign)
                hunterSign = sign
                if animated { popIn(sign) }
            }
            campGate?.setOpen(true, animated: animated)
            if animated {
                showToast("Gate opened!\nBears now raid the hunting grounds.", duration: 2.8)
            }
        case "serve":
            let table = ServeTable(capacity: economy.counterCapacity)
            table.setCounterCount(economy.counterCount)
            table.setFishServiceEnabled(economy.fisheryUnlocked)
            table.position = Tuning.tablePos
            table.setScale(1.12)
            table.zPosition = zFor(y: table.position.y)
            actorLayer.addChild(table)
            serveTable = table
            if animated {
                popIn(table)
                showToast("Frozen survivors are lining up.\nServe hot meals for cash!", duration: 2.8)
            }
        case "helper1", "helper2":
            let helper = spawnLumberjack(at: step.position)
            if animated {
                popIn(helper)
                showToast("Lumberjack assigned!\nHe chops, carries, and sells wood automatically.", duration: 3.2)
            }
        case "expand":
            revealFrontierLand(animated: animated)
            if animated {
                showToast("Camp expanded!\nBackpack +4.", duration: 2.4)
            }
        case "mega":
            if animated {
                spawnPoof(at: chief.position, count: 8)
                showToast("Bigger pack!\nCarry +8 and run faster.", duration: 2.4)
            }
        case "hall":
            let hall = WorkingBuildingNode(role: .townHall, title: "TOWN HALL", spriteName: "cabin")
            hall.position = townHallPosition
            addFacility(hall, key: step.key, animated: animated)
            if animated {
                showToast("Grand cabin complete!\nMeals sell for double — Frontier projects are now open.", duration: 3.4)
            }
        case "server":
            let server = ServerWorkerNode()
            server.position = CGPoint(x: Tuning.tablePos.x - 58, y: Tuning.tablePos.y + 44)
            server.zPosition = zFor(y: server.position.y)
            actorLayer.addChild(server)
            serverWorker = server
            if animated {
                popIn(server)
                showToast("Server hired!\nStock the counter — meals now sell themselves.", duration: 3.2)
            }
        case "runner":
            let runner = RunnerWorkerNode()
            runner.position = CGPoint(x: Tuning.firePos.x + 90, y: Tuning.firePos.y - 24)
            runner.zPosition = zFor(y: runner.position.y)
            actorLayer.addChild(runner)
            runnerWorker = runner
            runnerTask = .toFire
            if animated {
                popIn(runner)
                showToast("Runner hired!\nMeals go oven → counter on their own.", duration: 3.2)
            }
        default:
            break
        }
    }

    private func addFacility(_ facility: WorkingBuildingNode, key: String, animated: Bool) {
        facilities[key]?.removeFromParent()
        facility.zPosition = zFor(y: facility.position.y)
        actorLayer.addChild(facility)
        facilities[key] = facility
        if animated { popIn(facility) }
    }

    /// Frontier progress upgrades a named worksite instead of constructing a
    /// second copy of it. Replaying a mature save therefore yields one clear
    /// lumber depot, one lodge, one forge, etc. rather than a pile of history.
    private func applyFrontierProject(_ project: FrontierProject, level: Int,
                                      at _: CGPoint, animated: Bool) {
        if project.isServiceProject {
            applyServiceProject(project, level: level, animated: animated)
            if animated {
                showToast("\(project.title) \(level) complete!\n\(project.benefit)", duration: 3.2)
            }
            return
        }
        if project == .openFrontier {
            if animated {
                revealFrontierLand(animated: true)
                campGate?.setRegionTitle(currentRegionTitle())
                campGate?.setOpen(true, animated: true)
            }

            // The Grand Cabin is the single visual anchor for regional
            // progression. Frontier openings improve it rather than creating
            // a brand-new town hall every chapter.
            if economy.isBuilt("hall") {
                let hall = WorkingBuildingNode(role: .townHall,
                                               title: "TOWN HALL",
                                               spriteName: "cabin",
                                               level: max(1, level))
                hall.position = townHallPosition
                addFacility(hall, key: "hall", animated: animated)
            }
        } else {
            if project == .huntersLodge, let sign = hunterSign {
                sign.removeFromParent()
                hunterSign = nil
            }
            let facility = makeFrontierStructure(project: project, level: level)
            facility.position = facilityPosition(for: project)
            addFacility(facility, key: facilityKey(for: project), animated: animated)
        }

        if project == .lumberCrew {
            if helpers.count < maxVisibleLumberjacks {
                let helper = spawnLumberjack(at: lumberHelperSpawnPosition(index: helpers.count))
                if animated { popIn(helper) }
            }
            ensureForestSupply(animated: animated)
        }

        switch project {
        case .weaponForge:
            chief.setWeaponLevel(economy.weaponLevel)
        case .workerPacks:
            syncLumberHelperCapacity()
        case .hunterPatrol:
            syncHunterHelpers()
        default:
            break
        }

        if animated {
            showToast("\(project.title) \(level) complete!\n\(project.benefit)", duration: 3.2)
        }
    }

    /// Service growth stays attached to the existing kitchen/serve lane. These
    /// upgrades add one compact annex, one fishery, and one landmark rather
    /// than filling the camp with duplicate cabins.
    private func applyServiceProject(_ project: FrontierProject, level _: Int, animated: Bool) {
        serveTable?.setCapacity(economy.counterCapacity)
        serveTable?.setCounterCount(economy.counterCount)
        serveTable?.setFishServiceEnabled(economy.fisheryUnlocked)

        switch project {
        case .counterRacks:
            // The additional cooked-food stacks are the visible racks; avoid
            // another floating label over the counter.
            break

        case .waitingShelter:
            let shelter = makeWaitingShelter(level: economy.frontierLevel(for: .waitingShelter))
            shelter.position = CGPoint(x: Tuning.tablePos.x + (economy.secondCounterUnlocked ? 70 : 0),
                                       y: Tuning.tablePos.y - 225)
            replaceServiceProp(.waitingShelter, with: shelter, animated: animated)

        case .townCrier:
            let trail = makeHeatedTrail(level: economy.frontierLevel(for: .townCrier))
            trail.position = CGPoint(x: Tuning.tablePos.x + 18, y: Tuning.tablePos.y - 100)
            replaceServiceProp(.townCrier, with: trail, animated: animated)

        case .iceFishery:
            iceFishery?.removeFromParent()
            let fishery = IceFisheryNode(level: economy.frontierLevel(for: .iceFishery))
            fishery.position = CGPoint(x: -245, y: bearFenceLineY - 250)
            fishery.zPosition = zFor(y: fishery.position.y)
            actorLayer.addChild(fishery)
            iceFishery = fishery
            if animated { popIn(fishery) }

        case .secondCounter:
            serveTable?.setCounterCount(economy.counterCount)
            if economy.frontierLevel(for: .waitingShelter) > 0 {
                let shelter = makeWaitingShelter(
                    level: economy.frontierLevel(for: .waitingShelter)
                )
                shelter.position = CGPoint(x: Tuning.tablePos.x + 70,
                                           y: Tuning.tablePos.y - 225)
                replaceServiceProp(.waitingShelter, with: shelter, animated: animated)
            }
            for (index, entry) in queue.enumerated() where !entry.paying {
                entry.node.walk(along: [queueSlotPosition(index)],
                                speed: economy.villagerWalkSpeed * 0.75) { [weak self] in
                    guard let self,
                          let queueIndex = self.queue.firstIndex(where: { $0.node === entry.node }) else { return }
                    self.queue[queueIndex].settled = true
                }
                queue[index].settled = false
            }
            // The palisade opening grows with the annex, but all actors and
            // stations remain untouched.
            buildCampFloor(animated: animated)

        case .secondServer:
            if secondServerWorker == nil {
                let server = ServerWorkerNode()
                server.position = CGPoint(x: Tuning.tablePos.x + 87,
                                          y: Tuning.tablePos.y + 44)
                server.zPosition = zFor(y: server.position.y)
                actorLayer.addChild(server)
                secondServerWorker = server
                if animated { popIn(server) }
            }

        case .auroraBeacon:
            let beacon = AuroraBeaconNode(level: economy.beaconLevel)
            beacon.position = facilitySite(u: 0, v: 0.69)
            beacon.zPosition = zFor(y: beacon.position.y) + 2
            replaceServiceProp(.auroraBeacon, with: beacon, animated: animated)

        default:
            break
        }
    }

    private func replaceServiceProp(_ project: FrontierProject, with node: SKNode,
                                    animated: Bool) {
        serviceProps[project]?.removeFromParent()
        actorLayer.addChild(node)
        serviceProps[project] = node
        if animated { popIn(node) }
    }

    private func makeWaitingShelter(level: Int) -> SKNode {
        let shelter = SKNode()
        let width: CGFloat = economy.secondCounterUnlocked ? 205 : 132
        let roof = SKShapeNode(rectOf: CGSize(width: width, height: 22), cornerRadius: 8)
        roof.fillColor = SKColor(red: 0.48, green: 0.29, blue: 0.15, alpha: 1)
        roof.strokeColor = SKColor(red: 0.25, green: 0.16, blue: 0.10, alpha: 1)
        roof.lineWidth = 3
        roof.position = CGPoint(x: 0, y: 50)
        shelter.addChild(roof)
        let snow = SKShapeNode(rectOf: CGSize(width: width - 8, height: 8), cornerRadius: 4)
        snow.fillColor = SKColor(red: 0.91, green: 0.97, blue: 1, alpha: 0.96)
        snow.strokeColor = .clear
        snow.position = CGPoint(x: 0, y: 58)
        shelter.addChild(snow)
        for x in [-width * 0.42, width * 0.42] {
            let post = SKSpriteNode(color: SKColor(red: 0.37, green: 0.22, blue: 0.12, alpha: 1),
                                    size: CGSize(width: 9, height: 82))
            post.position = CGPoint(x: x, y: 9)
            shelter.addChild(post)
        }
        let bench = SKShapeNode(rectOf: CGSize(width: width * 0.70, height: 14), cornerRadius: 4)
        bench.fillColor = SKColor(red: 0.60, green: 0.39, blue: 0.21, alpha: 1)
        bench.strokeColor = SKColor(red: 0.30, green: 0.18, blue: 0.10, alpha: 1)
        bench.lineWidth = 2
        bench.position = CGPoint(x: 0, y: -21)
        shelter.addChild(bench)
        if level > 1 {
            let lantern = SKShapeNode(circleOfRadius: 8)
            lantern.fillColor = SKColor(red: 1, green: 0.60, blue: 0.16, alpha: 0.85)
            lantern.strokeColor = SKColor(white: 1, alpha: 0.65)
            lantern.glowWidth = 7
            lantern.position = CGPoint(x: 0, y: 40)
            shelter.addChild(lantern)
        }
        shelter.zPosition = zFor(y: Tuning.tablePos.y - 225)
        return shelter
    }

    private func makeHeatedTrail(level: Int) -> SKNode {
        let trail = SKNode()
        let lanternCount = min(5, 2 + max(0, level - 1))
        for index in 0..<lanternCount {
            let lamp = SKNode()
            let post = SKSpriteNode(color: SKColor(red: 0.34, green: 0.21, blue: 0.12, alpha: 1),
                                    size: CGSize(width: 6, height: 43))
            post.position = CGPoint(x: 0, y: 18)
            lamp.addChild(post)
            let glow = SKShapeNode(circleOfRadius: 7)
            glow.fillColor = SKColor(red: 1, green: 0.55, blue: 0.14, alpha: 0.88)
            glow.strokeColor = SKColor(white: 1, alpha: 0.62)
            glow.glowWidth = 8
            glow.position = CGPoint(x: 0, y: 42)
            lamp.addChild(glow)
            lamp.position = CGPoint(x: CGFloat(index.isMultiple(of: 2) ? -68 : 68),
                                    y: -CGFloat(index) * 68)
            trail.addChild(lamp)
        }
        trail.zPosition = zFor(y: Tuning.tablePos.y - 100)
        return trail
    }

    private func spawnLumberjack(at position: CGPoint) -> HelperNode {
        let helper = HelperNode()
        helper.setCarryCapacity(economy.workerCarryCapacity)
        helper.position = position
        helper.zPosition = zFor(y: position.y)
        actorLayer.addChild(helper)
        helpers.append(helper)
        return helper
    }

    private func syncLumberHelperCapacity() {
        for helper in helpers {
            helper.setCarryCapacity(economy.workerCarryCapacity)
        }
    }

    private var townHallPosition: CGPoint {
        let rect = Tuning.campRect(tier: economy.campTier)
        let bottom = rect.minY + 155
        return CGPoint(x: 14, y: min(rect.maxY - 118, bottom + 845))
    }

    /// Sites are fractions of the camp, CAPPED at a fixed town footprint:
    /// small camps stay cozy, growing camps spread the village once — and
    /// after the cap (~940×810) buildings never move again, no matter how
    /// much frontier land opens beyond the town.
    private func facilitySite(u: CGFloat, v: CGFloat) -> CGPoint {
        let rect = Tuning.campRect(tier: economy.campTier)
        // Compress the mature town into a portrait-friendly footprint. The
        // player can read both building columns without zooming the actors out.
        let usableHalfWidth = min(rect.width / 2 - 175, 330)
        let bottom = rect.minY + 155
        let top = min(rect.maxY - 130, bottom + 810)
        return CGPoint(x: u * usableHalfWidth, y: bottom + v * (top - bottom))
    }

    /// Four plots per side column, hall at the top — every building on its
    /// own patch of ground, spreading wider with each expansion.
    private func facilityPosition(for project: FrontierProject) -> CGPoint {
        switch project {
        case .lumberCrew: return facilitySite(u: -0.82, v: 0.08)
        case .hunterPatrol: return facilitySite(u: 0.82, v: 0.11)
        case .fieldKitchen: return facilitySite(u: -0.86, v: 0.36)
        case .supplyDepot: return facilitySite(u: 0.86, v: 0.39)
        case .workerPacks: return facilitySite(u: -0.84, v: 0.63)
        case .weaponForge: return facilitySite(u: 0.84, v: 0.66)
        case .lumberDepot: return facilitySite(u: -0.82, v: 0.90)
        case .huntersLodge: return facilitySite(u: 0.82, v: 0.93)
        case .counterRacks, .waitingShelter, .townCrier, .iceFishery,
             .secondCounter, .secondServer: return Tuning.tablePos
        case .auroraBeacon: return facilitySite(u: 0, v: 0.69)
        case .openFrontier: return townHallPosition
        }
    }

    private func projectForFacility(key: String) -> FrontierProject? {
        switch key {
        case "hunt": return .huntersLodge
        case "frontier.lumber": return .lumberDepot
        case "frontier.kitchen": return .fieldKitchen
        case "frontier.supplies": return .supplyDepot
        case "frontier.crew": return .lumberCrew
        case "frontier.forge": return .weaponForge
        case "frontier.packs": return .workerPacks
        case "frontier.patrol": return .hunterPatrol
        default: return nil
        }
    }

    /// Re-spreads every standing building for the current camp size.
    private func layoutFacilities(animated: Bool) {
        for (key, facility) in facilities {
            let target: CGPoint
            if key == "hall" {
                target = townHallPosition
            } else if let project = projectForFacility(key: key) {
                target = facilityPosition(for: project)
            } else {
                continue
            }
            guard facility.position.distance(to: target) > 4 else { continue }
            if animated {
                spawnPoof(at: facility.position, count: 4)
                let move = SKAction.move(to: target, duration: 0.6)
                move.timingMode = .easeInEaseOut
                facility.run(SKAction.sequence([move, SKAction.run { [weak self, weak facility] in
                    guard let self, let facility else { return }
                    facility.zPosition = self.zFor(y: facility.position.y)
                    self.spawnPoof(at: facility.position, count: 5)
                }]))
            } else {
                facility.position = target
                facility.zPosition = zFor(y: target.y)
            }
        }
    }

    private func facilityKey(for project: FrontierProject) -> String {
        switch project {
        // Preserve the original key because hunter automation and delivery
        // routes use it as their home position.
        case .huntersLodge: return "hunt"
        case .lumberDepot: return "frontier.lumber"
        case .fieldKitchen: return "frontier.kitchen"
        case .supplyDepot: return "frontier.supplies"
        case .lumberCrew: return "frontier.crew"
        case .weaponForge: return "frontier.forge"
        case .workerPacks: return "frontier.packs"
        case .hunterPatrol: return "frontier.patrol"
        case .counterRacks: return "service.racks"
        case .waitingShelter: return "service.shelter"
        case .townCrier: return "service.trail"
        case .iceFishery: return "service.fishery"
        case .secondCounter: return "service.annex"
        case .secondServer: return "service.crew"
        case .auroraBeacon: return "frontier.beacon"
        case .openFrontier: return "hall"
        }
    }

    private func lumberHelperSpawnPosition(index: Int) -> CGPoint {
        let slot = max(0, index - 2)
        let column = slot % 4
        let row = min(2, slot / 4)
        return CGPoint(x: -250 + CGFloat(column) * 48, y: -88 - CGFloat(row) * 38)
    }

    private func makeFrontierStructure(project: FrontierProject, level: Int) -> WorkingBuildingNode {
        let role: SettlementRole
        switch project {
        case .lumberDepot: role = .lumber
        case .huntersLodge: role = .hunting
        case .fieldKitchen: role = .kitchen
        case .supplyDepot: role = .supplies
        case .lumberCrew: role = .crew
        case .weaponForge: role = .armory
        case .workerPacks: role = .crew
        case .hunterPatrol: role = .hunting
        case .counterRacks, .waitingShelter, .townCrier, .iceFishery,
             .secondCounter, .secondServer: role = .supplies
        case .auroraBeacon: role = .townHall
        case .openFrontier: role = .townHall
        }
        let title = project == .openFrontier ? "FRONTIER OUTPOST" : project.title
        // Projects sharing a role need their own plaque wording.
        let plaqueText: String?
        switch project {
        case .workerPacks: plaqueText = "CREW PACKS"
        case .hunterPatrol: plaqueText = "AUTO HUNT"
        default: plaqueText = nil
        }
        let building = WorkingBuildingNode(role: role, title: title, spriteName: project.spriteName,
                                           level: level, plaqueText: plaqueText)
        building.setStatus(project == .openFrontier ? "REGION OPEN" : "WORKING")
        return building
    }

    private func revealFrontierLand(animated: Bool) {
        buildCampFloor(animated: animated)
        buildRegionScenery()
        clearTreesInsideCamp()
        clearDecoTreesInsideCamp(animated: animated)
        plantExpansionTrees(for: economy.campTier, animated: animated)
        layoutFacilities(animated: animated)
    }

    /// Compact wooden stand with the bear's face and an axe — the tutorial's
    /// "bear hunting unlocked" marker.
    private func makeBearSign() -> SKNode {
        let sign = SKNode()
        let post = SKSpriteNode(color: SKColor(red: 0.45, green: 0.27, blue: 0.13, alpha: 1),
                                size: CGSize(width: 11, height: 72))
        post.position = CGPoint(x: 0, y: 24)
        sign.addChild(post)
        let board = SKShapeNode(rectOf: CGSize(width: 92, height: 76), cornerRadius: 12)
        board.fillColor = SKColor(red: 0.78, green: 0.58, blue: 0.34, alpha: 1)
        board.strokeColor = SKColor(red: 0.40, green: 0.24, blue: 0.12, alpha: 1)
        board.lineWidth = 4
        board.position = CGPoint(x: 0, y: 74)
        sign.addChild(board)
        let face = BearNode.makeFace(scale: 0.85)
        face.position = board.position
        face.zPosition = 1
        sign.addChild(face)
        return sign
    }

    private func clearTreesInsideCamp() {
        let rect = Tuning.campRect(tier: economy.campTier).insetBy(dx: -30, dy: -30)
        for tree in trees where rect.contains(tree.position) {
            spawnPoof(at: tree.position, count: 4)
            tree.run(SKAction.sequence([
                SKAction.group([SKAction.fadeOut(withDuration: 0.3),
                                SKAction.scale(to: 0.4, duration: 0.3)]),
                SKAction.removeFromParent()
            ]))
        }
        trees.removeAll { rect.contains($0.position) }
    }

    private func plantExpansionTrees(for _: Int, animated: Bool) {
        // The south wilderness stays close to the learned gate even when an
        // endless region makes the settlement extremely wide.
        ensureForestSupply(animated: animated)
    }

    private func updateForestSupply(dt: TimeInterval) {
        forestMaintenanceTimer -= dt
        guard forestMaintenanceTimer <= 0 else { return }
        forestMaintenanceTimer = 1.25
        ensureForestSupply(animated: true)
    }

    /// Maintain a readable, capped pool based on visible workers. More paid
    /// crews increase income through representation rather than creating
    /// hundreds of overlapping actors and trees.
    private func ensureForestSupply(animated: Bool) {
        trees.removeAll { $0.parent == nil }
        let targetStanding = max(24, min(44, helpers.count * 3 + 14))
        let maximumTrees = targetStanding * 2
        let standing = trees.reduce(0) { $0 + ($1.standing ? 1 : 0) }
        let additions = min(4, max(0, targetStanding - standing),
                            max(0, maximumTrees - trees.count))
        guard additions > 0 else { return }

        let fenceY = Tuning.campRect(tier: economy.campTier).minY
        for _ in 0..<additions {
            var chosen: CGPoint?
            for _ in 0..<24 {
                let point = CGPoint(
                    x: Bool.random() ? .random(in: -650 ... -165) : .random(in: 390...710),
                    y: fenceY - .random(in: 105...620)
                )
                guard !queueCorridor.contains(point),
                      trees.allSatisfy({ $0.position.distance(to: point) > 66 }) else { continue }
                chosen = point
                break
            }
            guard let position = chosen else { continue }
            let tree = TreeNode()
            tree.position = position
            tree.zPosition = zFor(y: position.y)
            actorLayer.addChild(tree)
            trees.append(tree)
            if animated {
                tree.setScale(0.01)
                tree.run(SKAction.scale(to: 1, duration: 0.38))
            }
        }
    }

    // MARK: - Touch → joystick

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Subagent C: the horn CTA takes precedence over the joystick.
        // If the touch is over the horn, it consumes the tap (the
        // horn fires its own onTapped callback) and we skip the
        // joystick entirely. A tap on a hidden / non-tappable horn
        // still falls through to the joystick so the player can
        // always walk the chief from a top-right tap when the CTA
        // isn't actionable.
        if let touch = touches.first, let cam = camera,
           hornNode.handleTouch(at: touch.location(in: cam)) {
            return
        }
        guard joystickTouch == nil, let touch = touches.first, let cam = camera else { return }
        joystickTouch = touch
        joystick.begin(at: touch.location(in: cam))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = joystickTouch, touches.contains(touch), let cam = camera else { return }
        joystick.move(to: touch.location(in: cam))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = joystickTouch, touches.contains(touch) else { return }
        joystickTouch = nil
        joystick.end()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    // MARK: - Main loop

    override func update(_ currentTime: TimeInterval) {
        if lastTime == 0 { lastTime = currentTime; return }
        let dt = min(currentTime - lastTime, 1.0 / 20.0)
        lastTime = currentTime
        guard dt > 0 else { return }

        // Hunting Horn: advance the rush state machine every frame. The
        // controller is idempotent and side-effect-free when the state
        // hasn't reached a transition boundary, so calling it on every
        // frame (including expedition frames) is safe. We only act on
        // its `onWaveStarted` callback in camp — the rush is a
        // camp-only feature.
        let priorRushState = bearRushController.state
        bearRushController.update(currentTime: currentTime)
        let postRushState = bearRushController.state

        // Subagent C: the `bear_rush_started` analytics + the 1s horn
        // blast overlay fire on the .inactive → .warning edge. The
        // controller transitions synchronously inside `startRush`,
        // so the same frame the reward callback lands is the frame
        // this edge fires. D's notification-based reward handler
        // owns the startRush call, so we don't fire the analytics
        // or play the blast if D's double-callback guard rejected
        // the reward (which would leave the controller in
        // .inactive, not .warning).
        if priorRushState == .inactive, case .warning = postRushState {
            Analytics.shared.track(
                .bearRushStarted,
                properties: [
                    .chapter: String(economy.frontierChapter),
                    .usesThisTrial: String(economy.hornUsesThisTrial)
                ]
            )
            run(SoundManager.shared.action(for: .horn))
            hornBlast.play(on: self) { [weak self] in
                // After the blast fades, the controller has already
                // been in .warning for ~0.85s; the warning beat
                // is 2s, so the first wave will fire ~1.15s from
                // here. The `onWaveStarted` callback in
                // `wireBearRushControllerCallbacks` shows the
                // "BEAR RUSH • WAVE 1/3" toast at that point.
                _ = self
            }
            // Subagent E: arm the per-rush analytics accumulators on
            // the .inactive → .warning edge. The values are read in
            // the `onRushCompleted` callback to populate the
            // `bear_rush_completed` event. Reset (rather than add)
            // because the controller guarantees the edge fires
            // exactly once per rush.
            rushAnalyticsStartTime = currentTime
            rushAnalyticsWavesFired = 0
            rushAnalyticsBearsPlaced = 0
        }
        // Subagent E: if the rush was cancelled (back to .inactive
        // without firing `onRushCompleted`), drop the per-rush
        // accumulators so the next rush starts from a clean slate.
        // Catches the cancel reasons that route through
        // `bearRushController.onRushCancelled` (appBackgrounded,
        // expeditionEntered, chiefDefeated, trialCompleted).
        if priorRushState != .inactive, postRushState == .inactive {
            rushAnalyticsStartTime = nil
            rushAnalyticsWavesFired = 0
            rushAnalyticsBearsPlaced = 0
        }
        previousRushState = postRushState

        // Subagent C: refresh the horn CTA every frame from the live
        // game state. The CTA's `refresh` is the source of truth for
        // the visual; the controller's rush state is the source of
        // truth for whether a rush is in flight.
        hornNode.liveBearCount = bears.count
        hornNode.currentTime = currentTime
        let cooldownRemaining: TimeInterval? = {
            if let end = economy.hornCooldownEndTime, end > currentTime {
                return end - currentTime
            }
            return nil
        }()
        hornNode.refresh(
            rushState: postRushState,
            isFrontierTrialActive: economy.frontierTrialActive,
            trialRequiresBears: economy.frontierTrialActive
                && economy.frontierTrialProgress.bears < economy.frontierTrialProgress.bearTarget,
            hasReadyAd: RewardedAdProvidingBox.shared.isReady,
            liveBearCount: bears.count,
            hornUsesThisTrial: economy.hornUsesThisTrial,
            cooldownRemaining: cooldownRemaining
        )

        // Subagent D: trial-completion cancel guard. The spec says
        // "When the objective completes mid-rush: allow already spawned
        // bears to remain, but cancel future waves unless continuing
        // them is clearly intentional and safe." Future waves are
        // cancelled by routing the rush to `.inactive` (NOT cooldown,
        // NOT completion — those would either restart the horn's
        // 90s cooldown or falsely celebrate the rush as "done").
        // Already-spawned bears are left on screen — the controller's
        // `onRushCancelled` does not touch the bear list.
        if economy.frontierTrialActive {
            let trial = economy.frontierTrialProgress
            let targetMet = trial.bears >= trial.bearTarget
            let rushInFlight: Bool = {
                switch bearRushController.state {
                case .warning, .active: return true
                case .inactive, .cooldown: return false
                }
            }()
            if targetMet && rushInFlight {
                bearRushController.cancelRush(reason: .trialCompleted)
                showToast("TRIAL COMPLETE — bear objective done mid-rush.", duration: 2.5)
                // Subagent E: fire the `bear_rush_trial_completed`
                // event on the same edge. The event captures the
                // cross-feature relationship ("the player used a
                // rush and the trial finished mid-rush") which the
                // per-rush `bear_rush_completed` and per-bear
                // analytics don't otherwise expose. Fires only
                // when a rush is in flight (not when the target is
                // met outside a rush) so the property set stays
                // scoped to the rush-aware path.
                Analytics.shared.track(
                    .bearRushTrialCompleted,
                    properties: [
                        .chapter: String(economy.frontierChapter),
                        .usesThisTrial: String(economy.hornUsesThisTrial)
                    ]
                )
            }
        }

        var substeps = 1
        #if DEBUG
        substeps = debugHarnessFrame(currentTime: currentTime, dt: dt)
        #endif
        for _ in 0..<substeps {
            switch worldMode {
            case .camp:
                updateCamp(dt: dt)
            case .expedition:
                updateExpedition(dt: dt)
            }
        }
        updateCamera(dt: dt)
        updateObjectiveArrow()
        cashHUD.update(dt: dt)
        updateFullChip()
    }

    // MARK: - Camp update

    private func updateCamp(dt: TimeInterval) {
        updateChief(dt: dt)
        updateChopping(dt: dt)
        updateBears(dt: dt)
        updateSelling(dt: dt)
        updateBuying(dt: dt)
        updateCooking(dt: dt)
        updateFishing(dt: dt)
        updateServing(dt: dt)
        updateVillagers(dt: dt)
        updateForestSupply(dt: dt)
        updateHelpers(dt: dt)
        updateRunner(dt: dt)
        updateHunterHelpers(dt: dt)
        updatePickups()
        updateSurvivalHUD(dt: dt)
    }

    // MARK: - Expedition world transitions

    /// Enter the active expedition run.  Re-fetches the latest run from
    /// Economy so a force-quit mid-run still resolves the right chapter.
    private func beginEnterExpedition() {
        guard !isWorldTransitioning, worldMode == .camp else { return }
        guard let run = economy.currentExpeditionRun, run.phase != .rewarded else { return }
        guard chief.carriedCount == 0 else { return }
        isWorldTransitioning = true
        joystick.end()
        joystickTouch = nil
        // Subagent D: cancel any in-flight bear rush. A rush is a
        // camp-only feature — the bears it spawns are camp bears, not
        // expedition guards, and they have no representation in the
        // expedition world. Leaving the rush running would let it
        // fire `onWaveStarted` callbacks during the fade-out and try
        // to spawn camp bears into a hidden camp world.
        cancelRushForLifecycle(reason: .expeditionEntered)
        _ = economy.enterUnlockedExpedition()
        // Re-read after entering: `enterUnlockedExpedition` normalizes the
        // phase, so the build must use the persisted (not captured) run.
        let liveRun = economy.currentExpeditionRun ?? run
        runFade(duration: 0.22) { [weak self] in
            guard let self else { return }
            self.activeExpeditionRun = liveRun
            self.buildExpedition(for: liveRun)
            self.chief.removeFromParent()
            self.expeditionActorLayer.addChild(self.chief)
            self.chief.position = self.activeExpeditionLayout?.spawn ?? CGPoint(x: 0, y: -630)
            self.chief.zPosition = self.zFor(y: self.chief.position.y)
            self.world.isHidden = true
            self.expeditionWorld.isHidden = false
            self.worldMode = .expedition
            self.camera?.position = CGPoint(x: self.chief.position.x,
                                            y: self.chief.position.y + 40)
            self.lastTime = 0
            self.refreshExpeditionHUD(force: true)
            self.isWorldTransitioning = false
            let region = self.economy.unlockedExpeditionChapter?.region.title
                ?? self.economy.regionTitle
            self.showToast("\(region) EXPEDITION\nHold your ground to pry caches open.\nThe guards will defend them!", duration: 3.6)
        }
    }

    /// Return from the live expedition to camp.  Pays the reward if the
    /// run is in `readyToClaim` phase, then clears the expedition world
    /// and re-shows the camp.  Idempotent on repeat calls.
    private func beginReturnToCamp() {
        guard !isWorldTransitioning, worldMode == .expedition else { return }
        #if DEBUG
        // A3 device finding: who sends the chief home (caller frames only).
        let callers = Thread.callStackSymbols.dropFirst().prefix(4)
            .compactMap { $0.split(separator: " ").dropFirst(3).first.map(String.init) }
        print("WI_MODE return chief=\(Int(chief.position.x)),\(Int(chief.position.y)) callers=\(callers.joined(separator: "<"))")
        #endif
        isWorldTransitioning = true
        joystick.end()
        joystickTouch = nil
        let regionTitle = economy.unlockedExpeditionChapter?.region.title
            ?? economy.regionTitle
        let reward = economy.claimExpeditionRewardIfEligible()
        economy.returnToCampFromExpedition()
        if reward > 0 {
            run(SoundManager.shared.action(for: .upgrade))
            let totalBonus = economy.securedRegionCount * 4
            showToast("\(regionTitle) SECURED!\n+$\(compactCash(reward)) • Worker income +\(totalBonus)% forever",
                      duration: 4.2)
        }
        runFade(duration: 0.22) { [weak self] in
            guard let self else { return }
            self.clearExpeditionWorld()
            self.activeExpeditionRun = nil
            self.activeExpeditionLayout = nil
            self.activeExpeditionDescriptor = nil
            self.chief.removeFromParent()
            self.actorLayer.addChild(self.chief)
            self.chief.position = CGPoint(x: 0,
                                           y: self.expeditionTrailheadPosition.y + 145)
            self.chief.zPosition = self.zFor(y: self.chief.position.y)
            self.expeditionWorld.isHidden = true
            self.world.isHidden = false
            self.worldMode = .camp
            self.expeditionPortalRequiresExit = true
            self.camera?.position = CGPoint(x: self.chief.position.x,
                                            y: self.chief.position.y + 40)
            self.lastTime = 0
            // A rewarded run closes the trail; rebuilding removes the arch
            // (and its path) until the next OPEN FRONTIER opens a region.
            self.rebuildExpeditionTrailhead()
            self.refreshHUD(force: true)
            self.isWorldTransitioning = false
            if reward > 0 {
                self.celebrateCash(from: self.chief.position, bills: 10)
            }
        }
    }

    /// A short fade run on the cam overlay (section 4.4).  Implementation
    /// lives here so every transition uses the same 0.18–0.25s window and
    /// the camp + expedition stays a single retained `GameScene`.
    private func runFade(duration: TimeInterval, completion: @escaping () -> Void) {
        let veil = SKSpriteNode(color: SKColor(red: 0.04, green: 0.07, blue: 0.12, alpha: 1),
                                size: size)
        veil.position = .zero
        veil.zPosition = 9_000
        veil.alpha = 0
        camOverlay.addChild(veil)
        let fadeIn = SKAction.fadeAlpha(to: 1.0, duration: duration * 0.5)
        let fadeOut = SKAction.fadeAlpha(to: 0.0, duration: duration * 0.5)
        veil.run(SKAction.sequence([
            fadeIn,
            SKAction.run(completion),
            fadeOut,
            SKAction.removeFromParent()
        ]))
    }

    /// Restore the saved expedition (if any) on launch.  Section 5.6:
    /// claimOfflineLumberCash runs first, then this.  Acceptance test 8
    /// and 9: a force-quit inside the zone relaunches into the same
    /// zone; a force-quit after return relaunches into the camp.
    private func restoreExpeditionIfNeeded() {
        guard let run = economy.currentExpeditionRun else { return }
        // A rewarded run is finished: stay in camp.  A run abandoned at
        // camp needs nothing either — the camp was already built above.
        guard run.phase != .rewarded else { return }
        guard economy.expeditionLocation == .expedition else { return }
        // Subagent D: a force-quit during a rush would relaunch the
        // app directly into the expedition world (no camp fade-in),
        // so the rush controller would otherwise sit in `.warning` /
        // `.active` with no camp to spawn into. Cancel it now — the
        // rush is unrecoverable across a force-quit anyway (we don't
        // persist the controller's per-rush bookkeeping).
        cancelRushForLifecycle(reason: .expeditionEntered)
        activeExpeditionRun = run
        buildExpedition(for: run)
        chief.removeFromParent()
        expeditionActorLayer.addChild(chief)
        let spawn = activeExpeditionLayout?.spawn ?? CGPoint(x: 0, y: -630)
        chief.position = spawn
        chief.zPosition = zFor(y: spawn.y)
        world.isHidden = true
        expeditionWorld.isHidden = false
        worldMode = .expedition
        camera?.position = CGPoint(x: spawn.x, y: spawn.y + 40)
        refreshExpeditionHUD(force: true)
    }

    // MARK: - Expedition world lifecycle (stubs; expanded in phase 5/6)

    /// Build the expedition map for a given run.  Section 6 — every map
    /// shares the same bounds and spawn (6.1) but uses a per-region
    /// descriptor for visuals, props, and biome signature.  Caches and
    /// guards are filtered against the run's persisted IDs so a saved
    /// run rebuilds without re-spawning secured objectives.
    private func buildExpedition(for run: ExpeditionRun) {
        // Always start from a clean expedition world.
        clearExpeditionWorld()
        activeExpeditionRun = run
        let layout = ExpeditionLayoutDescriptor.makeLayout(
            for: run.regionID, seed: run.layoutSeed
        )
        let descriptor = ExpeditionLayoutDescriptor.descriptor(for: run.regionID)
        activeExpeditionLayout = layout
        activeExpeditionDescriptor = descriptor

        // 1. Ground: a tinted snow tile per descriptor, with a soft border
        //    inside the bounds so the player reads the map edges.
        let baseColor = SKColor(red: descriptor.baseColor.red,
                                 green: descriptor.baseColor.green,
                                 blue: descriptor.baseColor.blue, alpha: 1)
        let ground = SKSpriteNode(color: baseColor,
                                  size: CGSize(width: layout.bounds.width + 80,
                                                height: layout.bounds.height + 80))
        ground.position = CGPoint(x: layout.bounds.midX, y: layout.bounds.midY)
        ground.zPosition = -40
        expeditionGroundLayer.addChild(ground)
        // The same hand-painted snow tile as the camp keeps the expedition
        // from reading as a flat color slab; the biome tint shows through.
        let snowTexture = ArtCatalog.texture(FrontierRegion.from(id: run.regionID).map { "gnd_" + ArtSpec.regionArtName($0) } ?? "gnd_camp", fallback: "snow_ground_v2")
        snowTexture.filteringMode = .linear
        let tileSpacing: CGFloat = 768
        for row in -1...1 {
            for column in -1...1 {
                let tile = SKSpriteNode(texture: snowTexture,
                                        size: CGSize(width: tileSpacing + 4,
                                                     height: tileSpacing + 4))
                tile.position = CGPoint(x: CGFloat(column) * tileSpacing,
                                        y: CGFloat(row) * tileSpacing)
                tile.alpha = 0.5
                tile.zPosition = -39
                expeditionGroundLayer.addChild(tile)
            }
        }
        let border = SKShapeNode(rect: layout.bounds, cornerRadius: 18)
        border.fillColor = .clear
        border.strokeColor = SKColor(white: 1, alpha: 0.22)
        border.lineWidth = 3
        border.zPosition = -38
        expeditionGroundLayer.addChild(border)

        // 2. Biome prop clusters (2-4).  These are decorative, never
        //    collide, and never replace cache/guard positions.
        BiomePropBuilder.buildProps(in: expeditionPropLayer, descriptor: descriptor)

        // 3. Obstacles.  Every one is a solid rectangle the chief and
        //    bears cannot walk through.
        for obstacle in layout.obstacles {
            let node = ExpeditionObstacleNode(obstacle: obstacle, regionID: run.regionID)
            expeditionPropLayer.addChild(node)
            expeditionObstacles.append(node)
        }

        // 4. Caches — only build those the run has not already collected.
        for placement in layout.caches {
            if run.claimedCacheIDs.contains(placement.id) { continue }
            let cache = ExpeditionCacheNode(id: placement.id)
            cache.position = placement.position
            cache.zPosition = zFor(y: placement.position.y) + 1
            cache.xScale = placement.facing
            expeditionActorLayer.addChild(cache)
            expeditionCaches[placement.id] = cache
        }

        // 5. Guards — only build those the run has not already defeated.
        //    Guards read slightly larger than camp bears so they register
        //    as the region's dedicated protectors.
        for placement in layout.guards {
            if run.defeatedGuardIDs.contains(placement.id) { continue }
            let bear = BearNode(maxHitPoints: economy.expeditionGuardMaxHealth, asset: "enm_bear_storm")
            bear.setScale(min(1.1, 0.92 + CGFloat(run.chapter - 1) * 0.035))
            bear.position = placement.position
            bear.setFacing(placement.facing)
            bear.zPosition = zFor(y: placement.position.y)
            expeditionActorLayer.addChild(bear)
            expeditionBears.append(ExpeditionBearAgent(node: bear,
                                                      id: placement.id,
                                                      home: placement.home,
                                                      attackCooldown: 0))
        }

        // 6. Return gate — already lit green when a saved run comes back
        //    in the ready-to-claim phase.
        let gate = ExpeditionReturnGateNode()
        gate.position = layout.returnGatePosition
        gate.zPosition = zFor(y: layout.returnGatePosition.y) + 1
        expeditionActorLayer.addChild(gate)
        expeditionReturnGate = gate
        if run.isSecured() {
            gate.setSecured(true)
        }
    }

    /// Remove every expedition-only node.  Section 5: this is *only* for
    /// the expedition layers and arrays — the camp world is left intact
    /// so the return is a smooth re-show, not a re-build.
    private func clearExpeditionWorld() {
        expeditionGroundLayer.removeAllChildren()
        expeditionPropLayer.removeAllChildren()
        expeditionActorLayer.removeAllChildren()
        expeditionEffectLayer.removeAllChildren()
        expeditionCaches.removeAll()
        expeditionObstacles.removeAll()
        expeditionBears.removeAll()
        expeditionReturnGate = nil
        expeditionBubblesShown = false
        cacheOpeningID = nil
        cacheOpenProgress = 0
    }

    /// Expedition update — section 4.2 + 7.  Mirrors the camp update
    /// shape so the call site in `update(_:)` is one switch.  Each
    /// sub-system is its own focused method.
    private func updateExpedition(dt: TimeInterval) {
        updateExpeditionChief(dt: dt)
        updateExpeditionCombat(dt: dt)
        updateExpeditionBears(dt: dt)
        collectExpeditionCaches(dt: dt)
        expeditionChiefHitCooldown = max(0, expeditionChiefHitCooldown - dt)
        expeditionChiefRespawnCooldown = max(0, expeditionChiefRespawnCooldown - dt)
        combatToastCooldown = max(0, combatToastCooldown - dt)
        hudRefreshTimer -= dt
        refreshExpeditionHUD()
    }

    private func updateExpeditionChief(dt: TimeInterval) {
        guard activeExpeditionLayout != nil else { return }
        let speed = economy.chiefSpeed
        let velocity = CGVector(dx: moveVector.dx * speed, dy: moveVector.dy * speed)
        let old = chief.position
        var proposed = CGPoint(x: old.x + velocity.dx * CGFloat(dt),
                               y: old.y + velocity.dy * CGFloat(dt))
        proposed = resolveExpeditionCollisions(from: old, to: proposed)
        chief.position = proposed
        let actual = CGVector(dx: (proposed.x - old.x) / CGFloat(dt),
                              dy: (proposed.y - old.y) / CGFloat(dt))
        chief.update(dt: dt, velocity: actual)
        chief.zPosition = zFor(y: chief.position.y)
        checkExpeditionReturnGate(old: old, proposed: proposed)
    }

    private func resolveExpeditionCollisions(from old: CGPoint, to proposed: CGPoint) -> CGPoint {
        var p = proposed
        guard let layout = activeExpeditionLayout else { return p }
        let bounds = layout.bounds
        // Bounds.
        if p.x < bounds.minX { p.x = bounds.minX }
        if p.x > bounds.maxX { p.x = bounds.maxX }
        if p.y < bounds.minY { p.y = bounds.minY }
        if p.y > bounds.maxY { p.y = bounds.maxY }
        // Obstacles.  Phase 6 will refine the slide-along-edges math;
        // the simple push-out keeps the chief off the props for now.
        for obstacle in expeditionObstacles {
            let r = obstacle.collisionRect
            guard p.x > r.minX, p.x < r.maxX, p.y > r.minY, p.y < r.maxY else { continue }
            let leftPen = p.x - r.minX
            let rightPen = r.maxX - p.x
            let bottomPen = p.y - r.minY
            let topPen = r.maxY - p.y
            let smallest = min(leftPen, rightPen, bottomPen, topPen)
            if smallest == leftPen { p.x = r.minX }
            else if smallest == rightPen { p.x = r.maxX }
            else if smallest == bottomPen { p.y = r.minY }
            else { p.y = r.maxY }
        }
        _ = old
        return p
    }

    private func updateExpeditionCombat(dt: TimeInterval) {
        guard !chief.isBusySwinging else { return }
        // Pick the closest expedition guard within striking range.  Section
        // 7.2: spinning axe is the showpiece, so the chief targets any
        // live bear inside 100 points.
        guard let target = nearestExpeditionBear(to: chief.position, within: 100) else {
            chief.setAxeVisible(false)
            return
        }
        chief.setAxeVisible(true)
        run(SoundManager.shared.action(for: .swing))
        chief.spinAttack { [weak self] in self?.expeditionBearImpact(on: target) }
    }

    private func nearestExpeditionBear(to point: CGPoint, within range: CGFloat) -> BearNode? {
        var best: (BearNode, CGFloat)?
        for agent in expeditionBears {
            let node = agent.node
            guard !node.isDefeated else { continue }
            let distance = node.position.distance(to: point)
            if distance < range, distance < (best?.1 ?? .greatestFiniteMagnitude) {
                best = (node, distance)
            }
        }
        return best?.0
    }

    /// Section 7.2 — chief strikes a guard bear.  No meat, no respawn
    /// (those are camp-only), no camp earn.  Manual guard kills count
    /// toward the Regional Trial ONLY when the trial is active.
    private func expeditionBearImpact(on bear: BearNode) {
        guard let index = expeditionBears.firstIndex(where: { $0.node === bear }) else { return }
        run(SoundManager.shared.action(for: .bearHit))
        bear.setFacing(chief.position.x - bear.position.x)
        let away = CGVector(dx: bear.position.x - chief.position.x,
                            dy: bear.position.y - chief.position.y)
        let length = max(hypot(away.dx, away.dy), 0.01)
        bear.position = CGPoint(x: bear.position.x + away.dx / length * 12,
                                y: bear.position.y + away.dy / length * 12)
        bear.cancelAttack()
        spawnMeatChunks(at: bear.position, count: 2)
        if bear.takeHit(damage: economy.weaponDamage) {
            // Persist BEFORE visual removal so a force-quit between the
            // record and the node removal still has the guard marked.
            let guardID = expeditionBears[index].id
            defeatExpeditionGuard(id: guardID, bear: bear)
        } else {
            let hitBurst = max(2, economy.weaponDamage + 1)
            spawnPoof(at: bear.position, count: hitBurst)
        }
    }

    private func updateExpeditionBears(dt: TimeInterval) {
        guard let layout = activeExpeditionLayout else { return }
        for index in expeditionBears.indices {
            var agent = expeditionBears[index]
            let bear = agent.node
            guard !bear.isDefeated else { continue }
            agent.attackCooldown = max(0, agent.attackCooldown - dt)
            agent.patrolPhase += dt
            let distance = bear.position.distance(to: chief.position)
            // Section 7.2: pursue chief inside 360 points, return home
            // otherwise; attack inside 88 points with 1.45s cooldown.
            // Alerted guards pursue from anywhere at a hard-charging pace.
            if distance < 88, expeditionChiefRespawnCooldown <= 0 {
                bear.setThreatened(true)
                bear.animateWaddle(dt: dt, moving: false)
                if agent.attackCooldown <= 0, !bear.isWindingUpAttack, !bear.isAttacking {
                    agent.attackCooldown = 1.45
                    let direction = chief.position.x - bear.position.x
                    run(SoundManager.shared.action(for: .bearGrowl))
                    bear.attack(toward: direction, windupDuration: 0.28) { [weak self, weak bear] in
                        guard let self, let bear else { return }
                        self.resolveExpeditionBearAttack(from: bear)
                    }
                }
                expeditionBears[index] = agent
                continue
            }
            let target: CGPoint
            let speed: CGFloat
            if agent.alerted {
                target = chief.position
                speed = 70
            } else if distance < 360 {
                target = chief.position
                speed = bear.isRaging ? 59 : 45
            } else {
                // Off-duty guards amble a slow loop around their post so the
                // map feels inhabited rather than staged.
                target = CGPoint(x: agent.home.x + cos(agent.patrolPhase * 0.55) * 74,
                                 y: agent.home.y + sin(agent.patrolPhase * 1.1) * 40)
                speed = 26
            }
            let dx = target.x - bear.position.x
            let dy = target.y - bear.position.y
            let travel = max(hypot(dx, dy), 0.01)
            if travel < 14 {
                bear.setThreatened(distance < 88)
                bear.animateWaddle(dt: dt, moving: false)
                expeditionBears[index] = agent
                continue
            }
            let proposed = CGPoint(x: bear.position.x + dx / travel * speed * CGFloat(dt),
                                   y: bear.position.y + dy / travel * speed * CGFloat(dt))
            // Resolve bear path against bounds + obstacles.  Section 7.2
            // explicitly demands this so guards never slide through
            // solid props.
            let resolved = resolveExpeditionCollisions(from: bear.position, to: proposed)
            bear.position = resolved
            bear.setFacing(dx)
            bear.animateWaddle(dt: dt, moving: true)
            bear.zPosition = zFor(y: bear.position.y)
            expeditionBears[index] = agent
        }
        _ = layout
    }

    private func resolveExpeditionBearAttack(from bear: BearNode) {
        guard expeditionBears.contains(where: { $0.node === bear }),
              bear.position.distance(to: chief.position) < 132,
              expeditionChiefHitCooldown <= 0 else { return }
        expeditionChiefHitCooldown = 1.05
        // A landed guard hit always breaks the pry-open channel — the
        // player must answer the guard before working the lock.
        let wasOpening = cacheOpeningID != nil
        interruptCacheOpening()
        let damage = economy.expeditionGuardDamage
        let downed = chief.takeDamage(damage)
        spawnRedImpact(at: chief.position)
        if downed {
            // Subagent D: a downed-on-expedition cancel is unusual
            // (rushes are camp-only), but defensive — covers the
            // rare case of a stray rush state being alive when the
            // chief takes a fatal expedition hit.
            cancelRushForLifecycle(reason: .chiefDefeated)
            // Respawn at spawn with full health and a 3s hit cooldown.
            if let layout = activeExpeditionLayout {
                chief.position = layout.spawn
                chief.zPosition = zFor(y: layout.spawn.y)
            }
            chief.configureHealth(maximum: economy.playerMaxHealth)
            chief.restoreHealth()
            expeditionChiefRespawnCooldown = 3.0
            expeditionChiefHitCooldown = 3.0
            showToast("The guards knocked you down!\nAll progress is preserved — try again.", duration: 2.8)
        } else if combatToastCooldown <= 0 {
            combatToastCooldown = 2.6
            showToast(wasOpening
                ? "INTERRUPTED!\nDefeat the guard, then work the lock."
                : "Guard attack! Upgrade your weapon at the camp Armory.",
                duration: 2.1)
        }
        refreshExpeditionHUD(force: true)
    }

    /// Persist a guard defeat, remove the bear, and count the kill toward
    /// the Regional Trial only when the trial is active (section 7.2 +
    /// acceptance test 20).  No camp earn, no meat, no respawn.
    private func defeatExpeditionGuard(id: String, bear: BearNode) {
        let phaseBefore = economy.currentExpeditionRun?.phase
        if let updated = economy.recordExpeditionGuardDefeat(id: id) {
            // Keep the scene's copy in sync — the HUD, objective arrow,
            // and toast counters all read from it.
            activeExpeditionRun = updated
        }
        run(SoundManager.shared.action(for: .fireWhoosh))
        if economy.frontierTrialActive {
            // Count manual guard kills toward the active Regional Trial so
            // the player can use the expedition to clear one of the three
            // bars.  `recordTrialBearHunt` is itself gated to
            // `frontierTrialActive`, so duplicates are no-ops.
            economy.recordTrialBearHunt()
        }
        spawnMeatChunks(at: bear.position, count: 6)
        // Filter out the agent BEFORE removing the node so a subsequent
        // re-entry doesn't double-record.
        expeditionBears.removeAll { $0.node === bear }
        bear.run(SKAction.sequence([
            SKAction.wait(forDuration: bear.deathAnimationDuration),
            SKAction.group([SKAction.fadeOut(withDuration: 0.22),
                            SKAction.scale(to: 0.55, duration: 0.22)]),
            SKAction.removeFromParent()
        ]))
        let defeated = economy.currentExpeditionRun?.defeatedGuardIDs.count ?? 0
        showToast("GUARD DOWN \(min(defeated, 2))/2", duration: 2.0)
        announceRegionSecuredIfNeeded(previousPhase: phaseBefore)
        refreshExpeditionHUD(force: true)
    }

    /// Caches are defended objectives: the chief must hold his ground for
    /// `cacheOpenSeconds` while a progress ring fills.  Leaving the cache
    /// or taking a hit interrupts the work, and prying is loud — nearby
    /// guards rage and close in to defend it.
    private func collectExpeditionCaches(dt: TimeInterval) {
        guard activeExpeditionRun != nil else { return }
        let nearby = expeditionCaches.first { !$0.value.secured &&
            chief.position.distance(to: $0.value.position) < 58 }
        guard let (id, cache) = nearby else {
            interruptCacheOpening()
            return
        }
        if cacheOpeningID != id {
            interruptCacheOpening()
            cacheOpeningID = id
            cacheOpenProgress = 0
        }
        cacheOpenProgress += dt
        cache.setOpeningProgress(CGFloat(cacheOpenProgress / cacheOpenSeconds))
        alertGuards(near: cache.position)
        guard cacheOpenProgress >= cacheOpenSeconds else { return }
        cacheOpeningID = nil
        cacheOpenProgress = 0
        secureCache(id: id, cache: cache)
    }

    private func interruptCacheOpening() {
        guard let id = cacheOpeningID else { return }
        expeditionCaches[id]?.setOpeningProgress(0)
        cacheOpeningID = nil
        cacheOpenProgress = 0
    }

    /// Prying draws every living guard within earshot.  Alerted guards
    /// rage (red aura) and never calm down again this run.
    private func alertGuards(near point: CGPoint) {
        for index in expeditionBears.indices where !expeditionBears[index].alerted {
            let bear = expeditionBears[index].node
            guard !bear.isDefeated, bear.position.distance(to: point) < 480 else { continue }
            expeditionBears[index].alerted = true
            bear.setRaging(true)
        }
    }

    private func secureCache(id: String, cache: ExpeditionCacheNode) {
        let phaseBefore = economy.currentExpeditionRun?.phase
        guard let updatedRun = economy.recordExpeditionCache(id: id),
              updatedRun.claimedCacheIDs.contains(id) else { return }
        activeExpeditionRun = updatedRun
        run(SoundManager.shared.action(for: .delivery))
        cache.setSecured(true)
        cache.setOpeningProgress(0)
        spawnPoof(at: cache.position, count: 6)
        cache.run(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 1.18, duration: 0.18),
                            SKAction.fadeAlpha(to: 0.4, duration: 0.5)]),
            SKAction.removeFromParent()
        ]))
        expeditionCaches.removeValue(forKey: id)
        let collected = updatedRun.claimedCacheIDs.count
        showToast("CACHE SECURED \(min(collected, 3))/3", duration: 2.2)
        announceRegionSecuredIfNeeded(previousPhase: phaseBefore)
        refreshExpeditionHUD(force: true)
    }

    /// When the fifth objective lands, celebrate once and light the return
    /// gate so the player knows where the payout is.
    private func announceRegionSecuredIfNeeded(previousPhase: ExpeditionRunPhase?) {
        guard let run = economy.currentExpeditionRun,
              run.phase == .readyToClaim, previousPhase != .readyToClaim else { return }
        expeditionReturnGate?.setSecured(true)
        showToast("REGION SECURED\nReturn to camp for +$\(compactCash(run.reward)).", duration: 3.4)
    }

    /// Section 4.3 / 7.3: leaving is a deliberate north→south walk through
    /// the return arch, never a proximity radius — the chief spawns only
    /// 45 points from the gate, so a distance check would bounce every
    /// entry straight back to camp.
    private func checkExpeditionReturnGate(old: CGPoint, proposed: CGPoint) {
        guard !isWorldTransitioning, worldMode == .expedition,
              let gate = expeditionReturnGate else { return }
        guard gate.didCross(old: old, proposed: proposed) else { return }
        beginReturnToCamp()
    }

    /// Section 7.3: expedition HUD reads the region name, "CACHES x/3 •
    /// GUARDS y/2", and the camp resources are hidden.
    private func refreshExpeditionHUD(force: Bool = false) {
        guard force || hudRefreshTimer <= 0 else { return }
        hudRefreshTimer = 0.25
        // Read the live run from Economy — the scene's cached copy exists
        // for map identity, but progress counts must never go stale.
        guard let run = economy.currentExpeditionRun else { return }
        let region = economy.unlockedExpeditionChapter?.region.title ?? economy.regionTitle
        let collected = run.claimedCacheIDs.count
        let defeated = run.defeatedGuardIDs.count
        let progress = CGFloat(collected + defeated) / 5.0
        if run.phase == .readyToClaim {
            cashHUD.setObjective(
                title: "REGION SECURED",
                detail: "Return to camp for +$\(compactCash(run.reward))",
                progress: 1.0
            )
        } else {
            cashHUD.setObjective(
                title: "\(region) EXPEDITION",
                detail: "CACHES \(min(collected, 3))/3 • GUARDS \(min(defeated, 2))/2",
                progress: progress
            )
        }
        cashHUD.hideResources()
        if chief.currentHealth < chief.maximumHealth {
            cashHUD.setHealth(current: chief.currentHealth, maximum: chief.maximumHealth)
        } else {
            cashHUD.hideHealth()
        }
    }

    /// Section 7.3 arrow priority.  Returns the next objective the chief
    /// should walk toward.  Used by `updateObjectiveArrow` while the
    /// player is in expedition mode.
    private func expeditionObjectiveTarget() -> CGPoint? {
        guard let run = economy.currentExpeditionRun else { return nil }
        // 1. A live guard protecting the nearest remaining cache, if any.
        let remainingCaches = expeditionCaches.values
        if let nearestCache = remainingCaches.min(by: {
            chief.position.distance(to: $0.position) < chief.position.distance(to: $1.position)
        }) {
            if let guardingBear = expeditionBears
                .map(\.node)
                .filter({ !$0.isDefeated })
                .min(by: {
                    nearestCache.position.distance(to: $0.position) <
                    nearestCache.position.distance(to: $1.position)
                }), nearestCache.position.distance(to: guardingBear.position) < 320 {
                return guardingBear.position
            }
            return nearestCache.position
        }
        // 2. All caches are in but guards remain — hunt the nearest guard.
        if let remainingGuard = expeditionBears
            .map(\.node)
            .filter({ !$0.isDefeated })
            .min(by: {
                chief.position.distance(to: $0.position) <
                chief.position.distance(to: $1.position)
            }) {
            return remainingGuard.position
        }
        // 3. The return gate once the run is ready to pay out.
        if run.phase == .readyToClaim, let gate = expeditionReturnGate {
            return gate.position
        }
        return nil
    }

    // MARK: Chief movement

    private func updateChief(dt: TimeInterval) {
        let speed = economy.chiefSpeed
        let velocity = CGVector(dx: moveVector.dx * speed, dy: moveVector.dy * speed)
        let old = chief.position
        var proposed = CGPoint(x: old.x + velocity.dx * CGFloat(dt),
                               y: old.y + velocity.dy * CGFloat(dt))
        proposed = resolveCollisions(from: old, to: proposed)
        chief.position = proposed

        let actual = CGVector(dx: (proposed.x - old.x) / CGFloat(dt),
                              dy: (proposed.y - old.y) / CGFloat(dt))
        chief.update(dt: dt, velocity: actual)
        chief.zPosition = zFor(y: chief.position.y)

        // Trailhead entry check.  This logic deliberately lives here
        // (section 4.3): "the moving actor is the chief; this logic
        // belongs in updateChief, never in gateAwareTarget".  Helpers,
        // hunters, villagers, runner, and customers never call this
        // path because they never reach the trailhead position.
        checkTrailheadEntry(old: old, proposed: proposed)
    }

    /// Segment-crossing check for the expedition trailhead.  Section 4.3
    /// demands this — a permanent distance check would fire continuously
    /// while the chief stands near the arch.
    private func checkTrailheadEntry(old: CGPoint, proposed: CGPoint) {
        guard !isWorldTransitioning, worldMode == .camp else { return }
        guard let head = trailhead else { return }
        // After a return the portal stays locked until the chief has walked
        // at least 180 points away from the arch (section 4.3) — without
        // this, wandering near the spawn could immediately re-enter.
        if expeditionPortalRequiresExit {
            if proposed.distance(to: head.position) > 180 {
                expeditionPortalRequiresExit = false
            }
            return
        }
        guard head.didCross(old: old, proposed: proposed) else { return }
        // Empty pack required (section 3 / 4.3).
        if chief.carriedCount > 0 {
            showToast("SELL OR STORE YOUR PACK BEFORE EXPEDITION.", duration: 2.8)
            return
        }
        guard economy.canEnterUnlockedExpedition else {
            // No real run; the arch is purely decorative.
            return
        }
        beginEnterExpedition()
    }

    private func resolveCollisions(from old: CGPoint, to proposed: CGPoint) -> CGPoint {
        var p = proposed
        let rect = Tuning.campRect(tier: economy.campTier)
        let gate = (-Tuning.gateHalfWidth)...(Tuning.gateHalfWidth)

        // Horizontal fence walls (top has no gaps; bottom has the gate).
        func blockHorizontal(edgeY: CGFloat, gaps: [ClosedRange<CGFloat>]) {
            guard (old.y - edgeY) * (p.y - edgeY) <= 0 else { return }
            guard p.x > rect.minX - 8, p.x < rect.maxX + 8 else { return }
            if gaps.contains(where: { $0.contains(p.x) }) { return }
            p.y = edgeY + (old.y >= edgeY ? 10 : -10)
        }
        // Vertical fence walls.
        func blockVertical(edgeX: CGFloat) {
            guard (old.x - edgeX) * (p.x - edgeX) <= 0 else { return }
            guard p.y > rect.minY - 8, p.y < rect.maxY + 8 else { return }
            p.x = edgeX + (old.x >= edgeX ? 10 : -10)
        }

        blockHorizontal(edgeY: rect.minY, gaps: [gate])
        blockHorizontal(edgeY: rect.maxY, gaps: [])
        blockVertical(edgeX: rect.minX)
        blockVertical(edgeX: rect.maxX)

        // Solid props: fire pit and serve table.
        func pushOut(center: CGPoint, radius: CGFloat) {
            let distance = p.distance(to: center)
            guard distance < radius, distance > 0.01 else { return }
            p = CGPoint(x: center.x + (p.x - center.x) / distance * radius,
                        y: center.y + (p.y - center.y) / distance * radius)
        }
        if cookStation != nil { pushOut(center: Tuning.firePos, radius: 62) }
        if serveTable != nil { pushOut(center: Tuning.tablePos, radius: 52) }
        if economy.secondCounterUnlocked {
            pushOut(center: CGPoint(x: Tuning.tablePos.x + 145, y: Tuning.tablePos.y), radius: 52)
        }
        if let beacon = serviceProps[.auroraBeacon] {
            pushOut(center: beacon.position, radius: 50)
        }
        // Only the trailhead's post bases are solid (section 4.3) — the
        // opening between them stays walkable so crossing it can travel.
        if let head = trailhead {
            pushOut(center: CGPoint(x: head.position.x - 72, y: head.position.y), radius: 20)
            pushOut(center: CGPoint(x: head.position.x + 72, y: head.position.y), radius: 20)
        }
        // Buildings block a solid rectangle over their full base — resolved
        // along the axis of least penetration so the chief slides along the
        // walls instead of sticking.
        func pushOutRect(center: CGPoint, halfWidth: CGFloat, bottom: CGFloat, top: CGFloat) {
            let minX = center.x - halfWidth
            let maxX = center.x + halfWidth
            let minY = center.y + bottom
            let maxY = center.y + top
            guard p.x > minX, p.x < maxX, p.y > minY, p.y < maxY else { return }
            let leftPen = p.x - minX
            let rightPen = maxX - p.x
            let bottomPen = p.y - minY
            let topPen = maxY - p.y
            let smallest = min(leftPen, rightPen, bottomPen, topPen)
            if smallest == leftPen { p.x = minX }
            else if smallest == rightPen { p.x = maxX }
            else if smallest == bottomPen { p.y = minY }
            else { p.y = maxY }
        }
        for facility in facilities.values {
            pushOutRect(center: facility.position,
                        halfWidth: facility.collisionHalfWidth,
                        bottom: facility.collisionBottom,
                        top: facility.collisionTop)
        }

        return p
    }

    // MARK: Chopping & fighting

    private func updateChopping(dt: TimeInterval) {
        guard !chief.isBusySwinging else { return }

        // Bears win priority — the spin attack is the showpiece.
        if chief.position.y <= bearFenceLineY,
           let index = bears.firstIndex(where: { $0.node.position.distance(to: chief.position) < 100 }) {
            let bear = bears[index].node
            run(SoundManager.shared.action(for: .swing))
            chief.spinAttack { [weak self] in self?.bearImpact(on: bear) }
            return
        }

        guard chief.canCarryMore(capacity: economy.carryCapacity) else {
            chief.setAxeVisible(false)
            return
        }
        guard let tree = nearestStandingTree(to: chief.position, within: 86) else {
            chief.setAxeVisible(false)
            return
        }
        chief.setAxeVisible(true)
        run(SoundManager.shared.action(for: .swing))
        chief.swingAxe { [weak self] in self?.treeImpact(on: tree) }
    }

    private func nearestStandingTree(to point: CGPoint, within range: CGFloat) -> TreeNode? {
        var best: (TreeNode, CGFloat)?
        for tree in trees where tree.standing {
            let distance = tree.position.distance(to: point)
            if distance < range, distance < (best?.1 ?? .greatestFiniteMagnitude) {
                best = (tree, distance)
            }
        }
        return best?.0
    }

    private func treeImpact(on tree: TreeNode) {
        guard tree.standing, chief.canCarryMore(capacity: economy.carryCapacity) else { return }
        run(SoundManager.shared.action(for: .chop))
        let felled = tree.chopHit()
        spawnWoodChips(at: tree.position)
        flyPlankToChief(from: CGPoint(x: tree.position.x, y: tree.position.y + 30))
        if felled {
            spawnPoof(at: tree.position, count: 5)
        }
        if !toastShownForFirstPlank {
            toastShownForFirstPlank = true
            showToast("Carry planks to the SELL pad!", duration: 2.6)
        }
    }

    private func flyPlankToChief(from start: CGPoint) {
        guard chief.canCarryMore(capacity: economy.carryCapacity) else { return }
        chief.addItem(.plank)
        let plank = CarryItemNode.makeVisual(kind: .plank)
        plank.position = start
        plank.zPosition = 3000
        effectLayer.addChild(plank)
        animate(node: plank, toFollow: chief, headOffset: 70, duration: 0.24) {}
    }

    private func bearImpact(on bear: BearNode) {
        guard let index = bears.firstIndex(where: { $0.node === bear }) else { return }
        run(SoundManager.shared.action(for: .bearHit))
        bear.setFacing(chief.position.x - bear.position.x)
        // Knockback away from the chief.
        let away = CGVector(dx: bear.position.x - chief.position.x,
                            dy: bear.position.y - chief.position.y)
        let length = max(hypot(away.dx, away.dy), 0.01)
        bear.position = CGPoint(x: bear.position.x + away.dx / length * 14,
                                y: bear.position.y + away.dy / length * 14)
        bear.cancelAttack()
        spawnMeatChunks(at: bear.position, count: 2)

        if bear.takeHit(damage: economy.weaponDamage) {
            run(SoundManager.shared.action(for: .fireWhoosh))
            spawnMeatChunks(at: bear.position, count: 8)
            let deathPos = bear.position
            bears.remove(at: index)
            economy.recordTrialBearHunt()
            bear.run(SKAction.sequence([
                SKAction.wait(forDuration: bear.deathAnimationDuration),
                SKAction.group([SKAction.fadeOut(withDuration: 0.2),
                                SKAction.scale(to: 0.5, duration: 0.2)]),
                SKAction.removeFromParent()
            ]))
            earn(economy.bearBounty, from: deathPos, source: .bearBounty)
            for i in 0..<economy.bearMeatDrop {
                let delay = SKAction.wait(forDuration: 0.1 + Double(i) * 0.12)
                run(SKAction.sequence([delay, SKAction.run { [weak self] in
                    self?.dropMeat(at: deathPos)
                }]))
            }
            bearRespawnTimer = economy.bearRespawnSeconds
        } else {
            // The larger the weapon level, the clearer the satisfying impact.
            let hitBurst = max(2, economy.weaponDamage + 1)
            spawnPoof(at: bear.position, count: hitBurst)
        }
    }

    private func dropMeat(at point: CGPoint) {
        if chief.canCarryMore(capacity: economy.carryCapacity),
           chief.position.distance(to: point) < 160 {
            chief.addItem(.rawMeat)
            let meat = CarryItemNode.makeVisual(kind: .rawMeat)
            meat.position = point
            meat.zPosition = 3000
            effectLayer.addChild(meat)
            animate(node: meat, toFollow: chief, headOffset: 70, duration: 0.28) {}
        } else {
            leaveGroundMeat(at: CGPoint(x: point.x + .random(in: -40...40),
                                        y: point.y + .random(in: -30...30)))
        }
    }

    private func leaveGroundMeat(at point: CGPoint) {
        let meat = CarryItemNode.makeVisual(kind: .rawMeat)
        meat.position = point
        meat.zPosition = zFor(y: point.y)
        actorLayer.addChild(meat)
        meat.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.moveBy(x: 0, y: 5, duration: 0.5),
            SKAction.moveBy(x: 0, y: -5, duration: 0.5)
        ])))
        pickups.append(GroundPickup(node: meat, kind: .rawMeat))
    }

    private func updatePickups() {
        guard !pickups.isEmpty else { return }
        var picked: [Int] = []
        for (index, pickup) in pickups.enumerated() {
            guard chief.position.distance(to: pickup.node.position) < 56,
                  chief.canCarryMore(capacity: economy.carryCapacity) else { continue }
            picked.append(index)
            let node = pickup.node
            let kind = pickup.kind
            chief.addItem(kind)
            node.removeAllActions()
            node.move(toParent: effectLayer)
            node.zPosition = 3000
            animate(node: node, toFollow: chief, headOffset: 70, duration: 0.2) {}
        }
        for index in picked.reversed() { pickups.remove(at: index) }
    }

    // MARK: Bears

    private func updateBears(dt: TimeInterval) {
        guard economy.isBuilt("hunt") else { return }

        let maxBears = economy.maxBears
        if bears.count < maxBears {
            bearRespawnTimer -= dt
            if bearRespawnTimer <= 0 {
                spawnBear()
                bearRespawnTimer = economy.bearRespawnSeconds
            }
        }

        for index in bears.indices {
            var agent = bears[index]
            let bear = agent.node
            guard !bear.isDefeated else { continue }
            agent.attackCooldown = max(0, agent.attackCooldown - dt)

            // Bears are a hunting-ground threat, not a settlement intrusion.
            // The player can leave through the gate to fight them, but wildlife
            // always waits on the far side of the fence.
            let fenceLine = bearFenceLineY
            if bear.position.y > fenceLine {
                bear.position.y = fenceLine
            }
            let chiefIsHunting = chief.position.y <= fenceLine
            let distanceToChief = bear.position.distance(to: chief.position)
            let pursuitRange: CGFloat = 360
            if chiefIsHunting, distanceToChief < pursuitRange {
                agent.target = chief.position
                agent.menacing = true
            } else {
                // When the chief returns inside, the bear stays near the gate
                // rather than following through it or swiping through a fence.
                agent.target = CGPoint(x: min(max(chief.position.x, -Tuning.gateHalfWidth + 24),
                                            Tuning.gateHalfWidth - 24),
                                       y: fenceLine)
                agent.menacing = false
            }

            if chiefIsHunting, distanceToChief < 88 {
                bear.setThreatened(true)
                bear.animateWaddle(dt: dt, moving: false)
                if agent.attackCooldown <= 0, !bear.isWindingUpAttack, !bear.isAttacking {
                    agent.attackCooldown = 1.45
                    let direction = chief.position.x - bear.position.x
                    run(SoundManager.shared.action(for: .bearGrowl))
                    bear.attack(toward: direction, windupDuration: 0.28) { [weak self, weak bear] in
                        guard let self, let bear else { return }
                        self.resolveBearAttack(from: bear)
                    }
                }
                bears[index] = agent
                continue
            }

            let target = agent.target
            let dx = target.x - bear.position.x
            let dy = target.y - bear.position.y
            let distance = max(hypot(dx, dy), 0.01)
            if distance < 14 {
                bear.setThreatened(chiefIsHunting)
                bear.animateWaddle(dt: dt, moving: false)
                bears[index] = agent
                continue
            }
            let speed: CGFloat = bear.isRaging ? 59 : 45
            let proposed = CGPoint(x: bear.position.x + dx / distance * speed * CGFloat(dt),
                                   y: bear.position.y + dy / distance * speed * CGFloat(dt))
            bear.position = CGPoint(x: proposed.x, y: min(proposed.y, fenceLine))
            bear.setFacing(dx)
            bear.animateWaddle(dt: dt, moving: true)
            bear.zPosition = zFor(y: bear.position.y)
            bears[index] = agent
        }
    }

    /// Clearance below the southern palisade. Keeping the bound independent
    /// of the visible gate makes it robust across every endlessly expanding
    /// camp tier.
    private var bearFenceLineY: CGFloat {
        Tuning.campRect(tier: economy.campTier).minY - 30
    }

    private func resolveBearAttack(from bear: BearNode) {
        guard bears.contains(where: { $0.node === bear }),
              chief.position.y <= bearFenceLineY,
              bear.position.distance(to: chief.position) < 132,
              chiefHitCooldown <= 0 else { return }

        chiefHitCooldown = 1.05
        let damage = economy.bearAttackDamage
        let downed = chief.takeDamage(damage)
        spawnRedImpact(at: chief.position)
        if downed {
            // Subagent D: the chief is the player. A rush against the
            // player is no longer a rush. Cancel it here so already-
            // spawned bears are not left in a half-cancelled state
            // (the controller routes the cancel through its
            // `onRushCancelled` callback, which is wired to the
            // "RUSH CANCELLED — warm up at the kitchen" toast).
            cancelRushForLifecycle(reason: .chiefDefeated)
            showToast("The bear knocked you down!\nWarm up at the kitchen and try again.", duration: 2.8)
            chief.position = CGPoint(x: Tuning.firePos.x, y: Tuning.firePos.y - 94)
            chief.restoreHealth()
            chiefHitCooldown = 3.0
        } else if combatToastCooldown <= 0 {
            combatToastCooldown = 2.6
            showToast("Bear attack! Upgrade your weapon at the Armory.", duration: 2.1)
        }
        refreshHUD(force: true)
    }

    private func spawnBear() {
        let side: CGFloat = Bool.random() ? 1 : -1
        let bear = BearNode(maxHitPoints: economy.bearMaxHealth)
        // Bears should feel dangerous, not fill half the portrait screen.
        // Later chapters gain a modest silhouette boost with a safe cap.
        bear.setScale(min(1.02, 0.84 + CGFloat(economy.frontierChapter - 1) * 0.035))
        bear.position = CGPoint(x: side * .random(in: 260...480), y: .random(in: -640 ... -560))
        bear.zPosition = zFor(y: bear.position.y)
        bear.alpha = 0
        bear.run(SKAction.fadeIn(withDuration: 0.4))
        actorLayer.addChild(bear)
        let target = CGPoint(x: side * .random(in: 90...240), y: bearFenceLineY)
        bears.append(BearAgent(node: bear, target: target))
    }

    // MARK: - Hunting Horn (bear rush)

    /// Wire the controller's callbacks. Called from `didMove(to:)` so the
    /// controller is fully bound by the time the first frame runs. The
    /// `[weak self]` captures on the closures prevent a retain cycle:
    /// the controller is owned by `self`, so a strong capture would pin
    /// the scene alive forever. The completion / cancellation handlers
    /// just log for now — subagent C will hook the toast UI for
    /// "rush complete" and subagent D will hook the lifecycle cancels.
    private func wireBearRushControllerCallbacks() {
        bearRushController.onWaveStarted = { [weak self] waveIndex in
            // The controller guarantees one fire per (waveIndex, rushID).
            // Spawn the wave's bears now.
            self?.spawnRushWave(count: BearRushTuning.bearsPerWave)
            // Subagent C: surface a wave toast AFTER the blast fades.
            // The blast itself is 1.0s; the first wave fires at the
            // warning→active edge, so the wave 0 toast lands ~0s
            // after the blast finishes its fade-out. Waves 1 and 2
            // land 7s apart, in their natural cadence. The toast
            // is 1-indexed for display (per the empirical playtest
            // spec).
            let displayIndex = waveIndex + 1
            self?.showToast("BEAR RUSH • WAVE \(displayIndex)/\(BearRushTuning.waveCount)", duration: 1.4)
            #if DEBUG
            print("🐻‍❄️ bear rush wave \(waveIndex) fired (\(BearRushTuning.bearsPerWave) bears)")
            #endif
            // Subagent E: bump the per-rush wave counter. Read in
            // the `onRushCompleted` callback to populate the
            // `bear_rush_completed` event's `waves_spawned` property.
            // Idempotent because the controller guarantees one fire
            // per (waveIndex, rushID).
            self?.rushAnalyticsRecordWaveFired()
        }
        bearRushController.onRushCompleted = { [weak self] in
            // Subagent C: the rush is over, all three waves fired.
            // The controller's `.cooldown` state begins here; the
            // horn CTA's `refresh` will pick up the new state on
            // the next frame and surface "Horn ready in M:SS".
            self?.showToast("THE HUNT ENDS", duration: 1.6)
            #if DEBUG
            print("🐻‍❄️ bear rush completed — cooldown begins")
            #endif
            // Subagent E: fire the `bear_rush_completed` event with
            // the per-rush accumulators. Safe to call after C's
            // `showToast` — the analytics call is non-blocking and
            // has no visible side effect.
            self?.rushAnalyticsRecordCompleted()
        }
        bearRushController.onRushCancelled = { [weak self] reason in
            #if DEBUG
            print("🐻‍❄️ bear rush cancelled: \(reason.rawValue)")
            #endif
            // Subagent D: surface a "rush cancelled" toast to the
            // player. The exact copy depends on the cancel reason
            // (see `showRushCancelledToast`). App-backgrounded and
            // trial-completed are no-ops here because the former
            // backgrounded the app (toast would be invisible) and the
            // latter is toasted directly from the update loop with a
            // richer copy.
            self?.showRushCancelledToast(reason: reason)
            // Subagent E: clear the per-rush accumulators. A
            // cancelled rush never reaches `onRushCompleted`, so the
            // values would otherwise leak into the next rush's
            // accumulators (the .inactive → .inactive edge-detect in
            // `update(_:currentTime:)` also handles this, but doing
            // it here is a belt-and-braces guarantee).
            self?.rushAnalyticsRecordCancelled()
        }
    }

    /// Spawn a wave of bears as part of a Hunting Horn rush. The bear
    /// count is capped at the smaller of `economy.maxBears` and
    /// `BearRushTuning.safeLiveEnemyLimit` — the rush must NEVER overflow
    /// the hunting ground. If the cap is already reached, the wave is
    /// skipped silently (the controller still considers the wave
    /// "fired", so its bookkeeping stays consistent).
    ///
    /// Spawn distribution matches the empirical lull pattern midobk
    /// observed on the iPhone 14: three directions (left, right, lower)
    /// with a small per-spawn jitter so the wave does not pixel-stack
    /// on the same screen point. Each spawned bear is checked against
    /// the chief's current position and re-rolled if it would land
    /// closer than 200pt — a rush is no fun if it spawns on top of
    /// the player.
    func spawnRushWave(count: Int) {
        guard count > 0 else { return }
        // The hard cap. Whichever is smaller wins — the rush can never
        // exceed either source of truth.
        let liveCap = min(economy.maxBears, BearRushTuning.safeLiveEnemyLimit)
        let availableSlots = max(0, liveCap - bears.count)
        let spawnCount = min(count, availableSlots)
        guard spawnCount > 0 else { return }
        // Subagent E: bump the per-rush bear counter with the actual
        // spawn count (post-cap). A wave that hit the live cap and
        // spawned zero bears still counts as "fired" from the
        // controller's perspective, but contributes 0 to
        // `bears_spawned` so the analytics dashboard surfaces the
        // saturation case. Read in `onRushCompleted`.
        rushAnalyticsRecordBearsPlaced(spawnCount)

        // Three spawn directions matching the natural spread of bears
        // mid-fight. The "lower" direction is closer to the camp
        // fence; the two "side" directions are deeper in the hunting
        // ground.
        struct SpawnSite {
            let center: CGPoint
            let jitterX: ClosedRange<CGFloat>
            let jitterY: ClosedRange<CGFloat>
        }
        let sites: [SpawnSite] = [
            SpawnSite(center: CGPoint(x: -300, y: -600),
                      jitterX: -60...60, jitterY: -40...40),
            SpawnSite(center: CGPoint(x:  300, y: -600),
                      jitterX: -60...60, jitterY: -40...40),
            SpawnSite(center: CGPoint(x:    0, y: -700),
                      jitterX: -120...120, jitterY: -40...20),
        ]
        // Round-robin through the sites so a wave of 2 picks two
        // distinct directions. (A wave of 3 covers all three; a wave
        // of 4+ loops.)
        for offset in 0..<spawnCount {
            let site = sites[offset % sites.count]
            var position = CGPoint(
                x: site.center.x + .random(in: site.jitterX),
                y: site.center.y + .random(in: site.jitterY)
            )
            // Keep the rush bears off the chief. A second chance
            // (different site) before we settle on "best effort" — the
            // 200pt rule is a UX nicety, not a safety invariant.
            if chief.position.distance(to: position) < 200 {
                let alt = sites[(offset + 1) % sites.count]
                let altPos = CGPoint(
                    x: alt.center.x + .random(in: alt.jitterX),
                    y: alt.center.y + .random(in: alt.jitterY)
                )
                if chief.position.distance(to: altPos) >= 200 {
                    position = altPos
                }
            }
            let bear = BearNode(maxHitPoints: economy.bearMaxHealth)
            bear.setScale(min(1.02, 0.84 + CGFloat(economy.frontierChapter - 1) * 0.035))
            bear.position = position
            bear.zPosition = zFor(y: bear.position.y)
            bear.alpha = 0
            bear.run(SKAction.fadeIn(withDuration: 0.4))
            actorLayer.addChild(bear)
            // Rush bears target the chief's side of the fence so the
            // existing `updateBears` machinery immediately recognizes
            // them as in-fight (it reads `bearFenceLineY` and chief
            // hunting state — no parallel logic).
            let target = CGPoint(
                x: .random(in: -120...120),
                y: bearFenceLineY
            )
            bears.append(BearAgent(node: bear, target: target))
        }
    }

    // MARK: - Subagent E — analytics
    //
    // Per-rush accumulators + helpers for the
    // `bear_rush_completed` event. The state is reset on the
    // .inactive → .warning edge (in `update(_:currentTime:)`) and
    // the event fires from the `onRushCompleted` callback in
    // `wireBearRushControllerCallbacks`. A cancel path clears the
    // state so the next rush starts from a clean slate.
    //
    // Why these are private (not on the controller): the controller
    // is a pure state machine with no analytics surface. Adding
    // analytics to it would couple it to a specific backend shape.
    // Keeping the bookkeeping on the scene lets the controller stay
    // backend-agnostic and lets the analytics layer swap out without
    // touching the rush state machine.

    private func rushAnalyticsRecordWaveFired() {
        rushAnalyticsWavesFired += 1
    }

    private func rushAnalyticsRecordBearsPlaced(_ count: Int) {
        guard count > 0 else { return }
        rushAnalyticsBearsPlaced += count
    }

    /// Fire the `bear_rush_completed` event with the per-rush
    /// accumulators. Reads `rushAnalyticsStartTime` to compute
    /// `rush_duration_seconds`. If the start time is missing
    /// (e.g. the rush was force-armed by tests, or the update loop
    /// hasn't observed the .inactive → .warning edge yet), the
    /// duration is reported as 0 — the rest of the event is still
    /// well-formed and worth firing.
    private func rushAnalyticsRecordCompleted() {
        let duration: TimeInterval
        if let start = rushAnalyticsStartTime {
            // `lastTime` is the scene clock at the start of the
            // current update tick — close enough to "now" for an
            // analytics duration. Falls back to 0 if `lastTime`
            // somehow hasn't been set yet (fresh scene, no update
            // tick).
            let now = lastTime == 0 ? 0 : lastTime
            duration = max(0, now - start)
        } else {
            duration = 0
        }
        Analytics.shared.track(
            .bearRushCompleted,
            properties: [
                .chapter: String(economy.frontierChapter),
                .usesThisTrial: String(economy.hornUsesThisTrial),
                .rushDurationSeconds: String(format: "%.2f", duration),
                .wavesSpawned: String(rushAnalyticsWavesFired),
                .bearsSpawned: String(rushAnalyticsBearsPlaced)
            ]
        )
        // Clear the accumulators so the next rush starts from a
        // clean slate. The .inactive → .warning edge-detect in
        // `update(_:currentTime:)` would also reset, but doing it
        // here is a belt-and-braces guarantee against any code path
        // that bypasses the edge (tests, future state-machine
        // changes).
        rushAnalyticsStartTime = nil
        rushAnalyticsWavesFired = 0
        rushAnalyticsBearsPlaced = 0
    }

    /// Clear the per-rush accumulators on a cancellation. A
    /// cancelled rush never reaches `onRushCompleted`, so the
    /// values would otherwise leak into the next rush's
    /// accumulators.
    private func rushAnalyticsRecordCancelled() {
        rushAnalyticsStartTime = nil
        rushAnalyticsWavesFired = 0
        rushAnalyticsBearsPlaced = 0
    }

    // MARK: Selling

    private func updateSelling(dt: TimeInterval) {
        guard chief.position.distance(to: Tuning.sellPos) < 70,
              chief.hasItem(.plank) else {
            sellTimer = 0
            return
        }
        sellTimer -= dt
        guard sellTimer <= 0 else { return }
        sellTimer = 0.07

        guard let item = chief.popItem(.plank) else { return }
        let worldPos = CGPoint(x: chief.position.x + item.position.x,
                               y: chief.position.y + item.position.y)
        item.removeFromParent()
        item.position = worldPos
        item.zPosition = 3000
        effectLayer.addChild(item)
        let fly = SKAction.move(to: Tuning.sellPos, duration: 0.22)
        fly.timingMode = .easeIn
        item.run(SKAction.sequence([
            SKAction.group([fly, SKAction.scale(to: 0.3, duration: 0.22)]),
            SKAction.removeFromParent()
        ]))
        sellPad.pulse()
        sellSoundGate += 1
        if sellSoundGate % 3 == 0 {
            run(SoundManager.shared.action(for: .delivery))
        }
        earn(economy.plankValue, from: Tuning.sellPos, source: .plankSale)
    }

    // MARK: Buying (pouring cash into the active pad)

    private func updateBuying(dt: TimeInterval) {
        // A pad can arrive already paid off (e.g. a schedule migration made
        // the active pad cheaper than what was previously poured in). It must
        // complete on its own — draining $1 more can't be the only trigger.
        if buyPad != nil, economy.padIsPaidOff {
            if economy.currentPadHasAllRequirements {
                completeCurrentPad()
            } else if let pad = buyPad, chief.position.distance(to: pad.position) < 84,
                      trialToastCooldown <= 0,
                      let run = economy.currentExpeditionRun {
                // A later OPEN FRONTIER stays blocked until the previously
                // opened region is secured and its reward claimed.
                trialToastCooldown = 3.2
                let region = economy.unlockedExpeditionChapter?.region.title ?? economy.regionTitle
                showToast("SECURE \(region)\nCaches \(run.claimedCacheIDs.count)/3 • Guards \(run.defeatedGuardIDs.count)/2",
                          duration: 3.2)
            }
            return
        }
        if economy.frontierTrialActive, !economy.frontierTrialProgress.isReady {
            drainTimer = 0
            if let pad = buyPad, chief.position.distance(to: pad.position) < 84,
               trialToastCooldown <= 0 {
                trialToastCooldown = 3.2
                showToast("REGION TRIAL\n\(frontierTrialInstructions())", duration: 3.2)
            }
            return
        }
        guard let pad = buyPad,
              chief.position.distance(to: pad.position) < 78,
              economy.money > 0 else {
            drainTimer = 0
            return
        }
        drainTimer -= dt
        guard drainTimer <= 0 else { return }
        drainTimer = 0.05

        let chunk = max(1, pad.step.price / 36)
        let taken = economy.drainTowardPad(chunk: chunk)
        guard taken > 0 else { return }
        run(SoundManager.shared.action(for: .padTick))

        cashHUD.setMoney(economy.money)
        pad.setPaid(economy.paidIntoCurrentPad)
        pad.setLocked(economy.paidIntoCurrentPad >= (economy.currentStep?.price ?? .max)
                      && !economy.currentPadHasAllRequirements)
        refreshHUD(force: true)

        let bill = makeBillNode()
        bill.position = CGPoint(x: chief.position.x, y: chief.position.y + 40)
        bill.zPosition = 3000
        effectLayer.addChild(bill)
        let fly = SKAction.move(to: pad.position, duration: 0.2)
        fly.timingMode = .easeIn
        bill.run(SKAction.sequence([
            SKAction.group([fly, SKAction.rotate(byAngle: .random(in: -1...1), duration: 0.2),
                            SKAction.scale(to: 0.5, duration: 0.2)]),
            SKAction.removeFromParent()
        ]))

        if economy.padIsPaidOff, economy.currentPadHasAllRequirements {
            completeCurrentPad()
        }
    }

    // MARK: Cooking

    private func updateCooking(dt: TimeInterval) {
        guard let station = cookStation else { return }
        station.setCookDuration(economy.cookSeconds)
        station.setCookedPileCapacity(economy.cookedPileCapacity)

        let finished = station.update(dt: dt)
        if finished > 0 {
            run(SoundManager.shared.action(for: .crackle))
        }

        // Once hunters are unlocked, their visible hunting loop delivers meat
        // to the kitchen automatically. The chief still decides how to carry
        // and serve the finished meals, preserving the satisfying core loop.
        if hunterMeatReserve > 0, station.hasFreeSlot {
            autoCookTimer -= dt
            if autoCookTimer <= 0 {
                autoCookTimer = 0.42
                hunterMeatReserve -= 1
                deliverHunterMeat(to: station)
            }
        } else {
            autoCookTimer = 0
        }

        let nearFire = chief.position.distance(to: Tuning.firePos) < 105

        // The Field Kitchen is strictly the bear-meat kitchen. Fish uses the
        // independent smokehouse at the Ice Fishery, so a full meat pack can
        // never prevent premium customers from being served.
        let rawFood: CarryKind? = chief.hasItem(.rawMeat) ? .rawMeat : nil
        if nearFire, let rawFood, station.hasFreeSlot {
            feedFireTimer -= dt
            if feedFireTimer <= 0 {
                feedFireTimer = 0.22
                if let item = chief.popItem(rawFood) {
                    station.startCooking(rawFood)
                    let worldPos = CGPoint(x: chief.position.x + item.position.x,
                                           y: chief.position.y + item.position.y)
                    item.removeFromParent()
                    item.position = worldPos
                    item.zPosition = 3000
                    effectLayer.addChild(item)
                    let fly = SKAction.move(to: CGPoint(x: Tuning.firePos.x, y: Tuning.firePos.y + 55),
                                            duration: 0.2)
                    fly.timingMode = .easeIn
                    item.run(SKAction.sequence([fly, SKAction.removeFromParent()]))
                }
            }
        } else {
            feedFireTimer = 0
        }

        // Grab finished meals — but only once the serve counter exists.
        // Before it does, meals stage in the oven's visible pile instead of
        // filling the pack with food that has no sink; the pack stays free
        // for planks, so meal production can never stall lumber income.
        guard economy.isBuilt("serve") else {
            collectTimer = 0
            if station.cookedCount >= 3, !shownOvenPileToast {
                shownOvenPileToast = true
                showToast("Meals are waiting at the oven.\nBuild the serve counter to sell them!", duration: 3.2)
            }
            return
        }
        if nearFire, station.cookedCount > 0,
           chief.canCarryMore(capacity: economy.carryCapacity) {
            collectTimer -= dt
            if collectTimer <= 0 {
                collectTimer = 0.18
                let preferred = queue.first(where: { !$0.paying })?.requestedFood
                if let cookedKind = station.takeCooked(kind: preferred) {
                    // Reserve the backpack slot before the flight; the moving
                    // node is presentation only, so another transfer cannot
                    // steal the last capacity and destroy this meal.
                    chief.addItem(cookedKind)
                    let start = CGPoint(x: Tuning.firePos.x + 74, y: Tuning.firePos.y + 20)
                    let cooked = CarryItemNode.makeVisual(kind: cookedKind)
                    cooked.position = start
                    cooked.zPosition = 3000
                    effectLayer.addChild(cooked)
                    animate(node: cooked, toFollow: chief, headOffset: 70, duration: 0.2) {}
                }
            }
        } else {
            collectTimer = 0
        }
    }

    private func serveTableHasFood(_ kind: CarryKind) -> Bool {
        serveTable?.hasFood(kind) ?? false
    }

    // MARK: Fish smokehouse

    private func updateFishing(dt: TimeInterval) {
        guard economy.fisheryUnlocked, let fishery = iceFishery, let table = serveTable else {
            fishingTimer = 0
            legacyFishReleaseTimer = 0
            return
        }

        // Players who unlocked the fishery before this dedicated smokehouse
        // flow may have raw fish in their pack. Convert it safely, one at a
        // time, so their saved game is immediately unstuck.
        releaseLegacyFishFromPack(dt: dt, to: table)

        guard table.hasRoomForMeal(kind: .cookedFish) else {
            fishingTimer = 0
            return
        }

        if fishingTimer <= 0 { fishingTimer = economy.fishCatchSeconds }
        fishingTimer -= dt
        guard fishingTimer <= 0 else { return }
        fishingTimer = economy.fishCatchSeconds

        table.addMeal(kind: .cookedFish)
        flySmokedFish(from: fishery.position)
        run(SoundManager.shared.action(for: .delivery))
        if !shownFishToast {
            shownFishToast = true
            showToast("ICE FISHERY ONLINE\nSmoked fish goes straight to the counter.", duration: 2.8)
        }
    }

    private func releaseLegacyFishFromPack(dt: TimeInterval, to table: ServeTable) {
        guard chief.hasItem(.rawFish) else {
            legacyFishReleaseTimer = 0
            return
        }
        legacyFishReleaseTimer -= dt
        guard legacyFishReleaseTimer <= 0, table.hasRoomForMeal(kind: .cookedFish),
              let rawFish = chief.popItem(.rawFish) else { return }
        legacyFishReleaseTimer = 0.16
        rawFish.removeFromParent()
        table.addMeal(kind: .cookedFish)
        flySmokedFish(from: chief.position)
    }

    private func flySmokedFish(from start: CGPoint) {
        let fish = CarryItemNode.makeVisual(kind: .cookedFish)
        fish.position = CGPoint(x: start.x, y: start.y + 18)
        fish.zPosition = 3000
        effectLayer.addChild(fish)
        let stockX = economy.secondCounterUnlocked ? Tuning.tablePos.x + 133 : Tuning.tablePos.x - 12
        let fly = SKAction.move(to: CGPoint(x: stockX, y: Tuning.tablePos.y + 34), duration: 0.34)
        fly.timingMode = .easeInEaseOut
        fish.run(SKAction.sequence([fly, SKAction.removeFromParent()]))
    }

    // MARK: Villagers & serving

    private func queueSlotPosition(_ index: Int) -> CGPoint {
        let columns = economy.counterCount
        let column = index % columns
        let row = index / columns
        return CGPoint(x: Tuning.tablePos.x + CGFloat(column) * 145 + CGFloat(row % 2) * 5,
                       y: Tuning.tablePos.y - 70 - CGFloat(row) * 58)
    }

    private func updateVillagers(dt: TimeInterval) {
        guard economy.isBuilt("serve") else { return }

        villagerTimer -= dt
        if villagerTimer <= 0, queue.count < economy.queueCapacity {
            villagerTimer = economy.villagerSpawnSeconds
            let villager = VillagerNode()
            villager.position = CGPoint(x: .random(in: 300...380), y: -660)
            actorLayer.addChild(villager)
            let slot = queue.count
            let request: CarryKind = economy.fisheryUnlocked &&
                Double.random(in: 0...1) < economy.fishCustomerChance ? .cookedFish : .cookedMeat
            villager.setRequestedFood(request)
            queue.append(QueuedVillager(node: villager, requestedFood: request))
            let slotPos = queueSlotPosition(slot)
            villager.walk(along: [CGPoint(x: slotPos.x + 40, y: -400), slotPos],
                          speed: economy.villagerWalkSpeed) { [weak self] in
                guard let self else { return }
                if let i = self.queue.firstIndex(where: { $0.node === villager }) {
                    self.queue[i].settled = true
                }
            }
        }

        if queue.count >= economy.queueCapacity {
            queueFullTimer += dt
            if queueFullTimer >= 12,
               let last = queue.last(where: { $0.settled && !$0.paying }) {
                queueFullTimer = 0
                villagerTimer = economy.villagerSpawnSeconds
                serviceStreak = 0
                sendQueuedVillagerAway(last.node)
                showToast("The line was too slow — a customer left.", duration: 1.8)
            }
        } else {
            queueFullTimer = 0
        }

        for (index, entry) in queue.enumerated() {
            entry.node.zPosition = zFor(y: entry.node.position.y)
            entry.node.showHungerBubble(index < economy.counterCount && entry.settled && !entry.paying)
        }
        for guest in campGuests {
            guest.zPosition = zFor(y: guest.position.y)
        }
    }

    private func sendQueuedVillagerAway(_ villager: VillagerNode) {
        guard let index = queue.firstIndex(where: { $0.node === villager }) else { return }
        queue.remove(at: index)
        villager.showHungerBubble(false)
        villager.walk(along: [CGPoint(x: 340, y: -690)],
                      speed: economy.villagerWalkSpeed * 1.08) { [weak villager] in
            villager?.removeFromParent()
        }
    }

    private func updateServing(dt: TimeInterval) {
        guard let table = serveTable else {
            serveTimer = 0
            stockTimer = 0
            return
        }
        let annexCenter = CGPoint(x: Tuning.tablePos.x + 145, y: Tuning.tablePos.y)
        let chiefNearTable = chief.position.distance(to: Tuning.tablePos) < 96 ||
            (economy.secondCounterUnlocked && chief.position.distance(to: annexCenter) < 96)

        // Offload the chief's cooked meals onto the counter — they pile up
        // as visible plate towers and sell from there.
        var kindToStock: CarryKind?
        if let requested = queue.first(where: { !$0.paying })?.requestedFood,
           chief.hasItem(requested) {
            kindToStock = requested
        } else if chief.hasItem(.cookedMeat) {
            kindToStock = .cookedMeat
        } else if chief.hasItem(.cookedFish) {
            kindToStock = .cookedFish
        }
        if chiefNearTable, let kindToStock, table.hasRoomForMeal(kind: kindToStock) {
            stockTimer -= dt
            if stockTimer <= 0 {
                stockTimer = 0.15
                if let item = chief.popItem(kindToStock) {
                    // Claim counter capacity synchronously; the flying carry
                    // node is only the visual handoff.
                    table.addMeal(kind: kindToStock)
                    let worldPos = CGPoint(x: chief.position.x + item.position.x,
                                           y: chief.position.y + item.position.y)
                    item.removeFromParent()
                    item.position = worldPos
                    item.zPosition = 3000
                    effectLayer.addChild(item)
                    let stockX = kindToStock == .cookedFish && economy.secondCounterUnlocked
                        ? Tuning.tablePos.x + 133 : Tuning.tablePos.x - 12
                    let fly = SKAction.move(to: CGPoint(x: stockX,
                                                        y: Tuning.tablePos.y + 34),
                                            duration: 0.18)
                    fly.timingMode = .easeIn
                    item.run(SKAction.sequence([fly, SKAction.removeFromParent()]))
                }
            }
        } else {
            stockTimer = 0
        }

        // Automated workers are assigned to their own windows. The chief adds
        // one flexible manual service slot but cannot make the base server
        // operate the annex before its paid helper is unlocked.
        guard !queue.isEmpty, table.stockCount > 0,
              serverWorker != nil || secondServerWorker != nil || chiefNearTable else {
            serveTimer = 0
            return
        }
        serveTimer -= dt
        guard serveTimer <= 0 else { return }
        serveTimer = economy.serviceInterval

        var started = 0
        var manualSlots = chiefNearTable ? 1 : 0
        let frontCount = min(economy.counterCount, queue.count)
        for index in 0..<frontCount {
            let entry = queue[index]
            guard entry.settled, !entry.paying, table.hasFood(entry.requestedFood) else { continue }
            let automated = index == 0 ? serverWorker != nil : secondServerWorker != nil
            guard automated || manualSlots > 0 else { continue }
            if !automated { manualSlots -= 1 }
            queue[index].paying = true
            _ = table.takeMeal(kind: entry.requestedFood)
            if automated {
                if index == 0 { serverWorker?.serveBounce() }
                else { secondServerWorker?.serveBounce() }
            }

            let counterIndex = economy.counterCount > 1 ? index : 0
            let meal = CarryItemNode.makeVisual(kind: entry.requestedFood)
            meal.position = CGPoint(x: Tuning.tablePos.x - 12 + CGFloat(counterIndex) * 145,
                                    y: Tuning.tablePos.y + 34)
            meal.zPosition = 3000
            effectLayer.addChild(meal)
            let fly = SKAction.move(to: CGPoint(x: entry.node.position.x,
                                                y: entry.node.position.y + 40), duration: 0.25)
            fly.timingMode = .easeIn
            let requestedFood = entry.requestedFood
            let mealSource: IncomeSource = automated ? .servedMeal : .meal
            let villager = entry.node
            meal.run(SKAction.sequence([fly, SKAction.removeFromParent(), SKAction.run { [weak self] in
                guard let self else { return }
                villager.serve()
                self.run(SoundManager.shared.action(for: .delivery))
                self.serviceStreak += 1
                let base = requestedFood == .cookedFish ? self.economy.fishPrice : self.economy.mealPrice
                let streakMultiplier = 1 + min(0.30, Double(self.serviceStreak) * 0.03)
                self.earn(Int((Double(base) * streakMultiplier).rounded()),
                          from: villager.position, bills: requestedFood == .cookedFish ? 4 : 3, source: mealSource)
                self.economy.recordTrialMealServed()
                if self.serviceStreak > 0, self.serviceStreak.isMultiple(of: 10) {
                    self.showToast("HOT SERVICE ×\(self.serviceStreak)\nCash bonus +30%", duration: 1.8)
                }
                self.sendVillagerIntoCamp(villager)
            }]))
            started += 1
        }
        if started == 0 { serveTimer = 0 }
    }

    private func sendVillagerIntoCamp(_ villager: VillagerNode) {
        if let index = queue.firstIndex(where: { $0.node === villager }) {
            queue.remove(at: index)
        }
        // Shuffle everyone else forward.
        for (index, entry) in queue.enumerated() {
            guard !entry.paying else { continue }
            entry.node.walk(along: [queueSlotPosition(index)],
                            speed: economy.villagerWalkSpeed * 0.75) { [weak self] in
                guard let self else { return }
                if let i = self.queue.firstIndex(where: { $0.node === entry.node }) {
                    self.queue[i].settled = true
                }
            }
            if let i = self.queue.firstIndex(where: { $0.node === entry.node }) {
                queue[i].settled = false
            }
        }

        campGuests.append(villager)
        let firewarm = CGPoint(x: Tuning.firePos.x + .random(in: -120...120),
                               y: Tuning.firePos.y - .random(in: 60...130))
        villager.walk(along: [
            CGPoint(x: 120, y: -252),
            CGPoint(x: 0, y: -252),
            CGPoint(x: 0, y: -130),
            firewarm
        ], speed: economy.villagerWalkSpeed * 1.08) { [weak villager, weak self] in
            guard let villager, let self else { return }
            villager.run(SKAction.sequence([
                SKAction.wait(forDuration: .random(in: 12...20)),
                SKAction.run { [weak self, weak villager] in
                    guard let self, let villager else { return }
                    self.sendVillagerHome(villager)
                }
            ]))
        }
    }

    private func sendVillagerHome(_ villager: VillagerNode) {
        villager.walk(along: [
            CGPoint(x: 0, y: -130),
            CGPoint(x: 0, y: -260),
            CGPoint(x: 90, y: -420),
            CGPoint(x: 320, y: -680)
        ], speed: economy.villagerWalkSpeed * 1.08) { [weak villager, weak self] in
            villager?.removeFromParent()
            if let villager, let self,
               let index = self.campGuests.firstIndex(where: { $0 === villager }) {
                self.campGuests.remove(at: index)
            }
        }
    }

    // MARK: Helpers

    private func updateHelpers(dt: TimeInterval) {
        for (helperIndex, helper) in helpers.enumerated() {
            var velocity = CGVector(dx: 0, dy: 0)
            switch helper.task {
            case .pickTree:
                if let tree = nearestHelperTree(to: helper.position) {
                    helper.task = .walkToTree(tree)
                } else {
                    // Wait in a wide, indexed staging grid outside the gate;
                    // workers no longer freeze on top of the sell pad.
                    let idle = lumberIdlePosition(index: helperIndex)
                    velocity = moveNode(helper, toward: idle, speed: workerTravelSpeed, dt: dt)
                }
            case .walkToTree(let tree):
                guard tree.parent != nil, tree.standing else { helper.task = .pickTree; break }
                let target = CGPoint(x: tree.position.x + 30, y: tree.position.y - 8)
                let waypoint = gateAwareTarget(from: helper.position, to: target)
                velocity = moveNode(helper, toward: waypoint, speed: workerTravelSpeed, dt: dt)
                if helper.position.distance(to: target) < 14 {
                    helper.task = .chopping(tree, progress: 0)
                }
            case .chopping(let tree, var progress):
                guard tree.parent != nil else {
                    helper.task = helper.carriedCount > 0 ? .walkToSell : .pickTree
                    break
                }
                guard tree.standing || helper.carriedCount > 0 else {
                    helper.task = .pickTree
                    break
                }
                progress += dt
                if progress >= 1.1 {
                    progress = 0
                    if tree.standing {
                        _ = tree.chopHit()
                        helper.chopBounce()
                        helper.addPlank()
                        spawnWoodChips(at: tree.position)
                    }
                    if helper.carriedCount >= economy.workerCarryCapacity {
                        helper.task = .walkToSell
                        break
                    }
                    if !tree.standing {
                        helper.task = helper.carriedCount > 0 ? .walkToSell : .pickTree
                        break
                    }
                }
                helper.task = .chopping(tree, progress: progress)
            case .walkToSell:
                // Per-helper drop-off spots so a whole crew doesn't stand in
                // one overlapping pile at the pad.
                let column = CGFloat(helperIndex % 3)
                let row = CGFloat(helperIndex / 3)
                let target = CGPoint(x: Tuning.sellPos.x - 74 + column * 74,
                                     y: Tuning.sellPos.y + 34 + row * 66)
                let waypoint = gateAwareTarget(from: helper.position, to: target)
                velocity = moveNode(helper, toward: waypoint, speed: workerTravelSpeed, dt: dt)
                if helper.position.distance(to: target) < 16 {
                    helper.task = .selling(progress: 0)
                }
            case .selling(var progress):
                progress += dt
                if progress >= 0.5 {
                    let count = helper.dropAllPlanks()
                    if count > 0 {
                        sellPad.pulse()
                        let representedCount = count * lumberCrewMultiplier(for: helperIndex)
                        earn(economy.workerIncome(forPlanks: representedCount), from: Tuning.sellPos, source: .workerLumber)
                        economy.recordTrialLumberShipment()
                    }
                    helper.task = .pickTree
                } else {
                    helper.task = .selling(progress: progress)
                }
            }
            helper.animateWalk(dt: dt, velocity: velocity)
            helper.zPosition = zFor(y: helper.position.y)
        }
    }

    private func lumberIdlePosition(index: Int) -> CGPoint {
        let fenceY = Tuning.campRect(tier: economy.campTier).minY
        let column = index % 5
        let row = index / 5
        return CGPoint(x: -390 + CGFloat(column) * 76,
                       y: fenceY - 78 - CGFloat(row) * 76)
    }

    /// A capped number of readable actors represents every paid crew level.
    /// Remainders are spread over the first few workers so total productivity
    /// continues to scale without reintroducing the screenshot's crowd pile.
    private func lumberCrewMultiplier(for helperIndex: Int) -> Int {
        let visible = max(1, helpers.count)
        let paidWorkers = max(visible, economy.lumberjackCount)
        let base = paidWorkers / visible
        return base + (helperIndex < paidWorkers % visible ? 1 : 0)
    }

    /// Helpers only work outside the gate, but they now choose the nearest
    /// eligible tree rather than getting stuck on a closer in-camp tree. A
    /// claimed-tree check also keeps two lumberjacks from walking to the same
    /// target and looking broken.
    private func nearestHelperTree(to point: CGPoint) -> TreeNode? {
        var claimed: Set<ObjectIdentifier> = []
        for helper in helpers {
            switch helper.task {
            case .walkToTree(let tree), .chopping(let tree, _):
                claimed.insert(ObjectIdentifier(tree))
            default:
                break
            }
        }
        return trees
            .filter { $0.parent != nil && $0.standing && $0.position.y < -240 &&
                !claimed.contains(ObjectIdentifier($0)) }
            .min { point.distance(to: $0.position) < point.distance(to: $1.position) }
    }

    // MARK: Meal runner

    /// Oven → counter shuttle: loads finished meals at the fire's output
    /// pile, walks them over, and stacks them on the serve counter.
    private func updateRunner(dt: TimeInterval) {
        guard let runner = runnerWorker, let station = cookStation, let table = serveTable else { return }
        var velocity = CGVector(dx: 0, dy: 0)
        let ovenSpot = CGPoint(x: Tuning.firePos.x + 90, y: Tuning.firePos.y - 24)
        let counterSpot = CGPoint(x: Tuning.tablePos.x - 34, y: Tuning.tablePos.y + 58)

        switch runnerTask {
        case .toFire:
            velocity = moveNode(runner, toward: ovenSpot, speed: workerTravelSpeed, dt: dt)
            if runner.position.distance(to: ovenSpot) < 14 {
                runnerTask = .working(0)
            }
        case .working(var timer):
            timer += dt
            if timer >= 0.3 {
                timer = 0
                if station.cookedCount > 0, runner.carriedCount < runner.carryCapacity {
                    let preferred = queue.first(where: { !$0.paying })?.requestedFood
                    if let cookedKind = station.takeCooked(kind: preferred) {
                        runner.addMeal(kind: cookedKind)
                    }
                } else if runner.carriedCount > 0 {
                    runnerTask = .toCounter
                    break
                }
                // Nothing cooked and hands empty → keep waiting by the oven.
            }
            runnerTask = .working(timer)
        case .toCounter:
            velocity = moveNode(runner, toward: counterSpot, speed: workerTravelSpeed, dt: dt)
            if runner.position.distance(to: counterSpot) < 14 {
                runnerTask = .depositing(0)
            }
        case .depositing(var timer):
            timer += dt
            if timer >= 0.25 {
                timer = 0
                if let nextKind = runner.nextMealKind, table.hasRoomForMeal(kind: nextKind) {
                    if let cookedKind = runner.dropMeal() {
                        table.addMeal(kind: cookedKind)
                    }
                } else if runner.carriedCount == 0 {
                    runnerTask = .toFire
                    break
                }
                // Counter full while still carrying → wait here for a slot.
            }
            runnerTask = .depositing(timer)
        }
        runner.animateWalk(dt: dt, velocity: velocity)
        runner.zPosition = zFor(y: runner.position.y)
    }

    // MARK: Hunter automation

    private func syncHunterHelpers() {
        let desiredCount = min(maxVisibleHunters, economy.hunterAutomationCount)
        while hunterHelpers.count < desiredCount {
            let index = hunterHelpers.count
            let lodge = facilities["hunt"]?.position ?? hunterSign?.position ?? CGPoint(x: -170, y: 40)
            let column = CGFloat(index % 2)
            let row = CGFloat(index / 2)
            let spawn = CGPoint(x: lodge.x + (column == 0 ? -48 : 48),
                                y: lodge.y - 34 - row * 58)
            let hunter = HunterWorkerNode()
            hunter.position = spawn
            hunter.zPosition = zFor(y: hunter.position.y)
            actorLayer.addChild(hunter)
            hunterHelpers.append(HunterAgent(node: hunter))
            hunter.run(SKAction.sequence([
                SKAction.scale(to: 1.10, duration: 0.16),
                SKAction.scale(to: 1.0, duration: 0.12)
            ]))
        }
        while hunterHelpers.count > desiredCount {
            hunterHelpers.removeLast().node.removeFromParent()
        }
    }

    private func updateHunterHelpers(dt: TimeInterval) {
        guard economy.hunterAutomationUnlocked else { return }
        syncHunterHelpers()
        guard !hunterHelpers.isEmpty else { return }

        // The regional finale must still contain a hunt for the chief. If an
        // already-running patrol claimed every living bear just as the trial
        // began, release one target before assigning any new work.
        reserveOneTrialBearForChiefIfNeeded()

        for index in hunterHelpers.indices {
            var hunter = hunterHelpers[index]
            hunter.attackCooldown = max(0, hunter.attackCooldown - dt)
            var velocity = CGVector(dx: 0, dy: 0)

            let currentTargetIsAlive = hunter.target.map { target in
                bears.contains(where: { $0.node === target && !target.isDefeated })
            } ?? false
            if !currentTargetIsAlive {
                hunter.target = nearestHunterBear(to: hunter.node.position, excluding: index)
            }

            if let bear = hunter.target {
                let distance = hunter.node.position.distance(to: bear.position)
                if distance < 104 {
                    bear.setThreatened(true)
                    hunter.node.animateWalk(dt: dt, velocity: .zero)
                    if hunter.attackCooldown <= 0 {
                        hunter.attackCooldown = max(0.55, economy.hunterAutomationInterval * 0.14)
                        hunter.node.attack()
                        let hunterNode = hunter.node
                        hunterNode.run(SKAction.sequence([
                            SKAction.wait(forDuration: 0.11),
                            SKAction.run { [weak self, weak bear, weak hunterNode] in
                                guard let self, let bear, let hunterNode else { return }
                                self.hunterImpact(on: bear, from: hunterNode)
                            }
                        ]), withKey: "hunterStrike")
                    }
                } else {
                    let target = CGPoint(x: bear.position.x - (bear.facingDirection * 72), y: bear.position.y - 8)
                    let waypoint = gateAwareTarget(from: hunter.node.position, to: target)
                    velocity = moveNode(hunter.node, toward: waypoint, speed: workerTravelSpeed * 1.16, dt: dt)
                    hunter.node.animateWalk(dt: dt, velocity: velocity)
                }
            } else {
                let lodge = facilities["hunt"]?.position ?? hunterSign?.position ?? CGPoint(x: -170, y: 40)
                let patrol = CGPoint(x: lodge.x + CGFloat(index % 2 == 0 ? -42 : 42), y: lodge.y - 18)
                let waypoint = gateAwareTarget(from: hunter.node.position, to: patrol)
                velocity = moveNode(hunter.node, toward: waypoint, speed: workerTravelSpeed * 0.65, dt: dt)
                hunter.node.animateWalk(dt: dt, velocity: velocity)
            }
            hunter.node.zPosition = zFor(y: hunter.node.position.y)
            hunterHelpers[index] = hunter
        }
    }

    private func nearestHunterBear(to point: CGPoint, excluding hunterIndex: Int) -> BearNode? {
        var claimed: Set<ObjectIdentifier> = []
        for (index, hunter) in hunterHelpers.enumerated() where index != hunterIndex {
            if let target = hunter.target { claimed.insert(ObjectIdentifier(target)) }
        }
        let trial = economy.frontierTrialProgress
        let chiefStillNeedsBear = economy.frontierTrialActive && trial.bears < trial.bearTarget
        if chiefStillNeedsBear, claimed.count >= max(0, bears.count - 1) {
            return nil
        }
        return bears
            .map(\.node)
            .filter { !$0.isDefeated && !claimed.contains(ObjectIdentifier($0)) }
            .min { point.distance(to: $0.position) < point.distance(to: $1.position) }
    }

    private func reserveOneTrialBearForChiefIfNeeded() {
        let trial = economy.frontierTrialProgress
        guard economy.frontierTrialActive, trial.bears < trial.bearTarget else { return }
        let livingBearIDs = Set(bears.filter { !$0.node.isDefeated }.map { ObjectIdentifier($0.node) })
        guard !livingBearIDs.isEmpty else { return }

        let claimedIndices = hunterHelpers.indices.filter { index in
            guard let target = hunterHelpers[index].target else { return false }
            return livingBearIDs.contains(ObjectIdentifier(target))
        }
        if claimedIndices.count >= livingBearIDs.count, let releasedIndex = claimedIndices.last {
            hunterHelpers[releasedIndex].node.removeAction(forKey: "hunterStrike")
            hunterHelpers[releasedIndex].target = nil
            hunterHelpers[releasedIndex].attackCooldown = 0
        }
    }

    private func hunterImpact(on bear: BearNode, from hunter: HunterWorkerNode) {
        guard hunterHelpers.contains(where: { $0.node === hunter && $0.target === bear }) else { return }
        guard let bearIndex = bears.firstIndex(where: { $0.node === bear }), !bear.isDefeated else { return }
        bear.setFacing(hunter.position.x - bear.position.x)
        spawnMeatChunks(at: bear.position, count: 1)
        if bear.takeHit(damage: max(1, economy.hunterAutomationAttackDamage)) {
            let location = bear.position
            bears.remove(at: bearIndex)
            bear.run(SKAction.sequence([
                SKAction.wait(forDuration: bear.deathAnimationDuration),
                SKAction.group([
                    SKAction.fadeOut(withDuration: 0.24),
                    SKAction.scale(to: 0.58, duration: 0.24)
                ]),
                SKAction.removeFromParent()
            ]))
            earn(economy.hunterAutomationBounty, from: location, bills: 2, source: .hunterPatrol)
            hunterMeatReserve += economy.hunterAutomationMeatPerCycle
            spawnMeatChunks(at: location, count: 5)
            bearRespawnTimer = economy.bearRespawnSeconds
            if combatToastCooldown <= 0 {
                combatToastCooldown = 2.5
                showToast("Hunter crew brought in a bear bounty!", duration: 1.9)
            }
        }
    }

    private func deliverHunterMeat(to station: CookStation) {
        // Reserve the oven slot before animating delivery. Manual cooking later
        // in this same update can now see the occupied slot.
        station.startCooking(.rawMeat)
        let meat = CarryItemNode.makeVisual(kind: .rawMeat)
        let source = facilities["hunt"]?.position ?? hunterSign?.position ?? CGPoint(x: -170, y: 40)
        meat.position = CGPoint(x: source.x + 64, y: source.y + 28)
        meat.zPosition = 3000
        effectLayer.addChild(meat)
        let target = CGPoint(x: Tuning.firePos.x, y: Tuning.firePos.y + 62)
        let fly = SKAction.move(to: target, duration: 0.38)
        fly.timingMode = .easeInEaseOut
        meat.run(SKAction.sequence([
            fly,
            SKAction.removeFromParent()
        ]))
    }

    /// Detours a worker through the gate whenever a straight walk would pass
    /// through the southern palisade. Two committed stages — line up with the
    /// opening, then push through to the far side — so the route never
    /// flip-flops at the threshold (which read as workers "lagging" in place).
    private func gateAwareTarget(from origin: CGPoint, to target: CGPoint) -> CGPoint {
        let fenceY = Tuning.campRect(tier: economy.campTier).minY
        let insideNow = origin.y > fenceY
        let insideTarget = target.y > fenceY
        guard insideNow != insideTarget else { return target }
        let corridorHalfWidth = Tuning.gateHalfWidth - 30
        let gateX = max(-corridorHalfWidth, min(corridorHalfWidth, origin.x))
        if abs(origin.x) <= corridorHalfWidth + 6 {
            // Lined up — walk straight through to the far side. Once across,
            // the guard above hands control back to the real target, and the
            // x component stays constant so this stage cannot oscillate.
            return CGPoint(x: gateX, y: insideNow ? fenceY - 46 : fenceY + 40)
        }
        // Not lined up yet — walk along the fence to the opening first.
        return CGPoint(x: gateX, y: insideNow ? fenceY + 34 : fenceY - 42)
    }

    /// Straight-line steering used by helper NPCs. NPCs walk through the
    /// gate area only (their targets are chosen to make paths legal-ish).
    @discardableResult
    private func moveNode(_ node: SKNode, toward target: CGPoint, speed: CGFloat, dt: TimeInterval) -> CGVector {
        let dx = target.x - node.position.x
        let dy = target.y - node.position.y
        let distance = max(hypot(dx, dy), 0.001)
        let step = min(distance, speed * CGFloat(dt))
        node.position = CGPoint(x: node.position.x + dx / distance * step,
                                y: node.position.y + dy / distance * step)
        return CGVector(dx: dx / distance * speed, dy: dy / distance * speed)
    }

    private var workerTravelSpeed: CGFloat {
        let chapterBoost = min(0.65, CGFloat(max(0, economy.frontierChapter - 1)) * 0.045)
        return economy.helperSpeed * (1 + chapterBoost)
    }

    // MARK: Cash

    /// Adds money and flies bill(s) from a world point up to the HUD chip.
    private func earn(_ amount: Int, from worldPoint: CGPoint, bills: Int = 1, source: IncomeSource) {
        economy.earn(amount)
        #if DEBUG
        DebugHarness.shared.recordIncome(amount, source: source)
        #endif
        celebrateCash(from: worldPoint, bills: bills)
    }

    /// Visual-only bill flight to the HUD chip — used when Economy already
    /// banked the money (e.g. the expedition reward claim).
    private func celebrateCash(from worldPoint: CGPoint, bills: Int) {
        run(SoundManager.shared.action(for: .cashPickup))
        guard let cam = camera else {
            cashHUD.setMoney(economy.money)
            return
        }
        let start = cam.convert(worldPoint, from: world)
        for i in 0..<bills {
            let bill = makeBillNode()
            bill.position = start
            bill.zPosition = 60
            bill.setScale(0.9)
            camOverlay.addChild(bill)
            let delay = SKAction.wait(forDuration: Double(i) * 0.08)
            let fly = SKAction.move(to: cashHUD.position, duration: 0.42)
            fly.timingMode = .easeInEaseOut
            bill.run(SKAction.sequence([
                delay,
                SKAction.group([fly,
                                SKAction.rotate(byAngle: .random(in: -2...2), duration: 0.42),
                                SKAction.sequence([SKAction.scale(to: 1.15, duration: 0.2),
                                                   SKAction.scale(to: 0.5, duration: 0.22)])]),
                SKAction.removeFromParent(),
                SKAction.run { [weak self] in
                    guard let self else { return }
                    self.cashHUD.pop()
                    self.cashHUD.setMoney(self.economy.money)
                }
            ]))
        }
    }

    // MARK: Effects

    /// Flies a node toward a moving target (the chief), then hands off.
    private func animate(node: SKNode, toFollow target: SKNode, headOffset: CGFloat,
                         duration: TimeInterval, completion: @escaping () -> Void) {
        let start = node.position
        let elapsedKey = "flyTo"
        var elapsed: TimeInterval = 0
        let tick = SKAction.customAction(withDuration: duration) { [weak target] animNode, time in
            guard let target else { return }
            elapsed = TimeInterval(time)
            let fraction = CGFloat(min(1, elapsed / duration))
            let eased = fraction * fraction * (3 - 2 * fraction)
            let destination = CGPoint(x: target.position.x, y: target.position.y + headOffset)
            let arcLift = sin(fraction * .pi) * 36
            animNode.position = CGPoint(
                x: start.x + (destination.x - start.x) * eased,
                y: start.y + (destination.y - start.y) * eased + arcLift
            )
        }
        node.run(SKAction.sequence([tick, SKAction.removeFromParent(), SKAction.run(completion)]),
                 withKey: elapsedKey)
    }

    private func spawnWoodChips(at point: CGPoint) {
        for _ in 0..<5 {
            let chip = SKSpriteNode(color: SKColor(red: 0.78, green: 0.55, blue: 0.30, alpha: 1),
                                    size: CGSize(width: .random(in: 6...11), height: .random(in: 4...7)))
            chip.position = CGPoint(x: point.x + .random(in: -10...10), y: point.y + 34)
            chip.zPosition = 2900
            chip.zRotation = .random(in: 0...(2 * .pi))
            effectLayer.addChild(chip)
            let dx = CGFloat.random(in: -48...48)
            let jump = SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: dx, y: .random(in: 26...60), duration: 0.18),
                    SKAction.rotate(byAngle: .random(in: -3...3), duration: 0.4)
                ]),
                SKAction.group([
                    SKAction.moveBy(x: dx * 0.4, y: -70, duration: 0.22),
                    SKAction.fadeOut(withDuration: 0.22)
                ]),
                SKAction.removeFromParent()
            ])
            chip.run(jump)
        }
    }

    private func spawnMeatChunks(at point: CGPoint, count: Int) {
        for _ in 0..<count {
            let chunk = SKShapeNode(circleOfRadius: .random(in: 4...8))
            chunk.fillColor = SKColor(red: 0.86, green: 0.22, blue: 0.24, alpha: 1)
            chunk.strokeColor = SKColor(red: 0.55, green: 0.10, blue: 0.12, alpha: 1)
            chunk.lineWidth = 2
            chunk.position = CGPoint(x: point.x + .random(in: -14...14),
                                     y: point.y + .random(in: 0...30))
            chunk.zPosition = 2900
            effectLayer.addChild(chunk)
            let dx = CGFloat.random(in: -70...70)
            chunk.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: dx, y: .random(in: 40...90), duration: 0.2),
                ]),
                SKAction.group([
                    SKAction.moveBy(x: dx * 0.3, y: -100, duration: 0.26),
                    SKAction.fadeOut(withDuration: 0.26),
                    SKAction.scale(to: 0.4, duration: 0.26)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    private func spawnRedImpact(at point: CGPoint) {
        let ring = SKShapeNode(circleOfRadius: 22)
        ring.fillColor = .clear
        ring.strokeColor = SKColor(red: 0.96, green: 0.22, blue: 0.19, alpha: 0.95)
        ring.lineWidth = 5
        ring.position = CGPoint(x: point.x, y: point.y + 24)
        ring.zPosition = 2950
        effectLayer.addChild(ring)
        ring.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 2.1, duration: 0.24),
                SKAction.fadeOut(withDuration: 0.24)
            ]),
            SKAction.removeFromParent()
        ]))
        for _ in 0..<5 {
            let slash = SKSpriteNode(color: SKColor(red: 0.96, green: 0.22, blue: 0.19, alpha: 1),
                                     size: CGSize(width: 4, height: .random(in: 16...27)))
            slash.position = ring.position
            slash.zPosition = 2951
            slash.zRotation = .random(in: -.pi...(.pi))
            effectLayer.addChild(slash)
            slash.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: .random(in: -48...48), y: .random(in: -24...52), duration: 0.22),
                    SKAction.fadeOut(withDuration: 0.22)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    private func spawnPoof(at point: CGPoint, count: Int) {
        for _ in 0..<count {
            // fx_smoke_puff's 64-pt cell holds a soft puff with margin; 40 pt
            // matches the legacy 34-pt puff's visible size.
            let puff = ArtCatalog.specSprite("fx_smoke_puff", category: .fx, fallback: "smoke_puff",
                                             legacySize: CGSize(width: 34, height: 34), artWidth: 40)
            puff.position = CGPoint(x: point.x + .random(in: -26...26),
                                    y: point.y + .random(in: -10...26))
            puff.alpha = 0.75
            puff.zPosition = 2950
            effectLayer.addChild(puff)
            puff.run(SKAction.sequence([
                SKAction.group([
                    SKAction.scale(to: 1.8, duration: 0.4),
                    SKAction.fadeOut(withDuration: 0.4),
                    SKAction.moveBy(x: .random(in: -20...20), y: .random(in: 10...40), duration: 0.4)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    private func popIn(_ node: SKNode) {
        spawnPoof(at: node.position, count: 7)
        let finalScale = node.xScale
        node.setScale(0.1)
        let up = SKAction.scale(to: finalScale * 1.15, duration: 0.18)
        up.timingMode = .easeOut
        let settle = SKAction.scale(to: finalScale, duration: 0.12)
        node.run(SKAction.sequence([up, settle]))
    }

    // MARK: Camera / HUD

    private func updateCamera(dt: TimeInterval) {
        guard let cam = camera else { return }
        let lead = CGPoint(x: chief.position.x + moveVector.dx * 60,
                           y: chief.position.y + moveVector.dy * 60 + 40)
        cam.position = cam.position.lerped(toward: lead, factor: CGFloat(min(1, dt * 5)))
    }

    private func updateFullChip() {
        // The full-pack chip is a camp-only indicator.  Section 7.3 keeps
        // the camp chip hidden while the chief is in an expedition.
        if worldMode == .expedition {
            if shownFullChip {
                shownFullChip = false
                fullChip.removeAllActions()
                fullChip.run(SKAction.fadeOut(withDuration: 0.2))
            }
            return
        }
        let isFull = !chief.canCarryMore(capacity: economy.carryCapacity)
        if isFull, !shownFullChip {
            shownFullChip = true
            fullChip.removeAllActions()
            fullChip.run(SKAction.fadeIn(withDuration: 0.15))
        } else if !isFull, shownFullChip {
            shownFullChip = false
            fullChip.removeAllActions()
            fullChip.run(SKAction.fadeOut(withDuration: 0.2))
        }
    }

    /// Keeps the HUD informative rather than noisy: it shows one active goal,
    /// the carried resource mix, and survival health. The scene calls this on
    /// meaningful state changes and at a gentle cadence while playing.
    private func refreshHUD(force: Bool = false) {
        guard force || hudRefreshTimer <= 0 else { return }
        hudRefreshTimer = 0.25

        cashHUD.setMoney(economy.money)
        if let step = economy.currentStep {
            if economy.frontierTrialActive, !economy.frontierTrialProgress.isReady {
                let trial = economy.frontierTrialProgress
                let completed = min(trial.bears, trial.bearTarget) +
                    min(trial.meals, trial.mealTarget) +
                    min(trial.lumberShipments, trial.lumberTarget)
                let total = trial.bearTarget + trial.mealTarget + trial.lumberTarget
                // Section 7.4 — the HUD title uses the proper Regional
                // Trial name, the detail spells full Bears/Meals/Lumber.
                // When the next region is still unsecured, surface that
                // requirement on a second line so neither gate hides the
                // other.
                let title: String
                var detail = frontierTrialHUDSummary()
                if let run = economy.currentExpeditionRun, run.phase != .rewarded {
                    let region = economy.unlockedExpeditionChapter?.region.title
                        ?? economy.regionTitle
                    title = "REGIONAL TRIAL"
                    detail += "\nSECURE \(region) — Caches \(run.claimedCacheIDs.count)/3  •  Guards \(run.defeatedGuardIDs.count)/2"
                } else {
                    title = "REGIONAL TRIAL"
                }
                cashHUD.setObjective(title: title,
                                     detail: detail,
                                     progress: CGFloat(completed) / CGFloat(max(1, total)))
            } else if step.frontierProject == .openFrontier, economy.padIsPaidOff,
                      !economy.currentPadHasAllRequirements,
                      let run = economy.currentExpeditionRun {
                // The finale is fully paid but the previously opened region
                // still needs securing — the objective is the expedition now.
                let region = economy.unlockedExpeditionChapter?.region.title
                    ?? economy.regionTitle
                let done = run.claimedCacheIDs.count + run.defeatedGuardIDs.count
                cashHUD.setObjective(title: "SECURE \(region)",
                                     detail: "Caches \(run.claimedCacheIDs.count)/3 • Guards \(run.defeatedGuardIDs.count)/2",
                                     progress: CGFloat(done) / 5)
            } else {
                let progress = step.price > 0
                    ? CGFloat(economy.paidIntoCurrentPad) / CGFloat(step.price) : 0
                let remaining = max(0, step.price - economy.paidIntoCurrentPad)
                let benefit = shortObjectiveDetail(for: step)
                cashHUD.setObjective(title: step.title,
                                     detail: "$\(compactCash(remaining)) • \(benefit)",
                                     progress: progress)
            }
        } else {
            cashHUD.setFrontier(economy.frontierStatus)
        }

        let planks = chief.stack.filter { $0.kind == .plank }.count
        let rawMeat = chief.stack.filter { $0.kind == .rawMeat }.count
        let rawFish = chief.stack.filter { $0.kind == .rawFish }.count
        let cookedMeals = chief.stack.filter { $0.kind == .cookedMeat }.count
        let cookedFish = chief.stack.filter { $0.kind == .cookedFish }.count
        let carriedItems = planks + rawMeat + rawFish + cookedMeals + cookedFish
        if carriedItems > 0 {
            cashHUD.setResources(planks: planks, rawMeat: rawMeat, cookedMeals: cookedMeals,
                                 rawFish: rawFish, cookedFish: cookedFish,
                                 capacity: economy.carryCapacity)
        } else {
            cashHUD.hideResources()
        }

        if chief.currentHealth < chief.maximumHealth {
            cashHUD.setHealth(current: chief.currentHealth, maximum: chief.maximumHealth)
        } else {
            cashHUD.hideHealth()
        }
    }

    private func updateSurvivalHUD(dt: TimeInterval) {
        chiefHitCooldown = max(0, chiefHitCooldown - dt)
        combatToastCooldown = max(0, combatToastCooldown - dt)
        trialToastCooldown = max(0, trialToastCooldown - dt)
        hudRefreshTimer -= dt
        refreshHUD()
    }

    private func frontierTrialHUDSummary() -> String {
        let trial = economy.frontierTrialProgress
        // Section 7.4 — never abbreviate as B/M/W.  The HUD can be
        // compact, but the three labels must be the full words so the
        // player can read the requirement at a glance.
        return "Bears defeated \(min(trial.bears, trial.bearTarget))/\(trial.bearTarget)  •  " +
            "Meals served \(min(trial.meals, trial.mealTarget))/\(trial.mealTarget)  •  " +
            "Lumber deliveries \(min(trial.lumberShipments, trial.lumberTarget))/\(trial.lumberTarget)"
    }

    private func frontierTrialInstructions() -> String {
        let trial = economy.frontierTrialProgress
        return "HUNT BEARS: \(min(trial.bears, trial.bearTarget))/\(trial.bearTarget)\n" +
            "SERVE MEALS: \(min(trial.meals, trial.mealTarget))/\(trial.mealTarget)\n" +
            "SHIP LUMBER: \(min(trial.lumberShipments, trial.lumberTarget))/\(trial.lumberTarget)"
    }

    private func shortObjectiveDetail(for step: BuildStep) -> String {
        if let project = step.frontierProject {
            switch project {
            case .lumberDepot: return "wood value ↑"
            case .huntersLodge: return "bears + meat ↑"
            case .fieldKitchen: return "meals faster"
            case .supplyDepot: return "pack capacity ↑"
            case .lumberCrew: return "new lumber worker"
            case .weaponForge: return "axe damage ↑"
            case .workerPacks: return "workers carry more"
            case .hunterPatrol: return "auto bear hunting"
            case .counterRacks: return "counter capacity ↑"
            case .waitingShelter: return "longer customer line"
            case .townCrier: return "customers arrive faster"
            case .iceFishery: return "new premium product"
            case .secondCounter: return "second service window"
            case .secondServer: return "annex automation"
            case .auroraBeacon: return "unlock expeditions"
            case .openFrontier: return "new region opens"
            }
        }
        switch step.key {
        case "fire": return "cook bear meat"
        case "hunt": return "open bear raids"
        case "serve": return "sell hot meals"
        case "helper1", "helper2": return "auto lumber income"
        case "expand": return "more land + storage"
        case "mega": return "faster and stronger"
        case "hall": return "unlock frontier"
        case "server": return "meals sell themselves"
        case "runner": return "auto oven-to-counter"
        default: return "build the settlement"
        }
    }

    private func showToast(_ text: String, duration: TimeInterval) {
        camOverlay.childNode(withName: "toast")?.removeFromParent()
        let toast = SKNode()
        toast.name = "toast"

        let lines = text.components(separatedBy: "\n")
        let labels: [SKLabelNode] = lines.map { line in
            let label = SKLabelNode(text: line)
            label.fontName = "AvenirNext-Bold"
            label.fontSize = 16
            label.fontColor = .white
            label.verticalAlignmentMode = .center
            return label
        }
        let width = max(220, (labels.map { $0.frame.width }.max() ?? 0) + 44)
        let height = CGFloat(lines.count) * 22 + 18
        let chip = SKShapeNode(rectOf: CGSize(width: width, height: height), cornerRadius: height / 2)
        chip.fillColor = ArcadeColor.ink.withAlphaComponent(0.9)
        chip.strokeColor = SKColor(white: 1, alpha: 0.4)
        chip.lineWidth = 2
        toast.addChild(chip)
        for (index, label) in labels.enumerated() {
            label.position = CGPoint(x: 0, y: CGFloat(lines.count - 1) * 11 - CGFloat(index) * 22)
            toast.addChild(label)
        }
        toast.position = CGPoint(x: 0, y: size.height / 2 - 130)
        toast.alpha = 0
        toast.zPosition = 80
        camOverlay.addChild(toast)
        toast.run(SKAction.sequence([
            SKAction.fadeIn(withDuration: 0.2),
            SKAction.wait(forDuration: duration),
            SKAction.fadeOut(withDuration: 0.3),
            SKAction.removeFromParent()
        ]))
    }

    // MARK: - Depth

    /// Simple y-sort: lower on screen renders on top.
    private func zFor(y: CGFloat) -> CGFloat {
        500 - y * 0.05
    }

    // MARK: - Hunting Horn: presentation gate (subagent C)
    //
    // The horn CTA calls `requestRushPresentation` on tap. This
    // method is the gameplay-side gate: the actual rewarded ad is
    // presented by the view controller (so it owns the UIKit
    // `present(from:)` source). The flow is:
    //
    //   1. Check `economy.canUseHorn` — if false, surface a toast
    //      that names the reason and bail. This is a fast feedback
    //      path so the player never wonders why the horn did
    //      nothing.
    //   2. Call the view controller's `rewardedAdPresenter` closure
    //      with two child closures: a no-arg "reward" and an
    //      `(Error) -> Void` "failure". The view controller does
    //      the AdMob work and fires one of them.
    //   3. On reward, the view controller posts the
    //      `bearRushRewardEarned` notification (per D's contract).
    //      D's notification handler (when D ships) calls
    //      `BearRushRewardHandler.applyReward` which does the
    //      double-callback guard + recordHornUse + startRush. The
    //      update loop's `.inactive → .warning` edge detect then
    //      fires `bear_rush_started` analytics + the horn blast.
    //   4. On failure, the failure closure shows a brief "ad
    //      unavailable" toast on the scene.
    private func requestRushPresentation() {
        let now = lastTime == 0 ? 0 : lastTime
        let eligible = economy.canUseHorn(
            now: now,
            liveBearCount: bears.count,
            hasReadyAd: RewardedAdProvidingBox.shared.isReady
        )
        if !eligible {
            showHornIneligibleToast()
            return
        }
        // Guard against a re-entry: if a rush is already in flight
        // the controller is the source of truth (canUseHorn would
        // have allowed it because the economy's cooldown is
        // separate from the controller's, but the controller
        // would reject the startRush). Skip the ad entirely.
        switch bearRushController.state {
        case .inactive:
            break
        case .warning, .active, .cooldown:
            return
        }
        guard let presenter = viewController?.rewardedAdPresenter else {
            // No presenter (the view controller went away, or the
            // bridge closure wasn't installed). Surface a generic
            // failure toast and bail — never silently drop a tap.
            showAdUnavailableToast()
            return
        }
        presenter(
            { [weak self] in
                // The reward closure is a no-op on the scene side:
                // the view controller already posted the
                // `bearRushRewardEarned` notification that drives
                // the rush. We keep the closure so the presenter
                // can signal back "reward landed" if it ever needs
                // to (e.g. for sequencing), but the current
                // implementation doesn't.
                _ = self
            },
            { [weak self] _ in
                self?.showAdUnavailableToast()
            }
        )
    }

    /// Brief toast when the horn CTA was tapped but canUseHorn
    /// returned false. The text names the actual reason (the
    /// economy's canUseHorn is the canonical source) so the player
    /// learns what to do instead.
    private func showHornIneligibleToast() {
        let now = lastTime == 0 ? 0 : lastTime
        if !economy.frontierTrialActive {
            showToast("The horn is for frontier trials only.", duration: 2.4)
            return
        }
        let progress = economy.frontierTrialProgress
        if progress.bears >= progress.bearTarget {
            showToast("The bear objective is already complete.", duration: 2.4)
            return
        }
        if economy.hornUsesThisTrial >= BearRushTuning.maxRushesPerTrial {
            showToast("Both rushes are spent for this trial.", duration: 2.4)
            return
        }
        if let end = economy.hornCooldownEndTime, now < end {
            showToast("Horn on cooldown.", duration: 2.2)
            return
        }
        if bears.count >= 2 {
            showToast("Two bears or fewer required.", duration: 2.4)
            return
        }
        if !RewardedAdProvidingBox.shared.isReady {
            showToast("Loading the ad… try again in a moment.", duration: 2.2)
            return
        }
        // Catch-all: the canUseHorn gate rejected the tap but
        // none of the reasons above applied. Show a generic
        // message so the player isn't left wondering.
        showToast("The horn is not ready right now.", duration: 2.2)
    }

    /// Toast surfaced by the view controller's onFailure callback
    /// (the ad failed to present, an AdMob internal error, the ad
    /// is no longer ready, etc.). Distinct from the
    /// "horn ineligible" toast above so the player can tell the
    /// difference between "you can't press this right now" and
    /// "the ad didn't work".
    private func showAdUnavailableToast() {
        showToast("Ad unavailable. Try again later.", duration: 2.4)
    }
}

// MARK: - Input source (A1)

extension GameScene {
    /// The movement input for this frame: the player's joystick, or the
    /// DEBUG autoplay controller while the player is not touching.
    fileprivate var moveVector: CGVector {
        #if DEBUG
        if joystickTouch == nil, let vector = debugAutoplayVector { return vector }
        #endif
        return joystick.vector
    }
}

#if DEBUG
// MARK: - Debug harness hooks (A1, DEBUG only)

extension GameScene {
    /// Runs once per frame. Returns the number of simulation substeps.
    fileprivate func debugHarnessFrame(currentTime: TimeInterval, dt: TimeInterval) -> Int {
        let harness = DebugHarness.shared
        if !debugLaunchApplied {
            debugLaunchApplied = true
            debugApplyLaunchOptions()
        }
        let scaledDelta = dt * Double(harness.timeScale)
        if let autoplay = harness.autoplay {
            debugAutoplayVector = autoplay.vector(for: makeAutoplayWorld(), dt: scaledDelta)
        }
        if harness.options.artDebug, Int(currentTime * 60) % 30 == 0 { debugAttachArtCrosses() }
        if harness.options.snapshotAfter > 0, debugSnapshotsTaken < 5,
           (DebugHarness.secondsSinceProcessStart() ?? 0)
               >= harness.options.snapshotAfter + Double(debugSnapshotsTaken) * 3 {
            debugWriteSnapshot(index: debugSnapshotsTaken)
            debugSnapshotsTaken += 1
        }
        let mode = isWorldTransitioning ? "transition" : (worldMode == .camp ? "camp" : "expedition")
        harness.frame(currentTime: currentTime, scaledDelta: scaledDelta,
                      scene: self, economy: economy, mode: mode)
        return harness.timeScale
    }

    /// `-snapshot N`: five renders of the scene (HUD included), 3 s apart from
    /// N s after launch, as PNGs in the app's
    /// Documents, so a device screenshot can be copied off with devicectl.
    private func debugWriteSnapshot(index: Int) {
        // drawHierarchy captures what the screen shows; SKView.texture(from:)
        // flipped parts of the world on device (A15 pilot, 2026-12-10).
        guard let view else {
            print("WI_SNAPSHOT failed (no view)")
            return
        }
        let image = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in
            _ = view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
        }
        guard let data = image.pngData(),
              let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            print("WI_SNAPSHOT failed (encode)")
            return
        }
        let url = docs.appendingPathComponent("wi_snapshot_\(index).png")
        do {
            try data.write(to: url, options: .atomic)
            print("WI_SNAPSHOT Documents/wi_snapshot_\(index).png \(Int(image.size.width))x\(Int(image.size.height)) bytes=\(data.count)")
        } catch {
            print("WI_SNAPSHOT failed (\(error.localizedDescription))")
        }
    }

    /// Telemetry: the chief's position (A4 autoplay stall diagnosis).
    var chiefDebugPosition: CGPoint { chief.position }

    /// `-artDebug 1`: a magenta cross at each chief/building node origin, the
    /// point B's feet/base anchor must sit on (ASSET_SPEC in-game check).
    private func debugAttachArtCrosses() {
        let crossName = "wi.debugCross"
        var targets: [SKNode] = [chief]
        enumerateChildNodes(withName: "//*") { node, _ in
            if node is WorkingBuildingNode { targets.append(node) }
        }
        for node in targets where node.childNode(withName: crossName) == nil {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -14, y: 0)); path.addLine(to: CGPoint(x: 14, y: 0))
            path.move(to: CGPoint(x: 0, y: -14)); path.addLine(to: CGPoint(x: 0, y: 14))
            let cross = SKShapeNode(path: path)
            cross.name = crossName
            cross.strokeColor = .magenta
            cross.lineWidth = 2
            cross.zPosition = 10_000
            node.addChild(cross)
        }
    }

    private func debugApplyLaunchOptions() {
        let options = DebugHarness.shared.options
        // A15 pilot evidence: which B images resolve, and the texture point
        // size SpriteKit actually loads (SKTexture(imageNamed:)).
        let probes = ["bld_townhall_t1", "chr_chief_idle_fr_00", "chr_chief_walk_bk_07"]
        let art = probes.map { id -> String in
            guard ArtCatalog.has(id) else { return "\(id):missing" }
            let size = SKTexture(imageNamed: id).size()
            return "\(id):\(Int(size.width))x\(Int(size.height))"
        }
        let frames = ["idle", "walk"].flatMap { anim in
            [ArtDirection.fr, .bk].map { "\(anim)_\($0):\(ArtCatalog.frames(asset: "chr_chief", anim: anim, dir: $0).count)" }
        }
        print("WI_ART " + (art + frames).joined(separator: " "))
        if options.timeScale > 1 { speed = CGFloat(options.timeScale) }
        if options.showFPS, let view {
            view.showsFPS = true
            view.showsNodeCount = true
        }
        if options.expedition {
            if economy.canEnterUnlockedExpedition, chief.carriedCount == 0 {
                print("WI_HARNESS expedition entering chapter=\(economy.unlockedExpeditionChapter?.number ?? 0)")
                beginEnterExpedition()
            } else {
                print("WI_HARNESS expedition unavailable (needs an unlocked, unrewarded run and an empty pack)")
            }
        }
        if options.returnToCamp {
            if worldMode == .expedition {
                print("WI_HARNESS returnToCamp phase=\(economy.currentExpeditionRun.map { "\($0.phase)" } ?? "none")")
                beginReturnToCamp()
            } else {
                print("WI_HARNESS returnToCamp skipped (already in camp)")
            }
        }
    }

    private func makeAutoplayWorld() -> AutoplayWorld {
        var w = AutoplayWorld()
        if isWorldTransitioning {
            w.mode = .transitioning
            return w
        }
        w.chief = chief.position
        w.carried = chief.carriedCount
        w.capacity = economy.carryCapacity
        w.hasPlank = chief.hasItem(.plank)
        w.hasRawFood = chief.hasItem(.rawMeat)
        w.hasCookedFood = chief.hasItem(.cookedMeat) || chief.hasItem(.cookedFish)
        w.chiefHealthFraction = CGFloat(chief.currentHealth) / CGFloat(max(1, chief.maximumHealth))
        w.money = economy.money
        if worldMode == .expedition {
            w.mode = .expedition
            w.expeditionTarget = expeditionObjectiveTarget()
            if economy.currentExpeditionRun?.phase == .readyToClaim, let gate = expeditionReturnGate {
                w.expeditionExitGate = gate.position
            }
            return w
        }
        w.mode = .camp
        if let pad = buyPad, let offer = economy.currentStep {
            w.padPosition = pad.position
            w.padRemaining = max(0, offer.price - economy.paidIntoCurrentPad)
            w.padBlocked = economy.frontierTrialActive && !economy.frontierTrialProgress.isReady
        }
        w.trees = trees.filter(\.standing).map(\.position)
        w.bears = bears.map(\.node.position)
        w.pickups = pickups.map(\.node.position)
        w.hasCookStation = cookStation != nil
        w.fireHasFreeSlot = cookStation?.hasFreeSlot ?? false
        w.cookedReady = cookStation?.cookedCount ?? 0
        w.hasServeTable = serveTable != nil
        w.tableHasRoom = serveTable?.hasRoomForMeal ?? false
        w.counterNeedsChief = serverWorker == nil && (serveTable?.stockCount ?? 0) > 0 && !queue.isEmpty
        w.firePos = Tuning.firePos
        w.tablePos = Tuning.tablePos
        w.sellPos = Tuning.sellPos
        w.campRect = Tuning.campRect(tier: economy.campTier)
        w.gateHalfWidth = Tuning.gateHalfWidth
        return w
    }
}
#endif
