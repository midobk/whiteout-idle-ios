import SwiftUI
import Combine

struct WorkshopPanel: View {
    @ObservedObject var model: WorkshopModel
    @State private var page = 0
    @State private var now = Date()
    private let pulse = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let ink = Color(red: 0.04, green: 0.13, blue: 0.20)
    private let gold = Color(red: 1, green: 0.82, blue: 0.41)
    private let mint = Color(red: 0.49, green: 0.92, blue: 0.76)

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("\(model.assigned)/\(model.slots) crew", systemImage: "person.2.fill")
                Spacer()
                Label("Shift in \(max(0, Int(ceil(model.shiftEnd.timeIntervalSince(now)))))s", systemImage: "clock")
            }
            .font(.subheadline.bold()).foregroundStyle(mint).monospacedDigit()
            Picker("Workshop", selection: $page) {
                Text("Produce").tag(0)
                Text("Merchant").tag(1)
                Text("Upgrades").tag(2)
            }.pickerStyle(.segmented)
            Text(model.note).font(.footnote.bold()).foregroundStyle(gold)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("workshopStatus")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 9) {
                    if let recipe = model.landscape.recipe, page != 2 {
                        VStack(alignment: .leading, spacing: 7) {
                            Label(model.landscape.name + "  ·  " + recipe.name, systemImage: recipe.icon)
                                .font(.headline).foregroundStyle(gold)
                            supplies(recipe.inputs)
                            HStack {
                                Text("In stock  \(model.specialty)").font(.caption.bold())
                                Spacer()
                                action("Make", enabled: model.ready(recipe.inputs) && model.specialty < model.capacity) {
                                    model.produceSpecialty()
                                }
                                action("Ship $\(recipe.price)", enabled: model.specialty > 0) { model.shipSpecialty() }
                            }
                        }.padding(12).background(mint.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                    }
                    switch page {
                    case 0:
                        guide("Chopping and cooking send surplus here. Tap a person to assign or release a worker. Crew run for up to 8 hours away, until bins fill or supplies run out.")
                        ForEach(WorkshopModel.Good.allCases) { good in
                            station(good)
                        }
                    case 1:
                        guide("\(model.trades) deliveries completed. Ship workshop goods for camp cash. Each ingredient shows stock / needed.")
                        ForEach(WorkshopModel.Order.allCases) { order in
                            trade(order)
                        }
                    default:
                        guide("Hire camp staff and improve workshops for this camp. Each ingredient shows stock / needed.")
                        ForEach(WorkshopModel.Upgrade.allCases) { item in
                            upgrade(item)
                        }
                    }
                }.padding(.bottom, 22)
            }.id(page)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .fontDesign(.rounded)
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .frame(maxWidth: 560)
        .onAppear { now = Date(); model.advance(now: now) }
        .onReceive(pulse) { now = $0; model.advance(now: $0) }
        .sensoryFeedback(.success, trigger: model.trades)
    }

    private func guide(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.white.opacity(0.8))
            .fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
    }

    private func supplies(_ inputs: [(WorkshopModel.Good, Int)]) -> some View {
        inputs.map { good, count in
            Text("\(good.name) \(model.stock(good))/\(count)")
                .foregroundColor(model.stock(good) >= count ? mint : gold)
        }.reduce(Text("")) { partial, next in partial + next + Text("   ") }
            .font(.caption.bold()).fixedSize(horizontal: false, vertical: true)
    }

    private func action(_ title: String, enabled: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).font(.subheadline.bold())
                .foregroundStyle(enabled ? ink : Color.white.opacity(0.75))
                .padding(.horizontal, 14).frame(minWidth: 78, minHeight: 44)
                .background(enabled ? gold : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
        }.disabled(!enabled)
    }

    private func station(_ good: WorkshopModel.Good) -> some View {
        let spec = good.station
        let wait = model.remaining(good, now: now)
        let full = model.stock(good) + spec.yield > model.capacity
        let assigned = model.linked(good)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: spec.icon).foregroundStyle(mint).frame(width: 26)
                VStack(alignment: .leading, spacing: 4) {
                    Text(spec.title).font(.subheadline.bold())
                    Text("\(good.name)  \(model.stock(good))/\(model.capacity)").font(.caption).monospacedDigit()
                }
                Spacer(minLength: 0)
                Button { model.toggle(good) } label: {
                    Image(systemName: assigned ? "person.fill.checkmark" : "person.badge.plus")
                        .foregroundStyle(assigned ? ink : mint)
                        .frame(width: 44, height: 44)
                        .background(assigned ? mint : mint.opacity(0.1), in: Circle())
                }
                .accessibilityLabel("\(assigned ? "Release" : "Assign") worker at \(spec.title)")
                action(full ? "Full" : wait > 0 ? "\(wait)s" : "+\(spec.yield)", enabled: wait == 0 && model.canMake(good)) {
                    now = Date()
                    model.craft(good, now: now)
                }.accessibilityIdentifier("make-\(good.id)")
            }
            if !spec.ingredients.isEmpty { supplies(spec.ingredients) }
        }.padding(12).background(ink.opacity(0.55), in: RoundedRectangle(cornerRadius: 18))
    }

    private func trade(_ order: WorkshopModel.Order) -> some View {
        let locked = order == .freight && !model.hasSnowmobile
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(order.rawValue).font(.headline)
                Spacer()
                action("Sell $\(order.quote.cash)", enabled: !locked && model.ready(order.quote.cargo)) {
                    model.sell(order)
                }.accessibilityIdentifier("sell-\(order.id)")
            }
            supplies(order.quote.cargo)
            if locked { guide("Build the snowmobile to unlock this route.") }
        }.padding(14).background(ink.opacity(0.55), in: RoundedRectangle(cornerRadius: 18))
    }

    private func detail(_ item: WorkshopModel.Upgrade) -> String {
        switch item {
        case .collector: return "Walks between the market and meal counter to bank cash while you play."
        case .porter: return "Carries mill offcuts to the sawmill as workshop wood. Waiting at the mill · \(model.offcuts)"
        case .crew: return "One extra worker per level. Current team of \(model.slots)."
        case .racks: return "Add 16 spaces to each bin. Current capacity \(model.capacity)."
        case .speed: return "Cut 5s off crew shifts and 1s off manual cooldowns per level."
        case .mobile: return "Move 18% faster and unlock express freight."
        }
    }

    private func upgrade(_ item: WorkshopModel.Upgrade) -> some View {
        let cost = model.cost(item)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.rawValue).font(.headline)
                Spacer()
                let hire = item == .collector || item == .porter
                action(hire ? (cost.isEmpty ? "Hired" : "Hire") : (cost.isEmpty ? "Built" : model.level(item) == 0 ? "Build" : "Upgrade"),
                       enabled: !cost.isEmpty && model.ready(cost)) { model.upgrade(item) }
            }
            guide(detail(item))
            if !cost.isEmpty { supplies(cost) }
        }.padding(14).background(ink.opacity(0.55), in: RoundedRectangle(cornerRadius: 18))
    }
}
