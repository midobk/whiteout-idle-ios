//
//  RKTerrain.swift
//  whiteout Idle
//
//  The ground: a polar height field (fine near the camp, coarse with distance)
//  whose snow colour is baked into one texture, plus the mountain ring on the
//  horizon. Same shapes and colours as the approved storyboard.
//

import UIKit
import CryptoKit
import RealityKit
import simd

final class RKTerrain {
    enum Kind { case frostwood, gorge }

    /// Radius of the ground disc, in metres.
    nonisolated static let radius: Float = 165
    private nonisolated static let colorSize = 2048

    private var groundTexture: TextureResource?
    private weak var snowfield: ModelEntity?
    func tintSnow(_ color: UIColor) {
        guard let groundTexture else { return }
        snowfield?.model?.materials = [RKMat.matte(color, texture: groundTexture)]
    }

    let kind: Kind
    let root = Entity()
    private var trails: [[V2]] = []
    private var plaza: (center: V2, radius: Float)?
    private var footprintLayout = ""
    private var prints: [(at: V2, yaw: Float)] = []

    init(kind: Kind, trails: [[V2]] = [], plaza: (center: V2, radius: Float)? = nil) {
        self.kind = kind
        self.trails = trails
        self.plaza = plaza
    }

    /// Trodden paths and the packed ring around the furnace, drawn into the snow.
    func setPaths(trails: [[V2]], plaza: (center: V2, radius: Float)?) {
        self.trails = trails
        self.plaza = plaza
    }

    /// Footprints along a polyline, stamped into the ground texture.
    func addFootprints(along path: [V2], spacing: Float = 0.62) {
        footprintLayout += "/\(spacing.bitPattern):\(pathKey(path))"
        var side: Float = 1
        var carry: Float = 0
        for k in 0..<(path.count - 1) {
            let a = path[k], c = path[k + 1]
            let len = simd_distance(a, c)
            guard len > 0.01 else { continue }
            let dir = (c - a) / len
            var t = carry
            while t < len {
                let q = a + dir * t + V2(-dir.y, dir.x) * (0.14 * side)
                prints.append((q, atan2(dir.x, dir.y)))
                side = -side
                t += spacing
            }
            carry = t - len
        }
    }

    // Use source values instead of computed positions and yaw. Small
    // differences in SIMD and trig results between devices must not make
    // the same trail layout miss the bundled snow map.
    private func pathKey(_ path: [V2]) -> String {
        path.map { "\($0.x.bitPattern),\($0.y.bitPattern)" }.joined(separator: ";")
    }

    private func layoutKey() -> String {
        let paths = trails.map(pathKey).joined(separator: "/")
        let ring = plaza.map { "\(pathKey([$0.center])):\($0.radius.bitPattern)" } ?? "-"
        let key = "snow-v3-\(kind)-\(Self.colorSize)-\(paths)-\(ring)-\(footprintLayout)"
        return SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Height

    /// Rendering, actor placement and the snow baker share one elevation.
    func height(_ x: Float, _ z: Float) -> Float {
        Self.height(kind, x, z)
    }

    // MARK: - Build

    /// Builds the ground and the mountains. The colour bake runs off the main
    /// thread, so this is awaited while the game shows its loading screen.
    func build() async {
        var radii: [Float] = [0]
        var rad: Float = 0
        while rad < 26 { rad += 0.5; radii.append(rad) }
        while rad < 50 { rad += 1; radii.append(rad) }
        while rad < 90 { rad += 2.5; radii.append(rad) }
        while rad < RKTerrain.radius { rad += 6; radii.append(rad) }
        let mesh = Gen.polar(radii: radii, segments: 168, height: height)
        let uvs = mesh.p.map { RKTerrain.groundUV($0.x, $0.z) }

        let kind = self.kind
        let trails = self.trails
        let plaza = self.plaza
        let prints = self.prints
        let size = RKTerrain.colorSize
        let name = layoutKey()
        let pixels = await Task.detached(priority: .userInitiated) {
            // The shipping map is pre-baked. Development layouts that change
            // the trails or the palette still fall back to the terrain baker.
            if name == "bf1025b122f65eb95f0a57fb5a328bf94c80a0d3170030d6724a1c427e8bdcd9",
               let baked = Bundle.main.url(forResource: "Frostwood", withExtension: "lzfse"),
               let compressed = NSData(contentsOf: baked),
               let data = try? compressed.decompressed(using: .lzfse),
               data.length == size * size * 4 {
                return [UInt8](data as Data)
            }
            let url = URL.cachesDirectory.appending(path: name + ".rgba")
            if let data = try? Data(contentsOf: url), data.count == size * size * 4 {
                return [UInt8](data)
            }
            let pixels = RKTerrain.bakeGround(kind: kind, trails: trails, plaza: plaza, prints: prints, size: size)
            try? Data(pixels).write(to: url, options: .atomic)
            return pixels
        }.value

        if let image = RKTex.image(from: pixels, width: size, height: size),
           let texture = RKTex.texture(image),
           let resource = try? RKMesh.resource(positions: mesh.p, normals: mesh.n, indices: mesh.i,
                                                uvs: uvs, name: "ground") {
            let ground = ModelEntity(mesh: resource, materials: [RKMat.matte(.white, texture: texture)])
            // The ground receives shadows but never casts them: a low sun would
            // otherwise put the whole valley in the shadow of its own hills.
            ground.components.set(DynamicLightShadowComponent(castsShadow: false))
            root.addChild(ground)
            groundTexture = texture
            snowfield = ground
        }

        let range = RKTerrain.buildMountains()
        if let texture = RKTex.texture(RKTex.image(from: range.pixels, width: range.width, height: range.height)),
           let resource = try? RKMesh.resource(positions: range.mesh.p, normals: range.mesh.n,
                                               indices: range.mesh.i, uvs: range.uvs, name: "mountains") {
            let mountains = ModelEntity(mesh: resource, materials: [RKMat.matte(.white, texture: texture)])
            mountains.components.set(DynamicLightShadowComponent(castsShadow: false))
            root.addChild(mountains)
        }
    }

    /// Radial warp: the camp gets the texels, the far hills get what is left.
    /// A point at radius r maps to distance sqrt(r / R) from the texture centre.
    /// The returned v is the texture's: image row 0 (the top) is v = 1.
    static func groundUV(_ x: Float, _ z: Float) -> V2 {
        let r = sqrt(x * x + z * z)
        guard r > 1e-6 else { return V2(0.5, 0.5) }
        let rho = sqrt(min(r / radius, 1))
        return V2(0.5 + 0.5 * rho * x / r, 0.5 - 0.5 * rho * z / r)
    }

    /// The same point in the baked image: column and row, 0...1.
    private nonisolated static func groundTexel(_ x: Float, _ z: Float) -> V2 {
        let r = sqrt(x * x + z * z)
        guard r > 1e-6 else { return V2(0.5, 0.5) }
        let rho = sqrt(min(r / radius, 1))
        return V2(0.5 + 0.5 * rho * x / r, 0.5 + 0.5 * rho * z / r)
    }

    // MARK: - Ground colour

    private nonisolated static func groundColor(_ kind: Kind, _ x: Float, _ z: Float, _ r: Float, _ ny: Float,
                                    _ packed: Float) -> V4 {
        switch kind {
        case .frostwood:
            let shade = fbm(x * 0.12, z * 0.12, octaves: 3, seed: 31)
            var c = mixc(Pal.snowShade, Pal.snow, smoothstep(0.32, 0.78, shade + ny * 0.10))
            c = mixc(c, Pal.snowBlue, (1 - smoothstep(5, 14, r)) * 0.22)
            c = mixc(c, Pal.stoneDark, smoothstep(0.84, 0.6, ny) * 0.85)
            // Compacted ice sits below the softer snow along the paths.
            if packed > 0 {
                let grit = fbm(x * 2.8, z * 2.8, octaves: 2, seed: 61)
                let ice = mixc(Pal.iceDeep, Pal.snowBlue, 0.42 + 0.42 * grit)
                c = mixc(c, ice, smoothstep(0.02, 0.95, packed + (grit - 0.5) * 0.38) * 0.84)
            }
            return c
        case .gorge:
            let cx = sin(z * 0.11) * 2.2 + sin(z * 0.043 + 1) * 3
            let stream = smoothstep(2.4, 1.3, abs(x - cx - sin(z * 0.3) * 0.9))
            var c = mixc(Pal.snowShade, Pal.snow, smoothstep(0.3, 0.7, ny))
            c = mixc(c, Pal.ice, stream * 0.75)
            c = mixc(c, mixc(Pal.iceDeep, Pal.stone, 0.35), smoothstep(0.9, 0.55, ny) * 0.9)
            c = mixc(c, Pal.snowShade, packed * 0.55)
            return c
        }
    }

    /// 0...1: how trodden the snow is at a point (paths and the plaza).
    private nonisolated static func packed(_ q: V2, _ trails: [[V2]], _ plaza: (center: V2, radius: Float)?) -> Float {
        var t: Float = 0
        for trail in trails where trail.count > 1 {
            for k in 0..<(trail.count - 1) {
                let a = trail[k], ab = trail[k + 1] - trail[k]
                let l2 = simd_dot(ab, ab)
                let u = l2 > 0 ? clampf(simd_dot(q - a, ab) / l2, 0, 1) : 0
                t = max(t, 1 - smoothstep(0.4, 1.2, simd_distance(q, a + ab * u)))
            }
        }
        if let pl = plaza {
            t = max(t, 1 - smoothstep(0.2, 1.2, abs(simd_distance(q, pl.center) - pl.radius)))
        }
        return t
    }

    private nonisolated static func height(_ kind: Kind, _ x: Float, _ z: Float) -> Float {
        switch kind {
        case .frostwood:
            let r = sqrt(x * x + z * z)
            // Leave a margin for the coarse outer mesh triangles. The
            // meadow rises back into the foothills beyond the last trees.
            let north = smoothstep(10, 16, -z) * (1 - smoothstep(84, 111, -z))
            let meadow = north * smoothstep(-68, -45, x) * (1 - smoothstep(15, 38, x))
            let flat = smoothstep(20, 46, r)
            var h = (fbm(x * 0.045 + 11, z * 0.045 + 5, octaves: 4, seed: 2) - 0.45) * 5.5 * flat
            h += smoothstep(48, 95, r) * (4 + fbm(x * 0.02 + 3, z * 0.02 + 8, octaves: 3, seed: 7) * 20)
            h += (fbm(x * 0.22 + 4, z * 0.22 + 9, octaves: 3, seed: 9) - 0.5) * 0.2 * (1 - smoothstep(15, 21, r))
            let yard = smoothstep(10, 13, x) * (1 - smoothstep(82, 103, x))
                * (1 - smoothstep(53, 74, abs(z)))
            return h * (1 - yard) * (1 - meadow)
        case .gorge:
            let cx = sin(z * 0.11) * 2.2 + sin(z * 0.043 + 1) * 3
            let wall = smoothstep(3.4, 8.0, abs(x - cx))
            var h = wall * (10 + fbm(x * 0.06 + 2, z * 0.06 + 9, octaves: 3, seed: 4) * 10)
            h += smoothstep(38, 100, abs(z)) * 10
            return h
        }
    }

    /// sRGB RGBA8 pixels of the ground: one texel per (x, z) through `groundUV`.
    /// Compiled with optimisations even in Debug builds: four million texels of
    /// noise is otherwise a half-minute of loading screen.
    @_optimize(speed)
    private nonisolated static func bakeGround(kind: Kind, trails: [[V2]], plaza: (center: V2, radius: Float)?,
                                   prints: [(at: V2, yaw: Float)], size: Int) -> [UInt8] {
        var px = [UInt8](repeating: 255, count: size * size * 4)
        var lo = V2(repeating: 1e9), hi = V2(repeating: -1e9)
        for trail in trails {
            for q in trail {
                lo = simd_min(lo, q - V2(repeating: 1.4))
                hi = simd_max(hi, q + V2(repeating: 1.4))
            }
        }
        if let pl = plaza {
            lo = simd_min(lo, pl.center - V2(repeating: pl.radius + 1.4))
            hi = simd_max(hi, pl.center + V2(repeating: pl.radius + 1.4))
        }
        let nearPaths = lo.x < hi.x

        // Slope on a one-metre grid, sampled per texel: the height field is
        // smooth at that scale, and four height evaluations per texel would
        // dominate the bake.
        let R = Int(radius) + 2
        let span = 2 * R + 1
        var slopes = [Float](repeating: 1, count: span * span)
        for iz in 0..<span {
            for ix in 0..<span {
                let wx = Float(ix - R), wz = Float(iz - R)
                if wx * wx + wz * wz < 400 { continue }
                let dx = height(kind, wx + 1, wz) - height(kind, wx - 1, wz)
                let dz = height(kind, wx, wz + 1) - height(kind, wx, wz - 1)
                slopes[iz * span + ix] = 2 / sqrt(dx * dx + 4 + dz * dz)
            }
        }

        func put(_ o: Int, _ c: V4) {
            px[o] = UInt8(clampf(linearToSRGB(clampf(c.x, 0, 1)), 0, 1) * 255 + 0.5)
            px[o + 1] = UInt8(clampf(linearToSRGB(clampf(c.y, 0, 1)), 0, 1) * 255 + 0.5)
            px[o + 2] = UInt8(clampf(linearToSRGB(clampf(c.z, 0, 1)), 0, 1) * 255 + 0.5)
        }

        for y in 0..<size {
            let dv = (Float(y) + 0.5) / Float(size) - 0.5
            for x in 0..<size {
                let du = (Float(x) + 0.5) / Float(size) - 0.5
                let rho = sqrt(du * du + dv * dv) * 2
                if rho > 1 { continue }           // outside the disc: never sampled
                let r = rho * rho * radius
                let a = atan2(dv, du)
                let wx = r * cos(a), wz = r * sin(a)
                var ny: Float = 1
                if r > 20 {
                    let gx = wx + Float(R), gz = wz + Float(R)
                    let ix = min(Int(gx), span - 2), iz = min(Int(gz), span - 2)
                    let fx = gx - Float(ix), fz = gz - Float(iz)
                    let a = slopes[iz * span + ix], b = slopes[iz * span + ix + 1]
                    let c = slopes[(iz + 1) * span + ix], d = slopes[(iz + 1) * span + ix + 1]
                    ny = (a + (b - a) * fx) * (1 - fz) + (c + (d - c) * fx) * fz
                }
                var trodden: Float = 0
                if nearPaths, wx > lo.x, wx < hi.x, wz > lo.y, wz < hi.y {
                    trodden = packed(V2(wx, wz), trails, plaza)
                }
                put((y * size + x) * 4, groundColor(kind, wx, wz, r, ny, trodden))
            }
        }

        // Footprints: soft blue ovals, 14 x 26 cm, along the path direction.
        let tone = mixc(Pal.snowBlue, Pal.iceDeep, 0.68)
        for p in prints {
            let uv = groundTexel(p.at.x, p.at.y)
            let cx = Int(uv.x * Float(size)), cy = Int(uv.y * Float(size))
            let reach = Int(ceil(0.24 / max(texelSize(at: p.at), 0.02))) + 1
            let cs = cos(p.yaw), sn = sin(p.yaw)
            for yy in max(0, cy - reach)...min(size - 1, cy + reach) {
                for xx in max(0, cx - reach)...min(size - 1, cx + reach) {
                    let o = (yy * size + xx) * 4
                    let cur = V4(srgbToLinear(Float(px[o]) / 255), srgbToLinear(Float(px[o + 1]) / 255),
                                 srgbToLinear(Float(px[o + 2]) / 255), 1)
                    let m = texelSize(at: p.at)
                    // offset from the print centre, in metres
                    let wx = Float(xx - cx) * m, wz = Float(yy - cy) * m
                    let along = wx * sn + wz * cs, across = wx * cs - wz * sn
                    let d = sqrt((along / 0.13) * (along / 0.13) + (across / 0.07) * (across / 0.07))
                    put(o, mixc(cur, tone, (1 - smoothstep(0.55, 1.0, d)) * 0.8))
                }
            }
        }
        return px
    }

    /// Size of one ground texel at a world point, in metres (radial, worst case).
    private nonisolated static func texelSize(at p: V2) -> Float {
        let r = max(simd_length(p), 0.5)
        let rho = sqrt(r / radius)
        return 2 * rho * radius / Float(colorSize)
    }

    // MARK: - Mountains

    private static func buildMountains() -> (mesh: RawMesh, uvs: [V2], pixels: [UInt8], width: Int, height: Int) {
        let rings = 9, segs = 110
        let inner: Float = 125, outer: Float = 290
        var p: [V3] = [], idx: [UInt32] = []
        for j in 0...rings {
            let t = Float(j) / Float(rings)
            let r = mixf(inner, outer, t)
            for i in 0...segs {
                let a = Float(i) / Float(segs) * (.pi * 2)
                let ridge = fbm(cos(a) * 2.6 + 7, sin(a) * 2.6 + 2, octaves: 4, seed: 12)
                let peak = 22 + 85 * pow(ridge, 1.6)
                let prof = pow(max(0, sin(.pi * min(t * 1.15, 1))), 0.8)
                let jitter = fbm(Float(i) * 0.37, Float(j) * 0.9, octaves: 2, seed: 5) - 0.5
                p.append(V3(r * cos(a), peak * prof + jitter * 9 - 8, r * sin(a)))
            }
        }
        let row = UInt32(segs + 1)
        for j in 0..<UInt32(rings) {
            for i in 0..<UInt32(segs) {
                let a = j * row + i, b = a + 1, c = a + row, d = c + 1
                idx += [a, b, c, c, b, d]
            }
        }

        // Colour per grid vertex (smooth normals from the grid), then upsampled
        // into a small texture: the mesh stays faceted, the colour stays soft.
        var colors: [V4] = []
        colors.reserveCapacity(p.count)
        for j in 0...rings {
            for i in 0...segs {
                let l = p[j * (segs + 1) + (i == 0 ? segs - 1 : i - 1)]
                let r = p[j * (segs + 1) + (i == segs ? 1 : i + 1)]
                let d = p[max(j - 1, 0) * (segs + 1) + i], u = p[min(j + 1, rings) * (segs + 1) + i]
                var n = simd_cross(u - d, r - l)
                if n.y < 0 { n = -n }
                n = simd_normalize(n)
                let pos = p[j * (segs + 1) + i]
                let rock = mixc(Pal.stoneDark, mixc(Pal.stone, Pal.iceDeep, 0.35),
                                fbm(pos.x * 0.03, pos.z * 0.03 + pos.y * 0.05, octaves: 3, seed: 8))
                let snow = smoothstep(14, 46, pos.y + fbm(pos.x * 0.05, pos.z * 0.05, octaves: 2, seed: 3) * 22)
                    * smoothstep(0.25, 0.6, n.y)
                colors.append(mixc(rock, Pal.snow, snow))
            }
        }

        let up = 8
        let width = (segs + 1) * up, height = (rings + 1) * up
        var px = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            let fy = Float(y) / Float(up), j0 = min(Int(fy), rings - 1), ty = fy - Float(j0)
            for x in 0..<width {
                let fx = Float(x) / Float(up), i0 = min(Int(fx), segs - 1), tx = fx - Float(i0)
                let a = colors[j0 * (segs + 1) + i0], b = colors[j0 * (segs + 1) + i0 + 1]
                let c = colors[(j0 + 1) * (segs + 1) + i0], d = colors[(j0 + 1) * (segs + 1) + i0 + 1]
                let v = mixc(mixc(a, b, tx), mixc(c, d, tx), ty)
                let o = (y * width + x) * 4
                px[o] = UInt8(clampf(linearToSRGB(clampf(v.x, 0, 1)), 0, 1) * 255 + 0.5)
                px[o + 1] = UInt8(clampf(linearToSRGB(clampf(v.y, 0, 1)), 0, 1) * 255 + 0.5)
                px[o + 2] = UInt8(clampf(linearToSRGB(clampf(v.z, 0, 1)), 0, 1) * 255 + 0.5)
            }
        }

        let flat = RawMesh(p: p, n: p, i: idx).flat()
        let uvs = flat.p.map { q -> V2 in
            let a = atan2(q.z, q.x)
            let u = a < 0 ? a / (2 * .pi) + 1 : a / (2 * .pi)
            let t = clampf((simd_length(V2(q.x, q.z)) - inner) / (outer - inner), 0, 1)
            return V2(u, 1 - t)      // image row 0 (the inner ring) is v = 1
        }
        return (flat, uvs, px, width, height)
    }
}
