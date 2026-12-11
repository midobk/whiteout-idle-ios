import XCTest
@testable import whiteout_Idle

/// A15 (art-drop-05): the P1 characters switch to B's art when it ships.
final class WorkerArtTests: XCTestCase {
    func test_workersUseDrop05Art() {
        XCTAssertTrue(HunterWorkerNode().usesArt)
        XCTAssertTrue(ServerWorkerNode().usesArt)
        XCTAssertTrue(RunnerWorkerNode().usesArt)
    }

    func test_expeditionGuardsUseStormBear() {
        XCTAssertEqual(BearNode(maxHitPoints: 3, asset: "enm_bear_storm").artAsset, "enm_bear_storm")
        XCTAssertEqual(BearNode(maxHitPoints: 3).artAsset, "enm_bear")
        XCTAssertGreaterThan(BearNode(maxHitPoints: 3, asset: "enm_bear_storm").deathAnimationDuration, 0)
    }

    func test_missingBearVariantFallsBackToCampBear() {
        XCTAssertEqual(BearNode(maxHitPoints: 3, asset: "enm_bear_missing").artAsset, "enm_bear")
    }

    func test_villagersMixBothCoats() {
        let assets = Set((0..<60).map { _ in VillagerNode().artAsset })
        XCTAssertEqual(assets, ["chr_villager_a", "chr_villager_b"])
    }
}
