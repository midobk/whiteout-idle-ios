//
//  ArtCatalog.swift
//  whiteout Idle
//
//  A2: the one place that turns image names into textures. Every call site
//  asks for an ASSET_SPEC id plus the legacy placeholder name. When Agent B's
//  art for the id ships, it is used; until then the legacy image is, so the
//  game looks identical with no new art.
//

import SpriteKit
import UIKit

enum ArtCatalog {
    /// Existence probe; tests swap it out. Asset-catalog sprite-atlas
    /// images resolve through `UIImage(named:)` like plain imagesets.
    static var imageExists: (String) -> Bool = { UIImage(named: $0) != nil }

    private static var existence: [String: Bool] = [:]
    private static var frameCache: [String: [SKTexture]] = [:]

    /// Clears memoized lookups (tests, or after an art hot-swap).
    static func resetCache() {
        existence.removeAll()
        frameCache.removeAll()
    }

    static func has(_ name: String) -> Bool {
        if let known = existence[name] { return known }
        let found = imageExists(name)
        existence[name] = found
        return found
    }

    /// The image name that will actually be loaded for `id`.
    static func resolvedName(_ id: String, fallback: String) -> String {
        has(id) ? id : fallback
    }

    static func texture(_ id: String, fallback: String) -> SKTexture {
        SKTexture(imageNamed: resolvedName(id, fallback: fallback))
    }

    /// Same sizing as `SKSpriteNode(imageNamed:)`: the node takes the
    /// texture's point size.
    static func sprite(_ id: String, fallback: String) -> SKSpriteNode {
        SKSpriteNode(texture: texture(id, fallback: fallback))
    }

    /// A15: once B's image for `id` ships, the sprite takes the manifest cell
    /// size and anchor (ASSET_SPEC §5) so feet/bases sit on the node origin.
    /// Without the art it keeps the legacy size/anchor and returns false.
    /// A15: B's sprite at its manifest cell and anchor when the art ships
    /// (optionally scaled uniformly to `artWidth` pt for decor that keeps a
    /// legacy footprint), otherwise the legacy image at its legacy geometry.
    static func specSprite(_ id: String, category: ArtCategory, fallback: String,
                           legacySize: CGSize, legacyAnchor: CGPoint = CGPoint(x: 0.5, y: 0.5),
                           artWidth: CGFloat? = nil) -> SKSpriteNode {
        let node = sprite(id, fallback: fallback)
        if has(id) {
            let scale = artWidth.map { $0 / category.cell.width } ?? 1
            node.size = CGSize(width: category.cell.width * scale, height: category.cell.height * scale)
            node.anchorPoint = category.anchor
        } else {
            node.size = legacySize
            node.anchorPoint = legacyAnchor
        }
        node.texture?.filteringMode = .linear
        return node
    }

    /// Nine-slice insets in points (manifest notes, art-drop-03).
    static let nineSliceInsets: [String: CGFloat] = [
        "ui_panel_9": 32, "ui_pill_9": 18,
        "ui_btn_primary_9": 24, "ui_btn_secondary_9": 24, "ui_btn_ad_9": 24
    ]

    /// B's nine-slice at `size`. Cards shorter than both insets are drawn at
    /// k× and scaled by 1/k so the corners shrink instead of distorting.
    static func nineSlice(_ id: String, size: CGSize) -> SKNode? {
        guard has(id), let inset = nineSliceInsets[id] else { return nil }
        let texture = SKTexture(imageNamed: id)
        texture.filteringMode = .linear
        let cell = texture.size()
        let sprite = SKSpriteNode(texture: texture)
        sprite.centerRect = CGRect(x: inset / cell.width, y: inset / cell.height,
                                   width: max(0.01, (cell.width - 2 * inset) / cell.width),
                                   height: max(0.01, (cell.height - 2 * inset) / cell.height))
        let k = max(1, (2 * inset + 2) / max(1, min(size.width, size.height)))
        sprite.scale(to: CGSize(width: size.width * k, height: size.height * k))
        let holder = SKNode()
        holder.setScale(1 / k)
        holder.addChild(sprite)
        return holder
    }

    /// A15 (art-drop-03): swaps a legacy HUD card shape for B's nine-slice,
    /// keeping its position, z and alpha. Returns the shape when no art ships.
    static func skin(_ shape: SKShapeNode, with id: String, size: CGSize) -> SKNode {
        guard let card = nineSlice(id, size: size) else { return shape }
        card.position = shape.position
        // Below the labels/icons that share the parent (sibling order is ignored).
        card.zPosition = shape.zPosition - 0.5
        card.alpha = shape.alpha * 0.96
        return card
    }

    @discardableResult
    static func applySpecGeometry(_ sprite: SKSpriteNode, id: String, category: ArtCategory) -> Bool {
        guard has(id) else { return false }
        sprite.size = category.cell
        sprite.anchorPoint = category.anchor
        return true
    }

    // MARK: Frames

    /// `chr_chief_walk_fr_03`, `bld_furnace_lit_07`, `fx_hit_02`.
    nonisolated static func frameName(asset: String, anim: String, dir: ArtDirection?, index: Int) -> String {
        var parts = [asset]
        if !anim.isEmpty { parts.append(anim) }
        if let dir { parts.append(dir.rawValue) }
        parts.append(String(format: "%02d", index))
        return parts.joined(separator: "_")
    }

    /// Frame names from the ArtSpec table. Empty when the asset or anim is
    /// unknown, or when the direction is not one the asset ships (the bear's
    /// `die` is front-only: a `bk` request falls back to `fr`).
    nonisolated static func frameNames(asset: String, anim: String, dir: ArtDirection?) -> [String] {
        guard let entry = ArtSpec.entries[asset], let spec = entry.anim(anim) else { return [] }
        let resolvedDir: ArtDirection? = entry.dirs.isEmpty ? nil : (dir ?? .fr)
        return (0..<spec.frames).map { frameName(asset: asset, anim: anim, dir: resolvedDir, index: $0) }
    }

    /// Textures for an animation, or `[]` if any frame is missing, so the
    /// caller keeps its legacy visual instead of showing a broken cycle.
    static func frames(asset: String, anim: String, dir: ArtDirection?) -> [SKTexture] {
        var names = frameNames(asset: asset, anim: anim, dir: dir)
        // ASSET_SPEC: the bear's `die` ships front-only.
        if dir == .bk, let first = names.first, !has(first) {
            names = frameNames(asset: asset, anim: anim, dir: .fr)
        }
        let key = names.first ?? "\(asset)|\(anim)"
        if let cached = frameCache[key] { return cached }
        guard !names.isEmpty, names.allSatisfy({ has($0) }) else {
            frameCache[key] = []
            return []
        }
        let textures = names.map { SKTexture(imageNamed: $0) }
        frameCache[key] = textures
        return textures
    }

    // MARK: Preload

    /// Preloads whichever ASSET_SPEC atlases ship in the bundle (none until
    /// art drops land). Never blocks; completion runs on the main queue.
    static func preloadAvailableAtlases(completion: (() -> Void)? = nil) {
        let available = ArtSpec.atlasNames.filter { atlasShips($0) }
        guard !available.isEmpty else {
            completion?()
            return
        }
        SKTextureAtlas.preloadTextureAtlasesNamed(available) { error, _ in
            DispatchQueue.main.async {
                if let error {
                    print("ArtCatalog: atlas preload failed: \(error.localizedDescription)")
                }
                completion?()
            }
        }
    }

    /// An atlas ships when one of its known frames resolves.
    private static func atlasShips(_ atlas: String) -> Bool {
        if let probe = ArtSpec.atlasProbeIDs[atlas], has(probe) { return true }
        return ArtSpec.entries.values
            .filter { $0.atlas == atlas }
            .compactMap { entry in entry.anims.first.flatMap { frameNames(asset: entry.id, anim: $0.name, dir: .fr).first } }
            .contains { has($0) }
    }
}
