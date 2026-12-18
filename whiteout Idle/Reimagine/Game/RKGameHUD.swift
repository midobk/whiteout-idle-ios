//
//  RKGameHUD.swift
//  whiteout Idle
//
//  In-world guidance, work orders and the camp project. Touches between
//  controls are forwarded to the joystick and the 3D scene.
//

import SwiftUI
import Combine

/// What the HUD shows. The game writes it; nothing here knows the game.
@MainActor
final class GameHUDModel: ObservableObject {
    struct Project: Equatable {
        var title: String
        var paid: Int
        var available: Int
        var price: Int
        var ready: Bool
        /// Set while a paid project is being raised over real time.
        var building: Building?
    }
    struct Building: Equatable {
        var ends: Date
        var total: TimeInterval
        var freeRush: Bool
    }
    struct Stock: Equatable {
        let title: String
        let value: String
        let icon: String

        init(_ title: String, _ value: String, _ icon: String) {
            self.title = title
            self.value = value
            self.icon = icon
        }
    }
    struct Dialogue: Equatable { var name: String; var line: String }
    struct Clash: Equatable {
        var point: CGPoint
        var health: Float
        var charge: Float?
        /// A slow teaching charge: label the meter and pulse Dodge.
        var teach = false
    }
    struct Popup: Identifiable, Equatable {
        let id = UUID()
        var text: String
        var point: CGPoint
        var gain: Bool
    }
    enum Sheet: String, Identifiable {
        case bag, help, sled, mill, horn, village
        var id: String { rawValue }
    }

    @Published var balance = CampBalance()
    var cash: String { CampMoney.exact(balance) }
    @Published var legacy = CampLegacy()
    var pendingRetirement: Bool?
    var onRetire: ((Bool) -> Void)?
    var openLegacy = false
    @Published var chapter = "Frostwood"
    @Published var objective = ""
    @Published var project: Project?
    @Published var orders: [RKGame.Work] = []
    @Published var work: RKGame.Work = .chop
    @Published var load = ""
    @Published var hint: CGPoint?
    @Published var dialogue: Dialogue?
    @Published var badge = ""
    @Published var lastPowerChop = ""
    @Published var health = ""
    @Published var pack: [Stock] = []
    @Published var plankSale: String?
    @Published var stashLabel: String?
    @Published var clash: Clash?
    @Published var popups: [Popup] = []
    @Published var flash = false
    @Published var sheet: Sheet?
    @Published var soundOn = true
    @Published var musicOn = true
    @Published var rewards = CampRewardsUI()
    /// Menus and bars opened so far (see RKGame.campUnlocks).
    @Published var unlocks: Set<String> = []
    /// Draws attention to the main work button for a one-time tip.
    @Published var pulseWork = false
    /// Records a first-session event from a view (FirstSession).
    var onLog: ((String) -> Void)?
    /// Oren's away forecast toward the current build, once he's hired.
    @Published var millForecast: String?
    /// Shows the one-time offer of Oren's reminder.
    @Published var askReminder = false
    var onReminder: ((Bool) -> Void)?

    /// The floating joystick: the HUD draws it, the game reads its vector.
    @Published var valleyArea = "Pine Hollow"
    @Published var trailDistance = 0
    var mapPosition: V2 = .zero
    @Published var showValley = false
    @Published var inYard = false
    @Published var bearDistance = ""
    @Published var nearSite: YardSite?
    @Published var yardTarget: YardSite?
    @Published var siteTags: [YardTag] = []
    @Published var yardRiding = false
    @Published var yardOrder = WorkshopModel.Order.repairs
    var onYard: ((YardSite) -> Void)?
    var onYardUse: ((YardSite) -> Void)?
    var onRide: (() -> Void)?
    var onCamp: (() -> Void)?
    let village = Village()
    @Published var villageBadge = ""
    let stick = JoystickModel()

    var onWork: ((RKGame.Work) -> Void)?
    var onTap: ((CGPoint) -> Void)?
    var onSound: ((Bool) -> Void)?
    var onMusic: ((Bool) -> Void)?
    var onSellPack: (() -> Void)?
    var onStash: (() -> Void)?
    var onReward: ((CampRewardAction) -> Void)?
}

private let ink = Color(hex: 0x0A2234)
private let spruce = Color(hex: 0x164657)
private let sky = Color(hex: 0xB9E9F4)
private let honey = Color(hex: 0xFFD168)
private let mint = Color(hex: 0x7CEAC1)

/// Behind the controls only. No blur over the game, even on older devices.
private struct Enamel: View {
    var radius: CGFloat = 22

    var body: some View {
        let plate = RoundedRectangle(cornerRadius: radius, style: .continuous)
        plate.fill(LinearGradient(colors: [spruce, ink], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(plate.strokeBorder(
                LinearGradient(colors: [sky.opacity(0.58), sky.opacity(0.13)],
                               startPoint: .top, endPoint: .bottom), lineWidth: 1.25))
            .shadow(color: ink.opacity(0.26), radius: 5, y: 3)
    }
}

struct GameHUD: View {
    @ObservedObject var m: GameHUDModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("reimagine.muteHaptics") private var muteHaptics = false

    @State private var completed: String?
    @State private var gain: CampBalance?
    @State private var gainEvent = 0
    @State private var showingOrders = false

    var body: some View {
        GeometryReader { geo in
            // Taps, stick and projected positions use window coordinates.
            let origin = geo.frame(in: .global).origin
            ZStack {
                JoystickTouchView(model: m.stick) { p in m.onTap?(p) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                RadialGradient(colors: [.clear, ink.opacity(0.28)], center: .center,
                               startRadius: geo.size.width * 0.44, endRadius: max(geo.size.height * 0.6, 300))
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                if !reduceMotion { FlashView(on: m.flash) }

                ForEach(m.siteTags.filter {
                    $0.point.x - origin.x >= 53 && $0.point.x - origin.x <= geo.size.width - 53
                }) { tag in
                    Button { m.onYard?(tag.site) } label: {
                        Label(tag.site.title, systemImage: tag.site.icon)
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal,7).frame(maxWidth: 106,minHeight: 28)
                            .foregroundStyle(m.nearSite == tag.site ? ink : .white)
                            .background(m.nearSite == tag.site ? honey : ink.opacity(0.88), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .position(x: tag.point.x-origin.x,y: tag.point.y-origin.y)
                }
                if !m.inYard, let hint = m.hint,
                   hint.x - origin.x > 24, hint.x - origin.x < geo.size.width - 24,
                   hint.y - origin.y > 115, hint.y - origin.y < geo.size.height - 151 {
                    pineHint.position(x: hint.x - origin.x, y: hint.y - origin.y)
                }
                if let clash = m.clash {
                    let x = clash.point.x - origin.x
                    let y = clash.point.y - origin.y
                    if x >= 0, x <= geo.size.width, y >= 0, y <= geo.size.height {
                        BearMeter(clash: clash)
                            .position(x: max(49, min(x, geo.size.width - 49)),
                                      y: max(69, min(y, geo.size.height - 160)))
                            .allowsHitTesting(false)
                    }
                }
                ForEach(m.popups) { p in
                    PopupView(p: p)
                        .position(x: p.point.x - origin.x, y: p.point.y - origin.y)
                        .allowsHitTesting(false)
                }

                VStack(spacing: 8) {
                    topBar
                    if m.inYard || m.yardTarget != nil || (m.rewards.inCamp && m.clash == nil
                        && (m.unlocks.contains("yard") || m.unlocks.contains("explore") || !m.bearDistance.isEmpty)) {
                        YardBar(m: m)
                    }
                    if !m.inYard && m.yardTarget == nil { campMail }
                    if let d = m.dialogue {
                        dialogue(d).onTapGesture { m.dialogue = nil }
                    }
                    if m.askReminder && m.sheet == nil && m.clash == nil { reminderOffer }
                    Spacer(minLength: 0)
                    if let completed {
                        Label(completed, systemImage: "checkmark.seal.fill")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(ink)
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .background(honey.gradient, in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(0.65), lineWidth: 1.5))
                            .shadow(color: ink.opacity(0.24), radius: 5, y: 3)
                            .allowsHitTesting(false)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.84).combined(with: .opacity))
                    }
                    if m.inYard {
                        YardControls(m: m, model: m.village.workshop)
                    } else { project(m.project) }
                }
                .frame(maxWidth: 490)
                .padding(.horizontal, geo.size.width < 380 ? 10 : 15)
                .padding(.top, 5)
                .padding(.bottom, 8)

                JoystickView(m: m.stick, spaceOrigin: origin)
            }
            .allowsHitTesting(!showingOrders)
            .accessibilityHidden(showingOrders)
            .overlay(alignment: .bottom) {
                if showingOrders {
                    // Consume outside touches so closing the menu never issues a walk order.
                    Color.black.opacity(0.12).ignoresSafeArea()
                        .onTapGesture { showingOrders = false }
                        .accessibilityHidden(true)
                    CampOrders(m: m) { showingOrders = false }
                        .frame(maxWidth: 490, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.horizontal, geo.size.width < 380 ? 10 : 15)
                        .padding(.bottom, 76)
                        .padding(.top, 12)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.93, anchor: .bottomLeading).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: showingOrders)
            .onChange(of: canShowOrders) { _, available in
                if !available { showingOrders = false }
            }
            .onChange(of: m.clash != nil) { _, fighting in
                if fighting { showingOrders = false }
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: m.project?.title) { previous, next in
            // Entering or leaving an expedition changes the panel, not the project.
            guard let previous, next != nil else { completed = nil; return }
            withAnimation(reduceMotion ? nil : .snappy) { completed = milestone(previous) }
        }
        .task(id: completed) {
            guard completed != nil else { return }
            do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
            withAnimation(.easeOut(duration: 0.3)) { completed = nil }
        }
        .sheet(isPresented: $m.showValley) {
            ValleyMap(chief: m.mapPosition) { destination in
                m.showValley = false
                m.onYard?(destination)
            }.presentationDetents([.large])
        }
        .sheet(item: $m.sheet, onDismiss: {
            m.openLegacy = false
            if let fast = m.pendingRetirement {
                m.pendingRetirement = nil
                m.onRetire?(fast)
            }
        }) { which in sheet(which) }
    }

    private var topBar: some View {
        HStack(spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: "dollarsign")
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hex: 0x945006))
                    .frame(width: 27, height: 27)
                    .background(LinearGradient(colors: [Color(hex: 0xFFEC8E), Color(hex: 0xFFAC31)],
                                               startPoint: .top, endPoint: .bottom), in: Circle())
                    .overlay(Circle().strokeBorder(Color(hex: 0xFFF2B0), lineWidth: 2))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(CampMoney.compact(m.balance))
                            .font(.system(size: 19, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.32), value: m.balance)
                            .accessibilityIdentifier("cash")
                            .accessibilityValue(m.cash)
                        if let gain {
                            Text("+" + CampMoney.compact(gain))
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(mint)
                                .contentTransition(.numericText())
                                .transition(reduceMotion ? .opacity : .offset(y: 6).combined(with: .opacity))
                                .accessibilityHidden(true)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    chapter
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .frame(minHeight: 48)
            .background(Enamel())
            .onTapGesture {
                guard m.unlocks.contains("legacy") else { return }
                m.openLegacy = true
                m.sheet = .village
            }
            .accessibilityHint(m.unlocks.contains("legacy") ? "Show camp legacy" : "")
            .onChange(of: m.balance) { old, new in
                gainEvent += 1
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                    gain = new.subtracting(old)
                }
            }
            .task(id: gainEvent) {
                guard gain != nil else { return }
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { gain = nil }
            }
            if m.unlocks.contains("village") {
                circle("map.fill", id: "village", badge: m.villageBadge) { m.sheet = .village }
                    .accessibilityLabel("Village")
                    .transition(.scale.combined(with: .opacity))
            }
            circle("backpack.fill", id: "bag", badge: m.badge) { m.sheet = .bag }
            circle("gearshape.fill", id: "gear") { m.sheet = .help }
        }
        .foregroundStyle(.white)
    }

    private var chapter: some View {
        Text((m.legacy.unlocked ? "★ " : "") + m.chapter)
            .foregroundStyle(m.legacy.unlocked ? honey : sky)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("chapter")
    }

    @ViewBuilder
    private var campMail: some View {
        if let camp = m.rewards.camp, m.rewards.inCamp, m.clash == nil,
           !camp.orenSignEarned || camp.offlineReceipt != nil {
            HStack(spacing: 7) {
                if !camp.orenSignEarned {
                    mailButton(camp.sledClaimed ? "Oren’s trail" : "Sela’s sled",
                               detail: sledSummary(camp), icon: camp.sledClaimed ? "map.fill" : "snowflake",
                               tint: camp.sledIsReady ? mint : honey, sheet: .sled, id: "campSled")
                }
                if let receipt = camp.offlineReceipt {
                    mailButton("Mill receipt", detail: "$\(receipt.cash) credited", icon: "doc.text.fill",
                               tint: mint, sheet: .mill, id: "millReceipt")
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func sledSummary(_ camp: CampRewardsStatus) -> String {
        if camp.sledClaimed {
            return "\(1 + (camp.orenHuntCompleted ? 1 : 0) + (camp.orenMealsServed >= 3 ? 1 : 0))/3 landmarks"
        }
        if camp.sledIsReady { return "Ready to open" }
        guard let readyAt = camp.sledReadyAt else { return "Out scouting" }
        return "Back \(readyAt.formatted(date: .omitted, time: .shortened))"
    }

    private func mailButton(_ title: String, detail: String, icon: String, tint: Color,
                            sheet: GameHUDModel.Sheet, id: String) -> some View {
        Button { m.sheet = sheet } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 26, height: 26)
                    .background(tint.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(detail).font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(tint)
                }
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 10).padding(.vertical, 4)
            .frame(minHeight: 44)
            .background(Enamel(radius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
        .accessibilityIdentifier(id)
    }

    private func circle(_ icon: String, id: String, badge: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .frame(width: 44, height: 44)
                .background(Enamel())
                .overlay(alignment: .topTrailing) {
                    if !badge.isEmpty {
                        Text(badge)
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(ink)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(honey, in: Capsule())
                            .offset(x: 4, y: -3)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityValue(id == "bag" ? m.lastPowerChop : "")
        .accessibilityLabel(id == "gear" ? "Settings and help" : badge.isEmpty ? "Pack" : "Pack, \(badge) carried")
    }

    private func dialogue(_ d: GameHUDModel.Dialogue) -> some View {
        HStack(spacing: 10) {
            CampPortrait(name: d.name)
            VStack(alignment: .leading, spacing: 2) {
                Text(d.name.uppercased())
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(honey)
                    .accessibilityIdentifier("speaker")
                Text(d.line)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("line")
            }
        }
        .padding(.leading, 9).padding(.trailing, 14).padding(.vertical, 8)
        .background(Enamel(radius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Dismiss") { m.dialogue = nil }
    }

    /// Asked once, after the first sled: an in-game card before any system prompt.
    private var reminderOffer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                CampPortrait(name: "Oren")
                VStack(alignment: .leading, spacing: 2) {
                    Text("OREN").font(.system(size: 11, weight: .black, design: .rounded)).tracking(1.2)
                        .foregroundStyle(honey)
                    Text("Want word when the mill has paid for your next build? One notification per trip away, never more.")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                RewardButton(title: "Not now", icon: "xmark", id: "reminderNo", emphasis: false) {
                    m.onReminder?(false)
                }
                RewardButton(title: "Remind me", icon: "bell.fill", id: "reminderYes", color: mint) {
                    m.onReminder?(true)
                }
            }
        }
        .padding(12)
        .background(Enamel(radius: 18))
        .accessibilityElement(children: .contain)
    }

    private var pineHint: some View {
        Button { m.onWork?(.chop) } label: {
            VStack(spacing: -4) {
                Image(systemName: "tree.fill")
                    .font(.system(size: 18, weight: .heavy))
                    .frame(width: 34, height: 34)
                    .background(honey.gradient, in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                Image(systemName: "arrowtriangle.down.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(honey)
            }
            .foregroundStyle(ink)
            .shadow(color: ink.opacity(0.45), radius: 3, y: 2)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pineHint")
        .accessibilityLabel("Chop marked pine")
    }

    private func milestone(_ title: String) -> String {
        switch title {
        case "FIRE PIT": return "First fire lit"
        case "HUNT BEARS": return "Timberline open"
        case "SERVE MEALS": return "Cookhouse open"
        case "HIRE LUMBERJACK": return "New lumberjack on the team"
        case "EXPAND CAMP": return "Camp expanded"
        case "BIGGER PACK": return "Pack upgraded"
        case "GRAND CABIN": return "Grand Cabin built"
        case "HIRE SERVER": return "Maren is serving meals"
        case "HIRE COOK", "HIRE RUNNER": return "Sela is cooking"
        default: return "\(title.capitalized) complete"
        }
    }

    private func buildTitle(_ title: String) -> String {
        switch title {
        case "HUNT BEARS": return "Unlock hunting"
        case "SERVE MEALS": return "Build cookhouse"
        case "FIRE PIT", "GRAND CABIN": return "Build " + title.capitalized
        default: return title.capitalized
        }
    }

    private func project(_ b: GameHUDModel.Project?) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                if let b {
                    Image(systemName: ProjectDeck.symbol(b.title))
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundStyle(b.ready ? mint : honey)
                        .frame(width: 37, height: 37)
                        .background(ink.opacity(0.65), in: Circle())
                        .overlay(Circle().strokeBorder((b.ready ? mint : honey).opacity(0.46)))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(b?.title ?? "EXPEDITION")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .tracking(0.9)
                        .foregroundStyle(b?.ready == true ? mint : honey)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(m.objective)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("objective")
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    if let b, let building = b.building {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Label(Self.countdown(building.ends.timeIntervalSince(context.date)),
                                  systemImage: "hammer.fill")
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .foregroundStyle(honey)
                        }
                        .accessibilityIdentifier("buildCountdown")
                    } else if let b {
                        Text("$\(b.paid) / $\(b.price)")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .accessibilityIdentifier("funding")
                            .contentTransition(.numericText())
                    }
                    HStack(spacing: 5) {
                        if !m.health.isEmpty {
                            Label(m.health, systemImage: "heart.fill")
                                .foregroundStyle(Color(hex: 0xFFB2A3))
                        }
                        if !m.load.isEmpty && b != nil {
                            Label(m.load, systemImage: "backpack.fill")
                        }
                    }
                    .foregroundStyle(sky)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                }
                .layoutPriority(1)
                .lineLimit(1)
                .foregroundStyle(.white)
                .monospacedDigit()
            }
            .minimumScaleFactor(0.76)
            .padding(.horizontal, 2)
            if let b, let building = b.building {
                buildBar(building)
                rushButton(building)
            } else if let b { fundingBar(b) }
            actions()
        }
        .padding(12)
        .background(Enamel(radius: 24))
    }

    static func countdown(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// Fills as the crew works; mint like a paid bar, so it reads as progress.
    private func buildBar(_ building: GameHUDModel.Building) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            GeometryReader { geo in
                let left = max(0, building.ends.timeIntervalSince(context.date))
                let done = building.total > 0 ? 1 - min(1, left / building.total) : 1
                ZStack(alignment: .leading) {
                    Capsule().fill(.black.opacity(0.4))
                    Capsule().fill(mint.gradient).frame(width: geo.size.width * done)
                }
                .overlay(Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 0.7))
            }
        }
        .frame(height: 7)
        .accessibilityHidden(true)
    }

    /// Today's free rush first, then a rewarded video per 15 minutes. With
    /// no video available the build simply finishes on its own.
    @ViewBuilder
    private func rushButton(_ building: GameHUDModel.Building) -> some View {
        let minutes = Int(Economy.rushSeconds / 60)
        if building.freeRush {
            RewardButton(title: "Speed up · Free today · −\(minutes) min", icon: "bolt.fill",
                         id: "rushBuild", color: mint) { m.onReward?(.rushBuild) }
        } else {
            switch m.rewards.ad {
            case .ready:
                RewardButton(title: "Watch ad · −\(minutes) min", icon: "play.rectangle.fill",
                             id: "rushBuild", color: honey) { m.onReward?(.rushBuild) }
            case .preparing, .showing:
                RewardButton(title: "Loading video…", icon: "hourglass", id: "rushBuild",
                             emphasis: false, enabled: false) {}
            case .idle, .unavailable:
                RewardButton(title: "Speed up with an ad · −\(minutes) min", icon: "play.rectangle",
                             id: "rushBuild", emphasis: false) { m.onReward?(.rushBuild) }
            case .disabled:
                EmptyView()
            }
        }
    }

    private func fundingBar(_ b: GameHUDModel.Project) -> some View {
        GeometryReader { geo in
            let unit = geo.size.width / CGFloat(max(1, b.price))
            ZStack(alignment: .leading) {
                Capsule().fill(.black.opacity(0.4))
                Capsule().fill(honey.gradient)
                    .frame(width: min(geo.size.width, unit * CGFloat(b.paid + b.available)))
                Capsule().fill(mint.gradient)
                    .frame(width: min(geo.size.width, unit * CGFloat(b.paid)))
            }
            .overlay(Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 0.7))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: b)
        }
        .frame(height: 7)
        .accessibilityHidden(true)
    }

    private var canShowOrders: Bool {
        !m.inYard && (!m.orders.isEmpty || (m.rewards.inCamp && m.rewards.camp != nil))
    }

    private func actions() -> some View {
        let canShowHorn = m.rewards.hornAvailable && m.work != .dodge && m.work != .power
        let horn = canShowHorn ? m.rewards.camp?.horn : nil
        return HStack(spacing: 9) {
            if canShowOrders {
                Button { showingOrders = true } label: {
                    Image(systemName: showingOrders ? "xmark" : "list.bullet")
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(ink)
                        .frame(width: 46, height: 46)
                }
                .buttonStyle(CampKey(color: sky))
                .accessibilityLabel("Change task")
                .accessibilityIdentifier("orders")
            }
            CampButton(id: "work", title: m.work.title, icon: m.work.icon,
                       color: m.work.active ? honey : sky, enabled: m.work.active,
                       pulse: m.pulseWork && m.work.active) {
                m.onWork?(m.work)
            }
            if let horn, horn.isUnlocked {
                hornShortcut(horn)
            }
        }
    }

    private func hornShortcut(_ horn: HuntingHornStatus) -> some View {
        Button { m.sheet = .horn } label: {
            VStack(spacing: 3) {
                Image(systemName: "megaphone.fill")
                    .font(.system(size: 17, weight: .bold))
                if horn.marksRemaining > 0 {
                    Text("\(horn.marksRemaining) left")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                } else if horn.freeCallAvailable {
                    Text("Free")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                } else {
                    Text("Ad +1")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                }
            }
            .foregroundStyle(ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: 50, minHeight: 46)
        }
        .buttonStyle(CampKey(color: mint))
        .accessibilityLabel("Bear Horn")
        .accessibilityValue(horn.marksRemaining > 0 ? "\(horn.marksRemaining) marked hunts left" :
            horn.freeCallAvailable ? "Free call available" : "Watch an ad for one marked hunt")
        .accessibilityIdentifier("huntingHorn")
    }

    private func sheet(_ which: GameHUDModel.Sheet) -> some View {
        NavigationStack {
            Group {
                switch which {
                case .village:
                    VillageJournal(village: m.village, board: m.village.board, model: m)
                case .bag:
                    PackSheet(m: m)
                case .help:
                    ScrollView {
                        preferences
                            .padding(.horizontal, 20)
                            .padding(.vertical, 18)
                            .frame(maxWidth: 540, alignment: .leading)
                            .frame(maxWidth: .infinity)
                    }
                case .sled, .mill, .horn:
                    CampRewardsSheet(m: m, which: which, projectTitle: m.project.map { buildTitle($0.title) })
                }
            }
            .background(LinearGradient(colors: [spruce, ink], startPoint: .topLeading, endPoint: .bottomTrailing))
            .navigationTitle(sheetTitle(which))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { m.sheet = nil }
                        .foregroundStyle(honey)
                        .fontWeight(.bold)
                        .accessibilityIdentifier("closeSheet")
                }
            }
        }
        .fontDesign(.rounded)
        .presentationDetents(sheetHeights(which))
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private func sheetHeights(_ which: GameHUDModel.Sheet) -> Set<PresentationDetent> {
        if typeSize.isAccessibilitySize { return [.large] }
        switch which {
        case .village: return [.large]
        case .bag, .help: return [.medium, .large]
        case .sled: return [.height(390), .large]
        case .mill: return [.height(550), .large]
        case .horn: return [.height(475), .large]
        }
    }

    private func sheetTitle(_ which: GameHUDModel.Sheet) -> String {
        switch which {
        case .village: return "Village  ·  " + CampMoney.compact(m.balance)
        case .bag: return "Pack and stores"
        case .help: return "Frostwood"
        case .sled: return m.rewards.camp?.sledClaimed == true ? "Oren’s trail" : "Sela’s sled"
        case .mill: return "Oren’s mill"
        case .horn: return "Bear Horn"
        }
    }

    /// Keep the Chief's actions visible while the inventory below scrolls.
    private struct PackSheet: View {
        @ObservedObject var m: GameHUDModel

        var body: some View {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            packStatus
                            Spacer()
                            packCash
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            packStatus
                            packCash
                        }
                    }
                    .font(.headline.weight(.heavy))
                    if let sale = m.plankSale {
                        action(sale, icon: "dollarsign.circle.fill", color: honey, id: "sellPack") {
                            m.onSellPack?()
                        }
                    }
                    if let food = m.stashLabel {
                        action(food, icon: "archivebox.fill", color: mint, id: "stashPack") {
                            m.onStash?()
                        }
                    }
                    if m.plankSale == nil && m.stashLabel == nil {
                        Text("Stand at the stove to cook stored meat. Stand at the counter to serve meals.")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(sky)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("packEmpty")
                    }
                }
                .padding(14)
                .background(Enamel(radius: 19))
                ScrollView {
                    stock
                        .padding(.bottom, 18)
                }
            }
            .padding(.top, 10)
            .padding(.horizontal, 18)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }

        private var packStatus: some View {
            Label(m.plankSale == nil && m.stashLabel == nil ? "Pack empty" : "Empty pack",
                  systemImage: "backpack.fill")
                .accessibilityIdentifier("packStatus")
        }

        private var packCash: some View {
            Text(m.cash)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(honey)
                .accessibilityIdentifier("packCash")
        }

        private func action(_ text: String, icon: String, color: Color, id: String,
                            perform: @escaping () -> Void) -> some View {
            Button(action: perform) {
                Label(text, systemImage: icon)
                    .font(.subheadline.weight(.heavy))
                    .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(ink)
                    .padding(8)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(color.gradient, in: RoundedRectangle(cornerRadius: 13))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(id)
        }

        private var stock: some View {
            VStack(spacing: 0) {
                ForEach(m.pack, id: \.title) { item in
                    HStack(spacing: 12) {
                        Image(systemName: item.icon)
                            .frame(width: 28)
                            .foregroundStyle(honey)
                        Text(item.title)
                            .fontWeight(.semibold)
                        Spacer(minLength: 4)
                        Text(item.value)
                            .fontWeight(.heavy)
                            .monospacedDigit()
                            .foregroundStyle(sky)
                            .contentTransition(.numericText())
                    }
                    .frame(minHeight: 43)
                    .padding(.vertical, 2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(item.title)
                    .accessibilityValue(item.value)
                    .accessibilityIdentifier("stock.\(item.title)")
                    if item.title != m.pack.last?.title { Divider() }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(ink.opacity(0.6), in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private var preferences: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(spacing: 10) {
                Toggle(isOn: $m.soundOn) {
                    Label("Sound", systemImage: m.soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                }
                .onChange(of: m.soundOn) { _, on in m.onSound?(on) }
                Divider()
                Toggle(isOn: $m.musicOn) {
                    Label("Music", systemImage: "music.note")
                }
                .disabled(!m.soundOn)
                .onChange(of: m.musicOn) { _, on in m.onMusic?(on) }
                Divider()
                Toggle(isOn: Binding(get: { !muteHaptics }, set: { muteHaptics = !$0 })) {
                    Label("Haptics", systemImage: "iphone.radiowaves.left.and.right")
                }
            }
            .fontWeight(.semibold)
            .tint(Color(hex: 0x258765))
            .padding(16)
            .background(ink.opacity(0.6), in: RoundedRectangle(cornerRadius: 20))

            Text("How to play")
                .font(.title3.weight(.heavy))
            tip("hand.draw.fill", "Drag anywhere to steer the Chief. Tap the snow to walk to a spot.")
            tip("camera.fill", "Pinch to zoom. Twist two fingers to orbit the Chief. Double-tap with two fingers to reset the camera.")
            tip("tree.fill", "Stand by a pine to chop. Walk to the market to sell any load. Tap Chop pines for an automatic logging trip, or Power chop for a faster swing.")
            tip("backpack.fill", "Open the pack anywhere to sell planks instantly or send food to camp for free.")
            tip("bolt.shield.fill", "Hunt beyond the north gate marked with a paw. Tap Dodge during a bear’s charge to avoid damage and double the bounty. Miss three dodges and you’ll return to camp to recover. On expeditions, dodge to stay warm while collecting keys.")
            tip("hammer.fill", "Stand on the timber platform to fund the project. Step off to pause. Gold shows available cash and green shows what you’ve paid. Walk over the bills at the market and meal counter to collect them. Hire a collector and porter in Workshop → Upgrades.")
            tip("list.bullet", "Stand at the stove to cook meat, then at the counter to serve guests. Stand by a workshop to craft. Step away to stop. The task menu offers shortcuts.")
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                RewardButton(title: "Restore purchases", icon: "arrow.clockwise",
                             id: "restoreBrass", emphasis: false, enabled: !m.rewards.brassBusy) {
                    m.onReward?(.restoreBrass)
                }
                if let message = m.rewards.brassMessage {
                    Text(message).font(.subheadline).foregroundStyle(sky)
                }
            }
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Frostwood stores progress and settings on this device. Your device’s backup settings may include game data. Deleting the app removes its local data.")
                    Text("If you turn on Oren’s reminder, iOS schedules it on this device. Nothing about it leaves your phone, and you can turn notifications off in Settings.")
                    Text("If you choose to prepare a Bear Horn video, Google may receive device and ad request information to serve and measure the ad. Apple handles purchases and restores through the App Store.")
                    Link("How Google uses app information",
                         destination: URL(string: "https://policies.google.com/technologies/partner-sites")!)
                        .foregroundStyle(honey)
                }
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(sky)
                .padding(.top, 8)
            } label: {
                Label("Privacy policy", systemImage: "hand.raised.fill").fontWeight(.bold)
            }
            .tint(honey)
            if m.rewards.privacyOptions {
                RewardButton(title: "Ad privacy options", icon: "hand.raised.fill",
                             id: "adPrivacyOptions", emphasis: false) {
                    m.onReward?(.privacyOptions)
                }
            }
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 12) {
                    if let details = m.rewards.reportDetails {
                        Text(details)
                            .font(.subheadline)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("adReportDetails")
                    }
                    Link(destination: URL(string: "https://support.google.com/ads/troubleshooter/4578507")!) {
                        Label("Report to Google", systemImage: "arrow.up.right.square")
                            .frame(minHeight: 44, alignment: .leading)
                    }
                    .foregroundStyle(honey)
                }
                .foregroundStyle(sky)
                .padding(.top, 8)
            } label: {
                Label("Report an ad", systemImage: "flag.fill").fontWeight(.bold)
            }
            .tint(honey)
            .accessibilityIdentifier("reportAd")
        }
    }

    private func tip(_ icon: String, _ copy: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).frame(width: 22).foregroundStyle(honey).accessibilityHidden(true)
            Text(copy).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct CampRewardsSheet: View {
    @ObservedObject var m: GameHUDModel
    let which: GameHUDModel.Sheet
    let projectTitle: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var rewards: CampRewardsUI { m.rewards }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let camp = rewards.camp {
                    switch which {
                    case .sled: sled(camp)
                    case .mill: mill(camp)
                    case .horn: horn(camp.horn)
                    case .bag, .help, .village: EmptyView()
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            if which == .horn {
                let marked = (rewards.camp?.horn.marksRemaining ?? 0) > 0
                RewardButton(title: marked ? "Start marked hunt" : "Hunt normally",
                             icon: "pawprint.fill", id: "huntNormally", emphasis: false) {
                    m.onReward?(.huntNormally)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
                .background(ink)
            }
        }
    }

    @ViewBuilder
    private func sled(_ camp: CampRewardsStatus) -> some View {
        if camp.sledClaimed {
            panel {
                heading(camp.orenSignEarned ? "Oren’s sign is up" : "Follow Oren’s trail",
                        icon: camp.orenSignEarned ? "signpost.right.fill" : "map.fill",
                        accent: camp.orenSignEarned ? mint : honey)
                if camp.orenSignEarned {
                    copy("Oren’s hand-painted sign now marks the mill.")
                } else if camp.orenHired {
                    copy("Oren sent supplies back from the mill. Finish the route to hang his hand-painted sign.")
                } else {
                    copy("Oren spotted our campfire. Follow the landmarks to earn his hand-painted sign.")
                }
                landmark("Open Sela’s sled", done: true)
                landmark("Complete one hunt", done: camp.orenHuntCompleted)
                landmark("Serve three meals", done: camp.orenMealsServed >= 3,
                         count: "\(camp.orenMealsServed)/3")
                if !camp.orenHired {
                    copy("Hire Oren for $150 when his mill project becomes available.")
                }
            }
        } else {
            panel {
                heading(camp.sledIsReady ? "The sled is back" : "Sela is out scouting",
                        icon: camp.sledIsReady ? "shippingbox.fill" : "snowflake",
                        accent: camp.sledIsReady ? mint : honey)
                if camp.sledIsReady {
                    copy(camp.orenHired
                         ? "Oren sent a map, a note and $12 from the mill."
                         : "Sela found a torn map, a note from Oren and $12 from a supply sale.")
                    RewardButton(title: "Open sled · Claim $12", icon: "shippingbox.fill",
                                 id: "claimSled", color: mint) { m.onReward?(.claimSled) }
                } else {
                    copy("“Someone saw our fire. I’ll look for them.”")
                    if let readyAt = camp.sledReadyAt, readyAt > rewards.time {
                        Label {
                            Text("Back at \(readyAt.formatted(date: .omitted, time: .shortened))")
                                .monospacedDigit()
                        } icon: {
                            Image(systemName: "clock")
                        }
                        .font(.headline)
                        .foregroundStyle(honey)
                        .accessibilityIdentifier("sledReturnTime")
                    }
                }
            }
        }
    }

    private func landmark(_ title: String, done: Bool, count: String? = nil) -> some View {
        HStack(spacing: 9) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(done ? mint : honey)
                .accessibilityHidden(true)
            Text(title).foregroundStyle(.white)
            if let count {
                Spacer(minLength: 5)
                Text(count).monospacedDigit().foregroundStyle(sky)
            }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(done ? "Complete" : count ?? "To do")
    }

    @ViewBuilder
    private func mill(_ camp: CampRewardsStatus) -> some View {
        if let receipt = camp.offlineReceipt {
            panel {
                heading("$\(receipt.cash) credited", icon: "doc.text.fill", accent: mint)
                    .accessibilityIdentifier("millCredited")
                copy("Oren earned this while you were away. The cash is already in your camp balance.")
                if let project = m.project, let projectTitle {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(projectTitle).font(.headline)
                        let remaining = max(0, project.price - project.paid)
                        copy(remaining > 0 ? "$\(remaining) left to fund" : "Fully funded")
                    }
                    .padding(.top, 2)
                    RewardButton(title: "Preview project", icon: "map.fill", id: "previewBuild", color: mint) {
                        m.onReward?(.previewBuild)
                    }
                    copy("Stand on the timber platform to start paying.")
                }
                RewardButton(title: "Mark receipt as read", icon: "checkmark", id: "acknowledgeReceipt",
                             emphasis: false) {
                    m.onReward?(.acknowledgeReceipt(receipt.id))
                }
            }
        }
        if camp.orenHired {
            panel {
                heading("Away production", icon: "tree.fill", accent: honey)
                let rate = (camp.offlineRatePerMinute * 60).formatted(.number.precision(.fractionLength(0...1)))
                copy("Your mill earns $\(rate) per hour for up to \(camp.offlineCapHours) hours away.")
                if let forecast = m.millForecast {
                    copy(forecast).accessibilityIdentifier("millEstimate")
                }
                if camp.offlineReceipt == nil {
                    copy("New earnings are credited to your camp balance when you return.")
                }
            }
        }
    }

    @ViewBuilder
    private func horn(_ horn: HuntingHornStatus) -> some View {
        panel {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "megaphone.fill")
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(ink)
                    .frame(width: 50, height: 50)
                    .background(honey.gradient, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.6)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(horn.marksRemaining > 0
                         ? "\(horn.marksRemaining) marked \(horn.marksRemaining == 1 ? "hunt" : "hunts") left"
                         : "Call bears to the north clearing")
                        .font(.headline.weight(.heavy))
                        .accessibilityAddTraits(.isHeader)
                    Text("+$\(horn.marksRemaining > 0 ? horn.lockedBounty : horn.currentBounty) & 1 meat per marked hunt")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(mint)
                }
            }
            hornControls(horn)
            if let notice = rewards.notice {
                copy(notice).accessibilityIdentifier("hornNotice")
            }
        }
    }

    @ViewBuilder
    private func hornControls(_ horn: HuntingHornStatus) -> some View {
        if horn.marksRemaining > 0 {
            copy(horn.isAttracting ? "Bears are drawn to the clearing. Hunt with the Chief to earn bonuses." : "Hunt beyond the north gate. These marks don’t attract bears.")
        }
        if !rewards.hornAvailable {
            copy("The horn is available when the Chief is ready to hunt in camp.")
        } else {
            if horn.freeCallAvailable {
                copy("Your first call is free, then one free call every day. It calls a bear and adds 1 marked hunt.")
                RewardButton(title: "Free call · +1 hunt", icon: "megaphone.fill", id: "freeHornCall", color: mint) {
                    m.onReward?(.freeCall)
                }
            }
            adControls()
            if horn.marksRemaining == 0 && rewards.brassOwned && horn.brassMarksRemaining > 0 {
                copy("Your Brass Horn grants 3 marked hunts without attracting bears.")
                RewardButton(title: "Claim Brass bonus (\(horn.brassMarksRemaining) left)",
                             icon: "pawprint.fill", id: "claimBrassMarks", emphasis: false) {
                    m.onReward?(.claimBrassMarks)
                }
            }
        }
    }

    @ViewBuilder
    private func adControls() -> some View {
        if case .disabled = rewards.ad {
            copy("Videos are unavailable right now.")
        } else {
            copy("Each completed ad calls bears and adds 1 marked hunt. Only a win spends it.")
            switch rewards.ad {
            case .idle:
                RewardButton(title: "Prepare ad · +1 hunt", icon: "play.rectangle.fill", id: "loadHornAd") {
                    m.onReward?(.loadAd)
                }
            case .ready:
                RewardButton(title: "Watch ad · +1 hunt", icon: "play.rectangle.fill", id: "watchHornAd") {
                    m.onReward?(.watchAd)
                }
            case .preparing:
                ProgressView("Preparing video…").tint(mint).foregroundStyle(sky)
            case .showing:
                ProgressView("Opening video…").tint(mint).foregroundStyle(sky)
            case .unavailable(let message):
                copy(message)
                RewardButton(title: "Try video again", icon: "arrow.clockwise", id: "loadHornAd") {
                    m.onReward?(.loadAd)
                }
            case .disabled:
                EmptyView()
            }
        }
    }

    private func panel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Enamel(radius: 21))
    }

    private func heading(_ title: String, icon: String, accent: Color) -> some View {
        Label(title, systemImage: icon)
            .font(.title3.weight(.heavy))
            .foregroundStyle(accent)
            .accessibilityAddTraits(.isHeader)
    }

    private func copy(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(sky)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct RewardButton: View {
    let title: String
    let icon: String
    let id: String
    var color = honey
    var emphasis = true
    var enabled = true
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13)
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.heavy))
                .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
                .foregroundStyle(emphasis ? ink : sky)
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background((emphasis ? color : sky.opacity(0.13)).gradient, in: shape)
                .overlay(shape.strokeBorder((emphasis ? Color.white : sky).opacity(0.36)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.6)
        .accessibilityIdentifier(id)
    }
}

/// A little parka portrait for each speaker. Vector shapes stay sharp at every scale.
private struct CampPortrait: View {
    let name: String

    private var parka: Color {
        switch name {
        case "Maren": return Color(hex: 0x3A83B7)
        case "Tuk": return Color(hex: 0x578169)
        default: return Color(hex: 0xBA5757)
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(parka.gradient)
            Circle().fill(Color(hex: 0xFFEBCA).gradient).frame(width: 33)
            Circle().fill(Color(hex: 0x623E2B)).frame(width: 27)
            Capsule().fill(Color(hex: 0xEEAE74).gradient).frame(width: 23, height: 20).offset(y: 3)
            HStack(spacing: 7) {
                Capsule().frame(width: 3, height: 5)
                Capsule().frame(width: 3, height: 5)
            }
            .foregroundStyle(ink)
            .offset(y: 3)
            Capsule().fill(parka.gradient).frame(width: 24, height: 6).offset(y: -6)
            Capsule().fill(honey.gradient).frame(width: 28, height: 7).offset(y: 14)
        }
        .frame(width: 40, height: 40)
        .overlay(Circle().strokeBorder(sky.opacity(0.55)))
        .accessibilityHidden(true)
    }
}

// Use opaque enamel keys so a bright snowfield and an amber forest give
// the same contrast. The face depresses without changing the hit rectangle.
private struct CampKey: ButtonStyle {
    var color: Color

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        configuration.label
            .background(color.gradient, in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.65), lineWidth: 1.25))
            .background(shape.fill(color).brightness(-0.25).offset(y: configuration.isPressed ? 0 : 3))
            .brightness(configuration.isPressed ? -0.08 : 0)
            .offset(y: configuration.isPressed ? 3 : 0)
            .contentShape(Rectangle())
    }
}

private struct CampOrders: View {
    @ObservedObject var m: GameHUDModel
    let dismiss: () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            rows.fixedSize(horizontal: false, vertical: true)
            ScrollView { rows }.scrollBounceBehavior(.basedOnSize)
        }
        .padding(10)
        .frame(maxWidth: 276)
        .background(Enamel(radius: 23))
        .shadow(color: ink.opacity(0.34), radius: 12, y: 6)
        .padding(.leading, 12)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, dismiss)
    }

    private var rows: some View {
        VStack(spacing: 10) {
            if m.rewards.inCamp, let camp = m.rewards.camp {
                if camp.horn.isUnlocked && m.rewards.hornAvailable {
                    choice("Bear Horn", "megaphone.fill", honey, id: "orders.horn") { m.sheet = .horn }
                }
                if camp.orenHired || camp.offlineReceipt != nil {
                    choice("Oren’s mill", "doc.text.fill", sky, id: "orders.mill") { m.sheet = .mill }
                }
                choice(camp.sledClaimed ? "Oren’s trail" : "Sela’s sled", "map.fill", sky, id: "orders.sled") {
                    m.sheet = .sled
                }
            }
            ForEach(m.orders, id: \.self) { order in
                choice(order.title, order.icon, mint, id: "orders." + order.icon) { m.onWork?(order) }
            }
        }
        .padding(.bottom, 3)
    }

    private func choice(_ title: String, _ icon: String, _ color: Color, id: String,
                        perform: @escaping () -> Void) -> some View {
        Button {
            dismiss()
            perform()
        } label: {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(color)
                    .frame(width: 34, height: 34)
                    .background(ink, in: Circle())
                Text(title)
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .heavy))
            }
            .foregroundStyle(ink)
            .padding(.leading, 9)
            .padding(.trailing, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
        }
        .buttonStyle(CampKey(color: color))
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }
}

// Keep a stable native control through SwiftUI updates to the projected
// markers and cash counter. Its hit rectangle never moves when pressed.
private struct CampButton: View {
    let id: String
    let title: String
    let icon: String
    let color: Color
    var enabled = true
    var pulse = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var beat = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        face(shape)
            .overlay {
                if pulse {
                    shape.strokeBorder(.white, lineWidth: 3)
                        .opacity(beat ? 0.15 : 0.95)
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(pulse && beat && !reduceMotion ? 1.05 : 1)
            .animation(pulse ? .easeInOut(duration: 0.45).repeatForever(autoreverses: true) : .default, value: beat)
            .onChange(of: pulse, initial: true) { _, on in beat = on }
    }

    private func face(_ shape: RoundedRectangle) -> some View {
        Label(title, systemImage: icon)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.center)
            .font(.system(size: 17, weight: .heavy, design: .rounded))
            .foregroundStyle(ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(LinearGradient(colors: [color, color.opacity(0.87)], startPoint: .top, endPoint: .bottom), in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.52), lineWidth: 1.25))
            .shadow(color: color.opacity(0.5), radius: 0, y: 3)
            .accessibilityHidden(true)
            .overlay { TouchTarget(id: id, title: title, enabled: enabled, action: action) }
    }

    private struct TouchTarget: UIViewRepresentable {
        let id: String
        let title: String
        let enabled: Bool
        let action: () -> Void

        final class Control: UIButton {
            var activate: (() -> Void)?
            override var isHighlighted: Bool {
                didSet { backgroundColor = isHighlighted ? UIColor.black.withAlphaComponent(0.13) : .clear }
            }
            @objc func invoke() { activate?() }
        }

        func makeUIView(context: Context) -> Control {
            let button = Control(type: .custom)
            button.layer.cornerRadius = 14
            button.addTarget(button, action: #selector(Control.invoke), for: .primaryActionTriggered)
            return button
        }

        func updateUIView(_ button: Control, context: Context) {
            button.activate = action
            button.isEnabled = enabled
            button.accessibilityLabel = title
            button.accessibilityIdentifier = id
        }

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: Control, context: Context) -> CGSize? {
            proposal.replacingUnspecifiedDimensions()
        }
    }
}

private struct PopupView: View {
    let p: GameHUDModel.Popup
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    var body: some View {
        Text(p.text)
            .font(.system(size: 16, weight: .heavy, design: .rounded))
            .foregroundStyle(p.gain ? mint : Color.white)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(ink.opacity(0.96), in: Capsule())
            .shadow(color: ink, radius: 1.5, y: 1)
            .shadow(color: ink, radius: 1)
            .offset(y: up && !reduceMotion ? -42 : 0)
            .opacity(up ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 1)) { up = true } }
    }
}

/// The lower rail tracks game time directly so it ends at the actual swipe.
private struct BearMeter: View {
    let clash: GameHUDModel.Clash
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hp = min(1, max(0, CGFloat(clash.health)))
        let progress = min(1, max(0, CGFloat(clash.charge ?? 0)))
        let danger = clash.charge != nil
        let ember = Color(hex: 0xFF7550)
        HStack(spacing: 5) {
            Image(systemName: danger ? "exclamationmark.triangle.fill" : "pawprint.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(danger ? honey : sky)
                .frame(width: 16)
                .scaleEffect(reduceMotion ? 1 : 1 + progress * 0.16)
            VStack(spacing: 3) {
                Capsule().fill(mint.gradient)
                    .frame(width: 54 * hp, height: 5)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: hp)
                    .frame(width: 54, alignment: .leading)
                    .background(.black.opacity(0.6), in: Capsule())
                if danger {
                    Capsule().fill(LinearGradient(colors: [honey, ember], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 54 * progress, height: 5)
                        .frame(width: 54, alignment: .leading)
                        .background(.black.opacity(0.6), in: Capsule())
                }
            }
        }
        .frame(width: 90, height: 25)
        .background(ink, in: Capsule())
        .overlay(Capsule().strokeBorder(danger ? honey : sky.opacity(0.8), lineWidth: danger ? 2 : 1))
        .shadow(color: danger ? ember.opacity(0.7) : ink.opacity(0.4), radius: 3, y: 2)
        .overlay(alignment: .top) {
            if danger && clash.teach {
                Text("TAP DODGE!")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(ink)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(honey, in: Capsule())
                    .fixedSize()
                    .offset(y: -34)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(danger ? "Bear charging" : "Bear health")
        .accessibilityValue("\(Int((hp * 100).rounded())) percent")
    }
}

private struct FlashView: View {
    let on: Bool
    @State private var amount: Double = 0

    var body: some View {
        Color.white.opacity(amount)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .task(id: on) {
                guard on else { amount = 0; return }
                withAnimation(.easeIn(duration: 0.35)) { amount = 0.52 }
                do { try await Task.sleep(for: .milliseconds(420)) } catch { return }
                withAnimation(.easeOut(duration: 0.48)) { amount = 0 }
            }
    }
}
