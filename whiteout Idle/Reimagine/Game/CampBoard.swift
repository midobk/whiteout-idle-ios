import Foundation
import Combine

/// Separate from the campaign save so installing over an older camp keeps its progress.
@MainActor
final class CampBoard: ObservableObject {
    enum Job: String, Codable { case planks, sold, steps, build, fish, meals }

    struct Request: Identifiable {
        let name: String
        let text: String
        let job: Job
        let goal: Int
        let cash: Int
        var id: String { job.rawValue }
    }

    struct Festival {
        let title: String, symbol: String, prize: String, target: String, action: String
        let job: Job, goal: Int, task: String
        static let all = [
            Festival(title: "The Great Blizzard", symbol: "flame.fill", prize: "Ember", target: "🔥",
                     action: "Light the hearths", job: .planks, goal: 24, task: "Cut 24 planks for fuel"),
            Festival(title: "Frozen Fishing Festival", symbol: "fish.fill", prize: "Silverfin", target: "🐠",
                     action: "Catch the golden fish", job: .sold, goal: 20, task: "Sell 20 planks to fund bait"),
            Festival(title: "The Lost Expedition", symbol: "map.fill", prize: "North Star", target: "🧭",
                     action: "Trace the lost scouts", job: .steps, goal: 160, task: "Scout 160 m of trail"),
            Festival(title: "Sled Dog Derby", symbol: "pawprint.fill", prize: "Snowpaw", target: "🐾",
                     action: "Race through the checkpoints", job: .steps, goal: 200, task: "Train for 200 m"),
            Festival(title: "Aurora Festival", symbol: "sparkles", prize: "Polar Light", target: "✨",
                     action: "Gather the starlight", job: .planks, goal: 30, task: "Cut 30 planks for lanterns")
        ]
    }

    private struct Save: Codable {
        var day = 0, round = 0
        var daily = [String: Int](), weekend = [String: Int]()
        var claimed = Set<String>(), prizes = Set<Int>()
        var reputation = 0
        var cleared = false, paid = false
        var records = [String: Double]()
    }

    private let defaults: UserDefaults
    private let key = "frostwood.campboard.v1"
    private let clock: () -> Date
    @Published private var save: Save
    var onReward: ((Int) -> Void)?

    init(defaults: UserDefaults = .standard, clock: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.clock = clock
        save = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Save.self, from: $0) } ?? Save()
        refresh()
    }

    func reset() {
        save = Save()
        refresh()
    }

    private func commit(_ value: Save) {
        save = value
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    // Monday starts rehearsal. Saturday starts a fresh two-day scoring window.
    // Day numbers use local civil dates, so daylight saving doesn't shorten a round.
    func refresh() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let date = clock()
        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 1
        guard day > save.day else { return }
        var next = save
        next.day = day
        next.daily = [:]
        next.claimed = []
        let weekday = (calendar.component(.weekday, from: date) + 5) % 7
        let round = (day - weekday) * 2 + (weekday >= 5 ? 1 : 0)
        if round != next.round {
            next.round = round
            next.weekend = [:]
            next.cleared = false
            next.paid = false
        }
        commit(next)
    }

    var requests: [Request] {
        let shift = save.day % 3
        return [
            Request(name: "Oren", text: ["Cut 6 planks for a roof", "Cut 9 planks for sled runners", "Cut 12 planks for a footbridge"][shift],
                    job: .planks, goal: 6 + shift * 3, cash: 5 + 2 * shift),
            Request(name: "Sela", text: ["Sell 12 planks for provisions", "Sell 6 planks for blankets", "Sell 9 planks for boots"][shift],
                    job: .sold, goal: [12, 6, 9][shift], cash: 8),
            Request(name: "Maren", text: ["Search 60 m for paw prints", "Patrol 80 m around camp", "Scout 40 m for a new trail"][shift],
                    job: .steps, goal: [60, 80, 40][shift], cash: 6)
        ]
    }

    var reputation: Int { save.reputation }
    var decorationCount: Int { save.prizes.count }
    var isWeekend: Bool { save.round % 2 == 1 }
    var round: Int { save.round }
    var index: Int { (round / 2 / 7) % Festival.all.count }
    var festival: Festival { Festival.all[index] }
    var cleared: Bool { save.cleared }
    var paid: Bool { save.paid }
    var best: Double? { save.records[festival.prize] }
    var cash: Int { isWeekend ? 45 : 10 }
    var points: Int { isWeekend ? 50 : 10 }
    func hasPrize(_ id: Int) -> Bool { save.prizes.contains(id) }
    func claimed(_ request: Request) -> Bool { save.claimed.contains(request.id) }
    func progress(_ request: Request) -> Int { min(request.goal, save.daily[request.id, default: 0]) }
    var progress: Int {
        var count = save.weekend[festival.job.rawValue, default: 0]
        if festival.job == .sold { count += 4 * save.weekend["fish", default: 0] }
        if festival.job == .planks { count += 3 * save.weekend["meals", default: 0] }
        return min(count, festival.goal)
    }
    var canClaim: Bool { !paid && cleared && progress == festival.goal }
    var readyCount: Int {
        requests.filter { !claimed($0) && progress($0) == $0.goal }.count + (canClaim ? 1 : 0)
    }

    func record(_ job: Job, _ n: Int = 1) {
        guard n > 0 else { return }
        refresh()
        var next = save
        let id = job.rawValue
        if let task = requests.first(where: { $0.job == job }), progress(task) < task.goal {
            next.daily[id] = min(task.goal, progress(task) + n)
        }
        if progress < festival.goal && (job == festival.job ||
            (job == .fish && festival.job == .sold) || (job == .meals && festival.job == .planks)) {
            next.weekend[id, default: 0] += n
        }
        guard next.daily != save.daily || next.weekend != save.weekend else { return }
        commit(next)
    }

    func claim(_ task: Request) {
        refresh()
        guard let onReward, let current = requests.first(where: { $0.id == task.id }),
              current.text == task.text, !claimed(current), progress(current) == current.goal else { return }
        var next = save
        next.claimed.insert(task.id)
        next.reputation += 10
        commit(next)
        onReward(current.cash)
    }

    func finish(round expected: Int, seconds: Double) {
        refresh()
        guard round == expected, seconds.isFinite, seconds > 0 else { return }
        var next = save
        next.cleared = true
        next.records[festival.prize] = min(best ?? seconds, seconds)
        commit(next)
    }

    func claimFestival() {
        refresh()
        guard let onReward, canClaim else { return }
        var next = save
        next.paid = true
        next.reputation += points
        if isWeekend { next.prizes.insert(index) }
        commit(next)
        onReward(cash)
    }
}
