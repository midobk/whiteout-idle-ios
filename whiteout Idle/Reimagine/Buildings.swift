//
//  Buildings.swift
//  whiteout Idle
//
//  Procedural buildings. Everything static is baked into one mesh per
//  material; lit windows, lanterns and crystals use emissive materials so they
//  bloom under the HDR camera.
//

import SceneKit
import UIKit
import simd

private let white = V4(1, 1, 1, 1)

private func stoneColor(_ base: V4 = Pal.stone, _ alt: V4 = Pal.stoneDark) -> ColorFn {
    { p, _ in mixc(alt, base, fbm(p.x * 2.6, p.y * 3.1 + p.z * 2.2, octaves: 2, seed: 5)) }
}

private func roofColor(_ c: V4) -> ColorFn {
    { p, _ in scalec(c, mixf(0.84, 1.0, fbm(p.x * 1.8, p.z * 1.8 + p.y, octaves: 2, seed: 9))) }
}

enum Buildings {

    struct CabinSpec {
        var w: Float = 4.4          // width along x
        var d: Float = 3.4          // depth along z (front is +z)
        var wallH: Float = 2.0
        var roofH: Float = 1.7
        var wall = Pal.wood
        var wallAlt = Pal.woodDark
        var roof = Pal.roof
        var trim = Pal.woodLight
        var stone = Pal.stone
        var door = Pal.woodDeep
        var chimney = true
        var porch = false
        var wing = false
        var tower = false
        var banners = false
        var lit = true
        var snow: Float = 1
        var doorX: Float = 0
    }

    // MARK: - Log cabin

    static func cabin(_ s: CabinSpec, into m: Model) {
        let b = m.matte
        let g = m.glow
        let w = s.w, d = s.d, wallH = s.wallH
        let baseH: Float = 0.32
        let ov: Float = 0.38
        let halfD = d / 2
        let wallTop = baseH + wallH
        let snow = s.snow
        let frontZ = d / 2

        // foundation
        b.box(w + 0.3, baseH + 0.12, d + 0.3, r: 0.08, at: 0, baseH / 2, 0, color: ao(s.stone, 0, 0.6, 0.75))

        // log courses
        let courses = max(3, Int((wallH / 0.42).rounded()))
        let ch = wallH / Float(courses)
        for i in 0..<courses {
            let y = baseH + ch * (Float(i) + 0.5)
            let inset: Float = (i % 2 == 0) ? 0 : 0.04
            let tone = (i % 2 == 0) ? s.wall : mixc(s.wall, s.wallAlt, 0.5)
            b.box(w - inset, ch * 1.05, d - inset, r: min(ch * 0.44, 0.17), at: 0, y, 0,
                  color: ao(tone, baseH, wallTop, 0.8))
        }

        // corner posts
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                b.box(0.36, wallH + 0.08, 0.36, r: 0.1,
                      at: sx * (w / 2 - 0.04), baseH + wallH / 2, sz * (d / 2 - 0.04),
                      color: ao(s.wallAlt, baseH, wallTop, 0.8))
            }
        }

        // gable walls
        let gable = Gen.prism(points: [V2(-halfD, 0), V2(halfD, 0), V2(0, s.roofH)], depth: w - 0.08)
        b.raw(gable, at: 0, wallTop, 0, ry: .pi / 2,
              color: ao(mixc(s.wall, s.wallAlt, 0.35), wallTop, wallTop + s.roofH, 0.9))

        // roof slabs with snow
        let alpha = atan2(s.roofH, halfD)
        let L = sqrt(halfD * halfD + s.roofH * s.roofH) + ov
        let slabT: Float = 0.2
        let ridge = V3(0, wallTop + s.roofH, 0)
        for side: Float in [1, -1] {
            let dir = V3(0, -sin(alpha), side * cos(alpha))
            let nrm = V3(0, cos(alpha), side * sin(alpha))
            let rx = side > 0 ? alpha : (.pi - alpha)
            let c = ridge + dir * (L / 2 - 0.06) + nrm * (slabT / 2)
            b.box(w + 2 * ov, slabT, L, r: 0.07, at: c.x, c.y, c.z, rx: rx, color: roofColor(s.roof))
            if snow > 0 {
                let ls = L * 0.66
                let sc = ridge + dir * (ls / 2 - 0.1) + nrm * (slabT + 0.06)
                b.box(w + 2 * ov + 0.1, 0.2, ls, r: 0.09, at: sc.x, sc.y, sc.z, rx: rx, color: solid(Pal.snow))
            }
        }
        b.box(w + 2 * ov + 0.04, 0.24, 0.4, r: 0.1, at: 0, wallTop + s.roofH + 0.1, 0, color: solid(s.roof))
        if snow > 0 {
            b.box(w + 2 * ov + 0.1, 0.22, 0.5, r: 0.1, at: 0, wallTop + s.roofH + 0.26, 0, color: solid(Pal.snow))
        }

        // chimney
        if s.chimney {
            let cx = w * 0.26, cz = -d * 0.2
            let topY = wallTop + s.roofH + 0.75
            let botY = wallTop + 0.2
            b.box(0.66, topY - botY, 0.66, r: 0.08, at: cx, (topY + botY) / 2, cz, color: stoneColor())
            b.box(0.84, 0.14, 0.84, r: 0.05, at: cx, topY + 0.05, cz, color: solid(Pal.stoneDark))
            if snow > 0 { b.box(0.86, 0.14, 0.86, r: 0.06, at: cx, topY + 0.18, cz, color: solid(Pal.snow)) }
            m.smoke.append(V3(cx, topY + 0.35, cz))
        }

        // door
        let dx = s.doorX
        let doorH = min(2.14, wallH - 0.12)
        b.box(1.38, doorH + 0.10, 0.1, r: 0.04, at: dx, baseH + doorH / 2, frontZ + 0.01, color: solid(s.trim))
        b.box(1.16, doorH, 0.14, r: 0.05, at: dx, baseH + doorH / 2, frontZ + 0.03,
              color: ao(s.door, baseH, baseH + 1.5, 0.8))
        b.sphere(radius: 0.055, at: dx + 0.32, baseH + 0.75, frontZ + 0.12, segments: 8, color: solid(Pal.gold))
        b.box(1.5, 0.22, 0.7, r: 0.06, at: dx, 0.11, frontZ + 0.4, color: ao(s.stone, 0, 0.4, 0.8))

        // front windows
        let winY = baseH + wallH * 0.56
        let winXs: [Float] = w >= 4.0 ? [dx - 1.45, dx + 1.45] : [dx + 1.15]
        for wx in winXs where abs(wx) < w / 2 - 0.55 {
            let pane = s.lit ? g : b
            pane.box(0.7, 0.7, 0.06, r: 0.02, at: wx, winY, frontZ + 0.02, color: solid(s.lit ? white : Pal.navy))
            b.box(0.86, 0.09, 0.1, r: 0.03, at: wx, winY + 0.4, frontZ + 0.03, color: solid(s.trim))
            b.box(0.86, 0.09, 0.1, r: 0.03, at: wx, winY - 0.4, frontZ + 0.03, color: solid(s.trim))
            b.box(0.09, 0.86, 0.1, r: 0.03, at: wx - 0.4, winY, frontZ + 0.03, color: solid(s.trim))
            b.box(0.09, 0.86, 0.1, r: 0.03, at: wx + 0.4, winY, frontZ + 0.03, color: solid(s.trim))
            b.box(0.05, 0.7, 0.08, r: 0.02, at: wx, winY, frontZ + 0.05, color: solid(s.trim))
            b.box(0.7, 0.05, 0.08, r: 0.02, at: wx, winY, frontZ + 0.05, color: solid(s.trim))
            if snow > 0 { b.box(0.92, 0.1, 0.2, r: 0.04, at: wx, winY - 0.46, frontZ + 0.1, color: solid(Pal.snow)) }
        }

        // side windows and round gable windows
        for sx: Float in [-1, 1] {
            let x = sx * (w / 2 + 0.02)
            let pane = s.lit ? g : b
            pane.box(0.06, 0.7, 0.7, r: 0.02, at: x, winY, 0, color: solid(s.lit ? white : Pal.navy))
            b.box(0.1, 0.09, 0.86, r: 0.03, at: x, winY + 0.4, 0, color: solid(s.trim))
            b.box(0.1, 0.09, 0.86, r: 0.03, at: x, winY - 0.4, 0, color: solid(s.trim))
            b.box(0.1, 0.86, 0.09, r: 0.03, at: x, winY, 0.4, color: solid(s.trim))
            b.box(0.1, 0.86, 0.09, r: 0.03, at: x, winY, -0.4, color: solid(s.trim))
            b.box(0.08, 0.05, 0.7, r: 0.02, at: x, winY, 0, color: solid(s.trim))

            let gy = wallTop + s.roofH * 0.3
            pane.cyl(radius: 0.26, height: 0.06, at: x, gy, 0, rz: .pi / 2, segments: 14,
                     color: solid(s.lit ? white : Pal.navy))
            b.torus(ring: 0.27, pipe: 0.045, at: x, gy, 0, rz: .pi / 2, color: solid(s.trim))
        }

        // lantern by the door
        let lx = dx + 0.78
        m.lamp.box(0.16, 0.22, 0.16, r: 0.03, at: lx, baseH + 1.45, frontZ + 0.14, color: solid(white))
        b.box(0.22, 0.05, 0.22, r: 0.02, at: lx, baseH + 1.58, frontZ + 0.14, color: solid(Pal.navy))
        b.box(0.06, 0.06, 0.16, r: 0.02, at: lx, baseH + 1.58, frontZ + 0.06, color: solid(Pal.navy))
        m.lamps.append(V3(lx, baseH + 1.45, frontZ + 0.35))

        // porch
        if s.porch {
            b.box(2.4, 0.16, 1.1, r: 0.05, at: dx, baseH - 0.02, frontZ + 0.6, color: ao(s.trim, 0, 0.5, 0.8))
            for sx: Float in [-1, 1] {
                b.box(0.15, doorH, 0.15, r: 0.04, at: dx + sx * 1.05, baseH + doorH / 2, frontZ + 1.02,
                      color: solid(s.wallAlt))
            }
            b.box(2.7, 0.12, 1.35, r: 0.05, at: dx, baseH + doorH + 0.07, frontZ + 0.62, rx: 0.2, color: solid(s.roof))
            if snow > 0 {
                b.box(2.74, 0.14, 1.2, r: 0.06, at: dx, baseH + doorH + 0.19, frontZ + 0.58, rx: 0.2, color: solid(Pal.snow))
            }
        }

        // side wing
        if s.wing {
            var ws = s
            ws.w = w * 0.6
            ws.d = d * 0.78
            ws.wallH = wallH * 0.82
            ws.roofH = s.roofH * 0.78
            ws.chimney = false
            ws.porch = false
            ws.wing = false
            ws.tower = false
            ws.banners = false
            let outer = m.base
            m.base = SCNMatrix4Mult(outer, xf(w / 2 + ws.w / 2 - 0.25, 0, -0.2))
            cabin(ws, into: m)
            m.base = outer
        }

        // tower
        if s.tower {
            let tx = -w / 2 - 0.35, tz = -d / 2 + 0.2
            let th = wallH + s.roofH + 1.7
            b.box(1.6, th, 1.6, r: 0.12, at: tx, th / 2, tz,
                  color: ao(mixc(s.wall, s.wallAlt, 0.3), 0, th, 0.78))
            b.box(1.74, 0.16, 1.74, r: 0.05, at: tx, th - 0.1, tz, color: solid(s.trim))
            let pyr = Gen.lathe([V2(0, 0), V2(1.3, 0), V2(0, 1.25)], segments: 4, smooth: false)
            b.raw(pyr, at: tx, th, tz, ry: .pi / 4, color: roofColor(s.roof))
            if snow > 0 {
                let cap = Gen.lathe([V2(0, 0.45), V2(0.92, 0.45), V2(0.02, 1.36), V2(0, 1.36)], segments: 4, smooth: false)
                b.raw(cap, at: tx, th, tz, ry: .pi / 4, color: solid(Pal.snow))
            }
            let pane = s.lit ? g : b
            pane.box(0.5, 0.62, 0.06, r: 0.02, at: tx, th - 0.95, tz + 0.8, color: solid(s.lit ? white : Pal.navy))
            b.box(0.62, 0.08, 0.1, r: 0.03, at: tx, th - 0.6, tz + 0.81, color: solid(s.trim))
            b.box(0.62, 0.08, 0.1, r: 0.03, at: tx, th - 1.3, tz + 0.81, color: solid(s.trim))
            // flag
            b.cylBetween(V3(tx, th + 1.2, tz), V3(tx, th + 2.4, tz), radius: 0.035, color: solid(Pal.woodDeep))
            b.box(0.7, 0.42, 0.04, r: 0.02, at: tx + 0.37, th + 2.15, tz, color: solid(Pal.chiefRed))
        }

        // banners
        if s.banners {
            for sx: Float in [-1, 1] {
                let px = sx * (w / 2 + 0.3), pz = frontZ + 0.95
                b.cylBetween(V3(px, 0, pz), V3(px, 3.2, pz), radius: 0.05, color: solid(Pal.woodDeep))
                b.box(0.62, 1.25, 0.04, r: 0.02, at: px - sx * 0.34, 2.45, pz, color: solid(Pal.chiefRed))
                b.box(0.3, 0.3, 0.05, r: 0.02, at: px - sx * 0.34, 2.62, pz + 0.005, rz: .pi / 4, color: solid(Pal.gold))
                b.sphere(radius: 0.09, at: px, 3.24, pz, segments: 8, color: solid(Pal.gold))
            }
        }
    }

    // MARK: - Named buildings

    static func townHall(tier: Int, lit: Bool = true) -> Model {
        let m = Model()
        var s = CabinSpec(w: 4.6, d: 3.6, wallH: 2.1, roofH: 1.8, lit: lit)
        s.porch = tier >= 2
        s.wing = tier >= 2
        s.tower = tier >= 3
        s.banners = tier >= 3
        cabin(s, into: m)
        return m
    }

    static func house(w: Float = 3.6, d: Float = 3.0, roof: V4 = Pal.roofDark, lit: Bool = true) -> Model {
        let m = Model()
        var s = CabinSpec(w: w, d: d, wallH: 1.9, roofH: 1.5, roof: roof, lit: lit)
        s.chimney = true
        cabin(s, into: m)
        return m
    }

    static func tent(lit: Bool = false) -> Model {
        let m = Model()
        let b = m.matte
        let body = Gen.prism(points: [V2(-1.25, 0), V2(1.25, 0), V2(0, 1.6)], depth: 2.6)
        b.raw(body) { _, n in
            let tone = mixc(Pal.canvas, mixc(Pal.canvas, Pal.woodDark, 0.4), smoothstep(0.6, -0.2, n.y))
            return mixc(tone, Pal.snow, smoothstep(0.4, 0.7, n.y) * 0.85)
        }
        let flap = Gen.prism(points: [V2(-0.45, 0), V2(0.45, 0), V2(0, 1.15)], depth: 0.08)
        b.raw(flap, at: 0, 0, 1.3, color: solid(Pal.woodDeep))
        if lit { m.glow.box(0.42, 0.42, 0.05, r: 0.02, at: 0, 0.4, 1.36, color: solid(white)) }
        b.cylBetween(V3(0, 1.62, -1.45), V3(0, 1.62, 1.45), radius: 0.05, color: solid(Pal.woodDark))
        b.box(0.12, 1.78, 0.12, r: 0.03, at: 0, 0.89, 1.36, color: solid(Pal.woodDark))
        return m
    }

    static func sawmill() -> Model {
        let m = Model()
        let b = m.matte
        let W: Float = 4.2, D: Float = 3.0, H: Float = 2.4
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                let h = H + (sz > 0 ? 0 : 0.5)
                b.box(0.22, h, 0.22, r: 0.05, at: sx * W / 2, h / 2, sz * D / 2, color: ao(Pal.woodDark, 0, H, 0.75))
            }
        }
        let slope: Float = 0.16
        b.box(W + 0.9, 0.16, D + 1.0, r: 0.06, at: 0, H + 0.32, 0, rx: slope, color: roofColor(Pal.roof))
        b.box(W + 0.95, 0.18, D + 0.7, r: 0.08, at: 0, H + 0.48, -0.12, rx: slope, color: solid(Pal.snow))

        b.box(2.8, 0.16, 1.1, r: 0.05, at: 0, 0.92, 0.1, color: solid(Pal.wood))
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                b.box(0.14, 0.9, 0.14, r: 0.03, at: sx * 1.25, 0.45, 0.1 + sz * 0.42, color: ao(Pal.woodDark, 0, 0.9, 0.75))
            }
        }
        b.cyl(radius: 0.2, height: 2.2, at: -0.2, 1.2, 0.1, rz: .pi / 2, segments: 10) { p, n in
            abs(n.x) > 0.9 ? Pal.woodLight : scalec(Pal.woodDark, mixf(0.85, 1, smoothstep(1.0, 1.4, p.y)))
        }
        m.satin.cyl(radius: 0.52, height: 0.035, at: 0.5, 1.25, 0.1, rx: .pi / 2, segments: 20, color: solid(Pal.steel))
        b.box(0.5, 0.5, 0.16, r: 0.04, at: 0.5, 0.98, -0.06, color: solid(Pal.steelDark))
        return m
    }

    static func cookhouse(lit: Bool = true) -> Model {
        let m = Model()
        var s = CabinSpec(w: 4.2, d: 3.2, wallH: 2.0, roofH: 1.6, roof: Pal.roofDark, lit: lit, doorX: -1.15)
        s.chimney = true
        cabin(s, into: m)
        let b = m.matte
        let front = s.d / 2
        let cx: Float = 0.75

        b.box(2.5, 0.9, 0.6, r: 0.06, at: cx, 0.45, front + 0.5, color: ao(Pal.wood, 0, 0.9, 0.78))
        b.box(2.7, 0.1, 0.8, r: 0.04, at: cx, 0.95, front + 0.5, color: solid(Pal.woodLight))

        let stripes = 7
        let aw: Float = 2.9
        for i in 0..<stripes {
            let x = cx + (Float(i) + 0.5) / Float(stripes) * aw - aw / 2
            let tone = i % 2 == 0 ? Pal.chiefRed : Pal.apron
            b.box(aw / Float(stripes) + 0.01, 0.06, 1.35, r: 0.02, at: x, 2.25, front + 0.62, rx: 0.32, color: solid(tone))
        }
        b.box(aw + 0.05, 0.12, 1.2, r: 0.05, at: cx, 2.36, front + 0.52, rx: 0.32, color: solid(Pal.snow))
        for sx: Float in [-1, 1] {
            b.box(0.1, 2.0, 0.1, r: 0.03, at: cx + sx * 1.4, 1.0, front + 1.2, color: solid(Pal.woodDark))
        }

        let pot = Gen.lathe([V2(0, 0), V2(0.2, 0.02), V2(0.42, 0.25), V2(0.46, 0.5), V2(0.4, 0.56), V2(0, 0.5)],
                            segments: 12, smooth: true)
        m.satin.raw(pot, at: cx - 0.6, 1.0, front + 0.5, sx: 0.75, sy: 0.75, sz: 0.75, color: solid(Pal.steelDark))
        m.satin.raw(pot, at: cx + 0.5, 1.0, front + 0.5, sx: 0.6, sy: 0.6, sz: 0.6, color: solid(Pal.steel))
        return m
    }

    static func lodge(lit: Bool = true) -> Model {
        let m = Model()
        var s = CabinSpec(w: 3.8, d: 3.0, wallH: 1.9, roofH: 1.5,
                          wall: mixc(Pal.wood, Pal.woodDark, 0.4),
                          roof: mixc(Pal.hunterOlive, Pal.woodDeep, 0.5), lit: lit)
        s.chimney = false
        cabin(s, into: m)
        let b = m.matte
        let front = s.d / 2
        let bone = solid(Pal.fur)

        // antlers over the door
        for sx: Float in [-1, 1] {
            let a0 = V3(sx * 0.08, 1.98, front + 0.1)
            let a1 = V3(sx * 0.45, 2.22, front + 0.14)
            let a2 = V3(sx * 0.72, 2.62, front + 0.1)
            let a3 = V3(sx * 0.64, 2.98, front + 0.05)
            b.cylBetween(a0, a1, radius: 0.05, color: bone)
            b.cylBetween(a1, a2, radius: 0.042, color: bone)
            b.cylBetween(a2, a3, radius: 0.03, color: bone)
            b.cylBetween(a1, V3(sx * 0.56, 2.58, front + 0.2), radius: 0.03, color: bone)
        }
        b.sphere(radius: 0.13, at: 0, 1.98, front + 0.1, segments: 8, color: bone)

        // pelt on the wall
        b.box(0.9, 1.15, 0.06, r: 0.03, at: 1.25, 1.25, front + 0.04, color: { p, _ in
            mixc(Pal.furDark, Pal.fur, smoothstep(0.5, 0.9, fbm(p.x * 4, p.y * 4, octaves: 2, seed: 3)))
        })

        // spear rack
        for i in 0..<3 {
            let x = -1.45 + Float(i) * 0.16
            b.cylBetween(V3(x, 0.05, front + 0.75), V3(x + 0.05, 2.1, front + 0.12), radius: 0.022, color: solid(Pal.wood))
            b.cone(top: 0, bottom: 0.05, height: 0.22, at: x + 0.05, 2.2, front + 0.1, rx: -0.3, segments: 6, color: solid(Pal.steel))
        }
        return m
    }

    // MARK: - The furnace (camp hearth)

    struct Fire {
        let node: SCNNode
        let flames: [SCNNode]
        let flameBase: [SCNVector3]
        let light: SCNLight
    }

    /// The hearth on its own, without flames or light. The RealityKit game
    /// builds its fire from this.
    static func furnaceModel(lit: Bool = true) -> Model {
        let m = Model()
        let b = m.matte

        let bowl = Gen.lathe([V2(0, 0), V2(1.6, 0), V2(1.66, 0.28), V2(1.4, 0.78), V2(1.18, 1.06), V2(1.3, 1.24),
                              V2(1.3, 1.38), V2(1.02, 1.38), V2(0.82, 1.08), V2(0, 0.98)], segments: 16, smooth: false)
        b.raw(bowl) { p, _ in
            let r = sqrt(p.x * p.x + p.z * p.z)
            let ang = atan2(p.z, p.x)
            let v = fbm(ang * 2.4 + 4, p.y * 2.6, octaves: 2, seed: 3)
            let block = 0.5 + 0.5 * sin(p.y * 9.0) * sin(ang * 8.0)
            var c = mixc(Pal.stoneDark, Pal.stoneWarm, clampf(v * 0.8 + block * 0.25, 0, 1))
            if r < 1.05 && p.y > 0.9 { c = mixc(Pal.soot, c, smoothstep(1.05, 0.8, r) * 0.2) }
            return scalec(c, mixf(0.72, 1.0, smoothstep(0, 0.9, p.y)))
        }

        for k in 0..<4 {
            let a = Float(k) * 0.8 + 0.3
            let d = V3(cos(a), 0, sin(a)) * 0.55
            b.cylBetween(V3(0, 1.12, 0) - d, V3(0, 1.32, 0) + d * 0.6, radius: 0.11, segments: 8) { p, _ in
                mixc(Pal.woodDeep, Pal.soot, smoothstep(0.9, 1.5, p.y))
            }
        }
        if lit {
            m.part(Mats.shared.glow(0xFF6A1A, 2.4)).cyl(radius: 0.74, height: 0.08, at: 0, 1.06, 0, segments: 14,
                                                    color: solid(white))
        } else {
            b.cyl(radius: 0.74, height: 0.08, at: 0, 1.06, 0, segments: 14, color: solid(mixc(Pal.soot, Pal.stoneDark, 0.35)))
        }

        // tripod and cooking pot
        let apex = V3(0, 3.05, 0)
        for k in 0..<3 {
            let a = Float(k) * (.pi * 2 / 3) + 0.5
            let foot = V3(cos(a) * 1.8, 0, sin(a) * 1.8)
            b.cylBetween(foot, apex + V3(cos(a) * 0.08, 0.15, sin(a) * 0.08), radius: 0.045, segments: 6, color: solid(Pal.woodDeep))
        }
        b.cylBetween(V3(0, 3.05, 0), V3(0, 2.2, 0), radius: 0.018, segments: 6, color: solid(Pal.steelDark))
        let pot = Gen.lathe([V2(0, 0), V2(0.2, 0.02), V2(0.42, 0.25), V2(0.46, 0.5), V2(0.4, 0.56), V2(0, 0.5)],
                            segments: 12, smooth: true)
        m.satin.raw(pot, at: 0, 1.68, 0, color: solid(Pal.steelDark))
        return m
    }

    static func furnace(level: Int, lit: Bool = true) -> Fire {
        let m = furnaceModel(lit: lit)
        var rng = SplitMix(seed: 77)
        let node = m.node()

        // flames: additive teardrops, animated by the scene
        var flames: [SCNNode] = []
        var flameBase: [SCNVector3] = []
        let flameMesh = Gen.lathe([V2(0, 0), V2(0.3, 0.1), V2(0.36, 0.32), V2(0.22, 0.7), V2(0.08, 1.05), V2(0, 1.3)],
                                  segments: 10, smooth: true)
        let count = 3 + level
        for k in 0..<count {
            let a = Float(k) / Float(count) * (.pi * 2) + 0.7
            let dist = k == 0 ? Float(0) : Float.random(in: 0.2...0.46, using: &rng)
            let hgt = Float.random(in: 0.75...1.25, using: &rng) * (1 + 0.12 * Float(level))
            let fb = MeshBuilder()
            fb.raw(flameMesh) { p, _ in
                let t = clampf(p.y / 1.3, 0, 1)
                let hot = V4(1.7, 0.95, 0.26, 1), mid = V4(1.4, 0.42, 0.07, 1), cool = V4(0.4, 0.05, 0.01, 1)
                return t < 0.45 ? mixc(hot, mid, t / 0.45) : mixc(mid, cool, (t - 0.45) / 0.55)
            }
            let fn = fb.makeNode(material: Mats.shared.flame)
            fn.position = SCNVector3(cos(a) * dist, 1.08, sin(a) * dist)
            let base = SCNVector3(1, hgt, 1)
            fn.scale = base
            fn.eulerAngles.y = a
            node.addChildNode(fn)
            flames.append(fn)
            flameBase.append(base)
        }

        let light = SCNLight()
        light.type = .omni
        light.color = UIColor(hex: 0xFFA050)
        // Calibrated: SceneKit point lights are about 75x stronger per unit than
        // the directional sun, so a warm pool on snow needs an intensity near 20.
        light.intensity = CGFloat(10 + 4 * level)
        light.attenuationStartDistance = 1.0
        light.attenuationEndDistance = CGFloat(12 + 2 * level)
        light.attenuationFalloffExponent = 2.0
        light.castsShadow = false
        let lightNode = SCNNode()
        lightNode.light = light
        lightNode.position = SCNVector3(0, 2.4, 0)
        node.addChildNode(lightNode)

        return Fire(node: node, flames: flames, flameBase: flameBase, light: light)
    }

    // MARK: - Aurora beacon

    struct Beacon {
        let node: SCNNode
        let light: SCNLight
        let beam: SCNNode?
    }

    static func beacon(height: Float = 9, lit: Bool, seed: Int = 1) -> Beacon {
        let m = Model()
        let b = m.matte
        let k = height / 7.4
        let profile: [V2] = [V2(0, 0), V2(2.7, 0), V2(2.7, 0.45), V2(2.25, 0.9), V2(1.95, 3.0), V2(1.62, 6.4),
                             V2(1.8, 6.95), V2(2.15, 7.2), V2(2.15, 7.62), V2(1.5, 7.62), V2(1.3, 7.35), V2(0, 7.35)]
        let tower = Gen.lathe(profile.map { V2($0.x * k, $0.y * k) }, segments: 14, smooth: false)
        b.raw(tower) { p, n in
            let ang = atan2(p.z, p.x)
            let v = fbm(ang * 2.2 + 9, p.y * 1.1 / k, octaves: 3, seed: 21 + seed)
            let band = 0.5 + 0.5 * sin(p.y * 4.2 / k)
            var c = mixc(Pal.stoneDark, Pal.stone, clampf(v * 0.75 + band * 0.2, 0, 1))
            c = mixc(c, Pal.snow, smoothstep(0.55, 0.9, n.y) * 0.9)
            return scalec(c, mixf(0.7, 1.0, smoothstep(0, 2.5 * k, p.y)))
        }
        for i in 0..<4 {
            let a = Float(i) * (.pi / 2) + .pi / 4
            b.box(0.7 * k, 2.4 * k, 1.5 * k, r: 0.1,
                  at: cos(a) * 2.5 * k, 1.2 * k, sin(a) * 2.5 * k, ry: .pi / 2 - a, color: stoneColor())
        }

        // runes: a band and glyphs that wake when the beacon is lit
        let rune = lit ? m.part(Mats.shared.rune) : b
        let runeColor: ColorFn = lit ? solid(white) : solid(Pal.navy)
        rune.torus(ring: 1.93 * k, pipe: 0.05 * k, at: 0, 3.2 * k, 0, color: runeColor)
        for i in 0..<10 {
            let a = Float(i) / 10 * (.pi * 2)
            let rr = 1.78 * k
            rune.box(0.2 * k, (0.34 + 0.16 * Float(i % 3)) * k, 0.06, r: 0.02,
                     at: cos(a) * rr, 4.6 * k, sin(a) * rr, ry: .pi / 2 - a, color: runeColor)
        }

        // prongs cradling the crystal
        for i in 0..<4 {
            let a = Float(i) * (.pi / 2)
            let p0 = V3(cos(a) * 1.9 * k, 7.5 * k, sin(a) * 1.9 * k)
            let p1 = V3(cos(a) * 2.1 * k, 8.5 * k, sin(a) * 2.1 * k)
            let p2 = V3(cos(a) * 1.25 * k, 9.6 * k, sin(a) * 1.25 * k)
            b.cylBetween(p0, p1, radius: 0.16 * k, color: stoneColor())
            b.cylBetween(p1, p2, radius: 0.12 * k, color: stoneColor())
        }

        let node = m.node()

        // crystal
        let gem = Gen.lathe([V2(0, 0), V2(0.8, 1.1), V2(0, 3.0)], segments: 6, smooth: false)
        let gb = MeshBuilder()
        if lit {
            gb.raw(gem, color: solid(white))
        } else {
            gb.raw(gem) { p, n in
                mixc(scalec(Pal.iceDeep, 0.45), Pal.snow, smoothstep(0.3, 0.8, n.y) * 0.45 + smoothstep(2.0, 3.0, p.y) * 0.2)
            }
        }
        let gemNode = gb.makeNode(material: lit ? Mats.shared.crystal : Mats.shared.ice)
        gemNode.position = SCNVector3(0, 7.45 * k, 0)
        gemNode.scale = SCNVector3(k, k, k)
        node.addChildNode(gemNode)

        let light = SCNLight()
        light.type = .omni
        light.color = UIColor(hex: 0x5CF2C8)
        light.intensity = lit ? CGFloat(10 * k) : 0
        light.attenuationStartDistance = 2
        light.attenuationEndDistance = 40
        light.attenuationFalloffExponent = 2.0
        let lightNode = SCNNode()
        lightNode.light = light
        lightNode.position = SCNVector3(0, 9.2 * k, 0)
        node.addChildNode(lightNode)

        var beam: SCNNode?
        if lit {
            let bb = MeshBuilder()
            let cone = Gen.lathe([V2(0.5 * k, 0), V2(1.2 * k, 14), V2(3.2 * k, 90)], segments: 14, smooth: true)
            bb.raw(cone) { p, _ in
                let t = clampf(p.y / 90, 0, 1)
                let c = scalec(mixc(Pal.teal, Pal.violet, t), 1.5 * pow(1 - t, 1.6))
                return V4(c.x, c.y, c.z, 1)
            }
            let bn = bb.makeNode(material: Mats.shared.beam)
            bn.position = SCNVector3(0, 10.2 * k, 0)
            node.addChildNode(bn)
            beam = bn
        }

        return Beacon(node: node, light: light, beam: beam)
    }
}
