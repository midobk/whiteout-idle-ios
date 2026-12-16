// Original synthesized effects and two layered scores for the RealityKit camp.
import AVFoundation

@MainActor
final class RKSound {
    static let shared = RKSound()

    enum Cue: String {
        case delivery, fireWhoosh, upgrade
        case horn = "sfx_hunting_horn"
        case chop = "sfx_chop"
        case step = "sfx_step_snow"
        case falling = "sfx_tree_fall"
        case growl = "sfx_bear_growl"
        case cook = "sfx_cook_sizzle"
        case serve = "sfx_serve"
        case gate = "sfx_gate_travel"
        case cache = "sfx_cache_open"
        case cleared = "sfx_region_secured"
    }

    var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "reimagine.sound")
            if !enabled { pauseAll() }
            mix()
        }
    }
    var music: Bool {
        didSet {
            UserDefaults.standard.set(music, forKey: "reimagine.music")
            mix()
        }
    }

    private var players: [String: AVAudioPlayer] = [:]
    private var last: [Cue: TimeInterval] = [:]
    private var variation: [Cue: Int] = [:]
    private var loops: [String: AVAudioPlayer] = [:]
    private var active = false
    private var onTrail = false
    private var crossfade: Task<Void, Never>?

    private init() {
        let defaults = UserDefaults.standard
        enabled = defaults.object(forKey: "reimagine.sound") as? Bool ?? true
        music = defaults.object(forKey: "reimagine.music") as? Bool ?? true
        // Ambient respects silent mode and lets the player's own audio continue.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
    }

    func resume(onTrail: Bool) {
        self.onTrail = onTrail
        active = true
        try? AVAudioSession.sharedInstance().setActive(true)
        mix()
    }

    func suspend() {
        active = false
        pauseAll()
    }

    private func pauseAll() {
        crossfade?.cancel()
        for p in players.values { p.stop() }
        for p in loops.values { p.pause() }
    }

    private func mix() {
        guard enabled, active else { return }
        crossfade?.cancel()
        let place = onTrail ? "expedition" : "camp"
        var levels: [String: Float] = ["amb_\(place)_loop": 0.20]
        if music && !AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint {
            levels["mus_\(place)_loop"] = 0.17
        }

        for (key, volume) in levels {
            if loops[key] == nil,
               let url = Bundle.main.url(forResource: key, withExtension: "m4a"),
               let p = try? AVAudioPlayer(contentsOf: url) {
                loops[key] = p
                p.numberOfLoops = -1
            }
            guard let player = loops[key] else { continue }
            if !player.isPlaying {
                player.volume = 0
                player.play()
            }
            player.setVolume(volume, fadeDuration: 1.2)
        }
        let fading = loops.values.filter { player in
            guard let key = player.url?.deletingPathExtension().lastPathComponent else { return false }
            return player.isPlaying && levels[key] == nil
        }
        guard !fading.isEmpty else { return }
        for player in fading { player.setVolume(0, fadeDuration: 0.7) }
        crossfade = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(750)) } catch { return }
            for player in fading { player.pause() }
        }
    }

    func play(_ cue: Cue, volume: Float = 0.45, gap: TimeInterval = 0.08) {
        guard enabled, active else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let t = last[cue], now - t < gap { return }
        last[cue] = now
        var name = cue.rawValue
        if cue == .chop || cue == .step {
            let next = (variation[cue] ?? 0) % 3 + 1
            variation[cue] = next
            name += "_0\(next)"
        }
        if players[name] == nil, let url = Bundle.main.url(forResource: name, withExtension: "wav") {
            players[name] = try? AVAudioPlayer(contentsOf: url)
        }
        guard let player = players[name] else { return }
        player.volume = volume
        player.currentTime = 0
        player.play()
    }
}
