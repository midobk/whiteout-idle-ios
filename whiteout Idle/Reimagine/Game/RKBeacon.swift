// The storyboard's aurora beacon, proportioned for the clearing beyond
// the bear trail. Both states share a 1.6 m foundation and a 6.8 m crown.
import RealityKit
import UIKit
import simd

extension RKKit {
    static func beacon(lit: Bool) -> Entity? {
        let body = MeshBuilder()
        let inlay = MeshBuilder()
        let shaft = Gen.lathe([
            V2(0, -0.12), V2(1.36, -0.12), V2(1.36, 0.31), V2(1.16, 0.59),
            V2(1.01, 1.82), V2(0.84, 3.97), V2(0.96, 4.27), V2(1.16, 4.45),
            V2(1.16, 4.8), V2(0.81, 4.8), V2(0.69, 4.65), V2(0, 4.65)
        ], segments: 16, smooth: false)
        body.raw(shaft) { p, n in
            let grain = fbm(p.x * 3.2 + p.z, p.y * 2.2, octaves: 3, seed: 22)
            let colour = mixc(Pal.steelDark, Pal.stone, clampf(0.25 + 0.7 * grain, 0, 1))
            let stone = scalec(colour, mixf(0.48, 1, smoothstep(0, 1.9, p.y)))
            return mixc(stone, Pal.snow, smoothstep(0.58, 0.92, n.y))
        }

        let bronze = Pal.c(0xBC824C)
        for i in 0..<4 {
            let a = Float(i) * .pi / 2 + .pi / 4
            body.box(0.41, 1.57, 0.9, r: 0.055, at: sin(a) * 1.107, 0.73, cos(a) * 1.107,
                     ry: a, color: ao(Pal.stoneDark, 0, 1.5, 0.52))
            body.box(0.45, 0.13, 0.65, r: 0.056, at: sin(a) * 1.248, 1.51, cos(a) * 1.248,
                     ry: a, color: solid(Pal.snow))
        }

        // A continuous metal collar frames the light band. The recessed
        // sockets are still readable before the Chief wakes the beacon.
        body.cyl(radius: 1.043, height: 0.245, at: 0, 1.97, 0, segments: 16, color: solid(Pal.navy))
        inlay.torus(ring: 1.04, pipe: 0.045, at: 0, 1.97, 0, color: solid(Pal.teal))
        for i in 0..<8 {
            let a = Float(i) * .pi / 4
            let h: Float = i.isMultiple(of: 2) ? 0.52 : 0.34
            body.box(0.254, h + 0.16, 0.09, r: 0.042, at: 0.93 * sin(a), 2.94, 0.93 * cos(a),
                     rx: -0.08, ry: a, color: solid(Pal.navy))
            inlay.box(0.12, h, 0.068, r: 0.03, at: 0.98 * sin(a), 2.944, 0.98 * cos(a),
                      rx: -0.08, ry: a, color: solid(Pal.teal))
        }

        // Snow collects on the broad lip below four bent iron prongs.
        body.cyl(radius: 1.183, height: 0.094, at: 0, 4.48, 0, segments: 16, color: solid(Pal.navy))
        body.torus(ring: 1.15, pipe: 0.042, at: 0, 4.68, 0, color: solid(bronze))
        for i in 0..<4 {
            let a = Float(i) * .pi / 2
            let d = V3(sin(a), 0, cos(a))
            let foot = d * 0.975 + V3(0, 4.74, 0)
            let elbow = d * 1.098 + V3(0, 5.41, 0)
            let tip = d * 0.677 + V3(0, 6.04, 0)
            body.cylBetween(foot, elbow, radius: 0.111, color: solid(Pal.steelDark))
            body.cylBetween(elbow, tip, radius: 0.079, color: solid(Pal.navy))
            body.sphere(radius: 0.127, at: elbow.x, elbow.y, elbow.z, segments: 8, color: solid(bronze))
            inlay.sphere(radius: 0.092, at: tip.x, tip.y, tip.z, segments: 8, color: solid(Pal.teal))
        }

        let crystal = Gen.lathe([V2(0, 4.78), V2(0.54, 5.49), V2(0.48, 5.77), V2(0, 6.8)],
                                segments: 6, smooth: false)
        inlay.raw(crystal, ry: 0.34) { p, n in
            let shade = 0.12 * n.x + 0.14 * n.z
            let highlight = 0.28 + 0.48 * smoothstep(5.35, 6.8, p.y) + shade
            if lit { return mixc(Pal.c(0x00B99E), Pal.c(0xA0FFF1), highlight) }
            return mixc(Pal.iceDeep, Pal.snow, highlight)
        }
        guard let tower = body.rkModel(),
              let gem = lit ? emissive(inlay, intensity: 3.35) : inlay.rkModel(shade: .ice) else { return nil }
        let root = Entity()
        root.addChild(tower)
        root.addChild(gem)
        if lit {
            let light = Entity()
            light.position.y = 5.69
            light.components.set(PointLightComponent(color: UIColor(hex: 0x53F7CD),
                                                     intensity: 3900, attenuationRadius: 12))
            root.addChild(light)
            if let beam = auroraBeam() { root.addChild(beam) }
        }
        return root
    }

    /// Fade the beam out before its upper edge can be seen against the sky.
    private static func auroraBeam() -> ModelEntity? {
        let cone = Gen.lathe([V2(0.13, 0), V2(0.29, 0.52), V2(0.49, 3), V2(0.8, 11)], segments: 16)
        let uv = cone.p.map { V2(0.5, $0.y / 11) }
        let gradient = RKTex.image(width: 2, height: 64) { _, row in
            let t = 1 - Float(row) / 63
            var colour = mixc(Pal.teal, Pal.ice, t)
            colour.w = 1 - smoothstep(0.08, 1, t)
            return colour
        }
        guard let texture = RKTex.texture(gradient, mipmaps: false),
              let mesh = try? RKMesh.resource(positions: cone.p, normals: cone.n, indices: cone.i,
                                               uvs: uv, name: "aurora") else { return nil }
        var material = RKMat.unlit(tint: UIColor(white: 1.4, alpha: 1), texture: texture,
                                   opacity: 0.7, writesDepth: false)
        material.faceCulling = .back
        let beam = ModelEntity(mesh: mesh, materials: [material])
        beam.position.y = 6.49
        return beam
    }
}
