//
//  SaveVaultTests.swift
//  whiteout IdleTests
//
//  A5 done-when: corrupt blob -> restore, missing keys -> restore, checksum
//  mismatch -> skip slot, rollback -> 0 credit, lossless snapshot round-trip.
//  Every test uses an isolated UserDefaults suite and a temp directory.
//

import XCTest
@testable import whiteout_Idle

final class SaveVaultTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var dir: URL!
    private var vault: SaveVault!

    override func setUp() {
        super.setUp()
        suiteName = "wi.savevault.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName, isDirectory: true)
        vault = SaveVault(defaults: defaults, directory: dir)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: dir)
        super.tearDown()
    }

    private func seedValidSave(money: Int = 1_234, step: Int = 4) {
        defaults.set(money, forKey: "arcade.money")
        defaults.set(step, forKey: "arcade.step")
        defaults.set(2, forKey: "arcade.padPaid")
    }

    // MARK: Round trip

    func test_snapshotRoundTripIsLossless() throws {
        seedValidSave(money: 104_501_898_072, step: 10)
        let date = Date(timeIntervalSinceReferenceDate: 786_123_456.789_012_3)
        let blob = Data([0, 1, 2, 250, 255])
        defaults.set(0.1, forKey: "arcade.d1")
        defaults.set(1e300, forKey: "arcade.d2")
        defaults.set(1_765_412_345.678_9, forKey: "arcade.hornCooldownEnd")
        defaults.set(true, forKey: "arcade.flag")
        defaults.set("Aurora Basin ✓", forKey: "arcade.name")
        defaults.set(date, forKey: "arcade.lastActive")
        defaults.set(blob, forKey: "arcade.expedition.state.v1")
        defaults.set([1, 2, 3], forKey: "arcade.list")
        defaults.set(["a": 1], forKey: "arcade.map")
        defaults.set(99, forKey: "unrelated.key")
        let before = vault.currentValues()

        XCTAssertNotNil(vault.snapshot())
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("arcade.") {
            defaults.removeObject(forKey: key)
        }
        XCTAssertNotNil(vault.restoreIfNeeded())

        XCTAssertEqual(vault.currentValues(), before)
        XCTAssertEqual(defaults.integer(forKey: "arcade.money"), 104_501_898_072)
        XCTAssertEqual(defaults.integer(forKey: "arcade.step"), 10)
        XCTAssertEqual(defaults.double(forKey: "arcade.d1"), 0.1)
        XCTAssertEqual(defaults.double(forKey: "arcade.d2"), 1e300)
        XCTAssertEqual(defaults.double(forKey: "arcade.hornCooldownEnd"), 1_765_412_345.678_9)
        XCTAssertEqual(defaults.object(forKey: "arcade.flag") as? Bool, true)
        XCTAssertEqual(defaults.string(forKey: "arcade.name"), "Aurora Basin ✓")
        XCTAssertEqual(defaults.object(forKey: "arcade.lastActive") as? Date, date)
        XCTAssertEqual(defaults.data(forKey: "arcade.expedition.state.v1"), blob)
        XCTAssertEqual(defaults.array(forKey: "arcade.list") as? [Int], [1, 2, 3])
        XCTAssertEqual(defaults.dictionary(forKey: "arcade.map") as? [String: Int], ["a": 1])
        XCTAssertEqual(defaults.integer(forKey: "unrelated.key"), 99, "non-arcade keys are not touched")
    }

    func test_economyStateSurvivesRoundTrip() throws {
        seedValidSave(money: 777, step: 6)
        let economy = Economy(defaults: defaults)
        economy.persistNow()
        let money = economy.money, step = economy.step, fstep = economy.frontierStep
        XCTAssertNotNil(vault.snapshot())
        defaults.removeObject(forKey: "arcade.money")
        XCTAssertNotNil(vault.restoreIfNeeded())
        let restored = Economy(defaults: defaults)
        XCTAssertEqual([restored.money, restored.step, restored.frontierStep], [money, step, fstep])
    }

    // MARK: Restore triggers

    func test_corruptMoneyBlobRestores() {
        seedValidSave(money: 500)
        XCTAssertNotNil(vault.snapshot())
        defaults.set("corrupt", forKey: "arcade.money")
        XCTAssertNotNil(vault.restoreIfNeeded())
        XCTAssertEqual(defaults.integer(forKey: "arcade.money"), 500)
    }

    func test_outOfRangeStepRestores() {
        seedValidSave(money: 500, step: 4)
        XCTAssertNotNil(vault.snapshot())
        defaults.set(Tuning.steps.count + 5, forKey: "arcade.step")
        XCTAssertNotNil(vault.restoreIfNeeded())
        XCTAssertEqual(defaults.integer(forKey: "arcade.step"), 4)
    }

    func test_missingKeysRestore() {
        seedValidSave(money: 321, step: 3)
        XCTAssertNotNil(vault.snapshot())
        defaults.removeObject(forKey: "arcade.money")
        defaults.removeObject(forKey: "arcade.step")
        XCTAssertNotNil(vault.restoreIfNeeded())
        XCTAssertEqual(defaults.integer(forKey: "arcade.money"), 321)
        XCTAssertEqual(defaults.integer(forKey: "arcade.step"), 3)
    }

    func test_validLiveSaveIsNeverOverwritten() {
        seedValidSave(money: 900)
        XCTAssertNotNil(vault.snapshot())
        defaults.set(5, forKey: "arcade.money")
        XCTAssertNil(vault.restoreIfNeeded())
        XCTAssertEqual(defaults.integer(forKey: "arcade.money"), 5)
    }

    func test_freshInstallWithoutSnapshotDoesNothing() {
        XCTAssertNil(vault.restoreIfNeeded())
        XCTAssertNil(vault.snapshot(), "no valid core keys -> nothing to snapshot")
        XCTAssertNil(defaults.object(forKey: "arcade.money"))
    }

    // MARK: Slot verification

    func test_checksumMismatchSkipsSlot() throws {
        seedValidSave(money: 100)
        let first = try XCTUnwrap(vault.snapshot())
        seedValidSave(money: 200)
        let second = try XCTUnwrap(vault.snapshot())
        XCTAssertEqual(second.sequence, first.sequence + 1)

        // Tamper with the newest slot's payload without fixing its checksum.
        let url = vault.slotURL(second.sequence % SaveVault.slotCount)
        var tampered = second
        tampered.payload = second.payload.replacingOccurrences(of: "\"200\"", with: "\"999999\"")
        XCTAssertNotEqual(tampered.payload, second.payload)
        try JSONEncoder().encode(tampered).write(to: url)

        XCTAssertEqual(vault.latestValid()?.snapshot.sequence, first.sequence)
        defaults.removeObject(forKey: "arcade.money")
        XCTAssertEqual(vault.restoreIfNeeded()?.sequence, first.sequence)
        XCTAssertEqual(defaults.integer(forKey: "arcade.money"), 100)
    }

    func test_unreadableSlotFileIsSkipped() throws {
        seedValidSave(money: 100)
        XCTAssertNotNil(vault.snapshot())
        seedValidSave(money: 200)
        let second = try XCTUnwrap(vault.snapshot())
        try Data("{not json".utf8).write(to: vault.slotURL(second.sequence % SaveVault.slotCount))
        defaults.removeObject(forKey: "arcade.step")
        XCTAssertNotNil(vault.restoreIfNeeded())
        XCTAssertEqual(defaults.integer(forKey: "arcade.money"), 100)
    }

    func test_rotationKeepsNewestThreeSlots() throws {
        for money in 1...5 {
            seedValidSave(money: money)
            XCTAssertNotNil(vault.snapshot())
        }
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
        XCTAssertEqual(files, ["slot_0.json", "slot_1.json", "slot_2.json"])
        XCTAssertEqual(vault.readSlots().map(\.sequence).sorted(), [3, 4, 5])
        XCTAssertEqual(vault.latestValid()?.snapshot.sequence, 5)
    }

    func test_purchaseStateIsNeverSnapshottedOrRestored() {
        seedValidSave()
        defaults.set(true, forKey: "arcade.iap.removeAds")
        XCTAssertNil(vault.currentValues()["arcade.iap.removeAds"])
        XCTAssertNotNil(vault.snapshot())
        defaults.removeObject(forKey: "arcade.iap.removeAds")
        defaults.removeObject(forKey: "arcade.money")
        XCTAssertNotNil(vault.restoreIfNeeded())
        XCTAssertNil(defaults.object(forKey: "arcade.iap.removeAds"))
    }

    // MARK: Clock guard

    private func economyAway(_ seconds: TimeInterval, now: Date, hornLeftAtSave: TimeInterval? = nil) -> Economy {
        defaults.set(0, forKey: "arcade.money")
        defaults.set(5, forKey: "arcade.step") // both lumberjacks hired
        defaults.set(1, forKey: "arcade.coreScheduleVersion")
        let lastActive = now.addingTimeInterval(-seconds)
        defaults.set(lastActive, forKey: "arcade.lastActive")
        if let left = hornLeftAtSave {
            defaults.set(lastActive.timeIntervalSince1970 + left, forKey: "arcade.hornCooldownEnd")
        }
        return Economy(defaults: defaults)
    }

    func test_clockRollbackGivesZeroCreditAndKeepsHornTime() throws {
        let now = Date()
        let economy = economyAway(-3_600, now: now, hornLeftAtSave: 60)
        XCTAssertGreaterThan(economy.lumberjackCount, 0)
        XCTAssertEqual(economy.claimOfflineLumberCash(now: now), 0)
        XCTAssertEqual(economy.money, 0)
        XCTAssertEqual(economy.lastClockRollbackSeconds, 3_600, accuracy: 1)
        let end = try XCTUnwrap(economy.hornCooldownEndTime)
        XCTAssertEqual(end - now.timeIntervalSince1970, 60, accuracy: 0.5,
                       "the horn keeps the 60 s it had left at the last save")
    }

    func test_forwardJumpIsCappedAtOfflineCap() {
        let now = Date()
        let capped = economyAway(Economy.offlineCapSeconds, now: now).claimOfflineLumberCash(now: now)
        XCTAssertGreaterThan(capped, 0)
        let threeDays = economyAway(3 * 86_400, now: now).claimOfflineLumberCash(now: now)
        XCTAssertEqual(threeDays, capped)
    }
}
