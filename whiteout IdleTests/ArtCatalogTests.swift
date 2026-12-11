//
//  ArtCatalogTests.swift
//  whiteout IdleTests
//
//  A2: frame-name generation, fallback when art is missing, and the
//  facing (fr/bk + mirror) choice.
//

import CoreGraphics
import SpriteKit
import XCTest
@testable import whiteout_Idle

@MainActor
final class ArtCatalogTests: XCTestCase {
    private var savedProbe: ((String) -> Bool)!

    override func setUp() {
        super.setUp()
        savedProbe = ArtCatalog.imageExists
        ArtCatalog.resetCache()
    }

    override func tearDown() {
        ArtCatalog.imageExists = savedProbe
        ArtCatalog.resetCache()
        super.tearDown()
    }

    // MARK: Frame names

    func test_frameName_directionalAndLoops() {
        XCTAssertEqual(ArtCatalog.frameName(asset: "chr_chief", anim: "walk", dir: .fr, index: 0), "chr_chief_walk_fr_00")
        XCTAssertEqual(ArtCatalog.frameName(asset: "enm_bear", anim: "die", dir: .fr, index: 5), "enm_bear_die_fr_05")
        XCTAssertEqual(ArtCatalog.frameName(asset: "bld_furnace", anim: "lit", dir: nil, index: 7), "bld_furnace_lit_07")
        XCTAssertEqual(ArtCatalog.frameName(asset: "fx_hit", anim: "", dir: nil, index: 2), "fx_hit_02")
    }

    func test_frameNames_followArtSpecCounts() {
        let walk = ArtCatalog.frameNames(asset: "chr_chief", anim: "walk", dir: .bk)
        XCTAssertEqual(walk.count, 8)
        XCTAssertEqual(walk.first, "chr_chief_walk_bk_00")
        XCTAssertEqual(walk.last, "chr_chief_walk_bk_07")
        XCTAssertEqual(ArtCatalog.frameNames(asset: "chr_chief", anim: "swing", dir: .fr).count, 6)
        XCTAssertEqual(ArtCatalog.frameNames(asset: "bld_furnace", anim: "lit", dir: .fr),
                       (0..<8).map { String(format: "bld_furnace_lit_%02d", $0) },
                       "non-directional assets ignore the direction")
        XCTAssertTrue(ArtCatalog.frameNames(asset: "chr_unknown", anim: "walk", dir: .fr).isEmpty)
        XCTAssertTrue(ArtCatalog.frameNames(asset: "chr_chief", anim: "dance", dir: .fr).isEmpty)
    }

    func test_everyFrameNameMatchesAssetSpecRegex() throws {
        let regex = try NSRegularExpression(
            pattern: "^(chr|enm|bld|prp|res|gnd|exp|fx|ui|ico|iap|por)_[a-z0-9]+(_[a-z0-9]+)*(_(fr|bk))?(_[0-9]{2})?@[23]x\\.png$")
        for entry in ArtSpec.entries.values {
            for anim in entry.anims {
                for dir in entry.dirs.isEmpty ? [ArtDirection.fr] : entry.dirs {
                    for name in ArtCatalog.frameNames(asset: entry.id, anim: anim.name, dir: dir) {
                        let file = "\(name)@3x.png"
                        let range = NSRange(file.startIndex..., in: file)
                        XCTAssertNotNil(regex.firstMatch(in: file, range: range), "\(file) breaks ASSET_SPEC §2")
                    }
                }
            }
        }
    }

    func test_chiefSwingMatchesChopInterval() throws {
        let swing = try XCTUnwrap(ArtSpec.entries["chr_chief"]?.anim("swing"))
        XCTAssertEqual(swing.duration, Tuning.chopInterval, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(swing.impactTime), 3 / 16.7, accuracy: 0.0001)
    }

    // MARK: Fallback

    func test_resolvedName_fallsBackWhenArtMissing() {
        ArtCatalog.imageExists = { _ in false }
        XCTAssertEqual(ArtCatalog.resolvedName("prp_pine_a", fallback: "pine_tree"), "pine_tree")
    }

    func test_resolvedName_prefersSpecArtWhenPresent() {
        ArtCatalog.imageExists = { $0 == "prp_pine_a" }
        XCTAssertEqual(ArtCatalog.resolvedName("prp_pine_a", fallback: "pine_tree"), "prp_pine_a")
    }

    func test_existenceIsCached() {
        var probes = 0
        ArtCatalog.imageExists = { _ in probes += 1; return false }
        _ = ArtCatalog.has("res_plank")
        _ = ArtCatalog.has("res_plank")
        XCTAssertEqual(probes, 1)
    }

    func test_frames_emptyWhenAnyFrameMissing() {
        // Only 7 of 8 walk frames present → no partial cycle.
        ArtCatalog.imageExists = { $0.hasPrefix("chr_chief_walk_fr_") && $0 != "chr_chief_walk_fr_07" }
        XCTAssertTrue(ArtCatalog.frames(asset: "chr_chief", anim: "walk", dir: .fr).isEmpty)
    }

    func test_frames_backFallsBackToFrontWhenBackMissing() {
        // The bear's die anim ships front-only.
        ArtCatalog.imageExists = { $0.hasPrefix("enm_bear_die_fr_") }
        XCTAssertEqual(ArtCatalog.frames(asset: "enm_bear", anim: "die", dir: .bk).count, 6)
    }

    func test_sprite_withoutArtMatchesLegacySize() {
        ArtCatalog.imageExists = { _ in false }
        let legacy = SKSpriteNode(imageNamed: "pine_tree")
        let routed = ArtCatalog.sprite("prp_pine_a", fallback: "pine_tree")
        XCTAssertEqual(routed.size, legacy.size)
        XCTAssertGreaterThan(routed.size.width, 0, "legacy placeholder must still be in the bundle")
    }

    func test_buildingIDs() {
        XCTAssertEqual(WorkingBuildingNode.artID(for: .townHall, level: 1), "bld_townhall_t1")
        XCTAssertEqual(WorkingBuildingNode.artID(for: .lumber, level: 3), "bld_lumbermill_t2")
        XCTAssertEqual(WorkingBuildingNode.artID(for: .hunting, level: 4), "bld_hunterlodge_t3")
        XCTAssertEqual(WorkingBuildingNode.artID(for: .kitchen, level: 0), "bld_cookhouse_t1")
    }

    func test_regionGroundIDs() {
        XCTAssertEqual(FrontierRegion.allCases.map { "gnd_" + ArtSpec.regionArtName($0) },
                       ["gnd_frostwood", "gnd_icefall", "gnd_aurora", "gnd_ridge", "gnd_crown", "gnd_polarnight"])
    }

    // MARK: Facing

    func test_facing_downRightIsFrontUnmirrored() {
        let f = ArtFacing.resolve(velocity: CGVector(dx: 50, dy: -50), previous: .default)
        XCTAssertEqual(f, ArtFacing(dir: .fr, mirrored: false))
    }

    func test_facing_upLeftIsBackMirrored() {
        let f = ArtFacing.resolve(velocity: CGVector(dx: -50, dy: 50), previous: .default)
        XCTAssertEqual(f, ArtFacing(dir: .bk, mirrored: true))
    }

    func test_facing_idleKeepsPrevious() {
        let previous = ArtFacing(dir: .bk, mirrored: true)
        XCTAssertEqual(ArtFacing.resolve(velocity: CGVector(dx: 2, dy: -1), previous: previous), previous)
    }

    func test_facing_pureHorizontalKeepsVerticalFacing() {
        let previous = ArtFacing(dir: .bk, mirrored: false)
        let f = ArtFacing.resolve(velocity: CGVector(dx: -120, dy: 0), previous: previous)
        XCTAssertEqual(f, ArtFacing(dir: .bk, mirrored: true))
    }

    func test_facing_pureVerticalKeepsMirror() {
        let previous = ArtFacing(dir: .fr, mirrored: true)
        let f = ArtFacing.resolve(velocity: CGVector(dx: 0, dy: 90), previous: previous)
        XCTAssertEqual(f, ArtFacing(dir: .bk, mirrored: true))
    }

    // MARK: One-shot timeline

    func test_oneShot_impactFiresOnImpactFrame() {
        let steps = SpriteAnimator.oneShotSteps(frameCount: 6, fps: 16.7, impactFrame: 3)
        let impactIndex = steps.firstIndex(of: .impact)
        XCTAssertEqual(impactIndex.map { steps[$0 - 1] }, .frame(3))
        let waitedBeforeImpact = steps[..<(impactIndex ?? 0)].reduce(0.0) {
            if case .wait(let s) = $1 { return $0 + s } else { return $0 }
        }
        XCTAssertEqual(waitedBeforeImpact, 3 / 16.7, accuracy: 0.0001)
        XCTAssertEqual(steps.filter { $0 == .impact }.count, 1)
    }

    func test_oneShot_withoutImpactHasNone() {
        XCTAssertFalse(SpriteAnimator.oneShotSteps(frameCount: 4, fps: 10, impactFrame: nil).contains(.impact))
        XCTAssertTrue(SpriteAnimator.oneShotSteps(frameCount: 0, fps: 10, impactFrame: nil).isEmpty)
    }

    func test_animator_missingArtFiresImpactImmediately() {
        ArtCatalog.imageExists = { _ in false }
        let sprite = SKSpriteNode()
        let animator = SpriteAnimator(sprite: sprite, asset: "chr_chief")
        XCTAssertFalse(animator.isAvailable)
        var impacted = false
        var completed = false
        animator.playOnce("swing", onImpact: { impacted = true }, completion: { completed = true })
        XCTAssertTrue(impacted)
        XCTAssertTrue(completed)
    }

    func test_animator_mirrorsSpriteWhenMovingLeft() {
        ArtCatalog.imageExists = { _ in false }
        let sprite = SKSpriteNode()
        sprite.xScale = 0.8
        let animator = SpriteAnimator(sprite: sprite, asset: "chr_chief")
        animator.update(velocity: CGVector(dx: -100, dy: 0))
        XCTAssertEqual(sprite.xScale, -0.8, accuracy: 0.0001)
        animator.update(velocity: CGVector(dx: 100, dy: 0))
        XCTAssertEqual(sprite.xScale, 0.8, accuracy: 0.0001)
    }
}
