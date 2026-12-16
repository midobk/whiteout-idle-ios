import Foundation
import Combine

/// Workshop stock is offcuts and kitchen surplus, separate from the Chief's pack.
@MainActor
final class WorkshopModel: ObservableObject {
    enum Good: String, CaseIterable, Identifiable {
        case wood, berries, ore, fish, boards, fuel, iron, milk, smoked, food, bread, furniture, tools
        var id: String { rawValue }
        var name: String { self == .food ? "Meals" : rawValue.capitalized }
        var station: (title: String, icon: String, yield: Int, ingredients: [(Good, Int)]) {
            switch self {
            case .wood: return ("Pine grove", "tree.fill", 3, [])
            case .berries: return ("Berry patch", "leaf.fill", 3, [])
            case .ore: return ("Iron mine", "mountain.2.fill", 2, [])
            case .fish: return ("Ice hole", "fish.fill", 2, [])
            case .boards: return ("Sawmill", "square.stack.3d.up.fill", 2, [(.wood, 3)])
            case .fuel: return ("Woodpile", "flame.fill", 3, [(.wood, 2)])
            case .iron: return ("Foundry", "cube.fill", 2, [(.ore, 2), (.fuel, 1)])
            case .milk: return ("Reindeer pen", "drop.fill", 2, [(.berries, 2)])
            case .smoked: return ("Smokehouse", "smoke.fill", 2, [(.fish, 2), (.fuel, 1)])
            case .food: return ("Camp kitchen", "fork.knife", 2, [(.smoked, 1), (.berries, 1)])
            case .bread: return ("Berry bakery", "birthday.cake.fill", 2, [(.milk, 1), (.berries, 1), (.fuel, 1)])
            case .furniture: return ("Joinery", "chair.fill", 1, [(.boards, 2), (.iron, 1)])
            case .tools: return ("Tool shop", "hammer.fill", 1, [(.iron, 2), (.boards, 1)])
            }
        }
    }

    enum Order: String, CaseIterable, Identifiable {
        case repairs = "Pier repairs", heat = "Cabin heating", meals = "Lodge restaurant"
        case expedition = "Trail provisions", furniture = "Furnish a chalet", freight = "Express freight"
        var id: String { rawValue }
        var quote: (cash: Int, cargo: [(Good, Int)]) {
            switch self {
            case .repairs: return (3, [(.boards, 2)])
            case .heat: return (5, [(.fuel, 3), (.milk, 1)])
            case .meals: return (8, [(.food, 2), (.bread, 1)])
            case .expedition: return (12, [(.smoked, 2), (.food, 2), (.fuel, 2)])
            case .furniture: return (15, [(.furniture, 2)])
            case .freight: return (36, [(.furniture, 3), (.bread, 4), (.tools, 1)])
            }
        }
    }

    enum Upgrade: String, CaseIterable, Identifiable {
        case collector = "Cash collector", porter = "Mill porter"
        case crew = "Heated bunkhouse", racks = "Storage racks", speed = "Precision tools", mobile = "Snowmobile"
        var id: String { rawValue }
    }

    private struct Ledger: Codable {
        var bins: [String: Int] = ["wood": 3]
        var next: [String: Date] = [:]
        var crew: Set<String> = ["wood"]
        var ranks: [String: Int] = [:]
        var shift = Date()
        var trades = 0
        // A missing field preserves the established valley in older saves.
        var rebuilt: Set<String>?
        var offcuts: Int?
        var specialty: Int?
    }
    private static let key = "frostwood.workshop.v1"
    private let defaults: UserDefaults
    @Published private var book: Ledger
    @Published private(set) var note = "Turn wood into boards for pier repairs."
    var onSale: ((Int) -> Void)?
    var hasSnowmobile: Bool { level(.mobile) > 0 }
    var speedMultiplier: Float { hasSnowmobile ? 1.18 : 1 }
    var capacity: Int { 24 + level(.racks) * 16 }
    var slots: Int { 2 + level(.crew) }
    var assigned: Int { book.crew.count }
    var trades: Int { book.trades }
    var interval: Int { 30 - 5 * level(.speed) }
    var shiftEnd: Date { book.shift.addingTimeInterval(Double(interval)) }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        book = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Ledger.self, from: $0) } ?? Ledger()
        advance()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(book) { defaults.set(data, forKey: Self.key) }
    }

    @Published var landscape = Landscape.frostwood

    enum Landscape: Int, CaseIterable {
        case frostwood, amber, glacier, lantern
        init(run: Int) {
            self = run == 0 ? .frostwood : Landscape(rawValue: 1 + (run - 1) % 3)!
        }
        var name: String {
            switch self {
            case .frostwood: return "Frostwood"
            case .amber: return "Amber Vale"
            case .glacier: return "Icefjord"
            case .lantern: return "Ember Ridge"
            }
        }
        var recipe: (name: String, icon: String, inputs: [(Good,Int)], price: Int)? {
            switch self {
            case .frostwood: return nil
            case .amber: return ("Berry tarts", "birthday.cake.fill", [(.bread, 1), (.berries, 2)], 9)
            case .glacier: return ("Fisher’s crates", "fish.fill", [(.boards, 2), (.smoked, 1)], 14)
            case .lantern: return ("Storm lamps", "lamp.desk.fill", [(.iron, 1), (.fuel, 2)], 16)
            }
        }
    }

    var specialty: Int { book.specialty ?? 0 }
    func produceSpecialty() {
        guard let recipe = landscape.recipe, specialty < capacity, ready(recipe.inputs) else { return }
        spend(recipe.inputs)
        book.specialty = specialty + 1
        note = "Made one batch. Ship it to the merchant."
        save()
    }

    func shipSpecialty() {
        guard let recipe = landscape.recipe, specialty > 0, let onSale else { return }
        book.specialty = specialty - 1
        book.trades += 1
        build("merchant")
        note = "\(recipe.name) shipped  ·  +$\(recipe.price)"
        save()
        onSale(recipe.price)
    }

    var offcuts: Int { book.offcuts ?? 0 }
    func leaveOffcuts(_ count: Int) {
        guard count > 0, offcuts < capacity else { return }
        book.offcuts = min(capacity, offcuts + count)
        save()
    }

    // The mill owns cargo until drop-off so a relaunch cannot lose or duplicate it.
    func deliverOffcuts(_ count: Int) -> Int {
        let n = min(count, offcuts, capacity - stock(.wood))
        guard n > 0 else { return 0 }
        book.offcuts = offcuts - n
        book.bins[Good.wood.id, default: 0] += n
        build(Good.boards.id)
        save()
        return n
    }

    func handOver() {
        book = Ledger(bins: [:], crew: [], rebuilt: [])
        save()
    }

    func built(_ id: String) -> Bool { book.rebuilt?.contains(id) ?? true }

    func build(_ id: String) {
        guard !built(id) else { return }
        book.rebuilt?.insert(id)
        save()
    }

    func reset() {
        book = Ledger()
        note = "Turn wood into boards for pier repairs."
        save()
    }

    func stock(_ good: Good) -> Int { book.bins[good.id, default: 0] }
    func linked(_ good: Good) -> Bool { book.crew.contains(good.id) }
    func level(_ upgrade: Upgrade) -> Int { book.ranks[upgrade.id, default: 0] }
    func ready(_ inputs: [(Good, Int)]) -> Bool { inputs.allSatisfy { stock($0.0) >= $0.1 } }
    private func spend(_ inputs: [(Good, Int)]) {
        for (good, count) in inputs { book.bins[good.id, default: 0] -= count }
    }

    func gather(wood: Int = 0, food: Int = 0, berries: Int = 0, ore: Int = 0, fish: Int = 0) {
        advance()
        let cargo: [(Good, Int)] = [(.wood, wood), (.food, food), (.berries, berries), (.ore, ore), (.fish, fish)]
        for (good, count) in cargo where count > 0 {
            book.bins[good.id] = min(capacity, stock(good) + min(count, capacity))
        }
        save()
    }

    func canMake(_ good: Good) -> Bool {
        stock(good) + good.station.yield <= capacity && ready(good.station.ingredients)
    }

    private func make(_ good: Good) {
        spend(good.station.ingredients)
        book.bins[good.id, default: 0] += good.station.yield
    }

    /// Simulate complete shifts in supply-chain order, keeping partial shift time.
    func advance(now: Date = Date()) {
        let elapsed = now.timeIntervalSince(book.shift)
        guard elapsed >= Double(interval) else { return }
        let steps = Int(min(elapsed, 8 * 3600) / Double(interval))
        let stations = Good.allCases.filter { linked($0) }
        var batches = 0
        for _ in 0..<steps {
            let before = batches
            for good in stations where canMake(good) {
                make(good)
                batches += 1
            }
            if batches == before { break }
        }
        book.shift = now.addingTimeInterval(-elapsed.truncatingRemainder(dividingBy: Double(interval)))
        if batches > 0 { note = "Crew finished \(batches) \(batches == 1 ? "batch" : "batches")." }
        save()
    }

    func remaining(_ good: Good, now: Date) -> Int {
        max(0, Int(ceil((book.next[good.id] ?? .distantPast).timeIntervalSince(now))))
    }

    func craft(_ good: Good, now: Date = Date()) {
        advance(now: now)
        guard remaining(good, now: now) == 0, canMake(good) else { return }
        build(good.id)
        make(good)
        book.next[good.id] = now.addingTimeInterval(Double(5 - level(.speed)))
        note = "+\(good.station.yield) \(good.name.lowercased()) from the \(good.station.title.lowercased())."
        save()
    }

    func toggle(_ good: Good) {
        advance()
        if linked(good) {
            book.crew.remove(good.id)
            note = "Worker available for a new station."
        } else if assigned < slots {
            build(good.id)
            book.crew.insert(good.id)
            note = "Worker assigned to the \(good.station.title.lowercased())."
        } else {
            note = "Free a worker or upgrade the bunkhouse."
        }
        save()
    }

    func sell(_ order: Order) {
        advance()
        guard let onSale, order != .freight || hasSnowmobile, ready(order.quote.cargo) else { return }
        spend(order.quote.cargo)
        build("merchant")
        book.trades += 1
        note = "\(order.rawValue) delivered  ·  +$\(order.quote.cash)"
        save()
        onSale(order.quote.cash)
    }

    func cost(_ item: Upgrade) -> [(Good, Int)] {
        let rank = level(item)
        switch item {
        case .collector: return rank > 0 ? [] : [(.boards, 2), (.fuel, 2)]
        case .porter: return rank > 0 ? [] : [(.boards, 4), (.iron, 1)]
        case .crew: return rank >= Good.allCases.count - 2 ? [] : [(.boards, 2 + rank), (.fuel, 2), (.food, 1 + rank)]
        case .racks: return rank >= 4 ? [] : [(.boards, 4 + rank), (.iron, 2 + rank)]
        case .speed: return rank >= 3 ? [] : [(.tools, 1 + rank)]
        case .mobile: return hasSnowmobile ? [] : [(.tools, 3), (.iron, 4), (.fuel, 5)]
        }
    }

    func upgrade(_ item: Upgrade) {
        advance()
        let inputs = cost(item)
        guard !inputs.isEmpty, ready(inputs) else { return }
        spend(inputs)
        book.ranks[item.id, default: 0] += 1
        if item == .speed { book.shift = Date() }
        note = "\(item.rawValue) upgraded!"
        save()
    }
}
