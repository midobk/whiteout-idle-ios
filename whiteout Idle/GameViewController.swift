//
//  GameViewController.swift
//  whiteout Idle
//
//  Hosts the RealityKit camp. The development build also supports the
//  original SpriteKit scene and the art preview.
//

import UIKit
import SpriteKit

class GameViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()

        // 3D reimagining: the game now runs on RealityKit. `-storyboard 1` opens the
        // SceneKit storyboard viewer (tap to flip frames) and `-classic 1` shows the
        // original 2D game.
        #if DEBUG
        // StoreKit unit tests run inside the test app. Keep that process
        // separate from the playable camp, its save and its transaction listener.
        if Bundle.allBundles.contains(where: { $0.bundleIdentifier == "camera.whiteout3dtest.storetests" }) {
            return
        }
        let args = ProcessInfo.processInfo.arguments
        #else
        let args: [String] = []
        #endif
        if !args.contains("-classic") {
            let vc: UIViewController = args.contains("-storyboard")
                ? ReimagineViewController() : RKGameViewController()
            addChild(vc)
            vc.view.frame = view.bounds
            vc.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(vc.view)
            vc.didMove(toParent: self)
            return
        }

        guard let view = self.view as? SKView else { return }
        view.ignoresSiblingOrder = true
        // Performance counters are useful during development but they read as
        // an unfinished build on-device and cover the primary action button.
        view.showsFPS = false
        view.showsNodeCount = false

        let scene = GameScene(size: view.bounds.size)
        scene.scaleMode = .resizeFill
        view.presentScene(scene)
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return traitCollection.userInterfaceIdiom == .pad ? .all : .portrait
    }

    override var prefersStatusBarHidden: Bool {
        return true
    }
}
