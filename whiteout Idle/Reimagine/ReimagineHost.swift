//
//  ReimagineHost.swift
//  whiteout Idle
//
//  Hosts the 3D storyboard frames. The prototype opens on frame 1; tap anywhere
//  to flip to the next frame. Launch arguments:
//    -frame N   start on frame N (1...6)
//    -debug K   debug switches, see below
//    -classic 1 (in GameViewController) shows the original 2D game instead
//    -deviceShots 1  walk frames 1...6 on a real device, saving a JPEG of each
//                    to Documents (device_N_full.jpg with the HUD, device_N_scene.jpg
//                    without) plus the timings in device_shots.txt
//

import UIKit
import SceneKit
import SwiftUI

final class ReimagineViewController: UIViewController, SCNSceneRendererDelegate {
    private let scnView = SCNView()
    private var board: StoryboardScene!
    private var hudHost: UIHostingController<HUDView>?
    private var lastTime: TimeInterval = 0
    private var frameCount = 0
    private var frame = 1
    private var buildSeconds: Double = 0
    private var startedAt: Double = 0
    private var deviceShots = false

    static func arg(_ name: String, _ def: String) -> String {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: name), i + 1 < args.count { return args[i + 1] }
        return def
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        scnView.frame = view.bounds
        scnView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scnView.antialiasingMode = .multisampling4X
        scnView.preferredFramesPerSecond = 60
        scnView.rendersContinuously = true
        scnView.delegate = self
        view.addSubview(scnView)
        scnView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(nextFrame)))

        let debug = ReimagineViewController.arg("-debug", "0")
        if debug == "1" {
            Mats.fogEnabled = false
            LookRig.postEnabled = false
        } else if debug == "2" {
            LookRig.shadowsEnabled = false
        } else if debug == "3" {
            LookRig.shadowsEnabled = false
            LookRig.envEnabled = false
        } else if debug == "4" {
            LookRig.envEnabled = false
        } else if debug == "5" {
            LookRig.forwardShadows = true
        } else if debug == "6" {
            LookRig.skyEnabled = false
        } else if debug == "7" {
            LookRig.sunEnabled = false
        } else if debug == "8" {
            LookRig.envEnabled = false
        }
        deviceShots = ReimagineViewController.arg("-deviceShots", "0") == "1"
        if deviceShots {
            let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                for url in files where url.lastPathComponent.hasPrefix("device_") {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        }
        show(Int(ReimagineViewController.arg("-frame", "1")) ?? 1)
    }

    /// Tap anywhere: the next storyboard frame.
    @objc private func nextFrame() {
        show(frame % 6 + 1)
    }

    private func show(_ f: Int) {
        frame = min(max(f, 1), 6)
        startedAt = ProcessInfo.processInfo.systemUptime
        board = StoryboardScene(frame: frame)
        buildSeconds = ProcessInfo.processInfo.systemUptime - startedAt
        if ReimagineViewController.arg("-debug", "0") == "1" {
            board.scene.background.contents = UIColor.magenta
        }
        scnView.scene = board.scene
        scnView.pointOfView = board.rig.cameraNode
        frameCount = 0

        hudHost?.willMove(toParent: nil)
        hudHost?.view.removeFromSuperview()
        hudHost?.removeFromParent()
        hudHost = nil
        guard let hud = board.hud, !hud.cash.isEmpty || hud.dialogue != nil || hud.objective != nil else { return }
        let host = UIHostingController(rootView: HUDView(m: hud))
        host.view.backgroundColor = .clear
        // Taps fall through to the scene view.
        host.view.isUserInteractionEnabled = false
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        hudHost = host
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = lastTime == 0 ? 0 : time - lastTime
        lastTime = time
        board.update(time: time, dt: dt)

        frameCount += 1
        if frameCount == 4 {
            // Tells the capture script that the frame is on screen, with timings.
            let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let text = String(format: "frame=%d build=%.2fs firstFrames=%.2fs\n", frame, buildSeconds,
                              ProcessInfo.processInfo.systemUptime - startedAt)
            try? text.write(to: dir.appendingPathComponent("ready.txt"), atomically: true, encoding: .utf8)
            NSLog("[reimagine] %@", text)
        }
        if deviceShots && frameCount == 24 {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.saveDeviceShot()
                if self.frame < 6 { self.show(self.frame + 1) }
            }
        }
    }

    /// Device-only check: writes what this frame looks like on the real screen.
    private func saveDeviceShot() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let scene = scnView.snapshot()
        let full = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
        }
        try? full.jpegData(compressionQuality: 0.92)?.write(to: dir.appendingPathComponent("device_\(frame)_full.jpg"))
        try? scene.jpegData(compressionQuality: 0.92)?.write(to: dir.appendingPathComponent("device_\(frame)_scene.jpg"))
        let line = String(format: "frame=%d build=%.2fs firstFrames=%.2fs size=%dx%d\n", frame, buildSeconds,
                          ProcessInfo.processInfo.systemUptime - startedAt,
                          Int(scene.size.width * scene.scale), Int(scene.size.height * scene.scale))
        let url = dir.appendingPathComponent("device_shots.txt")
        let text = ((try? String(contentsOf: url, encoding: .utf8)) ?? "") + line
        try? text.write(to: url, atomically: true, encoding: .utf8)
        NSLog("[reimagine] shot %@", line)
    }
}
