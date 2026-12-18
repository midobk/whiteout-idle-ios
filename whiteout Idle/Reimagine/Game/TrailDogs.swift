import SwiftUI
import Combine

@MainActor
final class TrailDogs: ObservableObject {
    struct Breed: Identifiable {
        let id: Int
        let name: String
        let coat: String
        let fur: UInt32
        let harness: UInt32
        let threshold: Int
    }

    static let breeds = [
        Breed(id: 0, name: "Pip", coat: "Silver husky", fur: 0x50617B, harness: 0xF24D39, threshold: 0),
        Breed(id: 1, name: "Maple", coat: "Copper malamute", fur: 0xB0562D, harness: 0x16BCA7, threshold: 60),
        Breed(id: 2, name: "Nova", coat: "Rare • Midnight husky", fur: 0x1E2444, harness: 0xFFBF27, threshold: 240)
    ]

    private struct Pup: Codable {
        var name: String
        var meals = 0
    }

    private struct Save: Codable {
        var pack = [Pup]()
        var lead = 0
        var goods = 0
        var treats = 1
    }

    private let defaults: UserDefaults
    private static let key = "frostwood.sledDogs.v1"
    @Published private var state: Save {
        didSet {
            if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: Self.key) }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let save = try? JSONDecoder().decode(Save.self, from: data),
           save.pack.count <= Self.breeds.count, save.goods >= 0, save.treats >= 0,
           save.pack.allSatisfy({ (0...9).contains($0.meals) }),
           save.lead == 0 || save.pack.indices.contains(save.lead) {
            state = save
        } else {
            state = Save()
        }
    }

    func reset() { state = Save() }
    var count: Int { state.pack.count }
    var carryBonus: Int { count }
    var speedPercent: Int { state.pack.reduce(0) { $0 + 2 * (1 + $1.meals / 3) } }
    var speedMultiplier: Float { 1 + Float(speedPercent) / 100 }
    var lead: Int { state.lead }
    var treats: Int { state.treats }
    var goods: Int { state.goods }

    func recordDelivery(_ amount: Int) {
        guard amount > 0, goods < 1_000_000_000 else { return }
        var next = state
        next.goods += min(1_000_000, amount)
        next.treats += next.goods / 10 - goods / 10
        state = next
    }

    @discardableResult
    func rescue() -> String? {
        guard count < Self.breeds.count else { return nil }
        let name = Self.breeds[count].name
        state.pack.append(Pup(name: name))
        return name
    }

    func name(_ i: Int) -> String { state.pack.indices.contains(i) ? state.pack[i].name : Self.breeds[i].name }
    func meals(_ i: Int) -> Int { state.pack.indices.contains(i) ? state.pack[i].meals : 0 }

    func rename(_ i: Int, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard state.pack.indices.contains(i), !clean.isEmpty else { return }
        state.pack[i].name = String(clean.prefix(16))
    }

    func promote(_ i: Int) {
        guard state.pack.indices.contains(i) else { return }
        state.lead = i
    }

    func feed(_ i: Int) {
        guard state.pack.indices.contains(i), treats > 0, meals(i) < 9 else { return }
        var next = state
        next.treats -= 1
        next.pack[i].meals += 1
        state = next
    }
}

struct TrailDogsPanel: View {
    @ObservedObject var dogs: TrailDogs
    /// Opens Explore, where the first pup waits at the nearest site.
    var onExplore: (() -> Void)?
    @State private var editing = false
    @State private var selected = 0
    @State private var draft = ""
    private let mint = Color(hex: 0x7CEAC1)
    private let honey = Color(hex: 0xFFD168)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack { stats }
                VStack(alignment: .leading) { stats }
            }
            Text("Sell 10 goods for a treat. Every 3 treats raise a dog’s bond and add 2% travel speed.")
                .foregroundStyle(.white.opacity(0.8))
            ForEach(TrailDogs.breeds) { breed in
                card(breed)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.system(.subheadline, design: .rounded, weight: .medium))
        .foregroundStyle(.white)
        .alert("Name your dog", isPresented: $editing) {
            TextField("Name", text: $draft)
            Button("Save") { dogs.rename(selected, to: draft) }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder private var stats: some View {
        Label("\(dogs.treats) treats", systemImage: "fork.knife").foregroundStyle(honey)
        Label("+\(dogs.carryBonus) pack", systemImage: "backpack.fill")
        Label("+\(dogs.speedPercent)% speed", systemImage: "wind").foregroundStyle(mint)
    }

    private func card(_ breed: TrailDogs.Breed) -> some View {
        let i = breed.id
        let owned = i < dogs.count
        let meals = dogs.meals(i)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: owned ? "dog.fill" : "pawprint.fill")
                    .font(.title2)
                    .foregroundStyle(owned ? Color(hex: breed.harness) : .white.opacity(0.5))
                    .frame(width: 44, height: 44)
                    .background(Color(hex: 0x0A2234), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(dogs.name(i)).font(.headline)
                    Text(breed.coat).font(.caption).foregroundStyle(.white.opacity(0.8))
                }
                Spacer(minLength: 0)
                if owned {
                    Button {
                        selected = i
                        draft = dogs.name(i)
                        editing = true
                    } label: {
                        Image(systemName: "pencil").frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel("Rename \(dogs.name(i))")
                }
            }
            if owned {
                HStack {
                    Text("Bond \(meals / 3 + 1) • +\(2 * (meals / 3 + 1))% speed")
                    Spacer()
                    ForEach(0..<3, id: \.self) { n in
                        Image(systemName: meals == 9 || n < meals % 3 ? "heart.fill" : "heart")
                            .foregroundStyle(honey)
                    }
                }
                HStack {
                    if meals < 9 {
                        Button("Feed • 1 treat") { dogs.feed(i) }
                            .buttonStyle(.borderedProminent).tint(honey)
                            .foregroundStyle(Color(hex: 0x0A2234))
                            .disabled(dogs.treats == 0)
                    } else {
                        Text("Best friends").foregroundStyle(honey)
                    }
                    Spacer()
                    if dogs.lead == i {
                        Text("Lead dog").foregroundStyle(mint)
                    } else {
                        Button("Set lead") { dogs.promote(i) }.buttonStyle(.bordered).tint(mint)
                    }
                }
            } else if i == 0 && dogs.count == 0, let onExplore {
                Text("Sela’s map shows a pup stranded past the ridge. It’s the first stop on the trail.")
                Button("Follow Sela’s map", action: onExplore)
                    .buttonStyle(.borderedProminent).tint(mint).foregroundStyle(Color(hex: 0x0A2234))
                    .accessibilityIdentifier("followMap")
            } else if i == dogs.count && dogs.goods >= breed.threshold {
                Text(i == 0 ? "A puppy is sheltering beside the fire." : "A trader spotted fresh paw prints in the snow.")
                Button("Rescue \(breed.name)") { _ = dogs.rescue() }
                    .buttonStyle(.borderedProminent).tint(mint).foregroundStyle(Color(hex: 0x0A2234))
            } else {
                Text("Sell goods to follow the tracks • \(min(dogs.goods, breed.threshold))/\(breed.threshold)")
                ProgressView(value: Double(min(dogs.goods, breed.threshold)), total: Double(max(1, breed.threshold))).tint(mint)
            }
        }
        .padding(14)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
    }
}
