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
    @State private var section = 0
    @State private var exploring = false
    private let tabs = [("Requests", "list.bullet.clipboard.fill"), ("Dogs", "pawprint.fill"),
                        ("Workshop", "hammer.fill"), ("Explore", "mountain.2.fill"), ("Legacy", "star.fill")]
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach(tabs.indices, id: \.self) { i in
                    Button {
                        if i == 3 { exploring = true } else { section = i }
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: tabs[i].1).font(.system(size: 18, weight: .bold))
                            Text(tabs[i].0).font(.caption.bold()).lineLimit(nil)
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .foregroundStyle(section == i ? Color(hex: 0x0A2234) : .white)
                        .background(section == i ? Color(hex: 0xFFD168) : .white.opacity(0.09),
                                    in: RoundedRectangle(cornerRadius: 15))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("village" + tabs[i].0)
                }
            }.padding(.horizontal, 14).padding(.vertical, 10)
            switch section {
            case 4: LegacyPanel(model: model)
            case 1: ScrollView { TrailDogsPanel(dogs: village.dogs).padding(16) }
            case 2: WorkshopPanel(model: village.workshop)
            default: CampBoardView(board: board)
            }
        }
        .frame(maxWidth: 650, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
        .background(Color(hex: 0x0A2234))
        .onAppear { board.refresh(); if model.openLegacy { section = 4 } }
        .fullScreenCover(isPresented: $exploring) {
            WildlandsView(village: village, onReward: { kind, n in village.gift?(kind, n) })
        }
    }
}
