import Foundation
import Combine

/// A local record of how a camp's first minutes went, for playtests, plus
/// one-time tips. Nothing leaves the device: the log lives in UserDefaults and
/// a readable copy is written to Documents/first_session.txt.
@MainActor
final class FirstSession {
    private struct Save: Codable {
        var playSeconds: Double = 0
        var startedAtStep = 0
        var firsts: [String: Double] = [:]
        var counts: [String: Int] = [:]
        var exits: [String] = []
        var once: Set<String> = []
    }

    private let defaults: UserDefaults
    private let key = "frostwood.firstSession.v1"
    private var save: Save
    private var sheetWatch: AnyCancellable?
    private var lastSheet: GameHUDModel.Sheet?

    init(startingStep: Int) {
        var store = UserDefaults.standard
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-testCamp") {
            let suite = "camera.whiteout3dtest.sessionFixture"
            store = UserDefaults(suiteName: suite)!
            if !RKGameViewController.restarting && args.contains("-newCamp") {
                store.removePersistentDomain(forName: suite)
            }
        }
        #endif
        defaults = store
        if let data = store.data(forKey: key), let saved = try? JSONDecoder().decode(Save.self, from: data) {
            save = saved
        } else {
            save = Save()
            save.startedAtStep = startingStep
        }
    }

    var playSeconds: Double { save.playSeconds }

    /// Counts active time on screen, including time spent reading sheets.
    func tick(_ dt: TimeInterval) {
        let before = save.playSeconds
        save.playSeconds += min(max(dt, 0), 0.5)
        // Counters and play time are saved every 15 s of play as well.
        if Int(before / 15) != Int(save.playSeconds / 15) { persist() }
    }

    /// Records the first time something happened and counts every repeat.
    func mark(_ event: String) {
        save.counts[event, default: 0] += 1
        guard save.firsts[event] == nil else { return }
        save.firsts[event] = save.playSeconds.rounded()
        persist()
    }

    func count(_ event: String) -> Int { save.counts[event, default: 0] }

    /// True the first time it is asked for a given tip, then never again.
    func once(_ tip: String) -> Bool {
        guard !save.once.contains(tip) else { return false }
        save.once.insert(tip)
        persist()
        return true
    }

    func exit(step: Int) {
        save.exits.append("\(Self.clock(save.playSeconds)) step \(step)")
        if save.exits.count > 30 { save.exits.removeFirst(save.exits.count - 30) }
        persist()
    }

    func watch(_ hud: GameHUDModel) {
        sheetWatch = hud.$sheet.sink { [weak self] sheet in
            MainActor.assumeIsolated {
                guard let self, sheet != self.lastSheet else { return }
                self.lastSheet = sheet
                if let sheet { self.mark("sheet.\(sheet.rawValue)") }
            }
        }
    }

    var report: String {
        var lines = ["Frostwood first-session log · started at step \(save.startedAtStep)",
                     "play time \(Self.clock(save.playSeconds))", ""]
        for (event, time) in save.firsts.sorted(by: { $0.value < $1.value }) {
            let n = save.counts[event, default: 1]
            lines.append("\(Self.clock(time))  \(event)\(n > 1 ? "  ×\(n)" : "")")
        }
        if !save.exits.isEmpty {
            lines.append("")
            lines.append("left the app at: " + save.exits.joined(separator: ", "))
        }
        return lines.joined(separator: "\n")
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(save) { defaults.set(data, forKey: key) }
        let report = self.report
        Task.detached(priority: .utility) {
            guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
            try? report.write(to: dir.appendingPathComponent("first_session.txt"), atomically: true, encoding: .utf8)
        }
    }

    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}
