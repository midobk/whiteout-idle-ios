import SwiftUI

struct CampLegacy: Equatable {
    var runs = 0
    var bonus = 0
    var unlocked = false
    var available = false
    var trailblazer = false
}

struct LegacyPanel: View {
    @ObservedObject var model: GameHUDModel
    @State private var fast = false
    @State private var confirming = false
    private var legacy: CampLegacy { model.legacy }
    private let gold = Color(hex: 0xFFD168)
    private let mint = Color(hex: 0x7CEAC1)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label("CAMP \(legacy.runs + 1)  ·  +\(legacy.bonus)% INCOME", systemImage: "mountain.2.fill")
                    .font(.caption.bold()).foregroundStyle(mint)
                Text("Leave a legacy").font(.largeTitle.bold())
                if legacy.runs > 0 {
                    Text(legacy.trailblazer ? "Active perk  ·  15% faster walking" : "Active perk  ·  2 extra pack slots")
                        .foregroundStyle(gold).font(.subheadline.bold())
                }
                Text(legacy.unlocked
                     ? "Keep building here as long as you like, or hand this camp to the crew and start again."
                     : "Complete the first Open Frontier project to trade your camp for a permanent income boost.")
                HStack {
                    Image(systemName: "chart.line.uptrend.xyaxis").font(.title)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("+\(legacy.bonus + 25)% permanent income").font(.headline)
                        Text("Each handover adds 25 percentage points to earnings from sales, hunts and crew work.")
                            .font(.subheadline)
                    }
                }.foregroundStyle(mint).padding().frame(maxWidth: .infinity, alignment: .leading)
                    .background(mint.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                let next = WorkshopModel.Landscape(run: legacy.runs + 1)
                if let recipe = next.recipe {
                    Label("Next camp · " + next.name, systemImage: recipe.icon).font(.headline).foregroundStyle(gold)
                    Text("Produce " + recipe.name.lowercased() + " in the workshop and ship each batch for $\(recipe.price).")
                }
                Text("Choose one perk for the next camp").font(.headline)
                ForEach([false, true], id: \.self) { speed in
                    Button {
                        fast = speed
                    } label: {
                        HStack {
                            Label(speed ? "15% faster walking" : "2 extra pack slots",
                                  systemImage: speed ? "figure.run" : "backpack.fill")
                            Spacer()
                            Image(systemName: speed == fast ? "checkmark.circle.fill" : "circle")
                        }.font(.body.bold()).padding(14)
                            .foregroundStyle(speed == fast ? gold : .white)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                }
                Text("Keep your dogs, requests, collectibles, purchases and earned hunts. Camp buildings, workshops, vehicles, crew, cash, supplies, frontier projects and expeditions reset. Visit valley sites to rebuild them.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                if legacy.available {
                    Button("Hand over camp…") { confirming = true }
                        .buttonStyle(.borderedProminent).controlSize(.large).tint(gold)
                        .foregroundStyle(Color(hex: 0x0A2234)).fontWeight(.bold)
                        .accessibilityIdentifier("retireCamp")
                } else if legacy.unlocked {
                    Text("Return to camp and finish any encounter first.").foregroundStyle(gold)
                }
            }.padding(20).frame(maxWidth: .infinity,alignment: .leading)
        }
        .alert("Start camp \(legacy.runs + 2)?", isPresented: $confirming) {
            Button("Keep playing", role: .cancel) {}
            Button("Hand over and restart", role: .destructive) {
                model.pendingRetirement = fast
                model.sheet = nil
            }
        } message: {
            Text("This permanently resets your camp, workshops, vehicles, crew, cash, inventory and expeditions. Your new camp gets +\(legacy.bonus + 25)% income and \(fast ? "15% faster walking" : "2 extra pack slots"). This cannot be undone.")
        }
    }
}
