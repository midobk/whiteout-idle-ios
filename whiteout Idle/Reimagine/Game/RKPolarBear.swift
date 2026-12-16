// Rig-space polar bears. The clip transforms are deltas from the exported
// rest pose, so all ten meshes share an origin and stand on y = 0 facing +Z.
import RealityKit
import UIKit
import simd

@MainActor
enum RKPolarBear {
    static func build(storm: Bool) -> Entity? {
        let root = Entity()
        let ivory = Pal.c(storm ? 0xDDF6FF : 0xFFF5DB)
        let shade = Pal.c(storm ? 0x4A749D : 0xA7B5CC)
        let fur: ColorFn = { point, normal in
            // A cooler undercoat keeps the silhouette legible against snow.
            let sky = smoothstep(-0.95, 0.8, normal.y)
            let height = smoothstep(0.02, 1.26, point.y)
            return mixc(shade, ivory, 0.05 + sky * 0.48 + height * 0.47)
        }
        func attach(_ builder: MeshBuilder, as name: String) -> ModelEntity? {
            guard let model = builder.rkModel() else { return nil }
            model.name = name
            root.addChild(model)
            return model
        }

        let body = MeshBuilder()
        // Rounded haunches narrow into the waist, then rise into a high
        // shoulder ridge. Each ring follows the changing height of the spine.
        body.raw(loft([
            (-1.11, 0.85, 0.10, 0.13), (-1.06, 0.86, 0.27, 0.29),
            (-0.93, 0.87, 0.43, 0.42), (-0.74, 0.87, 0.51, 0.47),
            (-0.52, 0.85, 0.50, 0.46), (-0.28, 0.83, 0.46, 0.44),
            (-0.04, 0.84, 0.47, 0.47), (0.21, 0.87, 0.51, 0.51),
            (0.43, 0.90, 0.55, 0.55), (0.58, 0.93, 0.54, 0.54),
            (0.71, 0.96, 0.49, 0.48), (0.84, 0.99, 0.39, 0.39),
            (0.94, 1.02, 0.25, 0.31), (0.98, 1.05, 0.11, 0.18)
        ], sides: 20), color: fur)
        body.sphere(radius: 0.132, at: 0, 0.93, -1.06, sy: 0.89, segments: 12, color: fur)
        if storm { iceRidge(body) }
        guard attach(body, as: "trunk") != nil else { return nil }

        let head = MeshBuilder()
        let lights = MeshBuilder()
        face(head, lights: lights, storm: storm, fur: fur, ivory: ivory, shade: shade)
        guard let skull = attach(head, as: "head") else { return nil }
        if let glow = lights.rkModel() {
            glow.model?.materials = [RKMat.glow(UIColor(hex: 0x64FFF7), 2.2)]
            skull.addChild(glow)
        }

        for front in [true, false] {
            for sign: Float in [-1, 1] {
                let name = (front ? "front" : "rear") + (sign < 0 ? "_L" : "_R")
                let x = sign * 0.32, z: Float = front ? 0.55 : -0.65
                let leg = MeshBuilder()
                // The paw track pivots at the carpus. Overlap the upper leg
                // there to keep the silhouette connected at full extension.
                let bend: Float = front ? -0.045 : 0.045
                leg.raw(loft([
                    (0.29, 0.03, 0.11, 0.12), (0.37, 0.03, 0.154, 0.155),
                    (0.49, 0.015, 0.164, 0.18), (0.62, bend, 0.19, 0.20),
                    (0.79, bend, 0.224, 0.25), (0.94, 0.0, 0.205, 0.25),
                    (1.075, 0.0, 0.147, 0.164), (1.115, 0.0, 0.082, 0.10)
                ], vertical: true, sides: 14), at: x, 0, z, color: fur)
                let paw = MeshBuilder()
                paw.raw(loft([
                    (0.0, 0.112, 0.13, 0.166), (0.036, 0.114, 0.167, 0.216),
                    (0.095, 0.12, 0.178, 0.225), (0.164, 0.096, 0.174, 0.202),
                    (0.22, 0.05, 0.152, 0.151), (0.32, 0.032, 0.144, 0.144),
                    (0.42, 0.03, 0.142, 0.147), (0.49, 0.02, 0.105, 0.11)
                ], vertical: true, sides: 14), at: x, 0, z, color: fur)
                for toe: Float in [-1, 0, 1] {
                    let reach = z + 0.312 - abs(toe) * 0.024
                    paw.sphere(radius: 0.063, at: x + toe * 0.099, 0.092, reach,
                               sy: 1.15, sz: 1.11, segments: 9, color: fur)
                    paw.cone(top: 0.005, bottom: 0.031, height: 0.079,
                             at: x + toe * 0.099, 0.062, reach + 0.067,
                             rx: 1.92, segments: 7, color: solid(Pal.c(0x37475D)))
                }
                guard attach(leg, as: name) != nil, attach(paw, as: name + "_paw") != nil else { return nil }
            }
        }
        return root
    }

    private static func face(_ head: MeshBuilder, lights: MeshBuilder, storm: Bool,
                             fur: ColorFn, ivory: V4, shade: V4) {
        let ink = Pal.c(0x172639)
        let velvet = Pal.c(storm ? 0x577A9A : 0x907778)
        let chin = mixc(ivory, shade, 0.27)
        // Tilt the facial plane toward the elevated camera. The cheeks are
        // widest behind the eyes and flow into a short, forward-set snout.
        head.raw(loft([
            (0.55, 1.08, 0.17, 0.18), (0.65, 1.09, 0.31, 0.32),
            (0.78, 1.10, 0.407, 0.394), (0.94, 1.105, 0.455, 0.415),
            (1.075, 1.10, 0.452, 0.39), (1.18, 1.10, 0.397, 0.346),
            (1.26, 1.10, 0.32, 0.277), (1.32, 1.085, 0.223, 0.195),
            (1.358, 1.07, 0.135, 0.135)
        ], sides: 20), color: fur)
        head.raw(loft([
            (1.15, 0.946, 0.184, 0.132), (1.29, 0.936, 0.20, 0.127),
            (1.414, 0.957, 0.143, 0.093), (1.45, 0.969, 0.074, 0.064)
        ], sides: 12), color: solid(chin))
        head.sphere(radius: 0.16, at: 0, 0.965, 1.343, sx: 1.14, sy: 0.39, sz: 0.85,
                    segments: 12, color: solid(ink))
        head.raw(loft([
            (1.17, 1.052, 0.188, 0.147), (1.28, 1.064, 0.24, 0.156),
            (1.38, 1.088, 0.222, 0.145), (1.456, 1.107, 0.17, 0.126),
            (1.493, 1.12, 0.095, 0.097)
        ], sides: 16), color: { _, n in mixc(chin, Pal.c(0xFFFCF2), smoothstep(-1, 0.36, n.y)) })
        head.raw(loft([
            (1.42, 1.179, 0.09, 0.052), (1.468, 1.179, 0.139, 0.088),
            (1.525, 1.176, 0.14, 0.09), (1.565, 1.178, 0.097, 0.063)
        ], sides: 12), color: { _, n in mixc(ink, Pal.c(0x536478), smoothstep(0.25, 1, n.y)) })

        for s: Float in [-1, 1] {
            // The inner ear is recessed under an ivory rim, with a dark
            // centre that reads at the normal camp camera distance.
            head.sphere(radius: 0.139, at: s * 0.334, 1.417, 0.877,
                        sx: 0.97, sy: 1.07, sz: 0.72, segments: 14, color: fur)
            head.sphere(radius: 0.087, at: s * 0.345, 1.453, 0.941,
                        sy: 1.06, sz: 0.42, segments: 12, color: solid(velvet))
            head.sphere(radius: 0.059, at: s * 0.348, 1.447, 0.966,
                        sy: 0.88, sz: 0.28, segments: 10, color: solid(mixc(velvet, ink, 0.55)))

            let x = s * 0.212
            head.sphere(radius: 0.09, at: x, 1.237, 1.255, sx: 1.13, sy: 1.08,
                        sz: 0.76, segments: 12, color: solid(mixc(shade, ivory, 0.32)))
            head.sphere(radius: 0.064, at: x, 1.248, 1.284,
                        sy: 1.10, segments: 14, color: solid(ink))
            if storm {
                lights.sphere(radius: 0.044, at: x + s * 0.016, 1.261, 1.329,
                              sx: 1.07, sy: 0.78, sz: 0.7, segments: 12, color: solid(ivory))
            } else {
                head.sphere(radius: 0.021, at: x + 0.009, 1.284, 1.333,
                            segments: 9, color: solid(Pal.snow))
            }
            // Sloped brows distinguish a scowling guardian from a curious cub.
            let rise: Float = storm ? 0.050 : 0.023
            head.cylBetween(V3(0.13 * s, 1.292, 1.286), V3(0.280 * s, 1.292 + rise, 1.202),
                            radius: 0.035, segments: 9, color: solid(ivory))
            head.sphere(radius: 0.031, at: s * 0.076, 1.18, 1.552,
                        sy: 0.65, sz: 0.66, segments: 8, color: solid(Pal.c(0x09131E)))
            head.sphere(radius: 0.016, at: s * 0.133, 1.061, 1.468, segments: 7,
                        color: solid(mixc(shade, ink, 0.4)))
            head.sphere(radius: 0.013, at: s * 0.172, 1.092, 1.447, segments: 7,
                        color: solid(mixc(shade, ink, 0.4)))
        }
    }

    /// Faceted glacier plates swept back along the spine and shoulders.
    private static func iceRidge(_ b: MeshBuilder) {
        let deep = Pal.c(0x165080), rim = Pal.c(0x44DCEA), frost = Pal.c(0xD9FFFF)
        func crystal(_ x: Float, _ y: Float, _ z: Float, _ h: Float, _ r: Float) {
            let prism = Gen.lathe([V2(0, 0), V2(r, 0.04), V2(r * 0.79, h * 0.70),
                                   V2(0, h)], segments: 6, smooth: false)
            b.raw(prism, at: x, y, z, rx: -0.51, ry: x, rz: -x * 1.3) { p, n in
                let t = clampf((p.y - y) / h, 0, 1)
                let blue = mixc(deep, rim, smoothstep(0, 0.73, t + 0.11 * n.x))
                return mixc(blue, frost, smoothstep(0.50, 0.88, t))
            }
        }
        crystal(0, 1.32, 0.47, 0.59, 0.15)
        crystal(0, 1.24, 0.11, 0.47, 0.135)
        crystal(0, 1.19, -0.21, 0.374, 0.115)
        crystal(0, 1.17, -0.50, 0.293, 0.09)
        for s: Float in [-1, 1] {
            crystal(s * 0.26, 1.26, 0.48, 0.422, 0.12)
            crystal(s * 0.29, 1.17, 0.12, 0.339, 0.097)
            crystal(s * 0.27, 1.12, -0.19, 0.259, 0.082)
        }
    }

    /// A section is (distance along axis, offset, width radius, depth radius).
    /// Traverse +Z for the torso and skull, +Y for the articulated legs.
    private typealias Section = (Float, Float, Float, Float)
    private static func loft(_ sections: [Section], vertical: Bool = false, sides: Int) -> RawMesh {
        var mesh = RawMesh()
        for (d, c, w, r) in sections {
            for k in 0..<sides {
                let a = Float(k) * 2 * Float.pi / Float(sides)
                // Slightly squared sections give the paws a broad, flat sole.
                let cs = cos(a), sn = sin(a)
                let u = copysignf(pow(abs(cs), 0.86), cs) * w
                let v = copysignf(pow(abs(sn), 0.86), sn) * r
                mesh.p.append(vertical ? V3(u, d, c - v) : V3(u, c + v, d))
            }
        }
        let end = (sections.count - 1) * sides
        for k in 0..<sides {
            let next = (k + 1) % sides
            for row in stride(from: 0, to: end, by: sides) {
                let a = UInt32(row + k), b = UInt32(row + next), n = UInt32(sides)
                mesh.i += [a, b, a + n, b, b + n, a + n]
            }
        }
        for k in 1..<(sides - 1) {
            mesh.i += [0, UInt32(k + 1), UInt32(k)]
            mesh.i += [UInt32(end), UInt32(end + k), UInt32(end + k + 1)]
        }
        // Retain a hint of each plane while smoothing the ring transitions.
        var facets = mesh.flat()
        var smooth = Array(repeating: V3.zero, count: mesh.p.count)
        for (k, i) in mesh.i.enumerated() { smooth[Int(i)] += facets.n[k] }
        for (k, i) in mesh.i.enumerated() {
            let n = simd_normalize(smooth[Int(i)])
            facets.n[k] = simd_normalize(mix3(n, facets.n[k], 0.24))
        }
        return facets
    }
}
