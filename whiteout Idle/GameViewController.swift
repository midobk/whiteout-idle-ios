//
//  GameViewController.swift
//  whiteout Idle
//
//  Hosts the SpriteKit view. Builds the GameScene programmatically (we
//  don't use GameScene.sks / Actions.sks from the template).
//

import UIKit
import SpriteKit

class GameViewController: UIViewController {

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
        view.presentScene(scene)
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    override var prefersStatusBarHidden: Bool {
        return true
    }
}
