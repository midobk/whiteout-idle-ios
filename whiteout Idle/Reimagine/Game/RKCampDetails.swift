// Hand-built small details are batched into the same materials as the cabin.
// Walkable surfaces are shallow so they don't obstruct the paths.
import RealityKit
import UIKit
import simd

extension RKKit {
    static func market() -> Entity? {
        guard let shop = RKAssets.model("prp_sellpad") else { return nil }
        let m = Model()
        for side: Float in [-1, 1] {
            m.matte.box(0.10, 2.12, 0.10, r: 0.02, at: side * 0.69, 1.05, -0.76,
                        color: solid(Pal.woodDeep))
        }
        for i in -3...3 {
            let x = Float(i) * 0.256
            let cloth = i.isMultiple(of: 2) ? Pal.apron : Pal.lumberTeal
            m.matte.box(0.26, 0.08, 1.06, r: 0.024, at: x, 2.08, -0.43, rx: 0.16, color: solid(cloth))
            m.matte.box(0.255, 0.18, 0.07, r: 0.032, at: x, 1.94, 0.08, color: solid(cloth))
        }
        m.matte.box(1.85, 0.10, 0.26, r: 0.046, at: 0, 2.21, -0.85, rx: 0.16, color: solid(Pal.snow))
        shop.addChild(m.rkEntity())
        return shop
    }

    static func hearth(lit: Bool) -> Entity {
        let m = Buildings.furnaceModel(lit: lit)
        for i in 0..<14 {
            let a = Float(i) * 2 * .pi / 14
            let stone = mixc(Pal.stoneDark, Pal.stoneWarm, Float(i % 4) * 0.22)
            m.matte.box(0.58, 0.27, 0.33, r: 0.09, at: 1.21 * sin(a), 1.32, 1.21 * cos(a),
                        ry: a, color: solid(stone))
            m.matte.box(0.68, 0.38, 0.31, r: 0.09, at: 1.60 * sin(a), 0.22, 1.60 * cos(a),
                        ry: a, color: ao(stone, 0, 0.4, 0.58))
        }

        // Iron air inlets down the sloping face. The same ember material
        // lights the coals inside the bowl and the slots between the stones.
        let vents = lit ? m.part(Mats.shared.glow(0xFF6A1A, 2.4)) : m.matte
        for i in 0..<8 {
            let a = Float(i) * .pi / 4
            m.satin.box(0.34, 0.4, 0.096, r: 0.04, at: 1.496 * sin(a), 0.59, 1.496 * cos(a),
                        rx: -0.48, ry: a, color: solid(Pal.navy))
            vents.box(0.15, 0.25, 0.064, r: 0.03, at: 1.546 * sin(a), 0.616, 1.546 * cos(a),
                      rx: -0.48, ry: a, color: solid(lit ? V4(repeating: 1) : Pal.soot))
        }
        m.satin.torus(ring: 0.45, pipe: 0.036, at: 0, 2.193, 0, color: solid(Pal.woodLight))
        for i in 0..<3 {
            m.matte.torus(ring: 0.184 - 0.023 * Float(i), pipe: 0.034,
                          at: 0, 2.944 + Float(i) * 0.056, 0, color: solid(Pal.woodLight))
        }

        let hearth = m.rkEntity()
        if lit { addFlames(to: hearth) }
        return hearth
    }

    /// Keep the kit's painted gradients on luminous surfaces. Letting them
    /// light themselves keeps their colour under the camp's point lights.
    static func emissive(_ builder: MeshBuilder, intensity: Float) -> ModelEntity? {
        guard let model = builder.rkModel(),
              var material = model.model?.materials.first as? PhysicallyBasedMaterial else { return nil }
        material.emissiveColor = .init(color: .white)
        material.emissiveColor.texture = material.baseColor.texture
        material.emissiveIntensity = intensity
        material.baseColor = .init(tint: .black)
        material.specular = .init(floatLiteral: 0)
        model.model?.materials = [material]
        return model
    }

    private static func addFlames(to hearth: Entity) {
        // Curve each tongue twice so the tips curl independently of the base.
        // All six instances share one mesh and one painted emission texture.
        var tongue = Gen.lathe([V2(0, 0), V2(0.29, 0.08), V2(0.389, 0.23), V2(0.33, 0.41),
                                V2(0.224, 0.57), V2(0.148, 0.72), V2(0.07, 0.89), V2(0, 1)], segments: 10)
        for i in tongue.p.indices {
            let t = tongue.p[i].y
            tongue.p[i].x += 0.088 * sin(t * 7.5)
            tongue.p[i].z += 0.095 * sin(t * 4.8)
        }
        let mesh = MeshBuilder()
        mesh.raw(tongue.flat()) { p, _ in
            let core = mixc(Pal.c(0xFFF894), Pal.c(0xFF9915), smoothstep(0.14, 0.54, p.y))
            return mixc(core, Pal.c(0xE93308), smoothstep(0.48, 0.97, p.y))
        }
        guard let flame = emissive(mesh, intensity: 1.85) else { return }
        // Warm even under the cool, high-exposure midday sky.
        if var fire = flame.model?.materials.first as? PhysicallyBasedMaterial {
            let gradient = fire.emissiveColor.texture
            fire.emissiveColor = .init(color: UIColor(hex: 0xFF821D))
            fire.emissiveColor.texture = gradient
            flame.model?.materials = [fire]
        }
        let group = Entity()
        group.name = "flames"
        group.position.y = 1.1
        for i in 0..<6 {
            let a = Float(i) * .pi / 3
            let part = flame.clone(recursive: false)
            part.position = V3(0.535 * sin(a), 0, 0.535 * cos(a))
            group.addChild(part)
        }
        hearth.addChild(group)
        animateHearth(hearth, time: 0)
    }

    static func animateHearth(_ hearth: Entity, time: Float) {
        guard let group = hearth.children.first(where: { $0.name == "flames" }) else { return }
        for (index, flame) in group.children.enumerated() {
            let i = Float(index)
            let pulse = sin(time * 6.8 + i * 2.26)
            let flicker = sin(time * 11.3 - i * 4.15)
            // Keep the nearest tongue short enough to see the cooking pot.
            let height: Float = index == 0 ? 1.03 : (index.isMultiple(of: 2) ? 1.4 : 1.75)
            var pose = flame.transform
            pose.scale = V3(1 - pulse * 0.09, height + 0.17 * pulse + 0.094 * flicker, 1)
            pose.rotation = simd_quatf(angle: i * .pi / 3 + pulse * 0.42, axis: V3(0, 1, 0))
                * simd_quatf(angle: flicker * 0.09, axis: V3(0, 0, 1))
            flame.transform = pose
        }
    }

    static func dressCabin(_ m: Model) {
        // Lights and carved fascia under the eaves, clear of the door.
        for side: Float in [-1, 1] {
            m.matte.box(0.26, 0.16, 0.45, r: 0.04, at: side * 2.27, 2.58, 1.84, color: solid(Pal.woodDeep))
            for i in 0..<4 {
                m.matte.box(0.25, 0.08, 0.14, r: 0.025, at: side * 2.31, 0.64 + Float(i) * 0.47, 1.87,
                            color: solid(Pal.woodLight))
            }
        }
        func cord(_ i: Int) -> V3 {
            let x = Float(i) * 0.405
            return V3(x, 2.34 + x * x * 0.056, 2.04)
        }
        for i in -6...6 {
            let p = cord(i)
            if i < 6 { m.matte.cylBetween(p, cord(i + 1), radius: 0.023, color: solid(Pal.woodDeep)) }
            m.lamp.sphere(radius: 0.072, at: p.x, p.y - 0.075, p.z, sy: 1.3, segments: 7,
                          color: solid(V4(repeating: 1)))
        }
        m.matte.torus(ring: 0.29, pipe: 0.086, at: 0, 1.78, 1.87, rx: .pi / 2, color: solid(Pal.pine))
        m.matte.box(0.28, 0.11, 0.12, r: 0.04, at: 0, 1.5, 1.92, color: solid(Pal.chiefRed))
    }

    static func chimneySmoke() -> Entity {
        let e = Entity()
        var p = ParticleEmitterComponent()
        p.emitterShape = .sphere
        p.emitterShapeSize = V3(repeating: 0.22)
        p.emissionDirection = V3(0.35, 1, 0)
        p.speed = 0.85
        p.speedVariation = 0.14
        p.mainEmitter.birthRate = 4
        p.mainEmitter.lifeSpan = 2.65
        p.mainEmitter.size = 0.92
        p.mainEmitter.sizeVariation = 0.22
        p.mainEmitter.billboardMode = .billboard
        p.mainEmitter.isLightingEnabled = false
        p.mainEmitter.opacityCurve = .linearFadeOut
        p.mainEmitter.color = .constant(.single(UIColor(white: 0.97, alpha: 0.5)))
        p.mainEmitter.image = RKTex.texture(Tex.softDot(size: 64).cgImage, mipmaps: false)
        p.isEmitting = true
        e.components.set(p)
        return e
    }
}

extension RKCamp {
    func dressPlaza() {
        let accents = Model()
        // Splintered slats in the packed snow outside the lumber stall.
        let s = RKGame.Site.stall
        let a = RKGame.Site.stallYaw
        for i in 0..<6 {
            let d = Float(i) * 0.25 - 0.12
            let x = s.x + sin(a) * d, z = s.y + cos(a) * d
            let plank = i.isMultiple(of: 2) ? Pal.wood : Pal.woodDark
            accents.matte.box(1.96 - Float(i % 3) * 0.07, 0.08, 0.238, r: 0.025,
                              at: x, height(x, z), z, ry: a, color: solid(plank))
            for sign: Float in [-1, 1] {
                accents.satin.cyl(radius: 0.029, height: 0.04,
                                  at: x + sign * cos(a) * 0.78, height(x,z) + 0.03,
                                  z - sign * sin(a) * 0.78, segments: 6, color: solid(Pal.steelDark))
            }
        }
        // Snow pillows at the edge of paths break up straight foundation lines.
        for v: V3 in [V3(-8.56, 0.65, 4.1), V3(-8.26, 0.4, 4.28), V3(-4.24, 0.5, 8.41),
                      V3(-6.68, 1, -5.3), V3(10.12, 0.79, -1.41), V3(10.95, 0.6, -1.12),
                      V3(1.89, 0.63, 9.44), V3(-3.56, 0.5, -3.8), V3(7.38, 0.46, 3.45)] {
            accents.matte.sphere(radius: v.y, at: v.x, height(v.x,v.z) - 0.05, v.z,
                                 sy: 0.42, sz: 0.64, segments: 9, color: ao(Pal.snow, -0.1, 0.21, 0.75))
        }
        root.addChild(accents.rkEntity())
    }
}
