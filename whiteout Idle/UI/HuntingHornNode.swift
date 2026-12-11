//
//  HuntingHornNode.swift
//  whiteout Idle
//
//  The top-right call-to-action for the Hunting Horn bear rush. Pure
//  SpriteKit (the project does not use UIKit overlays for HUD elements),
//  anchored to `camOverlay` so it follows the camera through the world.
//
//  State machine (driven by `refresh(rushState:…:)` called once per frame
//  from `GameScene.update(_:currentTime:)`):
//
//    hidden     alpha 0      rush active OR not on a frontier trial bear
//                          objective
//    disabled   alpha 0.5    cooldown armed / live bear count too high /
//                          ad not loaded / per-trial rush budget spent
//    eligible   alpha 1.0    the player can press the horn to start a
//                          rush (the scene's own canUseHorn check is the
//                          real source of truth — `isTappable` is a
//                          UI-side mirror)
//
//  The horn consumes a touch as soon as one lands on its frame. The
//  scene's `touchesBegan(_:with:)` consults `handleTouch(at:)` first and
//  skips the joystick on a hit. The horn does NOT call out to the scene
//  for the disabled-state "wait" — the scene already shows toasts on
//  every disabled-state tap via its own `requestRushPresentation` path.
//
//  Concurrency: `@MainActor` because SpriteKit node work is main-only
//  and matches the rest of the project's `GameScene` / `CashHUD`
//  / `JoystickNode` types.

import SpriteKit

/// The top-right Hunting Horn CTA. Owned by `GameScene` and added to
/// `camOverlay` in `didMove(to:)`. The scene drives its state once per
/// frame via `refresh(...)` and forwards tap events through `onTapped`.
@MainActor
final class HuntingHornNode: SKNode {

    // MARK: - Layout constants
    //
    // The CTA is small enough to clear the top-right corner on a portrait
    // iPhone without overlapping the cash HUD (top-left) or the screen-
    // edge objective arrow (the arrow is constrained to
    // `y < size.height / 2 - 150` by `GameScene.updateObjectiveArrow`,
    // and this node sits below that line). The width is set so the full
    // title "SOUND THE HUNTING HORN" fits on a single line at 14pt.

    /// Width of the container, in points. Fixed; the label text shrinks
    /// to fit, but at the playtested 14pt the title takes ~150pt — 160
    /// leaves a small margin.
    static let containerWidth: CGFloat = 160
    /// Height of the container, in points. The horn icon + 2 stacked
    /// labels need ~78pt; 82 leaves a 2pt top + 2pt bottom pad.
    static let containerHeight: CGFloat = 82
    /// Distance from the safe-area top of the device, in points. The
    /// scene's `didMove(to:)` already clamps `safeTop` to 54 minimum;
    /// we add another 20pt so the CTA clears the notch.
    static let topMargin: CGFloat = 20
    /// Distance from the safe-area right edge, in points.
    static let rightMargin: CGFloat = 20

    // MARK: - Public state

    /// Number of live bears on the hunting ground. The scene sets this
    /// each frame so the disclosure text and the "two bears or fewer
    /// required" disabled state can react to the live count. Mirrors
    /// the value `GameScene.requestRushPresentation` consults to decide
    /// whether to actually present the ad.
    var liveBearCount: Int = 0

    /// True when `RewardedAdProvidingBox.shared.isReady` is true. The
    /// view controller is the canonical owner of the ad service, but
    /// the scene can also poll the ad service directly each frame and
    /// pass the value into `refresh(hasReadyAd:)`. Kept as a public
    /// property so the view controller can push updates synchronously
    /// (e.g. when an ad presentation finishes and a fresh preload
    /// completes) without going through the per-frame refresh path.
    var isAdReady: Bool = false

    /// The scene clock (`currentTime` from `GameScene.update`). The
    /// scene writes this each frame so the cooldown countdown ticks
    /// even on frames where the rush state machine is otherwise idle.
    var currentTime: TimeInterval = 0

    /// Called when the player taps an eligible horn. The scene wires
    /// this to `requestRushPresentation()`. Not fired on a disabled tap
    /// — the scene already surfaces the disabled reason via toasts
    /// driven by `canUseHorn`.
    var onTapped: (() -> Void)?

    /// Back-reference to the owning scene. Currently used by the scene
    /// to keep the reference cycle soft (weak). `HuntingHornNode` does
    /// not call into the scene itself — all side effects flow through
    /// `onTapped` and `refresh(...)`.
    ///
    /// Note: the property is intentionally `gameScene` (not `scene`).
    /// The parent `SKNode` already declares a strong `scene: SKScene?`
    /// property, and you cannot override a strong property with a
    /// weak one or narrow its type. `gameScene` is the workaround
    /// the orchestrator negotiated with subagent C at PR-prep time.
    weak var gameScene: GameScene?

    // MARK: - Read-only state (exposed for tests and for the scene's UI)

    /// `true` when the horn is in the eligible state AND a tap would
    /// fire `onTapped`. Mirrors the state the visual reflects so the
    /// scene's tap handler can decide whether to also show a disabled-
    /// reason toast on a hit.
    private(set) var isTappable: Bool = false

    /// `true` when the horn is in the hidden state (alpha 0). The
    /// scene can use this to skip the hit-test on a touch that's
    /// clearly on the HUD bar.
    private(set) var isHiddenState: Bool = true

    /// The text currently shown in the disclosure label. Tests read
    /// this to assert on the state machine without introspecting the
    /// label node.
    private(set) var disclosureText: String = ""

    // MARK: - Sub-nodes

    private let container: SKShapeNode
    private let hornIcon: SKShapeNode
    private let titleLabel: SKLabelNode
    private let disclosureLabel: SKLabelNode
    private let pulseRing: SKShapeNode

    /// Tracks the last visibility transition so the impression analytics
    /// only fires on a hidden → visible edge, not on every frame.
    private var hasLoggedImpressionThisAppearance: Bool = false

    // MARK: - Init

    override init() {
        container = SKShapeNode(
            rectOf: CGSize(width: HuntingHornNode.containerWidth,
                           height: HuntingHornNode.containerHeight),
            cornerRadius: 12
        )
        container.fillColor = SKColor(red: 0.10, green: 0.16, blue: 0.25, alpha: 0.92)
        container.strokeColor = SKColor(white: 1, alpha: 0.40)
        container.lineWidth = 1.2

        hornIcon = SKShapeNode(path: HuntingHornNode.hornIconPath(size: 28),
                               centered: true)
        hornIcon.fillColor = ArcadeColor.padYellow
        hornIcon.strokeColor = SKColor(red: 0.78, green: 0.55, blue: 0.10, alpha: 1)
        hornIcon.lineWidth = 1.0
        hornIcon.glowWidth = 0.6

        titleLabel = SKLabelNode(text: "SOUND THE HUNTING HORN")
        titleLabel.fontName = "AvenirNext-Heavy"
        titleLabel.fontSize = 12
        titleLabel.fontColor = .white
        titleLabel.verticalAlignmentMode = .center
        titleLabel.horizontalAlignmentMode = .center

        disclosureLabel = SKLabelNode(text: "Watch an ad to attract 6 bears")
        disclosureLabel.fontName = "AvenirNext-DemiBold"
        disclosureLabel.fontSize = 9
        disclosureLabel.fontColor = ArcadeColor.ice.withAlphaComponent(0.88)
        disclosureLabel.verticalAlignmentMode = .center
        disclosureLabel.horizontalAlignmentMode = .center

        // A faint pulse ring is drawn behind the container so the CTA
        // visually breathes even when nothing is happening. Disabled
        // and hidden states suppress the ring.
        pulseRing = SKShapeNode(
            rectOf: CGSize(width: HuntingHornNode.containerWidth + 14,
                           height: HuntingHornNode.containerHeight + 14),
            cornerRadius: 16
        )
        pulseRing.fillColor = .clear
        pulseRing.strokeColor = ArcadeColor.padYellow.withAlphaComponent(0.5)
        pulseRing.lineWidth = 2
        pulseRing.alpha = 0

        super.init()

        isUserInteractionEnabled = false
        zPosition = 60
        alpha = 0  // hidden by default; refresh() will surface us.

        // Stack: ring (back) → container → horn icon → title → disclosure.
        pulseRing.position = .zero
        pulseRing.zPosition = -1
        addChild(pulseRing)

        container.position = .zero
        container.zPosition = 0
        addChild(container)
        // A15 (art-drop-03): B's rewarded-ad button and ad glyph; the horn
        // glyph and labels stay on top.
        if let adButton = ArtCatalog.nineSlice("ui_btn_ad_9",
                                               size: CGSize(width: HuntingHornNode.containerWidth,
                                                            height: HuntingHornNode.containerHeight)) {
            container.fillColor = .clear
            container.strokeColor = .clear
            adButton.zPosition = -0.5
            addChild(adButton)
            if ArtCatalog.has("ico_ad") {
                let badge = ArtCatalog.sprite("ico_ad", fallback: "ico_ad")
                badge.size = CGSize(width: 30, height: 30)
                badge.position = CGPoint(x: HuntingHornNode.containerWidth / 2 - 18,
                                         y: HuntingHornNode.containerHeight / 2 - 14)
                badge.zPosition = 2
                addChild(badge)
            }
        }

        // The horn icon sits at the top of the container, centered
        // horizontally. Its center is at y = 22 (container is 82pt tall
        // so the top edge is at y = 41, leaving 19pt of headroom).
        hornIcon.position = CGPoint(x: 0, y: 22)
        hornIcon.zPosition = 1
        addChild(hornIcon)

        // Title under the icon.
        titleLabel.position = CGPoint(x: 0, y: 1)
        titleLabel.zPosition = 1
        addChild(titleLabel)

        // Disclosure below the title — long copy lives here.
        disclosureLabel.position = CGPoint(x: 0, y: -16)
        disclosureLabel.zPosition = 1
        addChild(disclosureLabel)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    // MARK: - Layout

    /// Position the horn at the top-right of the given scene, leaving
    /// `rightMargin` from the right safe-area edge and `topMargin` from
    /// the top safe-area edge. The scene calls this once in
    /// `didMove(to:)` and again whenever the safe-area insets change
    /// (rotation, etc. — the iPhone 14 is portrait-locked so this is a
    /// one-shot in practice).
    func layout(in size: CGSize, safeTop: CGFloat, safeRight: CGFloat) {
        let halfWidth = HuntingHornNode.containerWidth / 2
        let halfHeight = HuntingHornNode.containerHeight / 2
        position = CGPoint(
            x: size.width / 2 - safeRight - HuntingHornNode.rightMargin - halfWidth,
            y: size.height / 2 - safeTop - HuntingHornNode.topMargin - halfHeight
        )
    }

    // MARK: - Refresh (per-frame)

    /// Update the CTA's appearance and tappability from the latest
    /// gameplay state. The scene calls this every frame from
    /// `update(_:currentTime:)`. Pure side-effect: no `update` is run
    /// on the controller, no economy reads happen here. All inputs are
    /// passed in by the caller.
    ///
    /// Visibility hierarchy (first match wins):
    ///   1. rush in flight (`.warning` / `.active`)              → hidden
    ///   2. rush just cooled down (`.cooldown`)                 → hidden
    ///      (the scene surfaces the cooldown timer via toasts and
    ///      greys the controller out separately; the CTA itself is
    ///      not useful during the controller's 90s cooldown because
    ///      the controller is the source of truth for "can I rush?")
    ///   3. not on a frontier trial bear objective              → hidden
    ///   4. cooldown armed (`cooldownRemaining > 0`)            → disabled
    ///   5. live bear count is 2 or more                        → disabled
    ///   6. ad is not loaded                                    → disabled
    ///   7. per-trial rush budget spent                          → disabled
    ///   8. otherwise                                           → eligible
    func refresh(rushState: BearRushState,
                 isFrontierTrialActive: Bool,
                 trialRequiresBears: Bool,
                 hasReadyAd: Bool,
                 liveBearCount: Int,
                 hornUsesThisTrial: Int,
                 cooldownRemaining: TimeInterval?) {
        // Cache the latest inputs so tests (which don't go through
        // SpriteKit) can read them back via the public read-only
        // properties.
        self.liveBearCount = liveBearCount
        self.isAdReady = hasReadyAd
        self.disclosureText = "Watch an ad to attract 6 bears"  // default

        let isRushInFlight: Bool
        switch rushState {
        case .inactive:
            isRushInFlight = false
        case .warning, .active, .cooldown:
            isRushInFlight = true
        }

        let hidden = isRushInFlight || !isFrontierTrialActive || !trialRequiresBears
        if hidden {
            applyHiddenState()
            return
        }

        // Visible states share the same alpha-ramp animation; only the
        // disclosure text and the alpha differ.
        let cooldown = max(0, cooldownRemaining ?? 0)
        let tooManyBears = liveBearCount >= 2
        let outOfUses = hornUsesThisTrial >= BearRushTuning.maxRushesPerTrial

        if cooldown > 0 {
            applyDisabledState(disclosure: "Horn ready in \(Self.formatCooldown(cooldown))")
        } else if tooManyBears {
            applyDisabledState(disclosure: "Two bears or fewer required")
        } else if !hasReadyAd {
            applyDisabledState(disclosure: "Loading ad…")
        } else if outOfUses {
            applyDisabledState(disclosure: "All rushes used for this trial")
        } else {
            applyEligibleState()
        }
    }

    // MARK: - Touch dispatch

    /// Hit test. Called by `GameScene.touchesBegan(_:with:)` BEFORE the
    /// joystick handler. Returns `true` if the touch landed on the horn
    /// (consumed — do not also start the joystick). Returns `false` if
    /// the touch missed (the scene should fall through to the joystick
    /// / chip logic).
    ///
    /// The hit frame is `calculateAccumulatedFrame()` of the node (the
    /// container's full footprint in the parent's coordinate system —
    /// `camOverlay`'s, which is the camera's coordinate system). The
    /// scene passes the touch in camera space, so the comparison is
    /// apples-to-apples.
    func handleTouch(at point: CGPoint) -> Bool {
        // Don't even consume the touch if the horn is hidden. Falling
        // through to the joystick in that case matches player intent:
        // a tap in the top-right corner should still walk the chief
        // when the CTA isn't there.
        if isHiddenState { return false }
        let frame = calculateAccumulatedFrame()
        guard frame.contains(point) else { return false }
        if isTappable {
            onTapped?()
            Analytics.shared.track(
                .rewardedHornTapped,
                properties: hornAnalyticsProperties(includeRemainingBears: false)
            )
        }
        return true
    }

    // MARK: - Visual state helpers

    private func applyHiddenState() {
        isHiddenState = true
        isTappable = false
        disclosureText = ""
        if alpha > 0.01 {
            run(SKAction.fadeOut(withDuration: 0.18))
        } else {
            alpha = 0
        }
        pulseRing.removeAllActions()
        pulseRing.alpha = 0
        hasLoggedImpressionThisAppearance = false
    }

    private func applyEligibleState() {
        let wasHidden = isHiddenState
        isHiddenState = false
        isTappable = true
        disclosureText = "Watch an ad to attract 6 bears"
        disclosureLabel.text = disclosureText
        disclosureLabel.fontColor = ArcadeColor.ice.withAlphaComponent(0.92)
        runFadeInIfNeeded(wasHidden: wasHidden)
        startPulseRing()
        if wasHidden {
            logImpressionIfFirstAppearanceThisCycle()
        }
    }

    private func applyDisabledState(disclosure: String) {
        let wasHidden = isHiddenState
        isHiddenState = false
        isTappable = false
        disclosureText = disclosure
        disclosureLabel.text = disclosure
        disclosureLabel.fontColor = ArcadeColor.ice.withAlphaComponent(0.78)
        runFadeInIfNeeded(wasHidden: wasHidden)
        // Dim to 0.5 only — not full hidden. The CTA stays on screen
        // so the player sees why it's not tappable right now.
        if alpha < 0.5 - 0.01 || alpha > 0.5 + 0.01 {
            run(SKAction.fadeAlpha(to: 0.5, duration: 0.15))
        }
        pulseRing.removeAllActions()
        pulseRing.alpha = 0
        if wasHidden {
            logImpressionIfFirstAppearanceThisCycle()
        }
    }

    private func runFadeInIfNeeded(wasHidden: Bool) {
        if wasHidden {
            removeAllActions()
            alpha = 0
            run(SKAction.fadeIn(withDuration: 0.20))
        } else if alpha < 0.9 {
            run(SKAction.fadeIn(withDuration: 0.20))
        }
    }

    private func startPulseRing() {
        pulseRing.removeAllActions()
        pulseRing.alpha = 0.55
        pulseRing.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.15, duration: 0.95),
            SKAction.fadeAlpha(to: 0.55, duration: 0.95)
        ])))
    }

    private func logImpressionIfFirstAppearanceThisCycle() {
        guard !hasLoggedImpressionThisAppearance else { return }
        hasLoggedImpressionThisAppearance = true
        Analytics.shared.track(
            .rewardedHornImpression,
            properties: hornAnalyticsProperties(includeRemainingBears: true)
        )
    }

    /// Build the typed `[AnalyticsEventProperty: String]` bag for the
    /// horn's two analytics events. `includeRemainingBears` is
    /// `true` for the impression event (the player is choosing
    /// whether to press the horn and the dashboard wants to know
    /// how close the player is to the target) and `false` for the
    /// tap event (the player has already committed).
    private func hornAnalyticsProperties(includeRemainingBears: Bool) -> [AnalyticsEventProperty: String] {
        var props: [AnalyticsEventProperty: String] = [:]
        props[.chapter] = String(max(1, Economy.shared.frontierChapter))
        props[.usesThisTrial] = String(Economy.shared.hornUsesThisTrial)
        if includeRemainingBears {
            let target = Economy.shared.frontierTrialProgress.bearTarget
            let remaining = max(0, target - Economy.shared.frontierTrialProgress.bears)
            props[.remainingBearTarget] = String(remaining)
        }
        return props
    }

    // MARK: - Cooldown formatter (testable)

    /// Format a positive seconds count as "M:SS" (e.g. 90 → "1:30",
    /// 7 → "0:07"). Exposed as `internal` so the unit test target can
    /// pin the formatter contract.
    static func formatCooldown(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let minutes = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", minutes, secs)
    }

    // MARK: - Horn silhouette (shared with HornBlastOverlay)

    /// The procedural horn silhouette used for the CTA icon and the
    /// blast overlay. Sized so that `size` is the icon's nominal height
    /// (the path fits inside a `size × size * (24/28)` bounding box
    /// because the bell flares out beyond the body).
    ///
    /// Drawing the horn as a single filled path (rather than a stroked
    /// curve) keeps the visual robust at every scale — at the 28pt CTA
    /// size, a stroked line would either vanish or look like a worm.
    static func hornIconPath(size: CGFloat) -> CGPath {
        // Base coordinates are 28 wide × 28 tall. The bell flares a few
        // points past the body width, so the visible bounding box is
        // ~24 × 28 — we scale by `size / 28` to land in the right place.
        let s = size / 28
        let path = CGMutablePath()
        // Mouthpiece (left edge).
        path.move(to: CGPoint(x: -14, y: -3))
        // Down the mouthpiece.
        path.addLine(to: CGPoint(x: -14, y: 3))
        // Tube bottom (right) up to the bell flare.
        path.addLine(to: CGPoint(x: 4, y: 6))
        // Bell bottom flare.
        path.addQuadCurve(to: CGPoint(x: 14, y: 12),
                          control: CGPoint(x: 9, y: 6))
        // Bell right edge.
        path.addLine(to: CGPoint(x: 14, y: -12))
        // Bell top flare.
        path.addQuadCurve(to: CGPoint(x: 4, y: -6),
                          control: CGPoint(x: 9, y: -6))
        // Tube top back to mouthpiece.
        path.addLine(to: CGPoint(x: -14, y: -3))
        path.closeSubpath()
        // `copy(using:)` wants an inout CGAffineTransform. Build it
        // in a `var` so we can pass it by reference; the transform
        // itself is a value type and the copy is non-mutating on the
        // source path.
        var transform = CGAffineTransform(scaleX: s, y: s)
        return path.copy(using: &transform) ?? path
    }
}
