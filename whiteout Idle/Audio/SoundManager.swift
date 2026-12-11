//
//  SoundManager.swift
//  whiteout Idle
//
//  Returns a configured SKAction.playSoundFileNamed for each named cue so
//  callers can fire SFX without remembering filenames. The caller is
//  responsible for `run()`-ing the action on a scene.
//

import SpriteKit
import AVFoundation

final class SoundManager {
    static let shared = SoundManager()

    typealias Cue = SoundCue

    /// 0 = silent, 1 = full. Cached so callers can change volume in one place.
    var volume: Float = 0.45

    private init() {
        // Allow sounds to play even with the silent switch on — it's a game.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    /// Build an SKAction that plays the named SFX. Skips silently if the
    /// file isn't in the bundle.
    func action(for cue: Cue) -> SKAction {
        AudioDirector.shared.action(for: cue)
    }
}
