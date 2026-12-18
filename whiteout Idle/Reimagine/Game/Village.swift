import SwiftUI
import RealityKit

@MainActor
final class Village {
    let board: CampBoard
    let dogs: TrailDogs
    let workshop: WorkshopModel
    var gift: ((String, Int) -> Void)?
    var walked: Float = 0
    private var flags: [Entity] = []
    private let store: UserDefaults
    private let seenKey = "frostwood.village.seenTabs"
    /// Tabs the player has opened at least once.
    private(set) var seenTabs: Set<String>

    init() {
        var store = UserDefaults.standard
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-testCamp") {
            let suite = "camera.whiteout3dtest.villageFixture"
            store = UserDefaults(suiteName: suite)!
            if !RKGameViewController.restarting && ProcessInfo.processInfo.arguments.contains("-newCamp") { store.removePersistentDomain(forName: suite) }
        }
        #endif
        board = CampBoard(defaults: store)
        dogs = TrailDogs(defaults: store)
        workshop = WorkshopModel(defaults: store)
        self.store = store
        seenTabs = Set(store.stringArray(forKey: seenKey) ?? [])
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if !RKGameViewController.restarting && args.contains("-testCamp") && args.contains("-newCamp") && Bundle.main.bundleIdentifier == "camera.whiteout3dtest" {
            dogs.reset()
            board.reset()
            workshop.reset()
            UserDefaults.standard.removeObject(forKey: "frostwood.wildlands.v1")
        }
        #endif
    }

    /// The journal tabs in display order, with the unlock key for each.
    static let tabs: [(name: String, icon: String, unlock: String)] = [
        ("Requests", "list.bullet.clipboard.fill", "requests"), ("Dogs", "pawprint.fill", "dogs"),
        ("Workshop", "hammer.fill", "workshop"), ("Explore", "mountain.2.fill", "explore"),
        ("Legacy", "star.fill", "legacy")
    ]

    func hasUnseenTab(in unlocks: Set<String>) -> Bool {
        Self.tabs.contains { unlocks.contains($0.unlock) && !seenTabs.contains($0.name) }
    }

    /// False until this version first ran on the camp.
    var tracksSeenTabs: Bool { store.object(forKey: seenKey) != nil }

    func startTrackingTabs(alreadySeen: [String]) {
        seenTabs.formUnion(alreadySeen)
        store.set(Array(seenTabs).sorted(), forKey: seenKey)
    }

    func markSeen(_ tab: String) {
        guard seenTabs.insert(tab).inserted else { return }
        store.set(Array(seenTabs).sorted(), forKey: seenKey)
    }

    func decorate(_ camp: RKCamp) {
        let palette: [UIColor] = [.systemTeal, .systemOrange, .systemPink, .systemYellow, .systemIndigo]
        while flags.count < min(palette.count, board.decorationCount) {
            let index = flags.count
            let pole = Entity()
            func add(_ size: V3, _ p: V3, _ color: UIColor) {
                let part = ModelEntity(mesh: .generateBox(size: size, cornerRadius: 0.015),
                                       materials: [SimpleMaterial(color: color, isMetallic: false)])
                part.position = p
                pole.addChild(part)
            }
            add(V3(0.07, 2.2, 0.07), V3(0, 1.1, 0), .brown)
            add(V3(0.68, 0.44, 0.04), V3(0.35, 1.89, 0), palette[index])
            add(V3(0.19, 0.19, 0.06), V3(0.32, 1.89, 0), .white)
            add(V3(0.11, 0.11, 0.11), V3(0, 2.21, 0), .systemYellow)
            camp.place(pole, -2.4 + Float(index) * 1.18, 12.2, yaw: -0.36)
            flags.append(pole)
        }
    }
}

extension RKGame {
    var packLimit: Int { eco.carryCapacity + hud.village.dogs.carryBonus + (eco.retirements > 0 && !eco.trailblazer ? 2 : 0) }

    func connectVillage() {
        let village = hud.village
        village.board.onReward = { [weak self] amount in self?.creditVillage(amount, gift: true) }
        village.workshop.onSale = { [weak self] amount in
            self?.hud.village.dogs.recordDelivery(1)
            self?.creditVillage(amount, gift: true)
        }
        village.gift = { [weak self] kind, n in
            guard let self, n > 0 else { return }
            let v = self.hud.village
            switch kind {
            case "steps": v.board.record(.steps, n)
            case "berries": v.workshop.gather(berries: n)
            case "ore": v.workshop.gather(ore: n)
            case "fish":
                v.workshop.gather(fish: n)
                v.board.record(.fish, n)
            case "rescue":
                if let name = v.dogs.rescue() {
                    self.say("Maren", "\(name) is safe! Visit Dogs to meet your new companion.")
                } else { self.creditVillage(15, gift: true) }
            case "coins": self.creditVillage(n, gift: true)
            default: break
            }
        }
    }

    private func creditVillage(_ amount: Int, gift: Bool = false) {
        guard amount > 0 else { return }
        if gift { eco.grantCash(amount) } else { eco.earn(amount) }
        refreshHud()
    }
}

struct VillageJournal: View {
    let village: Village
    @ObservedObject var board: CampBoard
    @ObservedObject var model: GameHUDModel
    @State private var section = "Requests"
    @State private var exploring = false
    private var tabs: [(name: String, icon: String, unlock: String)] {
        Village.tabs.filter { model.unlocks.contains($0.unlock) }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach(tabs, id: \.name) { tab in
                    Button {
                        village.markSeen(tab.name)
                        model.onLog?("tab.\(tab.name)")
                        if tab.name == "Explore" { exploring = true } else { section = tab.name }
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: tab.icon).font(.system(size: 18, weight: .bold))
                            Text(tab.name).font(.caption.bold()).lineLimit(nil)
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .foregroundStyle(section == tab.name ? Color(hex: 0x0A2234) : .white)
                        .background(section == tab.name ? Color(hex: 0xFFD168) : .white.opacity(0.09),
                                    in: RoundedRectangle(cornerRadius: 15))
                        .overlay(alignment: .topTrailing) {
                            if !village.seenTabs.contains(tab.name) && section != tab.name {
                                Circle().fill(Color(hex: 0xFFD168)).frame(width: 9, height: 9)
                                    .overlay(Circle().strokeBorder(Color(hex: 0x0A2234), lineWidth: 1.5))
                                    .offset(x: -6, y: 6)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("village" + tab.name)
                }
            }.padding(.horizontal, 14).padding(.vertical, 10)
            switch section {
            case "Legacy": LegacyPanel(model: model)
            case "Dogs":
                ScrollView {
                    TrailDogsPanel(dogs: village.dogs, onExplore: model.unlocks.contains("explore") ? {
                        village.markSeen("Explore")
                        model.onLog?("tab.Explore")
                        exploring = true
                    } : nil).padding(16)
                }
            case "Workshop": WorkshopPanel(model: village.workshop)
            default: CampBoardView(board: board)
            }
        }
        .frame(maxWidth: 650, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
        .background(Color(hex: 0x0A2234))
        .onAppear {
            board.refresh()
            if model.openLegacy && model.unlocks.contains("legacy") { section = "Legacy" }
            // Open on the newest tab the player hasn't seen yet.
            else if let fresh = tabs.last(where: { !village.seenTabs.contains($0.name) && $0.name != "Explore" }) {
                section = fresh.name
            }
            village.markSeen(section)
        }
        .fullScreenCover(isPresented: $exploring) {
            WildlandsView(village: village, onReward: { kind, n in village.gift?(kind, n) })
        }
    }
}
