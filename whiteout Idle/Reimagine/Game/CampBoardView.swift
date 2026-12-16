import SwiftUI
import Combine

private let boardMint = Color(hex: 0x7CEAC1)
private let boardGold = Color(hex: 0xFFD168)
private let boardIce = Color(hex: 0xB9E9F4)
private let boardInk = Color(hex: 0x0A2234)

struct CampBoardView: View {
    @AppStorage("reimagine.muteHaptics") private var muted = false
    @ObservedObject var board: CampBoard
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Villager requests").font(.headline)
                    Spacer()
                    Label("\(board.reputation) rep", systemImage: "star.fill")
                        .foregroundStyle(boardGold).font(.subheadline.bold())
                        .accessibilityLabel("\(board.reputation) reputation")
                }
                Text("New each midnight. Keep all your supplies.")
                    .font(.footnote).foregroundStyle(boardIce)
                ForEach(board.requests) { request in
                    let count = board.progress(request)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Label(request.name, systemImage: symbol(request.job))
                                .font(.subheadline.bold()).foregroundStyle(boardGold)
                            Spacer()
                            if board.claimed(request) { done }
                            else { Text("$\(request.cash) · 10 rep").foregroundStyle(boardMint) }
                        }
                        Text(request.text)
                        meter(count, request.goal)
                        if count >= request.goal && !board.claimed(request) {
                            collect("Collect from \(request.name)") { board.claim(request) }
                        }
                    }
                    .boardCard()
                }
                festival.id(board.round)
                Text("Camp pennants · \(board.decorationCount)/5").font(.headline)
                HStack {
                    ForEach(CampBoard.Festival.all.indices, id: \.self) { i in
                        let item = CampBoard.Festival.all[i]
                        let won = board.hasPrize(i)
                        Image(systemName: item.symbol).font(.title3)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(won ? boardInk : boardIce.opacity(0.6))
                            .background(won ? boardGold : .white.opacity(0.09), in: RoundedRectangle(cornerRadius: 13))
                            .accessibilityLabel("\(item.prize) • \(won ? "earned" : "locked")")
                    }
                }
                Text("Win weekend events to fly pennants at camp. Every event returns in five weeks.")
                    .foregroundStyle(boardIce).font(.footnote)
            }
            .padding()
        }
        .font(.system(.subheadline, design: .rounded, weight: .medium))
        .foregroundStyle(.white)
        .background(boardInk)
        .onAppear { board.refresh() }
        .onReceive(timer) { _ in board.refresh() }
    }

    private var festival: some View {
        let event = board.festival
        return VStack(alignment: .leading, spacing: 10) {
            Label(board.isWeekend ? "WEEKEND  •  SAT–SUN" : "PRACTICE  •  MON–FRI", systemImage: event.symbol)
                .font(.caption.bold()).foregroundStyle(boardMint)
            Text(event.title).font(.title3.bold())
            Text(board.isWeekend ? "Win the \(event.prize) pennant by Sunday night." :
                 "Practice for a bonus. Start fresh Saturday to earn the \(event.prize) pennant.")
                .font(.footnote).foregroundStyle(boardIce)
            Text(event.task)
            meter(board.progress, event.goal)
            if event.job == .sold {
                Text("Each fish caught counts as 4 sales.").font(.caption).foregroundStyle(boardIce)
            } else if event.job == .planks {
                Text("Each meal served counts as 3 planks.").font(.caption).foregroundStyle(boardIce)
            }
            Divider().overlay(boardIce.opacity(0.2))
            CampBoardSprint(board: board)
            if board.paid { done }
            else if board.canClaim {
                collect("Collect $\(board.cash) + \(board.points) rep") { board.claimFestival() }
            } else {
                Text("Complete both for $\(board.cash) + \(board.points) rep").foregroundStyle(boardGold)
            }
        }
        .boardCard()
    }

    private var done: some View {
        Label("Collected", systemImage: "checkmark.circle.fill").foregroundStyle(boardMint)
    }

    private func symbol(_ job: CampBoard.Job) -> String {
        switch job {
        case .planks: return "tree.fill"
        case .sold: return "storefront.fill"
        default: return "figure.walk"
        }
    }

    private func meter(_ n: Int, _ goal: Int) -> some View {
        HStack {
            ProgressView(value: Double(n), total: Double(goal)).tint(boardMint)
            Text("\(n)/\(goal)").monospacedDigit().foregroundStyle(boardIce).font(.caption.bold())
        }
    }

    private func collect(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).bold().frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(boardInk).background(boardGold, in: Capsule())
        }.buttonStyle(.plain).sensoryFeedback(.success, trigger: board.reputation) { _, _ in !muted }
    }
}

private extension View {
    func boardCard() -> some View {
        padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Color(hex: 0x164657), Color(hex: 0x103243)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 19))
            .overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(boardIce.opacity(0.18)))
    }
}

/// Timing is optional. An event never removes progress on a mistake.
private struct CampBoardSprint: View {
    @ObservedObject var board: CampBoard
    @AppStorage("reimagine.muteHaptics") private var muted = false
    @State private var start: TimeInterval?
    @State private var last: Double?
    @State private var replay = false
    @State private var touches = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(board.festival.action).bold()
                Spacer()
                if board.cleared { Image(systemName: "checkmark.circle.fill").foregroundStyle(boardMint) }
            }
            if !board.cleared || replay {
                FestivalPlay(index: board.index, play: play)
            } else {
                if let last { Text("Finished in \(last, specifier: "%.2f") s") }
                HStack {
                    if let best = board.best {
                        Text("Best  \(best, specifier: "%.2f") s").monospacedDigit().foregroundStyle(boardMint)
                    }
                    Spacer()
                    Button("Play again") { replay = true }.buttonStyle(.bordered).tint(boardIce)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: touches) { _, _ in !muted }
    }

    private func play(_ completed: Bool) {
        touches += 1
        let now = ProcessInfo.processInfo.systemUptime
        if start == nil { start = now }
        if completed, let began = start {
            let elapsed = now - began
            last = elapsed
            board.finish(round: board.round, seconds: elapsed)
            replay = false
            start = nil
        }
    }
}

private struct FestivalPlay: View {
    let index: Int
    let play: (Bool) -> Void
    @State private var fuel = [3, 5, 4].shuffled()
    @State private var bundle = 2
    @State private var fish = 0
    @State private var casting = false
    @State private var bite = false
    @State private var deck = ["🧣", "🥾", "🧤", "🧣", "🥾", "🧤"].shuffled()
    @State private var up = [Int]()
    @State private var matched = Set<Int>()
    @State private var lane = 1
    @State private var gate = 0
    @State private var trail = [0, 2, 1, 0, 2, 0].shuffled()
    @State private var sky = [0, 1, 2, 3].shuffled()
    @State private var rings = [0, 0, 0, 0]
    private let signs = ["🌙", "⭐️", "💎", "☀️"]
    private let lanes = ["Left", "Center", "Right"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch index {
            case 0: blizzard
            case 1: fishing
            case 2: expedition
            case 3: derby
            default: aurora
            }
        }
        .buttonStyle(.plain)
    }

    private func tile(_ text: String, bright: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(bright ? boardInk : .white)
                .background(bright ? boardMint : boardInk, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    @ViewBuilder private var blizzard: some View {
        Text("Choose a bundle, then tap a cabin. Fill each hearth exactly.").foregroundStyle(boardIce)
        HStack {
            ForEach(1...3, id: \.self) { size in
                tile("🪵 ×\(size)", bright: bundle == size) { bundle = size; play(false) }
                    .accessibilityAddTraits(bundle == size ? .isSelected : [])
            }
        }
        HStack {
            ForEach(fuel.indices, id: \.self) { i in
                tile(fuel[i] == 0 ? "🔥" : "🏠 −\(fuel[i])", bright: fuel[i] == 0) {
                    fuel[i] -= bundle
                    play(fuel.allSatisfy { $0 == 0 })
                }
                .disabled(fuel[i] < bundle)
                .opacity(fuel[i] > 0 && fuel[i] < bundle ? 0.5 : 1)
                .accessibilityLabel("Cabin \(i+1), \(fuel[i]) logs needed")
            }
        }
    }

    @ViewBuilder private var fishing: some View {
        Text("Cast, wait for a bite, then reel in.  •  \(fish)/3").foregroundStyle(boardIce)
        tile(!casting ? "🎣  Cast line" : (bite ? "🐠  Reel in!" : "🫧  Waiting…"), bright: bite) {
            if bite {
                fish += 1
                casting = false
                bite = false
                play(fish == 3)
            } else {
                casting = true
                play(false)
            }
        }
        .disabled(casting && !bite)
        .task(id: casting) {
            guard casting else { return }
            try? await Task.sleep(for: .milliseconds(Int.random(in: 800...2600)))
            guard !Task.isCancelled else { return }
            bite = true
            play(false)
        }
    }

    @ViewBuilder private var expedition: some View {
        Text("Match each scout’s tracks. Turn two cards at a time.").foregroundStyle(boardIce)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
            ForEach(deck.indices, id: \.self) { i in
                let found = matched.contains(i)
                tile(found || up.contains(i) ? deck[i] : "?", bright: found) {
                    if up.count == 2 { up.removeAll() }
                    up.append(i)
                    if up.count == 2 && deck[up[0]] == deck[i] {
                        matched.formUnion(up)
                        up.removeAll()
                    }
                    play(matched.count == deck.count)
                }
                .disabled(found || (up.count == 1 && up[0] == i))
                .accessibilityHint("Card \(i+1)")
            }
        }
    }

    private var derby: some View {
        let goal = trail[min(gate, trail.count - 1)]
        return VStack(alignment: .leading, spacing: 8) {
            Text("Steer under the flag, then mush!  •  \(gate)/6").foregroundStyle(boardIce)
            HStack {
                ForEach(lanes.indices, id: \.self) { i in
                    Text("\(i == goal ? "🚩" : "🌲")\n\(lane == i ? "🛷" : "·")")
                        .font(.title2).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Gate \(lanes[goal]), sled \(lanes[lane])")
            HStack {
                tile("←") { lane -= 1; play(false) }.disabled(lane == 0).accessibilityLabel("Go left")
                tile("Mush", bright: lane == goal) {
                    gate += 1
                    play(gate == trail.count)
                }.disabled(lane != goal)
                tile("→") { lane += 1; play(false) }.disabled(lane == 2).accessibilityLabel("Go right")
            }
        }
    }

    @ViewBuilder private var aurora: some View {
        Text("Tap each prism to cycle its light. Match the sky above.").foregroundStyle(boardIce)
        HStack {
            ForEach(sky.indices, id: \.self) { i in
                VStack {
                    Text(signs[sky[i]]).font(.title2)
                    tile(signs[rings[i]], bright: rings[i] == sky[i]) {
                        rings[i] = (rings[i] + 1) % signs.count
                        play(rings == sky)
                    }
                    .accessibilityLabel("Prism \(i+1), \(signs[rings[i]]), target \(signs[sky[i]])")
                }
            }
        }
    }
}
