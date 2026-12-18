import SwiftUI

struct YardTag: Identifiable, Equatable {
    let site: YardSite
    let point: CGPoint
    var id: YardSite { site }
}

private let spruceInk = Color(hex: 0x0A2234)
private let sun = Color(hex: 0xFFD168)
private let frost = Color(hex: 0x7CEAC1)

struct YardBar: View {
    @ObservedObject var m: GameHUDModel
    var body: some View {
        let yardOpen = m.unlocks.contains("yard") || m.inYard || m.yardTarget != nil
        HStack(spacing: 6) {
            if yardOpen || m.unlocks.contains("explore") {
                Button { m.showValley = true } label: {
                    Label("Valley",systemImage:"map.fill")
                }.foregroundStyle(frost).accessibilityIdentifier("valleyMap")
            }
            if m.inYard || m.yardTarget != nil {
                Button { m.onCamp?() } label: { Label("Camp",systemImage:"arrow.left") }
                    .accessibilityIdentifier("yardCamp")
                Spacer()
                if let destination = m.yardTarget, !m.inYard {
                    Text(destination.title).foregroundStyle(frost)
                } else if m.yardRiding {
                    Button("Park ride") { m.onRide?() }.foregroundStyle(sun)
                }
                if m.nearSite != .garage && m.yardTarget == nil && !m.yardRiding {
                    Button { m.onYard?(.garage) } label: { Label("Garage",systemImage:"snowflake") }
                        .accessibilityIdentifier("yardGarage")
                }
            } else {
                Spacer()
                if !m.bearDistance.isEmpty {
                    Button { m.onWork?(.hunt) } label: {
                        Label(m.bearDistance, systemImage: "pawprint.fill")
                    }.accessibilityLabel("Track bear, \(m.bearDistance) from gate")
                    Spacer()
                }
                if yardOpen {
                    Button { m.onYard?(.make(.boards)) } label: {
                        Label("Workshops  →",systemImage:"hammer.fill")
                    }.foregroundStyle(sun).accessibilityIdentifier("yardEnter")
                }
            }
        }
        .font(.system(size: 13,weight: .heavy,design: .rounded))
        .buttonStyle(YardPill())
        .foregroundStyle(.white)
        .lineLimit(nil).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct YardPill: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8).padding(.vertical, 4).frame(minHeight: 36)
            .background(spruceInk.opacity(configuration.isPressed ? 0.65 : 0.94),in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.3)))
    }
}

struct YardControls: View {
    @ObservedObject var m: GameHUDModel
    @ObservedObject var model: WorkshopModel
    @State private var message = ""
    private func materials(_ items: [(WorkshopModel.Good,Int)]) -> String {
        items.map { "\($0.0.name) \(model.stock($0.0))/\($0.1)" }.joined(separator: "  ·  ")
    }
    private func action(_ title: String, ready: Bool = true, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6).padding(.vertical, 4).frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(ready ? spruceInk : .white.opacity(0.65))
                .background(ready ? sun : Color.white.opacity(0.13),in: RoundedRectangle(cornerRadius:14))
        }.disabled(!ready)
    }

    private func controls<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { content() }
            VStack(spacing: 6) { content() }
        }
    }

    var body: some View {
        VStack(alignment: .leading,spacing: 8) {
            if let dest = m.yardTarget {
                Label("\(dest.title)  ·  \(m.trailDistance) m",systemImage:dest.icon).foregroundStyle(frost)
            } else if let site = m.nearSite {
                switch site {
                case .make(let good):
                    let recipe = good.station
                    HStack {
                        Text(recipe.title).foregroundStyle(sun)
                        Spacer()
                        Text("\(good.name)  \(model.stock(good))/\(model.capacity)")
                    }
                    if !recipe.ingredients.isEmpty { Text(materials(recipe.ingredients)).foregroundStyle(frost) }
                    controls {
                        TimelineView(.periodic(from:.now,by:1)) { context in
                            let wait = model.remaining(good,now:context.date)
                            let full = model.stock(good) + recipe.yield > model.capacity
                            let title = full ? "Store full" : wait > 0 ? "Ready in \(wait)s" : "+\(recipe.yield) \(good.name)"
                            action(title,ready:wait == 0 && model.canMake(good)) { m.onYardUse?(site) }
                        }
                        Button(model.linked(good) ? "Release worker" : "Assign worker") {
                            model.toggle(good)
                            message = model.note
                        }.padding(.horizontal,8).frame(minHeight:42).foregroundStyle(frost)
                    }
                    if !message.isEmpty { Text(message).font(.caption) }
                case .merchant:
                    let order = m.yardOrder
                    let quote = order.quote
                    controls {
                        Button {
                            let all = WorkshopModel.Order.allCases
                            m.yardOrder = all[((all.firstIndex(of: order) ?? 0)+1)%all.count]
                        } label: { Label(order.rawValue,systemImage:"arrow.triangle.2.circlepath").foregroundStyle(frost) }
                        let locked = order == .freight && !model.hasSnowmobile
                        action(locked ? "Need motor" : "Sell +$\(quote.cash)", ready: !locked && model.ready(quote.cargo)) { m.onYardUse?(site) }
                    }
                    Text(materials(quote.cargo))
                case .garage:
                    let price = model.cost(.mobile)
                    controls {
                        action(m.yardRiding ? "Park ride" : model.hasSnowmobile ? "Ride snowmobile" : "Ride kick sled") { m.onRide?() }
                        if !model.hasSnowmobile {
                            action("Build snowmobile",ready:model.ready(price)) { model.upgrade(.mobile) }
                        }
                    }
                    Text(model.hasSnowmobile ? "Snowmobile ready  ·  Express freight unlocked" : materials(price)).foregroundStyle(frost)
                }
            } else {
                HStack {
                    Label(m.valleyArea,systemImage:"mountain.2.fill").foregroundStyle(frost)
                    Spacer()
                    Button("Choose a stop") { m.showValley = true }.foregroundStyle(sun)
                }.frame(minHeight:32)
            }
        }
        .onChange(of:m.nearSite) { _,_ in message = "" }
        .font(.system(size:14,weight:.bold,design:.rounded))
        .lineLimit(nil).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true).buttonStyle(.plain)
        .padding(12).foregroundStyle(.white)
        .background(spruceInk.opacity(0.95),in:RoundedRectangle(cornerRadius:22))
        .overlay(RoundedRectangle(cornerRadius:22).strokeBorder(.white.opacity(0.22)))
    }
}
