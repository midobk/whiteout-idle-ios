//
//  EconomyBalanceTests.swift
//  whiteout IdleTests
//
//  A4: asserts the pacing targets from plan/TASKS_AGENT_A.md A4 against
//  EconomyModel (live price schedule × calibrated income). The calibration
//  table and the resulting numbers are documented in plan/BALANCE.md.
//

#if DEBUG
import XCTest
@testable import whiteout_Idle

@MainActor
final class EconomyBalanceTests: XCTestCase {

    /// Income per minute at the start of each segment (index 0 = core camp,
    /// n = Chapter n), measured with `-startChapter n -autoplay 1
    /// -timeScale 4` (80 s ≈ 5.3 game-min; mean of the last 8 telemetry
    /// lines; the core camp uses the whole fresh-save run). Measured on the
    /// tuned build, 2026-12-10. See plan/BALANCE.md.
    static let calibration: [EconomyModel.Income] = [
        .init(chief: 96, auto: 6),   // core camp (whole run)
        .init(chief: 261, auto: 80),   // Ch1
        .init(chief: 470, auto: 280),   // Ch2
        .init(chief: 644, auto: 782),   // Ch3
        .init(chief: 1269, auto: 2215),   // Ch4
        .init(chief: 1986, auto: 5115),   // Ch5
        .init(chief: 2869, auto: 11365),   // Ch6
        .init(chief: 4924, auto: 22462),   // Ch7
        .init(chief: 7041, auto: 46949),   // Ch8
        .init(chief: 9165, auto: 97249)   // Ch9
    ]

    private static var cachedSchedule: [EconomyModel.Pad]?

    private func model() -> EconomyModel {
        let pads = Self.cachedSchedule ?? EconomyModel.liveSchedule(throughChapter: 8)
        Self.cachedSchedule = pads
        return EconomyModel(pads: pads, incomes: Self.calibration)
    }

    private func result(_ segment: Int) throws -> EconomyModel.SegmentResult {
        try XCTUnwrap(model().simulate().first { $0.segment == segment })
    }

    /// (segment, pads, cumulative target minutes)
    private let targets: [(Int, Int, Double)] = [
        (0, 10, 15), (1, 6, 45), (2, 9, 90), (3, 16, 165), (4, 16, 250), (5, 16, 345)
    ]

    func test_printBalanceTable() {
        for r in model().simulate() {
            print(String(format: "WI_BALANCE seg=%d pads=%d min=%.1f cum=%.1f worstPad=%.1f worstFinale=%.1f auto=%.0f%%",
                         r.segment, r.pads, r.minutes, r.cumulativeMinutes, r.worstPadMinutes,
                         r.worstFinaleMinutes, r.autoShareAtEnd * 100))
        }
    }

    func test_padCountsMatchSchedule() throws {
        for (segment, pads, _) in targets {
            XCTAssertEqual(try result(segment).pads, pads, "segment \(segment)")
        }
        XCTAssertEqual(try result(6).pads, 16)
    }

    func test_cumulativeMinutesWithin15Percent() throws {
        for (segment, _, target) in targets {
            let cum = try result(segment).cumulativeMinutes
            XCTAssertEqual(cum, target, accuracy: target * 0.15, "segment \(segment): \(cum) min vs \(target)")
        }
    }

    func test_chapter6PlusAdds100to110MinutesWithBoundedGrowth() throws {
        let results = model().simulate().filter { $0.segment >= 6 }
        XCTAssertFalse(results.isEmpty)
        var previous = try result(5).minutes
        for r in results {
            XCTAssertEqual(r.minutes, 105, accuracy: 105 * 0.15, "chapter \(r.segment) takes \(r.minutes) min")
            XCTAssertLessThanOrEqual(r.minutes / previous, 1.08 + 0.005, "chapter \(r.segment) grows > 8%")
            previous = r.minutes
        }
    }

    func test_firstPadWithin40Seconds() {
        XCTAssertLessThanOrEqual(model().minutesUntilBought(key: "fire") * 60, 40)
    }

    func test_hireLumberjackByMinute4() {
        XCTAssertLessThanOrEqual(model().minutesUntilBought(key: "helper1"), 4)
    }

    func test_noPadCostsMoreThan6MinutesOfIncome() {
        for r in model().simulate() where r.segment >= 1 {
            XCTAssertLessThanOrEqual(r.worstPadMinutes, 6, "segment \(r.segment)")
            XCTAssertLessThanOrEqual(r.worstFinaleMinutes, 10, "segment \(r.segment) finale")
        }
    }

    func test_automatedShareTargets() throws {
        XCTAssertEqual(try result(0).autoShareAtEnd, 0.25, accuracy: 0.08, "end of core camp")
        XCTAssertGreaterThanOrEqual(try result(3).autoShareAtEnd, 0.50, "Ch3")
        XCTAssertGreaterThanOrEqual(try result(5).autoShareAtEnd, 0.65, "Ch5")
    }

    /// Endless tail: growth per chapter fades toward the late worker growth,
    /// and a Ch57 pad costs ~5-6 min of the automated income the owner's
    /// iPhone measured there (WI_TELEMETRY ipm_auto ≈ 4.1e9, 2026-12-10).
    /// Regression: a flat x1.5 tail priced Ch57 pads at ~70,000 min.
    func test_endlessTailStaysPlayableAtChapter57() {
        var previous = Tuning.chapterPriceMultiplier(12)
        var previousGrowth = Double.infinity
        for chapter in 13...120 {
            let m = Tuning.chapterPriceMultiplier(chapter)
            let growth = m / previous
            XCTAssertLessThanOrEqual(growth, previousGrowth + 1e-9, "Ch\(chapter) growth must not rise")
            XCTAssertGreaterThan(growth, 1.065, "Ch\(chapter)")
            previous = m
            previousGrowth = growth
        }
        XCTAssertEqual(Tuning.chapterPriceMultiplier(13) / Tuning.chapterPriceMultiplier(12), 1.45, accuracy: 0.05)
        let bases = Tuning.serviceFrontierCycle.map { Double($0.basePrice) }
        let averagePad = bases.reduce(0, +) / Double(bases.count) * Tuning.chapterPriceMultiplier(57)
        let minutes = averagePad / (4.1e9 * EconomyModel.boostFactor)
        XCTAssertEqual(minutes, 5.6, accuracy: 0.6, "Ch57 average pad \(minutes) min")
    }

    func test_rewardedBoostsShortenAChapterByAtMost25Percent() {
        let boosted = model().simulate()
        let plain = EconomyModel(pads: model().pads, incomes: Self.calibration, boost: 1).simulate()
        for (b, p) in zip(boosted, plain) {
            let saving = 1 - b.minutes / p.minutes
            XCTAssertLessThanOrEqual(saving, 0.25 + 0.01, "segment \(b.segment) saves \(saving)")
        }
    }
}
#endif
