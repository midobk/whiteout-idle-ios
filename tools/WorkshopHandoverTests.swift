import Foundation

@main
struct WorkshopHandoverTests {
    @MainActor static func main() {
        let suite = "frostwood.workshop.test.\(UUID())"
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }
        let original = WorkshopModel(defaults: store)
        original.craft(.boards)
        precondition(original.stock(.boards) == 2)
        original.handOver()
        let fresh = WorkshopModel(defaults: store)
        precondition(fresh.assigned == 0 && fresh.trades == 0 && !fresh.hasSnowmobile)
        for good in WorkshopModel.Good.allCases {
            precondition(!fresh.built(good.id) && fresh.stock(good) == 0)
        }
        precondition(!fresh.built("garage") && !fresh.built("merchant"))
        fresh.craft(.wood)
        let restored = WorkshopModel(defaults: store)
        precondition(restored.built("wood") && !restored.built("boards"))
        restored.craft(.boards)
        precondition(restored.built("boards") && restored.stock(.boards) == 2)
        restored.handOver()
        precondition(!WorkshopModel(defaults: store).built("wood"))
        let shop = WorkshopModel(defaults: store)
        shop.leaveOffcuts(11)
        precondition(shop.deliverOffcuts(6) == 6 && shop.offcuts == 5 && shop.stock(.wood) == 6)
        let loaded = WorkshopModel(defaults: store)
        precondition(loaded.deliverOffcuts(6) == 5 && loaded.deliverOffcuts(1) == 0)
        loaded.craft(.boards)
        loaded.craft(.fuel)
        loaded.upgrade(.collector)
        precondition(loaded.level(.collector) == 1 && loaded.stock(.boards) == 0)
        precondition(WorkshopModel.Landscape(run: 4) == .amber)
        var cash = 0
        loaded.onSale = { cash += $0 }
        for run in 1...3 {
            loaded.handOver()
            loaded.landscape = .init(run: run)
            loaded.gather(wood: 18, berries: 12, ore: 8, fish: 6)
            for good in [WorkshopModel.Good.boards,.fuel,.milk,.bread,.smoked,.iron] {
                loaded.craft(good)
            }
            loaded.craft(.fuel, now: Date().addingTimeInterval(6))
            loaded.produceSpecialty()
            precondition(loaded.specialty == 1)
            loaded.shipSpecialty()
            loaded.shipSpecialty()
            precondition(loaded.specialty == 0 && loaded.trades == 1)
        }
        precondition(cash == 39)
        print("Workshop handover tests passed")
    }
}
