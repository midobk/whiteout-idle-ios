//
//  RKJoystick.swift
//  whiteout Idle
//
//  The 2D game's floating joystick, ported to the 3D HUD.
//
//  2D reference: `JoystickNode` in Arcade/StationNodes.swift, driven by the
//  "Touch → joystick" section of GameScene.swift. What it does:
//
//    * it is a child of the camera, so it appears wherever the thumb lands;
//    * it is invisible at rest, fades in over 0.08 s on touch and fades out
//      over 0.15 s on release;
//    * the knob is clamped to a 56-point radius and the vector is the drag
//      distance over that radius, so it runs linearly from 0 to 1 — there is
//      no dead zone, only a short drag;
//    * on release the vector drops to zero and the stick fades where it is;
//      the next touch re-centres the knob.
//
//  The 2D camera is scaled 1.24, so camera-space points are 1 / 1.24 screen
//  points: the ring's radius is 45.2 points on screen and full speed is
//  reached 45.2 points from where the thumb landed. The sizes below are the 2D
//  numbers divided by that scale.
//

import SwiftUI
import Combine
import UIKit

/// The stick's state: the HUD draws it and the game reads its vector.
final class JoystickModel: ObservableObject {
    /// The 2D camera's scale (GameScene.didMove: `cam.setScale(1.24)`).
    static let cameraScale: CGFloat = 1.24
    /// The ring's radius, and the drag distance at full deflection.
    static let radius: CGFloat = 56 / cameraScale
    /// The thumb's radius.
    static let knobRadius: CGFloat = 26 / cameraScale

    /// Where the thumb landed, in screen points.
    @Published private(set) var origin = CGPoint.zero
    /// The knob's offset from `origin`, clamped to `radius`.
    @Published private(set) var knob = CGPoint.zero
    /// Both the manual driver and follow camera consume a world-space
    /// direction. Keep the visible knob in screen space even after a twist.
    weak var camera: RKStage?
    var onCameraTakeover: (() -> Void)?
    var vector: CGVector {
        guard active else { return .zero }
        let yaw = CGFloat(camera?.viewYaw ?? 0)
        let x = knob.x / Self.radius, y = knob.y / Self.radius
        return CGVector(dx: cos(yaw) * x + sin(yaw) * y,
                        dy: cos(yaw) * y - sin(yaw) * x)
    }
    /// False at rest: the 2D stick is invisible until a touch lands.
    @Published private(set) var active = false

    func begin(at point: CGPoint) {
        origin = point
        knob = .zero
        active = true
    }

    func move(to point: CGPoint) {
        let dx = point.x - origin.x
        let dy = point.y - origin.y
        let distance = max(hypot(dx, dy), 0.001)
        let clamped = min(distance, Self.radius)
        knob = CGPoint(x: dx / distance * clamped, y: dy / distance * clamped)
    }

    /// The 2D `end()`: the vector goes to zero and the stick fades out where
    /// it stands — the knob is not pulled back, the next touch centres it.
    func end() {
        active = false
    }
}

/// The stick: a pale ring with a brighter thumb, drawn where the touch
/// landed. It never takes touches.
struct JoystickView: View {
    @ObservedObject var m: JoystickModel
    /// Where this view's own coordinate space starts on screen: the stick
    /// speaks in screen points, like the game's taps and world-anchored tags.
    var spaceOrigin: CGPoint

    var body: some View {
        ZStack {
            Circle()
                .fill(.white.opacity(0.16))
                .overlay(Circle().strokeBorder(.white.opacity(0.45),
                                               lineWidth: 3 / JoystickModel.cameraScale))
                .frame(width: JoystickModel.radius * 2, height: JoystickModel.radius * 2)
            Circle()
                .fill(.white.opacity(0.55))
                .overlay(Circle().strokeBorder(.white.opacity(0.8),
                                               lineWidth: 2 / JoystickModel.cameraScale))
                .frame(width: JoystickModel.knobRadius * 2, height: JoystickModel.knobRadius * 2)
                .offset(x: m.knob.x, y: m.knob.y)
        }
        .position(x: m.origin.x - spaceOrigin.x, y: m.origin.y - spaceOrigin.y)
        .opacity(m.active ? 1 : 0)
        .animation(.linear(duration: m.active ? 0.08 : 0.15), value: m.active)
        .allowsHitTesting(false)
    }
}

/// A single touch on the playfield steers or gives a tap order. Once a second
/// finger lands, the camera owns the whole contact sequence through the
/// final lift, even when the fingers leave one at a time.
struct JoystickTouchView: UIViewRepresentable {
    let model: JoystickModel
    /// A touch that never moved more than this many points is a tap, not a
    /// drag. Only movement tells them apart: a slow tap must still reach the
    /// game, exactly as it did before the stick existed.
    var tapSlop: CGFloat = 6
    var onTap: (CGPoint) -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.model = model
        view.tapSlop = tapSlop
        view.onTap = onTap
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.model = model
        view.tapSlop = tapSlop
        view.onTap = onTap
    }

    final class TouchView: UIView, UIGestureRecognizerDelegate {
        var model: JoystickModel?
        var tapSlop: CGFloat = 6
        var onTap: ((CGPoint) -> Void)?

        private var fingers = Set<UITouch>()
        private var stick: UITouch?
        private var landed = CGPoint.zero
        private var dragged = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isMultipleTouchEnabled = true

            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(zoom(_:)))
            let turn = UIRotationGestureRecognizer(target: self, action: #selector(orbit(_:)))
            let reset = UITapGestureRecognizer(target: self, action: #selector(resetView))
            reset.numberOfTouchesRequired = 2
            reset.numberOfTapsRequired = 2
            reset.require(toFail: pinch)
            reset.require(toFail: turn)
            for recognizer: UIGestureRecognizer in [pinch, turn, reset] {
                recognizer.cancelsTouchesInView = false
                recognizer.delaysTouchesBegan = false
                recognizer.delaysTouchesEnded = false
                recognizer.delegate = self
                addGestureRecognizer(recognizer)
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            other.view === self && !(gestureRecognizer is UITapGestureRecognizer) && !(other is UITapGestureRecognizer)
        }

        @objc private func zoom(_ pinch: UIPinchGestureRecognizer) {
            guard pinch.state == .began || pinch.state == .changed else { return }
            model?.camera?.adjustView(scale: Float(pinch.scale), turn: 0)
            pinch.scale = 1
        }

        @objc private func orbit(_ twist: UIRotationGestureRecognizer) {
            guard twist.state == .began || twist.state == .changed else { return }
            model?.camera?.adjustView(scale: 1, turn: Float(twist.rotation))
            twist.rotation = 0
        }

        @objc private func resetView() { model?.camera?.resetView() }

        required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

        /// Screen points: the game speaks in window coordinates.
        private func point(_ touch: UITouch) -> CGPoint { touch.location(in: nil) }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            fingers.formUnion(touches)
            guard fingers.count == 1 else {
                stick = nil
                model?.onCameraTakeover?()
                model?.end()
                return
            }
            guard let touch = touches.first else { return }
            stick = touch
            landed = point(touch)
            dragged = false
            model?.begin(at: landed)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = stick, touches.contains(touch) else { return }
            let p = point(touch)
            if hypot(p.x - landed.x, p.y - landed.y) > tapSlop { dragged = true }
            if dragged { model?.move(to: p) }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            fingers.subtract(touches)
            guard let touch = stick, touches.contains(touch) else { return }
            stick = nil
            let p = point(touch)
            model?.end()
            guard !dragged else { return }
            onTap?(p)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            fingers.subtract(touches)
            guard let touch = stick, touches.contains(touch) else { return }
            stick = nil
            model?.end()
        }
    }
}
