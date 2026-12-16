// Cold-weather cast. Each piece is in the original rig's rest space, with
// its origin at the soles. The exported matrices already include pivots.
import RealityKit
import simd

@MainActor
enum RKPeople {
    private struct Wardrobe {
        let coat: V4, hat: V4, scarf: V4, skin: V4, hair: V4
        let hood: Bool
        init(_ coat: UInt32, _ hat: UInt32, _ scarf: UInt32, _ skin: UInt32, _ hair: UInt32, hood: Bool = false) {
            self.coat = Pal.c(coat)
            self.hat = Pal.c(hat)
            self.scarf = Pal.c(scarf)
            self.skin = Pal.c(skin)
            self.hair = Pal.c(hair)
            self.hood = hood
        }
    }

    private static let cast: [String: Wardrobe] = [
        "chr_chief": .init(0xEB3931, 0xE02B24, 0xFFC13D, 0xFFB47B, 0x532D29, hood: true),
        "chr_lumberjack": .init(0x0B9292, 0xFF9D28, 0xF8C751, 0xCF8052, 0x542E24),
        "chr_hunter": .init(0x548056, 0x754631, 0xF46231, 0xDB925D, 0x603D2F, hood: true),
        "chr_server": .init(0x386BB6, 0x85C8F2, 0xFDD291, 0xFFD099, 0x663822),
        "chr_runner": .init(0x7856AE, 0x522F82, 0x74E5DB, 0xC4774D, 0x3B2735, hood: true),
        "chr_villager_a": .init(0x467399, 0x91DAD8, 0xF6BA38, 0xF2AD78, 0x412333),
        "chr_villager_b": .init(0xAF5B34, 0x913F47, 0x8AE8CC, 0xFFD099, 0x8B4634, hood: true)
    ]
    private static let cream = Pal.c(0xFFF0D2)
    private static let ink = Pal.c(0x201928)
    private static let leather = Pal.c(0x693829)
    private static let brass = Pal.c(0xFFB744)

    static func build(_ id: String) -> Entity? {
        guard let w = cast[id] else { return nil }
        let result = Entity()
        let size: Float = id == "chr_chief" ? 1 : id.hasPrefix("chr_villager") ? 0.895 : 0.947
        func attach(_ b: MeshBuilder, _ name: String) -> Bool {
            guard let mesh = b.rkModel() else { return false }
            mesh.name = name
            mesh.scale = V3(repeating: size)
            result.addChild(mesh)
            return true
        }
        let body = MeshBuilder(), head = MeshBuilder()
        makeParka(body, w, id: id)
        makeFace(head, w, id: id)
        guard attach(body, "body"), attach(head, "head") else { return nil }
        for s: Float in [-1, 1] {
            let suffix = s < 0 ? "_L" : "_R"
            let x = 0.181 * s
            let thigh = MeshBuilder(), boot = MeshBuilder()
            thigh.capsule(radius: 0.152, height: 0.568, at: x, 0.564, 0, segments: 10,
                          color: ao(Pal.c(0x304360), 0.3, 0.65, 0.55))
            boot.box(0.305, 0.215, 0.417, r: 0.081, at: x, 0.14, 0.053, color: solid(leather))
            boot.box(0.318, 0.08, 0.436, r: 0.035, at: x, 0.041, 0.055, color: solid(ink))
            boot.cyl(radius: 0.142, height: 0.221, at: x, 0.272, 0, color: solid(leather))
            boot.cyl(radius: 0.162, height: 0.082, at: x, 0.324, 0, color: solid(cream))
            boot.box(0.134, 0.042, 0.04, r: 0.011, at: x, 0.247, 0.137, color: solid(brass))
            let sleeve = MeshBuilder(), mitten = MeshBuilder()
            sleeve.capsule(radius: 0.153, height: 0.51, at: s * 0.363, 1.163, 0,
                           rz: 0.19 * s, segments: 12, color: ao(w.coat, 0.94, 1.3, 0.57))
            sleeve.cyl(radius: 0.15, height: 0.079, at: s * 0.398, 1.016, 0,
                       rz: s * 0.19, color: solid(cream))
            sleeve.cyl(radius: 0.151, height: 0.032, at: s * 0.39, 1.073, 0,
                       rz: s * 0.19, color: solid(w.scarf))
            mitten.sphere(radius: 0.132, at: s * 0.404, 0.91, 0.03, sy: 1.11, sz: 1.08,
                          segments: 10, color: solid(leather))
            mitten.sphere(radius: 0.066, at: s * 0.347, 0.948, 0.139, segments: 8, color: solid(Pal.woodDark))
            guard attach(thigh, "hip" + suffix), attach(boot, "shin" + suffix),
                  attach(sleeve, "arm" + suffix), attach(mitten, "hand" + suffix) else { return nil }
        }
        // Retain the original hand props and their authored grip offsets.
        if !id.hasPrefix("chr_villager"), let original = RKAssets.model(id) {
            for name in ["tool_axe", "tool_hunter", "tool_ice_blue"] {
                if let tool = original.findEntity(named: name) { result.addChild(tool) }
            }
        }
        return result
    }

    private static func makeParka(_ b: MeshBuilder, _ w: Wardrobe, id: String) {
        let shell = Gen.lathe([V2(0,0.63), V2(0.32,0.63), V2(0.38,0.7), V2(0.325,0.93),
                               V2(0.356,1.14), V2(0.328,1.3), V2(0.22,1.395), V2(0,1.4)], segments: 18)
        b.raw(shell, sz: 0.82, color: ao(w.coat, 0.64, 1.27, 0.65))
        b.raw(Gen.torus(ring: 0.321, pipe: 0.054, ringSegments: 16, pipeSegments: 6),
              at: 0, 0.67, 0, sz: 0.82, color: solid(cream))
        b.raw(Gen.cylinder(radius: 0.356, height: 0.1, segments: 18), at: 0, 0.895, 0,
              sz: 0.83, color: solid(leather))
        b.box(0.142, 0.115, 0.047, r: 0.018, at: 0, 0.895, 0.297, color: solid(brass))
        for y: Float in [1.039, 1.156] {
            b.box(0.117, 0.041, 0.038, r: 0.016, at: 0, y, 0.295, color: solid(cream))
        }
        for side: Float in [-1,1] {
            b.box(0.126, 0.122, 0.075, r: 0.026, at: 0.207 * side, 0.785, 0.241,
                  ry: 0.52 * side, color: solid(mixc(w.coat, leather, 0.24)))
        }
        if id == "chr_server" {
            b.box(0.475, 0.536, 0.084, r: 0.04, at: 0, 0.927, 0.278, color: solid(cream))
            b.box(0.31, 0.145, 0.04, r: 0.018, at: 0, 0.82, 0.33, color: solid(w.coat))
        }
        // A little rolled canvas daypack and twin buckled straps read from behind.
        b.box(0.46, 0.412, 0.218, r: 0.085, at: 0, 1.023, -0.303, color: solid(leather))
        b.box(0.464, 0.193, 0.099, r: 0.045, at: 0, 1.123, -0.389, color: solid(Pal.wood))
        for side: Float in [-1,1] {
            b.box(0.057, 0.317, 0.049, r: 0.02, at: 0.13 * side, 1.052, -0.431, color: solid(Pal.woodDeep))
            b.box(0.068, 0.047, 0.045, r: 0.015, at: 0.13 * side, 1.03, -0.459, color: solid(brass))
        }
        b.torus(ring: 0.286, pipe: 0.079, at: 0, 1.302, 0.04, color: solid(w.scarf))
        b.box(0.136, 0.321, 0.07, r: 0.026, at: -0.143, 1.163, 0.303, rz: -0.22, color: solid(w.scarf))
    }

    private static func makeFace(_ b: MeshBuilder, _ w: Wardrobe, id: String) {
        let hero = id == "chr_chief"
        let hunter = id == "chr_hunter"
        let radius: Float = hero ? 0.445 : 0.402
        let center: Float = 1.656
        // Face angled up towards the player. A flattened cheek plane keeps
        // the eyes readable even under a fur hood at the high camp angle.
        b.sphere(radius: radius, at: 0, center, -0.062, sy: 0.96, sz: 0.802, segments: 18,
                 color: ao(w.hood ? w.hat : w.hair, 1.25, 1.98, 0.61))
        b.box(0.628, 0.567, 0.402, r: 0.187, at: 0, center - 0.003, 0.16,
              rx: -0.21, color: ao(w.skin, 1.35, 1.79, 0.78))
        if w.hood {
            let trim = hunter ? Pal.c(0xE3AD73) : cream
            let ring: Float = hero ? 0.357 : 0.333
            b.raw(Gen.torus(ring: ring, pipe: 0.082, ringSegments: 24, pipeSegments: 8),
                  at: 0, center - 0.008, 0.202, rx: 1.36, sz: 0.938, color: solid(trim))
            for j in 0..<16 {
                let a = Float(j) * (.pi / 8)
                b.sphere(radius: j % 2 == 0 ? 0.091 : 0.087, at: ring * cos(a),
                         center + 0.908 * ring * sin(a), 0.209 - 0.20 * ring * sin(a),
                         segments: 8, color: solid(mixc(trim, Pal.furDark, Float(j % 3) * 0.095)))
            }
        } else {
            b.sphere(radius: 0.421, at: 0, 1.83, -0.026, sy: 0.612, sz: 0.973, segments: 16, color: solid(w.hat))
            b.raw(Gen.torus(ring: 0.364, pipe: 0.068), at: 0, 1.803, 0.01, rx: -0.13, color: solid(w.hat))
            b.sphere(radius: 0.096, at: 0, 2.09, -0.036, segments: 10, color: solid(w.scarf))
        }
        for side: Float in [-1,1] {
            let x = side * 0.124
            b.sphere(radius: 0.056, at: x, 1.69, 0.36, sy: 1.32, sz: 0.59, segments: 12, color: solid(ink))
            b.sphere(radius: 0.018, at: x - 0.015, 1.718, 0.389, segments: 8, color: solid(Pal.snow))
            b.box(0.108, 0.031, 0.037, r: 0.014, at: x, 1.788, 0.336,
                  rz: side * (hunter ? 0.27 : 0.12), color: solid(w.hair))
            b.sphere(radius: 0.067, at: side * 0.2, 1.604, 0.348, sy: 0.57, sz: 0.31,
                     segments: 10, color: solid(mixc(w.skin, Pal.c(0xDA3A2F), 0.5)))
        }
        b.sphere(radius: 0.049, at: 0, 1.611, 0.384, sx: 1.16, segments: 10,
                 color: solid(mixc(w.skin, Pal.chiefRed, 0.24)))
        if hunter || id == "chr_lumberjack" {
            b.sphere(radius: 0.238, at: 0, 1.467, 0.235, sy: 0.72, sz: 0.64, segments: 12, color: solid(w.hair))
            for side: Float in [-1,1] {
                b.box(0.134, 0.06, 0.074, r: 0.025, at: side * 0.071, 1.56, 0.376, rz: -side * 0.19, color: solid(w.hair))
            }
        } else {
            for side: Float in [-1,1] {
                b.cylBetween(V3(0,1.523,0.383), V3(side * 0.057,1.543,0.378),
                             radius: 0.012, segments: 7, color: solid(ink))
            }
        }
        if hero || id == "chr_runner" {
            // Snow goggles pushed up onto the hood, with a navy strap
            // wrapping the back where the follow camera sees it most.
            b.raw(Gen.torus(ring: radius * 0.899, pipe: 0.035),
                  at: 0, 1.776, -0.052, rx: -0.54, sz: 0.892, color: solid(Pal.navy))
            b.box(0.5, 0.153, 0.143, r: 0.065, at: 0, 1.997, 0.215, rx: -0.65, color: solid(ink))
            for side: Float in [-1,1] {
                let x = side * 0.12
                b.box(0.212, 0.151, 0.088, r: 0.043, at: x, 2.016, 0.264, rx: -0.65, color: solid(brass))
                b.box(0.169, 0.114, 0.086, r: 0.039, at: x, 2.034, 0.287, rx: -0.65, color: solid(Pal.c(0x136684)))
                b.box(0.091, 0.021, 0.024, r: 0.009, at: x - 0.019, 2.076, 0.309,
                      rx: -0.65, rz: 0.24, color: solid(Pal.c(0x87FBF8)))
            }
        }
    }
}
