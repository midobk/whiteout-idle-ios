//
//  Mesh.swift
//  whiteout Idle
//
//  Procedural geometry toolkit for the 3D reimagining: a mesh builder that
//  bakes SceneKit primitives into merged, vertex-coloured geometry, plus a few
//  generators (lathe, prism, icosphere, terrain grid) and noise helpers.
//

import SceneKit
import UIKit
import RealityKit
import simd

typealias V2 = SIMD2<Float>
typealias V3 = SIMD3<Float>
typealias V4 = SIMD4<Float>

/// (position, normal) in the builder's model space -> linear RGBA.
typealias ColorFn = (V3, V3) -> V4

// MARK: - Math helpers

@inline(__always) nonisolated func srgbToLinear(_ c: Float) -> Float {
    c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
}

@inline(__always) nonisolated func linearToSRGB(_ c: Float) -> Float {
    c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
}

@inline(__always) nonisolated func clampf(_ x: Float, _ lo: Float, _ hi: Float) -> Float {
    min(max(x, lo), hi)
}

@inline(__always) nonisolated func mixf(_ a: Float, _ b: Float, _ t: Float) -> Float {
    a + (b - a) * t
}

@inline(__always) nonisolated func mixc(_ a: V4, _ b: V4, _ t: Float) -> V4 {
    a + (b - a) * t
}

@inline(__always) func mix3(_ a: V3, _ b: V3, _ t: Float) -> V3 {
    a + (b - a) * t
}

@inline(__always) func scalec(_ a: V4, _ s: Float) -> V4 {
    V4(a.x * s, a.y * s, a.z * s, a.w)
}

/// Works for a > b as well (reversed edges).
@inline(__always) nonisolated func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clampf((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
}

/// Deterministic RNG so layouts are identical on every launch.
struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

nonisolated func hash2i(_ x: Int, _ y: Int, _ seed: Int) -> Float {
    var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 1_442_695_041)
    h = (h ^ (h >> 13)) &* 1_274_126_177
    h ^= (h >> 16)
    return Float(h & 0xFF_FFFF) / Float(0xFF_FFFF)
}

/// Smooth value noise in 0...1.
nonisolated func valueNoise(_ x: Float, _ y: Float, seed: Int = 0) -> Float {
    let xi = Int(floor(x)), yi = Int(floor(y))
    let fx = x - Float(xi), fy = y - Float(yi)
    let u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
    let a = hash2i(xi, yi, seed), b = hash2i(xi + 1, yi, seed)
    let c = hash2i(xi, yi + 1, seed), d = hash2i(xi + 1, yi + 1, seed)
    return mixf(mixf(a, b, u), mixf(c, d, u), v)
}

/// Fractal noise in 0...1.
nonisolated func fbm(_ x: Float, _ y: Float, octaves: Int = 4, seed: Int = 0) -> Float {
    var amp: Float = 0.5, f: Float = 1, sum: Float = 0, norm: Float = 0
    for o in 0..<octaves {
        sum += amp * valueNoise(x * f, y * f, seed: seed + o * 17)
        norm += amp
        amp *= 0.5
        f *= 2.03
    }
    return sum / norm
}

// MARK: - Colour

extension UIColor {
    convenience init(hex: UInt32, a: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: a)
    }
    /// sRGB components.
    var srgb: V4 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return V4(Float(r), Float(g), Float(b), Float(a))
    }
    /// Linear components (what vertex colours and shader uniforms expect).
    var lin: V4 {
        let c = srgb
        return V4(srgbToLinear(c.x), srgbToLinear(c.y), srgbToLinear(c.z), c.w)
    }
    var lin3: V3 { let c = lin; return V3(c.x, c.y, c.z) }
}

/// Palette, linear RGBA.
nonisolated enum Pal {
    // The terrain baker also runs away from the UI thread. Convert sRGB
    // components directly so the palette has no UIKit dependency.
    static func c(_ hex: UInt32) -> V4 {
        V4(srgbToLinear(Float((hex >> 16) & 255) / 255),
           srgbToLinear(Float((hex >> 8) & 255) / 255),
           srgbToLinear(Float(hex & 255) / 255), 1)
    }

    static let snow = c(0xF4F8FC)
    static let snowShade = c(0xC9D9EA)
    static let snowBlue = c(0xA9C4E4)
    static let ice = c(0x8EC5E8)
    static let iceDeep = c(0x3E7CB1)
    static let navy = c(0x1E2A3A)

    static let pine = c(0x3A7562)
    static let pineDark = c(0x27544A)
    static let pineLight = c(0x4E9078)

    static let wood = c(0xC68A4E)
    static let woodDark = c(0x7A4A2A)
    static let woodLight = c(0xE3B57E)
    static let woodDeep = c(0x55321C)

    static let roof = c(0xB5483B)
    static let roofDark = c(0x8C352C)
    static let fire = c(0xFF8A2B)
    static let ember = c(0xFFC94A)
    static let steel = c(0x8A96A3)
    static let steelDark = c(0x4B5663)
    static let cash = c(0x4DBA5C)
    static let teal = c(0x5CF2C8)
    static let violet = c(0x9A7CFF)

    static let bear = c(0xEDE6D6)
    static let bearShade = c(0xB9B2A6)

    static let chiefRed = c(0xC8382F)
    static let chiefRedDark = c(0x9A2A24)
    static let fur = c(0xE9DCC6)
    static let furDark = c(0x5A3B2A)
    static let lumberTeal = c(0x2E8C8C)
    static let hunterOlive = c(0x6B7F3A)
    static let serverBlue = c(0x3E6FA8)
    static let apron = c(0xE9D8B5)
    static let scarf = c(0xF2B33D)
    static let villagerA = c(0x6F6A8F)
    static let villagerB = c(0x8A5A3B)

    static let stone = c(0x8E96A3)
    static let stoneDark = c(0x5E6875)
    static let stoneWarm = c(0x9C9188)
    static let canvas = c(0xD9C9A8)
    static let soot = c(0x2A2623)

    static let skin = c(0xF2C9A5)
    static let skinShade = c(0xD9A57E)
    static let blush = c(0xEE9A8C)
    static let eye = c(0x1B2230)
    static let gold = c(0xF2C14E)
}

// MARK: - Colour functions

func solid(_ c: V4) -> ColorFn { { _, _ in c } }

/// Darkens toward the base to fake contact occlusion.
func ao(_ c: V4, _ y0: Float, _ y1: Float, _ dark: Float = 0.7) -> ColorFn {
    { p, _ in scalec(c, mixf(dark, 1, smoothstep(y0, y1, p.y))) }
}

/// Puts snow on upward-facing surfaces.
func snowTop(_ base: V4, amount: Float = 1, threshold: Float = 0.45) -> ColorFn {
    { _, n in mixc(base, Pal.snow, smoothstep(threshold, threshold + 0.3, n.y) * amount) }
}

// MARK: - Transforms

/// Translate * yaw * pitch * roll * scale.
///
/// SceneKit's rotate/scale helpers pre-multiply (`R * m`), so the rotation has to
/// start from identity and the translation be applied last. Building it the
/// other way round spins each primitive about the world origin.
func xf(_ x: Float, _ y: Float, _ z: Float,
        rx: Float = 0, ry: Float = 0, rz: Float = 0,
        sx: Float = 1, sy: Float = 1, sz: Float = 1) -> SCNMatrix4 {
    var m = SCNMatrix4Identity
    if ry != 0 { m = SCNMatrix4Rotate(m, ry, 0, 1, 0) }
    if rx != 0 { m = SCNMatrix4Rotate(m, rx, 1, 0, 0) }
    if rz != 0 { m = SCNMatrix4Rotate(m, rz, 0, 0, 1) }
    if sx != 1 || sy != 1 || sz != 1 { m = SCNMatrix4Scale(m, sx, sy, sz) }
    return SCNMatrix4Translate(m, x, y, z)
}

// MARK: - Raw mesh

struct RawMesh {
    var p: [V3] = []
    var n: [V3] = []
    var i: [UInt32] = []

    mutating func append(_ o: RawMesh) {
        let base = UInt32(p.count)
        p += o.p
        n += o.n
        i += o.i.map { $0 + base }
    }

    /// Unshares vertices and uses face normals (faceted look).
    func flat() -> RawMesh {
        var out = RawMesh()
        out.p.reserveCapacity(i.count)
        out.n.reserveCapacity(i.count)
        out.i.reserveCapacity(i.count)
        var k: UInt32 = 0
        var t = 0
        while t + 2 < i.count {
            let a = p[Int(i[t])], b = p[Int(i[t + 1])], c = p[Int(i[t + 2])]
            var fn = simd_cross(b - a, c - a)
            let l = simd_length(fn)
            if l > 1e-9 {
                fn = fn / l
            } else {
                fn = V3(0, 1, 0)
            }
            out.p.append(contentsOf: [a, b, c])
            out.n.append(contentsOf: [fn, fn, fn])
            out.i.append(contentsOf: [k, k + 1, k + 2])
            k += 3
            t += 3
        }
        return out
    }
}

enum Gen {

    /// Surface of revolution about +Y. `profile` is (radius, y); walk it so the
    /// outside is on the right (bottom -> top for an outer wall). Start and end
    /// at radius 0 to close the solid.
    static func lathe(_ profile: [V2], segments: Int, smooth: Bool = true) -> RawMesh {
        var out = RawMesh()
        let m = profile.count
        guard m >= 2 else { return out }

        var segN: [V2] = []
        for k in 0..<(m - 1) {
            let d = profile[k + 1] - profile[k]
            let l = max(simd_length(d), 1e-6)
            segN.append(V2(d.y / l, -d.x / l))
        }

        func ring(_ r: Float, _ y: Float, _ n2: V2) -> [UInt32] {
            var ids: [UInt32] = []
            for j in 0...segments {
                let a = Float(j) / Float(segments) * (.pi * 2)
                let ca = cos(a), sa = sin(a)
                out.p.append(V3(r * ca, y, r * sa))
                out.n.append(simd_normalize(V3(n2.x * ca, n2.y, n2.x * sa)))
                ids.append(UInt32(out.p.count - 1))
            }
            return ids
        }

        func strip(_ a: [UInt32], _ b: [UInt32]) {
            for j in 0..<segments {
                let A = a[j], B = a[j + 1], C = b[j], D = b[j + 1]
                out.i.append(contentsOf: [A, C, B, B, C, D])
            }
        }

        if smooth {
            var rings: [[UInt32]] = []
            for k in 0..<m {
                let a = segN[max(k - 1, 0)], b = segN[min(k, m - 2)]
                var s = a + b
                let l = simd_length(s)
                if l > 1e-4 {
                    s = s / l
                } else {
                    s = a
                }
                rings.append(ring(profile[k].x, profile[k].y, s))
            }
            for k in 0..<(m - 1) { strip(rings[k], rings[k + 1]) }
        } else {
            for k in 0..<(m - 1) {
                let a = ring(profile[k].x, profile[k].y, segN[k])
                let b = ring(profile[k + 1].x, profile[k + 1].y, segN[k])
                strip(a, b)
            }
        }
        return out
    }

    /// Convex polygon in XY (counter-clockwise), extruded along Z, centred.
    static func prism(points: [V2], depth: Float) -> RawMesh {
        var out = RawMesh()
        let n = points.count
        let hz = depth / 2
        guard n >= 3 else { return out }

        // caps
        var front: [UInt32] = [], back: [UInt32] = []
        for k in 0..<n {
            out.p.append(V3(points[k].x, points[k].y, hz)); out.n.append(V3(0, 0, 1))
            front.append(UInt32(out.p.count - 1))
            out.p.append(V3(points[k].x, points[k].y, -hz)); out.n.append(V3(0, 0, -1))
            back.append(UInt32(out.p.count - 1))
        }
        for k in 1..<(n - 1) {
            out.i.append(contentsOf: [front[0], front[k], front[k + 1]])
            out.i.append(contentsOf: [back[0], back[k + 1], back[k]])
        }

        // sides
        for k in 0..<n {
            let a = points[k], b = points[(k + 1) % n]
            let d = b - a
            let l = max(simd_length(d), 1e-6)
            let nn = V3(d.y / l, -d.x / l, 0)
            let base = UInt32(out.p.count)
            out.p.append(contentsOf: [V3(a.x, a.y, hz), V3(b.x, b.y, hz), V3(a.x, a.y, -hz), V3(b.x, b.y, -hz)])
            out.n.append(contentsOf: [nn, nn, nn, nn])
            out.i.append(contentsOf: [base, base + 2, base + 1, base + 1, base + 2, base + 3])
        }
        return out
    }

    /// Unit icosphere with smooth normals.
    static func icosphere(subdiv: Int) -> RawMesh {
        let t = Float((1 + sqrt(5.0)) / 2)
        var verts: [V3] = [
            V3(-1, t, 0), V3(1, t, 0), V3(-1, -t, 0), V3(1, -t, 0),
            V3(0, -1, t), V3(0, 1, t), V3(0, -1, -t), V3(0, 1, -t),
            V3(t, 0, -1), V3(t, 0, 1), V3(-t, 0, -1), V3(-t, 0, 1)
        ].map { simd_normalize($0) }
        var faces: [(Int, Int, Int)] = [
            (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11),
            (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
            (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9),
            (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)
        ]
        for _ in 0..<subdiv {
            var cache: [UInt64: Int] = [:]
            func mid(_ a: Int, _ b: Int) -> Int {
                let key = a < b ? (UInt64(a) << 32) | UInt64(b) : (UInt64(b) << 32) | UInt64(a)
                if let m = cache[key] { return m }
                verts.append(simd_normalize(verts[a] + verts[b]))
                cache[key] = verts.count - 1
                return verts.count - 1
            }
            var next: [(Int, Int, Int)] = []
            next.reserveCapacity(faces.count * 4)
            for (a, b, c) in faces {
                let ab = mid(a, b), bc = mid(b, c), ca = mid(c, a)
                next.append((a, ab, ca))
                next.append((b, bc, ab))
                next.append((c, ca, bc))
                next.append((ab, bc, ca))
            }
            faces = next
        }
        var out = RawMesh()
        out.p = verts
        out.n = verts
        out.i = faces.flatMap { [UInt32($0.0), UInt32($0.1), UInt32($0.2)] }
        return out
    }

    /// Height-field grid in the XZ plane with smooth normals.
    static func grid(size: Float, res: Int, height: (Float, Float) -> Float) -> RawMesh {
        var out = RawMesh()
        let step = size / Float(res)
        let half = size / 2
        let e = step * 0.5
        for j in 0...res {
            for i in 0...res {
                let x = -half + Float(i) * step, z = -half + Float(j) * step
                let dx = height(x + e, z) - height(x - e, z)
                let dz = height(x, z + e) - height(x, z - e)
                out.p.append(V3(x, height(x, z), z))
                out.n.append(simd_normalize(V3(-dx, 2 * e, -dz)))
            }
        }
        let row = UInt32(res + 1)
        for j in 0..<UInt32(res) {
            for i in 0..<UInt32(res) {
                let a = j * row + i, b = a + 1, c = a + row, d = c + 1
                out.i.append(contentsOf: [a, c, b, b, c, d])
            }
        }
        return out
    }

    /// Polar height field: fine near the centre, coarser with distance.
    static func polar(radii: [Float], segments: Int, height: (Float, Float) -> Float) -> RawMesh {
        var out = RawMesh()
        let e: Float = 0.2
        for r in radii {
            for i in 0...segments {
                let a = Float(i) / Float(segments) * (.pi * 2)
                let x = r * cos(a), z = r * sin(a)
                let dx = height(x + e, z) - height(x - e, z)
                let dz = height(x, z + e) - height(x, z - e)
                out.p.append(V3(x, height(x, z), z))
                out.n.append(simd_normalize(V3(-dx, 2 * e, -dz)))
            }
        }
        let row = UInt32(segments + 1)
        for j in 0..<UInt32(radii.count - 1) {
            for i in 0..<UInt32(segments) {
                let a = j * row + i, b = a + 1, c = a + row, d = c + 1
                out.i.append(contentsOf: [a, b, c, b, d, c])
            }
        }
        return out
    }

    /// A flat quad centred on `center`, spanned by `right` and `up`.
    static func quad(center: V3, right: V3, up: V3) -> RawMesh {
        var out = RawMesh()
        let nn = simd_normalize(simd_cross(right, up))
        out.p = [center - right - up, center + right - up, center - right + up, center + right + up]
        out.n = [nn, nn, nn, nn]
        out.i = [0, 1, 2, 1, 3, 2]
        return out
    }

    /// Box with rounded edges and corners, centred on the origin. The flat
    /// faces keep exact normals and the rounding is smooth, which is what
    /// catches the highlights in the diorama look.
    static func roundedBox(w: Float, h: Float, d: Float, r: Float, seg: Int = 2) -> RawMesh {
        var out = RawMesh()
        let half = V3(w / 2, h / 2, d / 2)
        let rr = max(0, min(r, min(half.x, min(half.y, half.z)) * 0.999))
        let inner = V3(half.x - rr, half.y - rr, half.z - rr)
        let steps = max(1, seg)

        // Sample points along one axis: the flat middle, then the two rounding
        // zones, spaced so they land evenly on the arc.
        func ticks(_ extent: Float) -> [Float] {
            var xs: [Float] = []
            for i in 0...steps {
                let t = 1 - Float(i) / Float(steps)
                xs.append(-(extent - rr) - rr * tan(t * .pi / 4))
            }
            for i in 0...steps {
                xs.append((extent - rr) + rr * tan(Float(i) / Float(steps) * .pi / 4))
            }
            return xs
        }

        // (normal axis, sign, u axis, v axis) with u × v = sign · normal.
        let faces: [(Int, Float, Int, Int)] = [(2, 1, 0, 1), (2, -1, 1, 0), (0, 1, 1, 2),
                                              (0, -1, 2, 1), (1, 1, 2, 0), (1, -1, 0, 2)]
        for (na, s, ua, va) in faces {
            let us = ticks(half[ua]), vs = ticks(half[va])
            let base = UInt32(out.p.count)
            for v in vs {
                for u in us {
                    var q = V3(repeating: 0)
                    q[ua] = u; q[va] = v; q[na] = s * half[na]
                    let c = simd_clamp(q, -inner, inner)
                    var n = q - c
                    let l = simd_length(n)
                    if l > 1e-9 {
                        n = n / l
                    } else {
                        n = V3(repeating: 0)
                        n[na] = s
                    }
                    out.p.append(c + n * rr)
                    out.n.append(n)
                }
            }
            let row = UInt32(us.count)
            for j in 0..<UInt32(vs.count - 1) {
                for i in 0..<UInt32(us.count - 1) {
                    let a = base + j * row + i, b = a + 1, c = a + row, e = c + 1
                    out.i.append(contentsOf: [a, b, c, b, e, c])
                }
            }
        }
        return out
    }

    /// UV sphere centred on the origin.
    static func sphere(radius: Float, segments: Int = 16) -> RawMesh {
        let rings = max(6, (segments * 2 + 2) / 3)
        var profile: [V2] = []
        for k in 0...rings {
            let a = Float(k) / Float(rings) * .pi               // 0 bottom ... π top
            profile.append(V2(radius * sin(a), -radius * cos(a)))
        }
        profile[0] = V2(0, -radius)
        profile[rings] = V2(0, radius)
        return lathe(profile, segments: segments, smooth: true)
    }

    /// Cylinder along Y, centred on the origin, hard edges.
    static func cylinder(radius: Float, height: Float, segments: Int = 12) -> RawMesh {
        let h = height / 2
        return lathe([V2(0, -h), V2(radius, -h), V2(radius, h), V2(0, h)], segments: segments, smooth: false)
    }

    /// Cone or frustum along Y, centred on the origin, hard edges.
    static func frustum(top: Float, bottom: Float, height: Float, segments: Int = 12) -> RawMesh {
        let h = height / 2
        var profile: [V2] = [V2(0, -h)]
        if bottom > 1e-6 { profile.append(V2(bottom, -h)) }
        if top > 1e-6 { profile.append(V2(top, h)) }
        profile.append(V2(0, h))
        return lathe(profile, segments: segments, smooth: false)
    }

    /// Capsule along Y, centred on the origin. `height` is the total length.
    static func capsule(radius: Float, height: Float, segments: Int = 12) -> RawMesh {
        let h = max(height / 2, radius)
        let steps = 4
        var profile: [V2] = []
        for k in 0...steps {
            let a = Float(k) / Float(steps) * (.pi / 2)
            profile.append(V2(radius * sin(a), -(h - radius) - radius * cos(a)))
        }
        for k in 0...steps {
            let a = Float(k) / Float(steps) * (.pi / 2)
            profile.append(V2(radius * cos(a), (h - radius) + radius * sin(a)))
        }
        profile[0] = V2(0, -h)
        profile[profile.count - 1] = V2(0, h)
        return lathe(profile, segments: segments, smooth: true)
    }

    /// Torus around the Y axis.
    static func torus(ring: Float, pipe: Float, ringSegments: Int = 20, pipeSegments: Int = 8) -> RawMesh {
        var out = RawMesh()
        for i in 0...ringSegments {
            let th = Float(i) / Float(ringSegments) * (.pi * 2)
            let ct = cos(th), st = sin(th)
            for j in 0...pipeSegments {
                let ph = Float(j) / Float(pipeSegments) * (.pi * 2)
                let cp = cos(ph), sp = sin(ph)
                out.p.append(V3((ring + pipe * cp) * ct, pipe * sp, (ring + pipe * cp) * st))
                out.n.append(V3(cp * ct, sp, cp * st))
            }
        }
        let row = UInt32(pipeSegments + 1)
        for i in 0..<UInt32(ringSegments) {
            for j in 0..<UInt32(pipeSegments) {
                let a = i * row + j, b = a + 1, c = a + row, d = c + 1
                out.i.append(contentsOf: [a, b, c, c, b, d])
            }
        }
        return out
    }
}


// MARK: - Mesh builder

/// Accumulates baked primitives into one vertex-coloured geometry.
final class MeshBuilder {
    private var pos: [Float] = []
    private var nrm: [Float] = []
    private var col: [Float] = []
    private var idx: [UInt32] = []

    /// Pre-multiplied onto every added primitive (lets a model contain sub-models).
    var base: SCNMatrix4 = SCNMatrix4Identity

    var vertexCount: Int { pos.count / 3 }
    var isEmpty: Bool { idx.isEmpty }

    func addRaw(positions: [V3], normals: [V3], indices: [UInt32],
                transform: SCNMatrix4 = SCNMatrix4Identity, color: ColorFn) {
        let m = simd_float4x4(SCNMatrix4Mult(base, transform))
        let it = m.inverse.transpose
        let nm = simd_float3x3(SIMD3<Float>(it.columns.0.x, it.columns.0.y, it.columns.0.z),
                               SIMD3<Float>(it.columns.1.x, it.columns.1.y, it.columns.1.z),
                               SIMD3<Float>(it.columns.2.x, it.columns.2.y, it.columns.2.z))
        let flip = m.determinant < 0
        let start = UInt32(pos.count / 3)

        for k in positions.indices {
            let p = m * SIMD4<Float>(positions[k], 1)
            var n = nm * normals[k]
            let l = simd_length(n)
            if l > 1e-8 {
                n = n / l
            } else {
                n = V3(0, 1, 0)
            }
            let c = color(V3(p.x, p.y, p.z), n)
            pos.append(contentsOf: [p.x, p.y, p.z])
            nrm.append(contentsOf: [n.x, n.y, n.z])
            col.append(contentsOf: [c.x, c.y, c.z, c.w])
        }

        if flip {
            var t = 0
            while t + 2 < indices.count {
                idx.append(contentsOf: [start + indices[t], start + indices[t + 2], start + indices[t + 1]])
                t += 3
            }
        } else {
            for k in indices { idx.append(start + k) }
        }
    }

    // MARK: Primitive shorthands

    func box(_ w: Float, _ h: Float, _ d: Float, r: Float = 0.05,
             at x: Float, _ y: Float, _ z: Float,
             rx: Float = 0, ry: Float = 0, rz: Float = 0, color: ColorFn) {
        let mesh = Gen.roundedBox(w: w, h: h, d: d, r: r, seg: r >= 0.04 ? 2 : 1)
        raw(mesh, at: x, y, z, rx: rx, ry: ry, rz: rz, color: color)
    }

    func cyl(radius: Float, height: Float, at x: Float, _ y: Float, _ z: Float,
             rx: Float = 0, ry: Float = 0, rz: Float = 0, segments: Int = 12, color: ColorFn) {
        let mesh = Gen.cylinder(radius: radius, height: height, segments: segments)
        raw(mesh, at: x, y, z, rx: rx, ry: ry, rz: rz, color: color)
    }

    func cone(top: Float, bottom: Float, height: Float, at x: Float, _ y: Float, _ z: Float,
              rx: Float = 0, ry: Float = 0, rz: Float = 0, segments: Int = 12, color: ColorFn) {
        let mesh = Gen.frustum(top: top, bottom: bottom, height: height, segments: segments)
        raw(mesh, at: x, y, z, rx: rx, ry: ry, rz: rz, color: color)
    }

    func sphere(radius: Float, at x: Float, _ y: Float, _ z: Float,
                sx: Float = 1, sy: Float = 1, sz: Float = 1, segments: Int = 16, color: ColorFn) {
        let mesh = Gen.sphere(radius: radius, segments: segments)
        raw(mesh, at: x, y, z, sx: sx, sy: sy, sz: sz, color: color)
    }

    func capsule(radius: Float, height: Float, at x: Float, _ y: Float, _ z: Float,
                 rx: Float = 0, ry: Float = 0, rz: Float = 0, segments: Int = 12, color: ColorFn) {
        let mesh = Gen.capsule(radius: radius, height: height, segments: segments)
        raw(mesh, at: x, y, z, rx: rx, ry: ry, rz: rz, color: color)
    }

    func torus(ring: Float, pipe: Float, at x: Float, _ y: Float, _ z: Float,
               rx: Float = 0, ry: Float = 0, rz: Float = 0, color: ColorFn) {
        let mesh = Gen.torus(ring: ring, pipe: pipe)
        raw(mesh, at: x, y, z, rx: rx, ry: ry, rz: rz, color: color)
    }

    func raw(_ mesh: RawMesh, at x: Float = 0, _ y: Float = 0, _ z: Float = 0,
             rx: Float = 0, ry: Float = 0, rz: Float = 0,
             sx: Float = 1, sy: Float = 1, sz: Float = 1, color: ColorFn) {
        addRaw(positions: mesh.p, normals: mesh.n, indices: mesh.i,
               transform: xf(x, y, z, rx: rx, ry: ry, rz: rz, sx: sx, sy: sy, sz: sz), color: color)
    }

    /// Cylinder between two points.
    func cylBetween(_ a: V3, _ b: V3, radius: Float, segments: Int = 8, color: ColorFn) {
        let d = b - a
        let len = simd_length(d)
        guard len > 1e-5 else { return }
        let q = simd_quatf(from: V3(0, 1, 0), to: d / len)
        // Use the same column convention as addRaw. The hand-written matrix
        // transposed the rotation, splaying the tripod poles away from the pot.
        let rot = SCNMatrix4(simd_float4x4(q))
        let mid = (a + b) / 2
        let mesh = Gen.cylinder(radius: radius, height: len, segments: segments)
        addRaw(positions: mesh.p, normals: mesh.n, indices: mesh.i,
               transform: SCNMatrix4Translate(rot, mid.x, mid.y, mid.z), color: color)
    }

    // MARK: Output

    func makeGeometry() -> SCNGeometry? {
        guard !idx.isEmpty else { return nil }
        let pData = pos.withUnsafeBufferPointer { Data(buffer: $0) }
        let nData = nrm.withUnsafeBufferPointer { Data(buffer: $0) }
        let cData = col.withUnsafeBufferPointer { Data(buffer: $0) }
        let iData = idx.withUnsafeBufferPointer { Data(buffer: $0) }
        let n = pos.count / 3
        let pSrc = SCNGeometrySource(data: pData, semantic: .vertex, vectorCount: n,
                                     usesFloatComponents: true, componentsPerVector: 3,
                                     bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        let nSrc = SCNGeometrySource(data: nData, semantic: .normal, vectorCount: n,
                                     usesFloatComponents: true, componentsPerVector: 3,
                                     bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        let cSrc = SCNGeometrySource(data: cData, semantic: .color, vectorCount: n,
                                     usesFloatComponents: true, componentsPerVector: 4,
                                     bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let el = SCNGeometryElement(data: iData, primitiveType: .triangles,
                                    primitiveCount: idx.count / 3, bytesPerIndex: 4)
        return SCNGeometry(sources: [pSrc, nSrc, cSrc], elements: [el])
    }

    func makeNode(material: SCNMaterial) -> SCNNode {
        let node = SCNNode()
        if let g = makeGeometry() {
            g.materials = [material]
            node.geometry = g
        }
        // Unlit geometry (sky, flames, beams) must never block the sun.
        node.castsShadow = material.lightingModel != .constant
        return node
    }

    // MARK: - RealityKit twin

    /// The same vertex-coloured geometry for RealityKit, which has no vertex
    /// colours without a custom shader. Every triangle owns a 2x2 texel block in
    /// a small atlas, and the block's fourth texel is set so that a bilinear
    /// lookup equals the barycentric blend of the three corners. Contact shading
    /// and snow-on-top gradients therefore stay as smooth as in SceneKit.
    @MainActor
    func rkModel(shade: RKKitShade = .matte) -> ModelEntity? {
        let tris = idx.count / 3
        guard tris > 0 else { return nil }
        let perRow = Int(ceil(sqrt(Double(tris))))
        var side = 8
        while side < perRow * 2 { side *= 2 }
        var px = [UInt8](repeating: 255, count: side * side * 4)
        var p: [V3] = [], n: [V3] = [], uv: [V2] = [], ind: [UInt32] = []
        p.reserveCapacity(tris * 3)
        n.reserveCapacity(tris * 3)
        uv.reserveCapacity(tris * 3)
        ind.reserveCapacity(tris * 3)
        let inv = 1 / Float(side)

        func put(_ x: Int, _ y: Int, _ c: V4) {
            let o = (y * side + x) * 4
            px[o] = UInt8(linearToSRGB(clampf(c.x, 0, 1)) * 255 + 0.5)
            px[o + 1] = UInt8(linearToSRGB(clampf(c.y, 0, 1)) * 255 + 0.5)
            px[o + 2] = UInt8(linearToSRGB(clampf(c.z, 0, 1)) * 255 + 0.5)
        }
        func color(_ v: Int) -> V4 { V4(col[v * 4], col[v * 4 + 1], col[v * 4 + 2], 1) }
        func position(_ v: Int) -> V3 { V3(pos[v * 3], pos[v * 3 + 1], pos[v * 3 + 2]) }
        func normal(_ v: Int) -> V3 { V3(nrm[v * 3], nrm[v * 3 + 1], nrm[v * 3 + 2]) }

        for t in 0..<tris {
            let a = Int(idx[t * 3]), b = Int(idx[t * 3 + 1]), c = Int(idx[t * 3 + 2])
            let ca = color(a), cb = color(b), cc = color(c)
            let bx = (t % perRow) * 2, by = (t / perRow) * 2
            put(bx, by, ca)
            put(bx + 1, by, cb)
            put(bx, by + 1, cc)
            put(bx + 1, by + 1, V4(clampf(cb.x + cc.x - ca.x, 0, 1), clampf(cb.y + cc.y - ca.y, 0, 1),
                                    clampf(cb.z + cc.z - ca.z, 0, 1), 1))
            let base = UInt32(p.count)
            p.append(contentsOf: [position(a), position(b), position(c)])
            n.append(contentsOf: [normal(a), normal(b), normal(c)])
            // Texture v runs bottom-up in RealityKit, image rows run top-down.
            uv.append(contentsOf: [V2((Float(bx) + 0.5) * inv, 1 - (Float(by) + 0.5) * inv),
                                   V2((Float(bx) + 1.5) * inv, 1 - (Float(by) + 0.5) * inv),
                                   V2((Float(bx) + 0.5) * inv, 1 - (Float(by) + 1.5) * inv)])
            ind.append(contentsOf: [base, base + 1, base + 2])
        }

        guard let image = RKTex.image(from: px, width: side, height: side),
              let texture = RKTex.texture(image, mipmaps: false),
              let mesh = try? RKMesh.resource(positions: p, normals: n, indices: ind, uvs: uv, name: "kit") else {
            return nil
        }
        return ModelEntity(mesh: mesh, materials: [shade.material(texture: texture)])
    }
}
