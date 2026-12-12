//
//  ArtSpec.swift
//  whiteout Idle
//
//  A2: the code-side copy of plan/ASSET_SPEC.md §5 and §8 (spec v1.0).
//  Cell sizes and anchors are in points; anims are name:frames@fps with an
//  optional impact frame. Keep in sync with ASSET_SPEC when it changes.
//

import CoreGraphics
import Foundation

nonisolated enum ArtDirection: String, CaseIterable, Equatable {
    case fr, bk
}

nonisolated struct ArtAnim: Equatable {
    let name: String
    let frames: Int
    let fps: Double
    let impactFrame: Int?

    init(_ name: String, _ frames: Int, _ fps: Double, impact: Int? = nil) {
        self.name = name
        self.frames = frames
        self.fps = fps
        self.impactFrame = impact
    }

    var duration: TimeInterval { Double(frames) / fps }
    var impactTime: TimeInterval? { impactFrame.map { Double($0) / fps } }
}

nonisolated struct ArtCategory: Equatable {
    let cell: CGSize
    let anchor: CGPoint

    static let character = ArtCategory(cell: CGSize(width: 128, height: 128), anchor: CGPoint(x: 0.50, y: 0.16))
    static let enemy = ArtCategory(cell: CGSize(width: 224, height: 224), anchor: CGPoint(x: 0.50, y: 0.28))
    static let building = ArtCategory(cell: CGSize(width: 384, height: 384), anchor: CGPoint(x: 0.50, y: 0.08))
    static let station = ArtCategory(cell: CGSize(width: 192, height: 192), anchor: CGPoint(x: 0.50, y: 0.15))
    static let tree = ArtCategory(cell: CGSize(width: 128, height: 176), anchor: CGPoint(x: 0.50, y: 0.06))
    static let smallProp = ArtCategory(cell: CGSize(width: 64, height: 64), anchor: CGPoint(x: 0.50, y: 0.15))
    static let largeProp = ArtCategory(cell: CGSize(width: 128, height: 128), anchor: CGPoint(x: 0.50, y: 0.15))
    static let expeditionStructure = ArtCategory(cell: CGSize(width: 288, height: 288), anchor: CGPoint(x: 0.50, y: 0.08))
    static let expeditionObstacle = ArtCategory(cell: CGSize(width: 192, height: 192), anchor: CGPoint(x: 0.50, y: 0.12))
    static let cache = ArtCategory(cell: CGSize(width: 128, height: 128), anchor: CGPoint(x: 0.50, y: 0.12))
    static let carryItem = ArtCategory(cell: CGSize(width: 48, height: 48), anchor: CGPoint(x: 0.50, y: 0.50))
    static let icon = ArtCategory(cell: CGSize(width: 64, height: 64), anchor: CGPoint(x: 0.50, y: 0.50))
    static let fx = ArtCategory(cell: CGSize(width: 64, height: 64), anchor: CGPoint(x: 0.50, y: 0.50))
}

nonisolated struct ArtSpecEntry: Equatable {
    let id: String
    let category: ArtCategory
    /// Empty for non-directional assets (loops, props). Frame names then
    /// omit the direction token: `bld_furnace_lit_00`.
    let dirs: [ArtDirection]
    let anims: [ArtAnim]
    /// ASSET_SPEC atlas name, used for preloading.
    let atlas: String

    func anim(_ name: String) -> ArtAnim? { anims.first { $0.name == name } }
}

nonisolated enum ArtSpec {
    private static let both: [ArtDirection] = [.fr, .bk]

    /// Animated ids (ASSET_SPEC §8.1, §8.3, §8.4, §8.5).
    static let entries: [String: ArtSpecEntry] = {
        let list: [ArtSpecEntry] = [
            // §8.1 characters and enemies (atlas = id)
            ArtSpecEntry(id: "chr_chief", category: .character, dirs: both,
                         anims: [ArtAnim("idle", 6, 8), ArtAnim("walk", 8, 12), ArtAnim("swing", 6, 16.7, impact: 3)],
                         atlas: "chr_chief"),
            ArtSpecEntry(id: "chr_lumberjack", category: .character, dirs: both,
                         anims: [ArtAnim("idle", 4, 6), ArtAnim("walk", 8, 12), ArtAnim("chop", 6, 15, impact: 3)],
                         atlas: "chr_lumberjack"),
            ArtSpecEntry(id: "chr_villager_a", category: .character, dirs: both,
                         anims: [ArtAnim("idle", 4, 6), ArtAnim("walk", 8, 12), ArtAnim("cheer", 4, 10)],
                         atlas: "chr_villager_a"),
            ArtSpecEntry(id: "chr_villager_b", category: .character, dirs: both,
                         anims: [ArtAnim("idle", 4, 6), ArtAnim("walk", 8, 12), ArtAnim("cheer", 4, 10)],
                         atlas: "chr_villager_b"),
            ArtSpecEntry(id: "enm_bear", category: .enemy, dirs: both,
                         anims: [ArtAnim("idle", 6, 8), ArtAnim("walk", 8, 10), ArtAnim("attack", 6, 12, impact: 3),
                                 ArtAnim("die", 6, 12)],
                         atlas: "enm_bear"),
            ArtSpecEntry(id: "enm_bear_storm", category: .enemy, dirs: both,
                         anims: [ArtAnim("idle", 6, 8), ArtAnim("walk", 8, 10), ArtAnim("attack", 6, 12, impact: 3),
                                 ArtAnim("die", 6, 12)],
                         atlas: "enm_bear_storm"),
            ArtSpecEntry(id: "chr_hunter", category: .character, dirs: both,
                         anims: [ArtAnim("idle", 4, 6), ArtAnim("walk", 8, 12), ArtAnim("attack", 6, 15, impact: 3)],
                         atlas: "chr_hunter"),
            ArtSpecEntry(id: "chr_server", category: .character, dirs: both,
                         anims: [ArtAnim("idle", 4, 6), ArtAnim("walk", 8, 12), ArtAnim("serve", 4, 10)],
                         atlas: "chr_server"),
            ArtSpecEntry(id: "chr_runner", category: .character, dirs: both,
                         anims: [ArtAnim("idle", 4, 6), ArtAnim("walk", 8, 12)],
                         atlas: "chr_runner"),
            // §8.3 / §8.4 / §8.5 non-directional loops and one-shots
            ArtSpecEntry(id: "bld_furnace", category: .station, dirs: [],
                         anims: [ArtAnim("lit", 8, 10)], atlas: "prp_camp"),
            ArtSpecEntry(id: "prp_cookstation", category: .station, dirs: [],
                         anims: [ArtAnim("cook", 4, 8)], atlas: "prp_camp"),
            ArtSpecEntry(id: "exp_cache_open", category: .cache, dirs: [],
                         anims: [ArtAnim("", 6, 12)], atlas: "exp_common"),
            ArtSpecEntry(id: "fx_beacon_glow", category: ArtCategory(cell: CGSize(width: 256, height: 256),
                                                                    anchor: CGPoint(x: 0.5, y: 0.5)),
                         dirs: [], anims: [ArtAnim("", 8, 10)], atlas: "fx"),
            ArtSpecEntry(id: "fx_hit", category: ArtCategory(cell: CGSize(width: 96, height: 96),
                                                            anchor: CGPoint(x: 0.5, y: 0.5)),
                         dirs: [], anims: [ArtAnim("", 6, 20)], atlas: "fx"),
            ArtSpecEntry(id: "fx_levelup", category: ArtCategory(cell: CGSize(width: 192, height: 192),
                                                                anchor: CGPoint(x: 0.5, y: 0.5)),
                         dirs: [], anims: [ArtAnim("", 8, 15)], atlas: "fx")
        ]
        return Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }()

    /// Every ASSET_SPEC atlas name, for preloading whichever ones ship.
    static let atlasNames: [String] = {
        let animated = Set(entries.values.map(\.atlas))
        let statics: Set<String> = ["bld_camp", "prp_camp", "res_items", "exp_common", "fx", "ui"]
        return animated.union(statics).sorted()
    }()

    /// One P0 id per static atlas, used to tell whether that atlas ships.
    static let atlasProbeIDs: [String: String] = [
        "bld_camp": "bld_townhall_t1",
        "prp_camp": "prp_pine_a",
        "res_items": "res_plank",
        "exp_common": "exp_cache_locked",
        "fx": "fx_shadow_blob",
        "ui": "ui_panel_9"
    ]

    // MARK: Static id helpers (call-site mappings live here, not in nodes)

    /// The resting frame of an animated character, used where code shows a
    /// single still sprite.
    static func stillFrame(_ asset: String) -> String {
        "\(asset)_idle_fr_00"
    }

    /// Ground footprints (width × depth, metres) from the manifest notes, for
    /// collision boxes (A15 step 3). Origin is the footprint's front-centre.
    static let footprints: [String: CGSize] = [
        "bld_townhall_t1": CGSize(width: 3.55, height: 2.56),
        "bld_cookhouse_t1": CGSize(width: 3.87, height: 2.48),
        "bld_hunterlodge_t1": CGSize(width: 3.54, height: 2.62),
        "bld_lumbermill_t1": CGSize(width: 4.00, height: 2.65),
        "bld_furnace": CGSize(width: 1.54, height: 1.33),
        "prp_cookstation": CGSize(width: 1.48, height: 1.25),
        "prp_counter_t1": CGSize(width: 1.46, height: 0.83),
        "prp_counter_t2": CGSize(width: 1.72, height: 0.83),
        "prp_sellpad": CGSize(width: 1.46, height: 0.83),
        "prp_buypad_active": CGSize(width: 1.59, height: 1.21)
    ]
    static let pointsPerMetre: CGFloat = 64
    /// The 50° camera elevation shortens ground depth on screen by sin 50°.
    static let depthForeshortening: CGFloat = 0.766

    /// Screen-space footprint in points: half width and projected depth.
    static func screenFootprint(_ id: String) -> (halfWidth: CGFloat, depth: CGFloat)? {
        guard let metres = footprints[id] else { return nil }
        return (metres.width * pointsPerMetre / 2, metres.height * pointsPerMetre * depthForeshortening)
    }

    /// B ships three pine variants (art-drop-02); legacy art has one.
    static let pineVariants = ["prp_pine_a", "prp_pine_b", "prp_pine_c"]
    static func pineVariant(_ seed: Int) -> String { pineVariants[abs(seed) % pineVariants.count] }
    static let smallRockVariants = ["prp_rock_s_a", "prp_rock_s_b"]

    /// Building tiers: project level 1 → t1, 2-3 → t2, 4+ → t3.
    static func buildingTier(level: Int) -> Int {
        level >= 4 ? 3 : (level >= 2 ? 2 : 1)
    }

    /// Short art name for each frontier region (ground tiles, obstacles).
    /// A15 (art-drop-07): B's three obstacle props per region (ASSET_SPEC
    /// §8.4), picked by the layout obstacle's type prefix. Unknown prefixes
    /// rotate through the region's three props by suffix letter (D-012).
    static func expeditionObstacleArt(regionID: String, obstacleID: String) -> String? {
        let table: [String: (props: [String], byPrefix: [String: String])] = [
            "frostwood": (["pinecluster", "drift", "rangerlantern"],
                          ["tree": "pinecluster", "drift": "drift", "rock": "drift", "log": "rangerlantern"]),
            "icefall_pass": (["iceshelf", "iceshard", "streamrock"],
                             ["shelf": "iceshelf", "ice": "iceshard", "rock": "streamrock", "log": "streamrock"]),
            "aurora_basin": (["crystal", "surveyflag", "crescentwall"],
                             ["barrier": "crescentwall", "crystal": "crystal", "flag": "surveyflag"]),
            "whiteout_ridge": (["deadpines", "snowwall", "windrock"],
                               ["snowwall": "snowwall", "pine": "deadpines", "ridge": "windrock"]),
            "glacial_crown": (["icearch", "palerock", "frozenpillar"],
                              ["crown": "frozenpillar", "arch": "icearch", "rock": "palerock"]),
            "polar_night": (["darkrock", "lanternpool", "starcrystal"],
                            ["island": "darkrock", "drift": "darkrock", "rock": "starcrystal"])
        ]
        let regionNames = ["frostwood": "frostwood", "icefall_pass": "icefall", "aurora_basin": "aurora",
                           "whiteout_ridge": "ridge", "glacial_crown": "crown", "polar_night": "polarnight"]
        guard let entry = table[regionID], let region = regionNames[regionID] else { return nil }
        let parts = obstacleID.split(separator: ".")
        let prefix = parts.first.map(String.init) ?? obstacleID
        let suffix = parts.last.flatMap { $0.unicodeScalars.first?.value } ?? 0
        var name = entry.byPrefix[prefix] ?? entry.props[Int(suffix) % entry.props.count]
        // Polar night alternates its two small props so rock rows don't repeat.
        if regionID == "polar_night", prefix == "rock", suffix % 2 == 0 { name = "lanternpool" }
        return "exp_\(region)_\(name)"
    }

    static func regionArtName(_ region: FrontierRegion) -> String {
        switch region {
        case .frostwood: return "frostwood"
        case .icefallPass: return "icefall"
        case .auroraBasin: return "aurora"
        case .whiteoutRidge: return "ridge"
        case .glacialCrown: return "crown"
        case .polarNight: return "polarnight"
        }
    }

    /// Carried / displayed resources.
    static func resourceID(for kind: CarryKind) -> String {
        switch kind {
        case .plank: return "res_plank"
        case .rawMeat: return "res_meat_raw"
        case .cookedMeat: return "res_meat_cooked"
        case .rawFish: return "res_fish_raw"
        case .cookedFish: return "res_fish_smoked"
        }
    }

    /// HUD pill icons keyed by their legacy image name.
    static let hudIconIDs: [String: String] = [
        "wood_bundle": "ico_plank",
        "meat_raw": "ico_meat",
        "meat_cooked": "ico_meal",
        "arctic_fish": "ico_fish"
    ]
}
