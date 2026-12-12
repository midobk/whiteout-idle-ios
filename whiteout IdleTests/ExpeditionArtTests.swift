import XCTest
import SpriteKit
@testable import whiteout_Idle

/// A15 (art-drop-07): every layout obstacle and decoration resolves to one of
/// its region's three shipped props, and the structures switch to B's art.
final class ExpeditionArtTests: XCTestCase {
    private let regions = ["frostwood", "icefall_pass", "aurora_basin", "whiteout_ridge", "glacial_crown", "polar_night"]

    func test_everyLayoutObstacleMapsToShippedRegionArt() {
        for region in regions {
            let layout = ExpeditionLayoutDescriptor.makeLayout(for: region, seed: 7)
            XCTAssertFalse(layout.obstacles.isEmpty, region)
            for obstacle in layout.obstacles {
                guard let id = ArtSpec.expeditionObstacleArt(regionID: region, obstacleID: obstacle.id) else {
                    return XCTFail("\(region) \(obstacle.id) unmapped")
                }
                XCTAssertTrue(ArtCatalog.has(id), "\(region) \(obstacle.id) -> \(id) not in bundle")
                XCTAssertTrue(id.hasPrefix("exp_"), id)
            }
        }
    }

    func test_eachRegionUsesAtLeastTwoDistinctProps() {
        for region in regions {
            let layout = ExpeditionLayoutDescriptor.makeLayout(for: region, seed: 7)
            let ids = Set(layout.obstacles.compactMap { ArtSpec.expeditionObstacleArt(regionID: region, obstacleID: $0.id) })
            XCTAssertGreaterThanOrEqual(ids.count, 2, region)
        }
    }

    func test_unknownRegionHasNoArt() {
        XCTAssertNil(ArtSpec.expeditionObstacleArt(regionID: "moon", obstacleID: "rock.a"))
    }

    func test_regionGroundShips() {
        for region in FrontierRegion.allCases {
            XCTAssertTrue(ArtCatalog.has("gnd_" + ArtSpec.regionArtName(region)), "\(region)")
        }
    }

    func test_cacheAndGateFramesShip() {
        XCTAssertEqual(ArtCatalog.frames(asset: "exp_cache_open", anim: "", dir: nil).count, 6)
        for id in ["exp_cache_locked", "exp_cache_secured", "exp_trailhead", "exp_returngate"] {
            XCTAssertTrue(ArtCatalog.has(id), id)
        }
    }

    func test_obstacleNodeDrawsArtAndKeepsCollision() {
        let rect = ExpeditionObstacleRect(id: "shelf.a", rect: CGRect(x: -120, y: -35, width: 240, height: 70))
        let node = ExpeditionObstacleNode(obstacle: rect, regionID: "icefall_pass")
        XCTAssertEqual(node.collisionRect, rect.rect)
        let sprites = node.children.compactMap { $0 as? SKSpriteNode }.filter { !$0.isHidden }
        XCTAssertEqual(sprites.count, 2, "a 240×70 footprint is drawn as two props")
        XCTAssertTrue(node.children.filter { $0 is SKShapeNode }.allSatisfy(\.isHidden))
    }
}
