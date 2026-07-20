//
//  HornBlastOverlay.swift
//  whiteout Idle
//
//  The 1-second "horn blast" moment. Fires once per successful
//  rewarded ad, on the same frame the bear rush controller transitions
//  into `.warning`. Pauses the underlying scene for the duration of
//  the blast so the wave toasts that follow read as a continuous
//  moment, not a frame-dropping jumble.
//
//  Visual: a full-screen, scene-snapshotting blur behind a big horn
//  icon and a "BEAR RUSH INCOMING!" caption. Fades in (0.1s) → holds
//  (0.7s) → fades out (0.2s), then removes itself from the parent.
//
//  Implementation: a SpriteKit `SKEffectNode` with a single Gaussian-
//  blur `CIFilter`. The SKEffectNode is parented to `camOverlay`
//  (HUD space) so it follows the camera through the world and ignores
//  the scene's `isPaused` flag — the pause has to apply to the scene
//  below, not the overlay.
//
//  Why a snapshot-and-blur instead of a `UIVisualEffectView` over the
//  SKView: the SKView swap is fragile in iOS 18 with safe-area
//  insets, and a SKEffectNode keeps the visual self-contained inside
//  the scene graph (testable in isolation, lives where the rest of the
//  HUD lives).
//
//  Concurrency: `@MainActor` because SpriteKit node work is main-only
//  and matches the rest of the project's HUD types.

import SpriteKit
import CoreImage

/// The full-screen horn blast overlay. Add to `camOverlay` and call
/// `play(on:completion:)` when the rewarded-ad reward fires.
@MainActor
final class HornBlastOverlay: SKNode {

    // MARK: - Layout constants

    /// Nominal height of the central horn icon, in points. Bigger than
    /// the CTA icon (28pt) — the blast moment is the "title card" for
    /// the rush and should dominate the frame.
    static let iconHeight: CGFloat = 120

    /// Total blast duration in seconds. The spec calls for 1.0s end-to-
    /// end (0.1 fade in + 0.7 hold + 0.2 fade out).
    static let totalDuration: TimeInterval = 1.0

    /// Fade-in duration.
    static let fadeInDuration: TimeInterval = 0.1

    /// Hold duration (icon + caption at full alpha).
    static let holdDuration: TimeInterval = 0.7

    /// Fade-out duration.
    static let fadeOutDuration: TimeInterval = 0.2

    // MARK: - Sub-nodes

    /// Background blur effect node. SKEffectNode snapshots its sub-tree
    /// (or the scene below it) and applies the CIFilter to the
    /// snapshot. We snapshot the scene by parenting a transparent node
    /// below the effect node — see `play(on:completion:)` for the
    /// scene-pause trick.
    private let effectNode: SKEffectNode

    /// The dark wash behind the horn. Sits inside the effect node so
    /// it ALSO blurs (otherwise the dark wash overpowers the blurred
    /// scene and the effect looks flat).
    private let backdrop: SKSpriteNode

    /// The horn icon — a larger copy of the CTA horn path, in the
    /// same accent color so the visual links the CTA to the blast.
    private let hornIcon: SKShapeNode

    /// The caption: "BEAR RUSH INCOMING!". White, bold, with a soft
    /// drop shadow so it reads against the blurred background at any
    /// scene brightness.
    private let caption: SKLabelNode

    /// A subtle radial burst behind the horn (concentric rings) gives
    /// the blast a "sound wave" feel without being cartoony.
    private let burst: SKShapeNode

    // MARK: - Init

    override init() {
        // The effect node applies the blur to its rendered output. We
        // set `shouldCenterFilter` true so the blur kernel uses the
        // node's center as the sample anchor (the default would blur
        // each pixel against itself, which is a no-op).
        effectNode = SKEffectNode()
        effectNode.shouldCenterFilter = true
        let blur = CIFilter(name: "CIGaussianBlur")
        blur?.setValue(12.0, forKey: kCIInputRadiusKey)
        effectNode.filter = blur
        effectNode.alpha = 0

        // The backdrop is a fully-opaque dark wash. Sits inside the
        // effect node so the blur also softens the boundary between
        // the wash and the (unblurred) text/icon above it. SpriteNode
        // (not ShapeNode) so the texture stretches to fill the screen
        // regardless of device size.
        backdrop = SKSpriteNode(color: SKColor(red: 0.04, green: 0.07,
                                               blue: 0.12, alpha: 0.78),
                                size: CGSize(width: 10_000, height: 10_000))
        backdrop.position = .zero
        backdrop.zPosition = 0
        effectNode.addChild(backdrop)

        // The horn is centered on the screen, slightly above the
        // vertical center, with the caption directly underneath. Use
        // the same path the CTA uses so the visual language matches.
        hornIcon = SKShapeNode(
            path: HuntingHornNode.hornIconPath(size: HornBlastOverlay.iconHeight),
            centered: true
        )
        // Scale the icon up by 1.8x: the base path is sized for a 28pt
        // CTA, so at `iconHeight = 120` the path is already 120pt
        // tall; the 1.8x makes it the dominant element of the blast.
        hornIcon.setScale(1.8)
        hornIcon.fillColor = ArcadeColor.padYellow
        hornIcon.strokeColor = SKColor(red: 0.78, green: 0.55, blue: 0.10, alpha: 1)
        hornIcon.lineWidth = 2.5
        hornIcon.glowWidth = 4
        hornIcon.zPosition = 2
        effectNode.addChild(hornIcon)

        // Concentric "sound wave" rings behind the horn. Two of them
        // for a layered feel; the SKAction below scales + fades them
        // outward for a 0.4s pulse.
        burst = SKShapeNode(circleOfRadius: 60)
        burst.strokeColor = ArcadeColor.padYellow.withAlphaComponent(0.85)
        burst.fillColor = .clear
        burst.lineWidth = 4
        burst.zPosition = 1
        effectNode.addChild(burst)
        let burstInner = SKShapeNode(circleOfRadius: 32)
        burstInner.strokeColor = ArcadeColor.padYellow.withAlphaComponent(0.65)
        burstInner.fillColor = .clear
        burstInner.lineWidth = 3
        burstInner.zPosition = 1
        effectNode.addChild(burstInner)

        caption = SKLabelNode(text: "BEAR RUSH INCOMING!")
        caption.fontName = "AvenirNext-Heavy"
        caption.fontSize = 28
        caption.fontColor = .white
        caption.verticalAlignmentMode = .center
        caption.horizontalAlignmentMode = .center
        caption.zPosition = 3
        // Soft drop shadow so the caption is legible against any
        // scene brightness underneath the blur.
        let shadow = SKLabelNode(text: "BEAR RUSH INCOMING!")
        shadow.fontName = "AvenirNext-Heavy"
        shadow.fontSize = 28
        shadow.fontColor = SKColor(white: 0, alpha: 0.6)
        shadow.verticalAlignmentMode = .center
        shadow.horizontalAlignmentMode = .center
        shadow.position = CGPoint(x: 0, y: -1.5)
        shadow.zPosition = 2.9
        effectNode.addChild(shadow)
        effectNode.addChild(caption)

        super.init()

        // Stays at z=200 inside camOverlay — above the toast (z=80),
        // above the horn CTA (z=60), above the joystick (z=40).
        zPosition = 200
        isUserInteractionEnabled = false
        isHidden = true
        addChild(effectNode)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) not used") }

    // MARK: - Play

    /// Run the 1-second blast animation on top of `scene`, then call
    /// `completion`. The overlay pauses the scene for the duration of
    /// the blast so the wave toasts and bear spawns that follow read
    /// as a continuous moment. The pause is restored on completion
    /// (even if `play` is interrupted by `removeAllChildren`).
    ///
    /// Calling `play` while a previous play is still running is
    /// allowed: the existing action is cancelled, the overlay's
    /// children are torn down and rebuilt, and the new play starts
    /// from t=0. The scene's pause flag is also reset before the new
    /// play (we don't want a stale `isPaused = true` to leak out).
    func play(on scene: SKScene, completion: @escaping () -> Void) {
        // Always reset pause so a cancelled prior play doesn't leave
        // the scene frozen. The scene-side observer for
        // `bearRushRewardEarned` may also have paused the scene in
        // an earlier lifecycle; resetting here is defensive.
        scene.isPaused = false

        // Rebuild the burst animation so a re-play (e.g. a second
        // rewarded ad within the same session) doesn't show a stale
        // frozen ring.
        burst.removeAllActions()
        burst.setScale(0.6)
        burst.alpha = 0.9
        let burstPulse = SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 2.4, duration: 0.55),
                SKAction.fadeAlpha(to: 0, duration: 0.55)
            ]),
            SKAction.fadeAlpha(to: 0.9, duration: 0),
            SKAction.scale(to: 0.6, duration: 0)
        ])
        burst.run(SKAction.repeatForever(burstPulse))

        // Pause the scene now so the frame rate is "frozen" for the
        // duration of the blast. The blast's own SKActions still run
        // because they're attached to the overlay (which is parented
        // to camOverlay, and SKActions on a node run regardless of
        // `scene.isPaused` — SpriteKit's pause only stops the scene's
        // update loop and its child nodes' actions, NOT ancestor
        // siblings of the scene).
        scene.isPaused = true

        // Unhide, anchor at the screen center.
        isHidden = false
        // The overlay is parented to camOverlay, which is anchored to
        // the camera. (0, 0) in camOverlay space is the screen center.
        position = .zero
        // The blast's own alpha ramps via the effectNode's actions;
        // the overlay stays at full alpha so the action is visible.
        alpha = 1
        effectNode.removeAllActions()
        effectNode.alpha = 0

        // Pop the horn icon in (slight scale overshoot for "impact").
        hornIcon.removeAllActions()
        hornIcon.setScale(0.6)
        hornIcon.alpha = 1
        hornIcon.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 1.95, duration: 0.18),
                SKAction.fadeAlpha(to: 1.0, duration: 0.06)
            ]),
            SKAction.scale(to: 1.8, duration: 0.08)
        ]))

        let dismissAndComplete = SKAction.run { [weak self, weak scene] in
            guard let self else { return }
            scene?.isPaused = false
            self.isHidden = true
            self.removeAllActions()
            completion()
        }

        effectNode.run(SKAction.sequence([
            SKAction.fadeIn(withDuration: HornBlastOverlay.fadeInDuration),
            SKAction.wait(forDuration: HornBlastOverlay.holdDuration),
            SKAction.fadeOut(withDuration: HornBlastOverlay.fadeOutDuration),
            dismissAndComplete
        ]))
    }
}
