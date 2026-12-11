//
//  AudioDirector.swift
//  whiteout Idle
//
//  A7 / A15 (art-drop-04): maps each cue to its ASSET_SPEC §8.8 file, falls
//  back to the legacy WAVs, picks a random `_01.._03` variant, throttles
//  rapid repeats, and loops the camp ambience. SoundManager stays the thin
//  SKAction wrapper that callers already use.
//

import AVFoundation
import SpriteKit

enum SoundCue: String, CaseIterable {
    // Legacy cue names (existing call sites).
    case tap, footstep, delivery, fireWhoosh, crackle, upgrade
    // art-drop-04 cues.
    case chop, swing, cashPickup, padTick, bearGrowl, bearHit, horn

    /// §8.8 base name. Variant cues end in `_NN` once a variant is chosen.
    var specBase: String? {
        switch self {
        case .tap: return "sfx_ui_tap"
        case .footstep: return "sfx_step_snow"
        case .delivery: return "sfx_deliver"
        case .fireWhoosh: return "sfx_fire_whoosh"
        case .upgrade: return "sfx_pad_complete"
        case .crackle: return nil // amb_camp_loop is a loop, not a one-shot
        case .chop: return "sfx_chop"
        case .swing: return "sfx_swing"
        case .cashPickup: return "sfx_cash_pickup"
        case .padTick: return "sfx_pad_tick"
        case .bearGrowl: return "sfx_bear_growl"
        case .bearHit: return "sfx_bear_hit"
        case .horn: return "sfx_horn"
        }
    }

    var variantCount: Int {
        switch self {
        case .footstep, .chop: return 3
        default: return 1
        }
    }

    /// Legacy WAV used when no §8.8 file ships.
    var legacyFile: String? {
        switch self {
        case .tap, .footstep, .delivery, .fireWhoosh, .crackle, .upgrade: return rawValue
        case .chop, .bearHit, .swing: return "tap"
        case .cashPickup, .padTick: return nil
        case .bearGrowl, .horn: return nil
        }
    }

    /// Minimum seconds between two plays of the cue.
    var minInterval: TimeInterval {
        switch self {
        case .padTick: return 0.1
        case .cashPickup, .chop, .footstep: return 0.08
        case .bearGrowl: return 1.5
        default: return 0.04
        }
    }
}

final class AudioDirector {
    static let shared = AudioDirector()

    /// Settings toggles (A6 owns the UI); default on.
    static let soundKey = "settings.sound"
    static let musicKey = "settings.music"

    private let defaults: UserDefaults
    private let fileExists: (String) -> Bool
    private var lastPlayed: [SoundCue: TimeInterval] = [:]
    private var ambience: AVAudioPlayer?
    private let ambienceVolume: Float = 0.35

    init(defaults: UserDefaults = .standard,
         fileExists: @escaping (String) -> Bool = AudioDirector.bundleHasFile) {
        self.defaults = defaults
        self.fileExists = fileExists
    }

    /// D-005: a MainActor-isolated deinit aborts in the hosted test runtime.
    nonisolated deinit {}

    nonisolated static func bundleHasFile(_ name: String) -> Bool {
        let url = URL(fileURLWithPath: name)
        return Bundle.main.url(forResource: url.deletingPathExtension().lastPathComponent,
                               withExtension: url.pathExtension) != nil
    }

    var soundEnabled: Bool { defaults.object(forKey: Self.soundKey) as? Bool ?? true }
    var musicEnabled: Bool { defaults.object(forKey: Self.musicKey) as? Bool ?? true }

    /// The file a cue plays, or nil when nothing ships for it.
    func fileName(for cue: SoundCue, variant: Int? = nil) -> String? {
        if let base = cue.specBase {
            let name: String
            if cue.variantCount > 1 {
                let pick = variant ?? Int.random(in: 1...cue.variantCount)
                name = String(format: "%@_%02d.wav", base, min(max(1, pick), cue.variantCount))
            } else {
                name = base + ".wav"
            }
            if fileExists(name) { return name }
        }
        if let legacy = cue.legacyFile, fileExists(legacy + ".wav") { return legacy + ".wav" }
        return nil
    }

    /// SKAction for the cue, or an empty wait when muted, throttled or missing.
    func action(for cue: SoundCue, now: TimeInterval = CACurrentMediaTime()) -> SKAction {
        guard let file = fileToPlay(cue, now: now) else { return SKAction.wait(forDuration: 0) }
        return SKAction.playSoundFileNamed(file, waitForCompletion: false)
    }

    /// The file to play now, or nil when muted, throttled or missing.
    /// Records the play time when it returns a file.
    func fileToPlay(_ cue: SoundCue, now: TimeInterval) -> String? {
        guard soundEnabled, let file = fileName(for: cue) else { return nil }
        if let last = lastPlayed[cue], now - last < cue.minInterval { return nil }
        lastPlayed[cue] = now
        return file
    }

    // MARK: - Ambience

    /// Camp ambience at full level; the expedition keeps it at 40% until the
    /// P1 amb_expedition_loop ships (1 s fade either way).
    func setAmbience(expedition: Bool) {
        guard musicEnabled, fileExists("amb_camp_loop.m4a") else {
            ambience?.stop()
            return
        }
        if ambience == nil,
           let url = Bundle.main.url(forResource: "amb_camp_loop", withExtension: "m4a"),
           let player = try? AVAudioPlayer(contentsOf: url) {
            player.numberOfLoops = -1
            player.volume = 0
            player.prepareToPlay()
            ambience = player
        }
        guard let ambience else { return }
        if !ambience.isPlaying { ambience.play() }
        ambience.setVolume(expedition ? ambienceVolume * 0.4 : ambienceVolume, fadeDuration: 1)
    }

    func stopAmbience() {
        ambience?.setVolume(0, fadeDuration: 0.3)
    }
}
