//
//  DebugHarness.swift
//  whiteout Idle
//
//  A1: launch-argument driven verification harness. DEBUG builds only;
//  nothing in this file compiles into Release.
//
//  Launch arguments (ProcessInfo.arguments, "-name value"):
//    -resetSave 1      simulator only: wipes every `arcade.*` key before
//                      Economy loads. Refused on device.
//    -startChapter N   simulator only: replays the real progression APIs
//                      until `frontierChapter == N`. Refused on device so
//                      the owner's save is never rewritten.
//    -autoplay 1       a virtual joystick plays the camp loop.
//    -timeScale N      1-8x: N simulation substeps per frame + scene speed.
//    -showFPS 1        SKView FPS / node-count overlay.
//    -expedition 1     enter the unlocked expedition right after launch.
//    -artDebug 1       magenta cross on chief/building node origins (A15 feet check).
//    -returnToCamp 1   leave the expedition through the arch's own return path.
//    -corruptSave 1    simulator only: break arcade.money/arcade.step before the A5 restore check.
//    -snapshot N       from N s, render the scene 5x (3 s apart) to Documents/wi_snapshot_K.png (device evidence).
//
//  Telemetry: one `WI_TELEMETRY ...` stdout line every 5 real seconds,
//  plus one `WI_LAUNCH first_frame_ms=...` line on the first frame.
//

#if DEBUG
import Darwin
import Foundation
import SpriteKit

// MARK: - Options

nonisolated struct DebugLaunchOptions: Equatable {
    var resetSave = false
    var startChapter: Int?
    var autoplay = false
    var timeScale = 1
    var showFPS = false
    var expedition = false
    var artDebug = false
    var returnToCamp = false
    var snapshotAfter: Double = 0
    var corruptSave = false

    static let maxTimeScale = 8
    static let maxStartChapter = 60

    static func parse(_ args: [String]) -> DebugLaunchOptions {
        func value(_ name: String) -> String? {
            guard let index = args.lastIndex(of: name), index + 1 < args.count else { return nil }
            return args[index + 1]
        }
        func flag(_ name: String) -> Bool {
            guard let raw = value(name)?.lowercased() else { return false }
            return raw == "1" || raw == "yes" || raw == "true"
        }
        var options = DebugLaunchOptions()
        options.resetSave = flag("-resetSave")
        options.autoplay = flag("-autoplay")
        options.showFPS = flag("-showFPS")
        options.expedition = flag("-expedition")
        options.artDebug = flag("-artDebug")
        options.returnToCamp = flag("-returnToCamp")
        options.corruptSave = flag("-corruptSave")
        if let raw = value("-snapshot"), let secs = Double(raw), secs.isFinite, secs > 0 {
            options.snapshotAfter = min(secs, 600)
        }
        if let raw = value("-startChapter"), let chapter = Int(raw), chapter >= 1 {
            options.startChapter = min(chapter, maxStartChapter)
        }
        if let raw = value("-timeScale"), let scale = Double(raw), scale.isFinite {
            options.timeScale = max(1, min(maxTimeScale, Int(scale.rounded())))
        }
        return options
    }
}

// MARK: - Income attribution

extension IncomeSource {
    var isChief: Bool {
        switch self {
        // Served meals stay "active": the chief hunts the meat (D-007).
        case .plankSale, .bearBounty, .meal, .servedMeal: return true
        case .workerLumber, .hunterPatrol, .reward: return false
        }
    }

    /// Hands-free income only (D-004, D-007).
    var isAutomated: Bool { self == .workerLumber || self == .hunterPatrol }
}

// MARK: - Harness

final class DebugHarness {
    static let shared = DebugHarness()

    let options: DebugLaunchOptions
    let isSimulator: Bool
    private(set) var autoplay: AutoplayController?

    /// Game-time seconds (scaled), used for the income-per-minute window.
    private var gameTime: TimeInterval = 0
    private var incomeEvents: [(time: TimeInterval, amount: Int, source: IncomeSource)] = []
    private var lastTelemetryAt: TimeInterval?
    private var framesSinceTelemetry = 0
    private var firstRealTime: TimeInterval?
    private var launchLogged = false
    private let telemetryInterval: TimeInterval = 5

    private init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        options = DebugLaunchOptions.parse(arguments)
        #if targetEnvironment(simulator)
        isSimulator = true
        #else
        isSimulator = false
        #endif
        if options.autoplay {
            autoplay = AutoplayController(allowSpending: isSimulator)
        }
    }

    var timeScale: Int { options.timeScale }

    // MARK: Launch

    /// Called from AppDelegate before anything touches `Economy.shared`.
    func applyAtLaunch() {
        let o = options
        guard o != DebugLaunchOptions() else { return }
        print("WI_HARNESS args autoplay=\(o.autoplay ? 1 : 0) timeScale=\(o.timeScale) "
              + "startChapter=\(o.startChapter.map(String.init) ?? "-") resetSave=\(o.resetSave ? 1 : 0) "
              + "expedition=\(o.expedition ? 1 : 0) simulator=\(isSimulator ? 1 : 0)")
        if o.resetSave {
            if isSimulator {
                let defaults = UserDefaults.standard
                let keys = defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix("arcade.") }
                keys.forEach { defaults.removeObject(forKey: $0) }
                SaveVault.shared.debugRemoveAllSlots()
                print("WI_HARNESS resetSave removed=\(keys.count) vault=cleared")
            } else {
                print("WI_HARNESS resetSave REFUSED on device (would delete the owner's save)")
            }
        }
        if o.corruptSave {
            if isSimulator {
                let defaults = UserDefaults.standard
                defaults.set("corrupt", forKey: SaveVault.moneyKey)
                defaults.removeObject(forKey: SaveVault.stepKey)
                print("WI_HARNESS corruptSave money=garbage step=removed slots=\(SaveVault.shared.readSlots().count)")
            } else {
                print("WI_HARNESS corruptSave REFUSED on device (would damage the owner's save)")
            }
        }
        // A5: restore before startChapter (or anything else) reads Economy.shared.
        SaveVault.shared.restoreIfNeeded()
        if let chapter = o.startChapter {
            if isSimulator {
                let pads = Economy.shared.debugAdvance(toChapter: chapter)
                let e = Economy.shared
                print("WI_HARNESS startChapter=\(chapter) pads_completed=\(pads) chapter=\(e.frontierChapter) "
                      + "step=\(e.step) frontierStep=\(e.frontierStep) money=\(e.money)")
            } else {
                print("WI_HARNESS startChapter REFUSED on device (would overwrite the owner's save)")
            }
        }
    }

    // MARK: Per-frame

    func recordIncome(_ amount: Int, source: IncomeSource) {
        incomeEvents.append((gameTime, amount, source))
    }

    /// Called once per rendered frame with the real frame delta.
    func frame(currentTime: TimeInterval, scaledDelta: TimeInterval, scene: SKScene,
               economy: Economy, mode: String) {
        gameTime += scaledDelta
        framesSinceTelemetry += 1
        if firstRealTime == nil { firstRealTime = currentTime }
        if !launchLogged {
            launchLogged = true
            print("WI_LAUNCH first_frame_ms=\(Int((Self.secondsSinceProcessStart() ?? 0) * 1000))")
        }
        guard let last = lastTelemetryAt else {
            lastTelemetryAt = currentTime
            framesSinceTelemetry = 0
            return
        }
        let elapsed = currentTime - last
        guard elapsed >= telemetryInterval else { return }
        let fps = Double(framesSinceTelemetry) / elapsed
        lastTelemetryAt = currentTime
        framesSinceTelemetry = 0

        let window: TimeInterval = 60
        incomeEvents.removeAll { gameTime - $0.time > window }
        let span = max(1, min(window, gameTime)) / 60
        let chief = incomeEvents.filter { $0.source.isChief }.reduce(0) { $0 + $1.amount }
        let auto = incomeEvents.filter { $0.source.isAutomated }.reduce(0) { $0 + $1.amount }
        let t = currentTime - (firstRealTime ?? currentTime)

        let chiefPos = (scene as? GameScene)?.chiefDebugPosition ?? .zero
        print(String(format: "WI_TELEMETRY t=%.0f fps=%.1f nodes=%d money=%ld ipm_chief=%.0f ipm_auto=%.0f "
                     + "step=%d chapter=%d mem_mb=%.0f fstep=%d gt=%.0f ts=%d mode=%@",
                     t, fps, Self.nodeCount(scene), economy.money, Double(chief) / span,
                     Double(auto) / span, economy.step, economy.frontierChapter,
                     Self.memoryFootprintMB(), economy.frontierStep, gameTime, timeScale, mode)
              + " src=" + Self.sourceBreakdown(incomeEvents.map { ($0.amount, $0.source) }, minutes: span)
              + (autoplay.map { " ap=" + $0.goalSummary } ?? "")
              + " pad=\(economy.currentStep?.price ?? 0)/\(economy.paidIntoCurrentPad)"
              + " chief=\(Int(chiefPos.x)),\(Int(chiefPos.y))")
    }

    /// Per-source income per minute: `pl` planks, `bo` bounties, `me` meals the chief served, `sm` meals a hired server sold,
    /// `wl` worker lumber, `hp` hunter patrol, `rw` rewards (A4 calibration).
    static func sourceBreakdown(_ events: [(Int, IncomeSource)], minutes: Double) -> String {
        let order: [(IncomeSource, String)] = [(.plankSale, "pl"), (.bearBounty, "bo"), (.meal, "me"), (.servedMeal, "sm"),
                                               (.workerLumber, "wl"), (.hunterPatrol, "hp"), (.reward, "rw")]
        return order.map { source, tag in
            let total = events.filter { $0.1 == source }.reduce(0) { $0 + $1.0 }
            return "\(tag):\(Int((Double(total) / max(minutes, 1e-9)).rounded()))"
        }.joined(separator: ",")
    }

    // MARK: Measurements

    static func nodeCount(_ node: SKNode) -> Int {
        node.children.reduce(1) { $0 + nodeCount($1) }
    }

    static func memoryFootprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / 1_048_576
    }

    static func secondsSinceProcessStart() -> Double? {
        var kinfo = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &kinfo, &size, nil, 0) == 0 else { return nil }
        let start = kinfo.kp_proc.p_un.__p_starttime
        let startSeconds = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        return Date().timeIntervalSince1970 - startSeconds
    }
}

// MARK: - Economy seeding (uses only the real progression APIs)

extension Economy {
    /// Replays pad purchases (and the trial / expedition gates in front of
    /// OPEN FRONTIER) until `frontierChapter >= chapter`. Returns the number
    /// of pads completed. Simulator-only by policy (see DebugHarness).
    @discardableResult
    func debugAdvance(toChapter chapter: Int) -> Int {
        var completed = 0
        // The core camp always completes first, so `-startChapter 1` means
        // "Chapter 1 begins" (frontierChapter reads 1 during the core camp too).
        while step < Tuning.steps.count || frontierChapter < chapter, completed < 5_000 {
            guard let pad = currentStep else { break }
            if frontierTrialActive {
                let trial = frontierTrialProgress
                for _ in 0..<max(0, trial.bearTarget - trial.bears) { recordTrialBearHunt() }
                for _ in 0..<max(0, trial.mealTarget - trial.meals) { recordTrialMealServed() }
                for _ in 0..<max(0, trial.lumberTarget - trial.lumberShipments) { recordTrialLumberShipment() }
            }
            if pad.frontierProject == .openFrontier, let run = currentExpeditionRun, run.phase != .rewarded {
                ExpeditionRun.allowedCacheIDs.sorted().forEach { recordExpeditionCache(id: $0) }
                ExpeditionRun.allowedGuardIDs.sorted().forEach { recordExpeditionGuardDefeat(id: $0) }
                claimExpeditionRewardIfEligible()
            }
            let remaining = pad.price - paidIntoCurrentPad
            if remaining > 0 {
                earn(remaining)
                _ = drainTowardPad(chunk: remaining)
            }
            let before = (step, frontierStep)
            completeCurrentPad()
            guard (step, frontierStep) != before else {
                print("WI_HARNESS startChapter stuck at step=\(step) frontierStep=\(frontierStep)")
                break
            }
            completed += 1
        }
        return completed
    }
}
#endif
