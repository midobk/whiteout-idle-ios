//
//  EconomyModel.swift
//  whiteout IdleTests
//
//  A4: a pure pacing model. Prices come from the live game schedule (a fresh
//  Economy walked pad by pad through its real APIs), so any price tuning in
//  ArcadeState is reflected automatically. Income per minute comes from the
//  autoplay telemetry calibration in plan/BALANCE.md (measured at the start
//  of each segment, then interpolated across the segment by spend).
//

#if DEBUG
import Foundation
@testable import whiteout_Idle

struct EconomyModel {
    struct Pad {
        /// 0 = core camp, n = frontier chapter n.
        let segment: Int
        let key: String
        let title: String
        let price: Int
        let project: FrontierProject?
        var isFinale: Bool { project == .openFrontier }
    }

    /// Income per minute at the start of a segment, by source group.
    struct Income {
        let chief: Double
        let auto: Double
        var total: Double { chief + auto }
        var autoShare: Double { total > 0 ? auto / total : 0 }
    }

    struct SegmentResult {
        let segment: Int
        let pads: Int
        let minutes: Double
        let cumulativeMinutes: Double
        /// Largest pad price ÷ the active (boosted, D-007) income when it is bought.
        let worstPadMinutes: Double
        let worstFinaleMinutes: Double
        let autoShareAtEnd: Double
    }

    /// Optimal-play assumption from the A4 brief: 4 rewarded "Aurora
    /// Blessing" boosts per hour = 20 min of 2x income per 60 → x4/3.
    static let boostFactor = 4.0 / 3.0
    /// Walking out, securing and returning from one expedition (measured:
    /// ~20 s at 2x autoplay; doubled for a human).
    static let expeditionMinutes = 1.0

    let pads: [Pad]
    /// index 0 = core start, 1 = Ch1 start, …; one past the last segment
    /// simulated is needed for interpolation.
    let incomes: [Income]
    let boost: Double

    init(pads: [Pad], incomes: [Income], boost: Double = EconomyModel.boostFactor) {
        self.pads = pads
        self.incomes = incomes
        self.boost = boost
    }

    // MARK: Schedule from the live game

    /// Walks a fresh Economy through `chapters` frontier chapters using the
    /// same pay → complete path the game uses (Trial filled, region secured).
    @MainActor
    static func liveSchedule(throughChapter chapters: Int) -> [Pad] {
        let suite = "wi.tests.balance.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else { return [] }
        defer { defaults.removePersistentDomain(forName: suite) }
        let e = Economy(defaults: defaults)
        var result: [Pad] = []
        while result.count < 2_000 {
            guard let pad = e.currentStep else { break }
            let segment = e.step < Tuning.steps.count ? 0 : e.frontierChapter
            if segment > chapters { break }
            result.append(Pad(segment: segment, key: pad.key, title: pad.title, price: pad.price,
                              project: pad.frontierProject))
            if e.frontierTrialActive {
                let t = e.frontierTrialProgress
                for _ in 0..<max(0, t.bearTarget - t.bears) { e.recordTrialBearHunt() }
                for _ in 0..<max(0, t.mealTarget - t.meals) { e.recordTrialMealServed() }
                for _ in 0..<max(0, t.lumberTarget - t.lumberShipments) { e.recordTrialLumberShipment() }
            }
            if pad.frontierProject == .openFrontier, let run = e.currentExpeditionRun, run.phase != .rewarded {
                ExpeditionRun.allowedCacheIDs.sorted().forEach { e.recordExpeditionCache(id: $0) }
                ExpeditionRun.allowedGuardIDs.sorted().forEach { e.recordExpeditionGuardDefeat(id: $0) }
                e.claimExpeditionRewardIfEligible()
            }
            let remaining = pad.price - e.paidIntoCurrentPad
            if remaining > 0 {
                e.earn(remaining)
                _ = e.drainTowardPad(chunk: remaining)
            }
            let before = (e.step, e.frontierStep)
            e.completeCurrentPad()
            if (e.step, e.frontierStep) == before { break }
        }
        return result
    }

    // MARK: Simulation

    /// Base (no-boost) income when `spentFraction` of a segment's prices is paid.
    func income(segment: Int, spentFraction: Double) -> Income {
        let a = incomes[min(segment, incomes.count - 1)]
        let b = incomes[min(segment + 1, incomes.count - 1)]
        let f = max(0, min(1, spentFraction))
        return Income(chief: a.chief + (b.chief - a.chief) * f, auto: a.auto + (b.auto - a.auto) * f)
    }

    func simulate() -> [SegmentResult] {
        var results: [SegmentResult] = []
        var cumulative = 0.0
        let segments = Array(Set(pads.map(\.segment))).sorted()
        for segment in segments {
            let segPads = pads.filter { $0.segment == segment }
            let total = Double(segPads.reduce(0) { $0 + $1.price })
            var spent = 0.0
            var minutes = 0.0
            var worst = 0.0
            var worstFinale = 0.0
            for pad in segPads {
                let base = income(segment: segment, spentFraction: spent / max(total, 1)).total
                // D-007: "current active income" = income under the play assumption.
                let padMinutes = Double(pad.price) / max(base * boost, 1)
                if pad.isFinale { worstFinale = max(worstFinale, padMinutes) } else { worst = max(worst, padMinutes) }
                minutes += padMinutes
                if pad.isFinale, segment >= 3 { minutes += Self.expeditionMinutes }
                spent += Double(pad.price)
            }
            cumulative += minutes
            results.append(SegmentResult(segment: segment, pads: segPads.count, minutes: minutes,
                                         cumulativeMinutes: cumulative, worstPadMinutes: worst,
                                         worstFinaleMinutes: worstFinale,
                                         autoShareAtEnd: income(segment: segment, spentFraction: 1).autoShare))
        }
        return results
    }

    /// Minutes (base income, no boost) until the pad with `key` is bought.
    func minutesUntilBought(key: String, boost: Double = 1) -> Double {
        var t = 0.0
        for segment in Array(Set(pads.map(\.segment))).sorted() {
            let segPads = pads.filter { $0.segment == segment }
            let total = Double(segPads.reduce(0) { $0 + $1.price })
            var spent = 0.0
            for pad in segPads {
                let base = income(segment: segment, spentFraction: spent / max(total, 1)).total
                t += Double(pad.price) / max(base * boost, 1)
                if pad.key == key { return t }
                spent += Double(pad.price)
            }
        }
        return t
    }
}
#endif
