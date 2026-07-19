//
//  ExpeditionModels.swift
//  whiteout Idle
//
//  Pure data for the real expedition zones that the Frontier now opens.
//  This file is intentionally SpriteKit-free so the layout descriptors
//  can be exercised by Economy and unit tests without any scene access.
//
//  One versioned `arcade.expedition.state.v1` blob holds the player's
//  current zone, the unlocked chapter, and the live run.  All layout
//  positions are deterministic from the run's `layoutSeed` so force-quit
//  recovery is exact: a saved run rebuilds the same map.
//

import CoreGraphics
import Foundation

// MARK: - Persistent location

/// Where the player currently lives: the home camp, or a real expedition map.
enum ExpeditionLocation: String, Codable {
    case camp
    case expedition
}

/// Phase of the live expedition run.  A run is created in `.active`,
/// flips to `.readyToClaim` when every cache + guard is recorded, and
/// finally becomes `.rewarded` after the return gate pays out.
enum ExpeditionRunPhase: String, Codable {
    case active
    case readyToClaim
    case rewarded
}

// MARK: - Run record

/// The persistent state of a single live expedition run.  Caches and
/// guards are tracked as sorted-unique ID lists so duplicate calls are
/// no-ops and force-quit recovery is unambiguous.
struct ExpeditionRun: Codable, Equatable {
    let version: Int
    /// Stable identifier: "chapter-<chapter>-<regionID>".
    let runID: String
    let chapter: Int
    let regionID: String
    /// chapter * 7_919 + 41, used for deterministic layout offsets.
    let layoutSeed: Int
    /// Fixed at run creation so the return-gate reward is stable.
    let reward: Int
    var claimedCacheIDs: [String]    // sorted unique cache.a / b / c
    var defeatedGuardIDs: [String]   // sorted unique guard.a / b
    var phase: ExpeditionRunPhase

    static let currentVersion = 1

    /// IDs Economy is allowed to record on this run.
    static let allowedCacheIDs: Set<String> = ["cache.a", "cache.b", "cache.c"]
    static let allowedGuardIDs: Set<String> = ["guard.a", "guard.b"]

    func hasCollectedAllCaches() -> Bool {
        Self.allowedCacheIDs.allSatisfy { claimedCacheIDs.contains($0) }
    }

    func hasDefeatedAllGuards() -> Bool {
        Self.allowedGuardIDs.allSatisfy { defeatedGuardIDs.contains($0) }
    }

    func isSecured() -> Bool {
        hasCollectedAllCaches() && hasDefeatedAllGuards()
    }
}

/// Top-level persistent blob, stored under `arcade.expedition.state.v1`.
struct ExpeditionPersistentState: Codable, Equatable {
    let version: Int
    var location: ExpeditionLocation
    /// 0 means no real region has been unlocked yet.
    var unlockedChapter: Int
    var run: ExpeditionRun?

    static let currentVersion = 1

    static let campOnly = ExpeditionPersistentState(
        version: currentVersion,
        location: .camp,
        unlockedChapter: 0,
        run: nil
    )
}

// MARK: - Map contract

/// One expedition run's complete map.  All positions are deterministic
/// from `seed` so two players with the same chapter see the same map
/// and one player sees the same map after a force-quit.
///
/// Bounds are shared by every region; the layout still reads as distinct
/// because each `ExpeditionLayoutDescriptor` places its own biome props,
/// obstacles, and cache/guard coordinates.
struct ExpeditionLayout: Equatable {
    let bounds: CGRect
    let spawn: CGPoint              // chief drop-in
    let returnGatePosition: CGPoint // exit arch
    let caches: [ExpeditionCachePlacement]
    let guards: [ExpeditionGuardPlacement]
    let obstacles: [ExpeditionObstacleRect]
    let seed: Int

    /// The bounds are identical for every region (the section 6.1 contract).
    static let sharedBounds = CGRect(x: -620, y: -760, width: 1240, height: 1520)

    /// 26-point inset: a chief can walk up to a prop's base but never through it.
    static let chiefInset: CGFloat = 26

    /// Width of the clear arrival lane leading out from `spawn`.
    static let arrivalLaneHalfWidth: CGFloat = 75
}

/// One cache on the map.  `id` is one of `cache.a` / `cache.b` / `cache.c`.
struct ExpeditionCachePlacement: Equatable {
    let id: String
    let position: CGPoint
    /// A small facing bias so the prop and the read text line up.
    let facing: CGFloat
}

/// One bear guard on the map.  `id` is one of `guard.a` / `guard.b`.
struct ExpeditionGuardPlacement: Equatable {
    let id: String
    let position: CGPoint
    /// Patrol home point (where the bear returns to when the chief is far away).
    let home: CGPoint
    let facing: CGFloat
}

/// A static obstacle rectangle the chief and bears must not walk through.
struct ExpeditionObstacleRect: Equatable {
    let id: String
    let rect: CGRect
}

// MARK: - Per-region descriptors

/// Per-region visual + route data.  The GameScene reads this through
/// `ExpeditionLayout.descriptor(for: regionID, seed:)` and uses it to
/// build biome props, but the placement of caches/guards/obstacles is
/// already encoded by `ExpeditionLayout` itself.
struct ExpeditionLayoutDescriptor: Equatable {
    let regionID: String
    let baseColor: SIMDColorComponents
    let accentColor: SIMDColorComponents
    /// Cluster centroids in world coordinates (2-4 clusters).  The scene
    /// renders the biome signature by drawing a few small props around
    /// each centroid without changing gameplay collision.
    let biomeClusters: [CGPoint]
    /// Optional lantern light color used by the trailhead copy and a
    /// few archway warm lights.
    let lanternTint: SIMDColorComponents

    /// Build a fully populated layout for the given region + seed.
    /// The placement values are encoded directly per section 6.2.
    static func makeLayout(for regionID: String, seed: Int) -> ExpeditionLayout {
        let caches: [ExpeditionCachePlacement]
        let guards: [ExpeditionGuardPlacement]
        let obstacles: [ExpeditionObstacleRect]

        switch regionID {
        case "frostwood":
            caches = [
                ExpeditionCachePlacement(id: "cache.a", position: CGPoint(x: -330, y: -245), facing: 1),
                ExpeditionCachePlacement(id: "cache.b", position: CGPoint(x: 210, y: 105), facing: -1),
                ExpeditionCachePlacement(id: "cache.c", position: CGPoint(x: -190, y: 490), facing: 1)
            ]
            guards = [
                ExpeditionGuardPlacement(id: "guard.a", position: CGPoint(x: 195, y: -25),
                                         home: CGPoint(x: 195, y: -25), facing: -1),
                ExpeditionGuardPlacement(id: "guard.b", position: CGPoint(x: -155, y: 350),
                                         home: CGPoint(x: -155, y: 350), facing: 1)
            ]
            obstacles = frostwoodObstacles()

        case "icefall_pass":
            caches = [
                ExpeditionCachePlacement(id: "cache.a", position: CGPoint(x: 315, y: -285), facing: -1),
                ExpeditionCachePlacement(id: "cache.b", position: CGPoint(x: -245, y: 125), facing: 1),
                ExpeditionCachePlacement(id: "cache.c", position: CGPoint(x: 245, y: 500), facing: -1)
            ]
            guards = [
                ExpeditionGuardPlacement(id: "guard.a", position: CGPoint(x: 130, y: 55),
                                         home: CGPoint(x: 130, y: 55), facing: 1),
                ExpeditionGuardPlacement(id: "guard.b", position: CGPoint(x: -120, y: 390),
                                         home: CGPoint(x: -120, y: 390), facing: -1)
            ]
            obstacles = icefallPassObstacles()

        case "aurora_basin":
            caches = [
                ExpeditionCachePlacement(id: "cache.a", position: CGPoint(x: -300, y: -180), facing: 1),
                ExpeditionCachePlacement(id: "cache.b", position: CGPoint(x: 285, y: 175), facing: -1),
                ExpeditionCachePlacement(id: "cache.c", position: CGPoint(x: -25, y: 555), facing: 1)
            ]
            guards = [
                ExpeditionGuardPlacement(id: "guard.a", position: CGPoint(x: 100, y: 10),
                                         home: CGPoint(x: 100, y: 10), facing: -1),
                ExpeditionGuardPlacement(id: "guard.b", position: CGPoint(x: -170, y: 415),
                                         home: CGPoint(x: -170, y: 415), facing: 1)
            ]
            obstacles = auroraBasinObstacles()

        case "whiteout_ridge":
            caches = [
                ExpeditionCachePlacement(id: "cache.a", position: CGPoint(x: 280, y: -200), facing: -1),
                ExpeditionCachePlacement(id: "cache.b", position: CGPoint(x: -300, y: 210), facing: 1),
                ExpeditionCachePlacement(id: "cache.c", position: CGPoint(x: 245, y: 540), facing: -1)
            ]
            guards = [
                ExpeditionGuardPlacement(id: "guard.a", position: CGPoint(x: -70, y: 5),
                                         home: CGPoint(x: -70, y: 5), facing: 1),
                ExpeditionGuardPlacement(id: "guard.b", position: CGPoint(x: 135, y: 390),
                                         home: CGPoint(x: 135, y: 390), facing: -1)
            ]
            obstacles = whiteoutRidgeObstacles()

        case "glacial_crown":
            caches = [
                ExpeditionCachePlacement(id: "cache.a", position: CGPoint(x: -280, y: -270), facing: 1),
                ExpeditionCachePlacement(id: "cache.b", position: CGPoint(x: 300, y: 80), facing: -1),
                ExpeditionCachePlacement(id: "cache.c", position: CGPoint(x: -280, y: 515), facing: 1)
            ]
            guards = [
                ExpeditionGuardPlacement(id: "guard.a", position: CGPoint(x: 95, y: -55),
                                         home: CGPoint(x: 95, y: -55), facing: -1),
                ExpeditionGuardPlacement(id: "guard.b", position: CGPoint(x: -155, y: 365),
                                         home: CGPoint(x: -155, y: 365), facing: 1)
            ]
            obstacles = glacialCrownObstacles()

        case "polar_night":
            caches = [
                ExpeditionCachePlacement(id: "cache.a", position: CGPoint(x: 290, y: -235), facing: -1),
                ExpeditionCachePlacement(id: "cache.b", position: CGPoint(x: -280, y: 145), facing: 1),
                ExpeditionCachePlacement(id: "cache.c", position: CGPoint(x: 40, y: 540), facing: 1)
            ]
            guards = [
                ExpeditionGuardPlacement(id: "guard.a", position: CGPoint(x: -115, y: -15),
                                         home: CGPoint(x: -115, y: -15), facing: 1),
                ExpeditionGuardPlacement(id: "guard.b", position: CGPoint(x: 170, y: 405),
                                         home: CGPoint(x: 170, y: 405), facing: -1)
            ]
            obstacles = polarNightObstacles()

        default:
            // Unknown region ID — return a small, safe frostwood-flavoured layout
            // so a force-quit save with a corrupt regionID still loads.
            caches = [
                ExpeditionCachePlacement(id: "cache.a", position: CGPoint(x: -300, y: -200), facing: 1),
                ExpeditionCachePlacement(id: "cache.b", position: CGPoint(x: 200, y: 100), facing: -1),
                ExpeditionCachePlacement(id: "cache.c", position: CGPoint(x: -150, y: 500), facing: 1)
            ]
            guards = [
                ExpeditionGuardPlacement(id: "guard.a", position: CGPoint(x: 150, y: -50),
                                         home: CGPoint(x: 150, y: -50), facing: -1),
                ExpeditionGuardPlacement(id: "guard.b", position: CGPoint(x: -150, y: 300),
                                         home: CGPoint(x: -150, y: 300), facing: 1)
            ]
            obstacles = frostwoodObstacles()
        }

        // Apply a small deterministic offset to obstacle rectangles so a
        // run with a different seed feels slightly different while keeping
        // the safe corridors readable.  Seed offsets are capped at 24 pts.
        let offsetX = CGFloat((seed % 47) - 23)
        let offsetY = CGFloat(((seed / 47) % 47) - 23)
        let adjustedObstacles: [ExpeditionObstacleRect] = obstacles.map { obstacle in
            let nudged = obstacle.rect.offsetBy(dx: offsetX * 0.4, dy: offsetY * 0.4)
            return ExpeditionObstacleRect(id: obstacle.id, rect: nudged)
        }

        return ExpeditionLayout(
            bounds: ExpeditionLayout.sharedBounds,
            spawn: CGPoint(x: 0, y: -630),
            returnGatePosition: CGPoint(x: 0, y: -675),
            caches: caches,
            guards: guards,
            obstacles: adjustedObstacles,
            seed: seed
        )
    }

    /// Visual descriptor for a given region ID.
    static func descriptor(for regionID: String) -> ExpeditionLayoutDescriptor {
        switch regionID {
        case "frostwood":
            return ExpeditionLayoutDescriptor(
                regionID: "frostwood",
                baseColor: SIMDColorComponents(red: 0.62, green: 0.74, blue: 0.86),
                accentColor: SIMDColorComponents(red: 0.96, green: 0.65, blue: 0.18),
                biomeClusters: [
                    CGPoint(x: -340, y: -180), CGPoint(x: 280, y: -260),
                    CGPoint(x: -260, y: 380), CGPoint(x: 340, y: 460)
                ],
                lanternTint: SIMDColorComponents(red: 1.0, green: 0.72, blue: 0.32)
            )
        case "icefall_pass":
            return ExpeditionLayoutDescriptor(
                regionID: "icefall_pass",
                baseColor: SIMDColorComponents(red: 0.36, green: 0.72, blue: 0.94),
                accentColor: SIMDColorComponents(red: 0.96, green: 1.0, blue: 1.0),
                biomeClusters: [
                    CGPoint(x: 320, y: -240), CGPoint(x: -310, y: -160),
                    CGPoint(x: -240, y: 440), CGPoint(x: 280, y: 480)
                ],
                lanternTint: SIMDColorComponents(red: 0.78, green: 0.95, blue: 1.0)
            )
        case "aurora_basin":
            return ExpeditionLayoutDescriptor(
                regionID: "aurora_basin",
                baseColor: SIMDColorComponents(red: 0.34, green: 0.92, blue: 0.78),
                accentColor: SIMDColorComponents(red: 0.62, green: 0.55, blue: 1.0),
                biomeClusters: [
                    CGPoint(x: -320, y: -120), CGPoint(x: 300, y: 140),
                    CGPoint(x: 0, y: 480)
                ],
                lanternTint: SIMDColorComponents(red: 0.55, green: 1.0, blue: 0.78)
            )
        case "whiteout_ridge":
            return ExpeditionLayoutDescriptor(
                regionID: "whiteout_ridge",
                baseColor: SIMDColorComponents(red: 0.78, green: 0.84, blue: 0.92),
                accentColor: SIMDColorComponents(red: 0.22, green: 0.30, blue: 0.40),
                biomeClusters: [
                    CGPoint(x: -360, y: -180), CGPoint(x: 340, y: -160),
                    CGPoint(x: 320, y: 380)
                ],
                lanternTint: SIMDColorComponents(red: 0.95, green: 0.98, blue: 1.0)
            )
        case "glacial_crown":
            return ExpeditionLayoutDescriptor(
                regionID: "glacial_crown",
                baseColor: SIMDColorComponents(red: 0.78, green: 0.88, blue: 0.96),
                accentColor: SIMDColorComponents(red: 0.40, green: 0.55, blue: 0.78),
                biomeClusters: [
                    CGPoint(x: 0, y: 280),
                    CGPoint(x: -340, y: 100), CGPoint(x: 340, y: 80),
                    CGPoint(x: 0, y: -200)
                ],
                lanternTint: SIMDColorComponents(red: 0.72, green: 0.88, blue: 1.0)
            )
        case "polar_night":
            return ExpeditionLayoutDescriptor(
                regionID: "polar_night",
                baseColor: SIMDColorComponents(red: 0.18, green: 0.26, blue: 0.42),
                accentColor: SIMDColorComponents(red: 0.95, green: 0.84, blue: 0.42),
                biomeClusters: [
                    CGPoint(x: 360, y: -200), CGPoint(x: -340, y: 200),
                    CGPoint(x: 200, y: 500)
                ],
                lanternTint: SIMDColorComponents(red: 1.0, green: 0.84, blue: 0.46)
            )
        default:
            return descriptor(for: "frostwood")
        }
    }

    // MARK: Obstacle tables

    /// Each region has 6-10 obstacles.  Rectangles describe the solid
    /// footprint the chief and bears collide against; the visual prop is
    /// drawn smaller inside that rectangle by `ExpeditionObstacleNode`.
    private static func frostwoodObstacles() -> [ExpeditionObstacleRect] {
        [
            ExpeditionObstacleRect(id: "rock.a",
                rect: CGRect(x: -260, y: -110, width: 110, height: 90)),
            ExpeditionObstacleRect(id: "rock.b",
                rect: CGRect(x: 240, y: -200, width: 120, height: 100)),
            ExpeditionObstacleRect(id: "tree.a",
                rect: CGRect(x: -380, y: 100, width: 90, height: 100)),
            ExpeditionObstacleRect(id: "tree.b",
                rect: CGRect(x: 360, y: 50, width: 90, height: 100)),
            ExpeditionObstacleRect(id: "drift.a",
                rect: CGRect(x: -130, y: 320, width: 220, height: 70)),
            ExpeditionObstacleRect(id: "drift.b",
                rect: CGRect(x: 60, y: 530, width: 240, height: 70)),
            ExpeditionObstacleRect(id: "log.a",
                rect: CGRect(x: 260, y: 300, width: 100, height: 70))
        ]
    }

    private static func icefallPassObstacles() -> [ExpeditionObstacleRect] {
        [
            ExpeditionObstacleRect(id: "shelf.a",
                rect: CGRect(x: -300, y: -260, width: 240, height: 70)),
            ExpeditionObstacleRect(id: "shelf.b",
                rect: CGRect(x: 60, y: -150, width: 240, height: 70)),
            ExpeditionObstacleRect(id: "shelf.c",
                rect: CGRect(x: -240, y: 80, width: 220, height: 70)),
            ExpeditionObstacleRect(id: "ice.a",
                rect: CGRect(x: 200, y: 250, width: 240, height: 80)),
            ExpeditionObstacleRect(id: "ice.b",
                rect: CGRect(x: -260, y: 320, width: 220, height: 70)),
            ExpeditionObstacleRect(id: "rock.c",
                rect: CGRect(x: 300, y: -380, width: 90, height: 80)),
            ExpeditionObstacleRect(id: "rock.d",
                rect: CGRect(x: -330, y: 470, width: 100, height: 80)),
            ExpeditionObstacleRect(id: "log.b",
                rect: CGRect(x: 0, y: 380, width: 100, height: 60))
        ]
    }

    private static func auroraBasinObstacles() -> [ExpeditionObstacleRect] {
        [
            ExpeditionObstacleRect(id: "barrier.a",
                rect: CGRect(x: -300, y: -30, width: 200, height: 60)),
            ExpeditionObstacleRect(id: "barrier.b",
                rect: CGRect(x: 120, y: 200, width: 220, height: 60)),
            ExpeditionObstacleRect(id: "barrier.c",
                rect: CGRect(x: -260, y: 360, width: 200, height: 60)),
            ExpeditionObstacleRect(id: "crystal.a",
                rect: CGRect(x: 280, y: -160, width: 90, height: 110)),
            ExpeditionObstacleRect(id: "crystal.b",
                rect: CGRect(x: -330, y: 200, width: 100, height: 100)),
            ExpeditionObstacleRect(id: "flag.a",
                rect: CGRect(x: 0, y: -300, width: 60, height: 60)),
            ExpeditionObstacleRect(id: "flag.b",
                rect: CGRect(x: 200, y: 460, width: 60, height: 60))
        ]
    }

    private static func whiteoutRidgeObstacles() -> [ExpeditionObstacleRect] {
        [
            ExpeditionObstacleRect(id: "snowwall.a",
                rect: CGRect(x: -360, y: -100, width: 240, height: 60)),
            ExpeditionObstacleRect(id: "snowwall.b",
                rect: CGRect(x: 120, y: 130, width: 240, height: 60)),
            ExpeditionObstacleRect(id: "snowwall.c",
                rect: CGRect(x: -300, y: 360, width: 240, height: 60)),
            ExpeditionObstacleRect(id: "pine.dead.a",
                rect: CGRect(x: 280, y: -260, width: 80, height: 100)),
            ExpeditionObstacleRect(id: "pine.dead.b",
                rect: CGRect(x: -340, y: 220, width: 80, height: 100)),
            ExpeditionObstacleRect(id: "pine.dead.c",
                rect: CGRect(x: 320, y: 480, width: 80, height: 100)),
            ExpeditionObstacleRect(id: "ridge.a",
                rect: CGRect(x: -100, y: 280, width: 80, height: 60))
        ]
    }

    private static func glacialCrownObstacles() -> [ExpeditionObstacleRect] {
        [
            ExpeditionObstacleRect(id: "crown.a",
                rect: CGRect(x: -300, y: -100, width: 200, height: 60)),
            ExpeditionObstacleRect(id: "crown.b",
                rect: CGRect(x: 100, y: 180, width: 200, height: 60)),
            ExpeditionObstacleRect(id: "crown.c",
                rect: CGRect(x: -240, y: 410, width: 200, height: 60)),
            ExpeditionObstacleRect(id: "arch.a",
                rect: CGRect(x: 0, y: -360, width: 120, height: 60)),
            ExpeditionObstacleRect(id: "arch.b",
                rect: CGRect(x: -380, y: 120, width: 100, height: 60)),
            ExpeditionObstacleRect(id: "rock.e",
                rect: CGRect(x: 340, y: 320, width: 100, height: 100))
        ]
    }

    private static func polarNightObstacles() -> [ExpeditionObstacleRect] {
        [
            ExpeditionObstacleRect(id: "island.a",
                rect: CGRect(x: -300, y: -150, width: 200, height: 60)),
            ExpeditionObstacleRect(id: "island.b",
                rect: CGRect(x: 120, y: 50, width: 200, height: 60)),
            ExpeditionObstacleRect(id: "island.c",
                rect: CGRect(x: -220, y: 320, width: 200, height: 60)),
            ExpeditionObstacleRect(id: "rock.f",
                rect: CGRect(x: 360, y: -260, width: 100, height: 80)),
            ExpeditionObstacleRect(id: "rock.g",
                rect: CGRect(x: -360, y: 60, width: 100, height: 80)),
            ExpeditionObstacleRect(id: "rock.h",
                rect: CGRect(x: 360, y: 280, width: 100, height: 80)),
            ExpeditionObstacleRect(id: "drift.c",
                rect: CGRect(x: -40, y: 460, width: 200, height: 60))
        ]
    }
}

// MARK: - Color helpers

/// Plain RGB triple used for descriptor color storage.  Decoupled from
/// SpriteKit so the layout layer never imports the scene module.
struct SIMDColorComponents: Equatable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat
}
