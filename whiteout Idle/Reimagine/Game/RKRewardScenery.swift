import RealityKit
import simd

@MainActor
final class RKRewardScenery {
    let sledPoint = V2(4.5, 11.55)
    let signPoint: V2

    private let sled = Entity()
    private let sledHighlight = Entity()
    private let tradeSign = Entity()
    private let tracks = Entity()

    init(camp: RKCamp) {
        let millYaw = RKGame.Site.millYaw
        let signOffset = simd_quatf(angle: millYaw, axis: V3(0, 1, 0)).act(V3(1.52, 0, 1.04))
        signPoint = RKGame.Site.mill + V2(signOffset.x, signOffset.z)

        if let model = Self.makeSled() { sled.addChild(model) }
        if let model = Self.makeSledHighlight() { sledHighlight.addChild(model) }
        sledHighlight.position.y = 1.31
        sled.addChild(sledHighlight)
        camp.place(sled, sledPoint.x, sledPoint.y, yaw: -0.24)

        tradeSign.addChild(Self.makeTradeSign())
        camp.place(tradeSign, signPoint.x, signPoint.y, yaw: millYaw)

        if let model = Self.makeTracks(in: camp) { tracks.addChild(model) }
        camp.root.addChild(tracks)
        sync(showSled: false, ready: false, sign: false, horn: false)
    }

    func sync(showSled: Bool, ready: Bool, sign: Bool, horn: Bool) {
        sled.isEnabled = showSled
        sledHighlight.isEnabled = showSled && ready
        tradeSign.isEnabled = sign
        tracks.isEnabled = horn
    }

    func update(time: Float, reducedMotion: Bool) {
        guard sledHighlight.isEnabled else { return }
        let wave: Float = reducedMotion ? 0 : sin(time * 3.4)
        sledHighlight.position.y = 1.36 + wave * 0.095
        sledHighlight.scale = V3(repeating: 1 + wave * 0.1)
    }

    private static func makeSled() -> ModelEntity? {
        let mesh = MeshBuilder()
        let runner = solid(Pal.chiefRed)
        let rim = solid(Pal.woodLight)
        let iron = solid(Pal.steelDark)

        for x: Float in [-0.47, 0.47] {
            mesh.box(0.14, 0.16, 1.62, r: 0.065, at: x, 0.16, -0.13, color: runner)
            mesh.box(0.14, 0.15, 0.52, r: 0.065, at: x, 0.27, 0.78, rx: -0.48, color: runner)
            mesh.box(0.11, 0.045, 1.42, r: 0.018, at: x, 0.077, -0.14, color: iron)
            for z: Float in [-0.62, 0.52] {
                mesh.box(0.14, 0.25, 0.14, r: 0.025, at: x, 0.28, z, color: solid(Pal.woodDark))
            }
            mesh.box(0.13, 0.19, 1.66, r: 0.035, at: x, 0.46, -0.04, color: runner)
            mesh.box(0.08, 0.045, 1.64, r: 0.02, at: x, 0.561, -0.04, color: rim)
        }

        for i in 0..<5 {
            mesh.box(1.05, 0.12, 0.29, r: 0.027, at: 0, 0.43, -0.65 + Float(i) * 0.302,
                     color: solid(i.isMultiple(of: 2) ? Pal.wood : Pal.woodLight))
        }

        // Cut log ends and contrasting lashings stay readable from above.
        for x: Float in [-0.27, 0, 0.27] {
            mesh.cyl(radius: 0.133, height: 1.12, at: x, 0.61, -0.14, rx: .pi / 2, segments: 9) { _, normal in
                abs(normal.z) > 0.9 ? Pal.woodLight : Pal.woodDark
            }
        }
        mesh.cyl(radius: 0.12, height: 0.93, at: 0.04, 0.806, -0.21, rx: .pi / 2, segments: 9) { _, normal in
            abs(normal.z) > 0.9 ? Pal.woodLight : Pal.woodDark
        }
        for z: Float in [-0.57, 0.14] {
            mesh.cylBetween(V3(-0.47, 0.54, z), V3(-0.18, 0.88, z), radius: 0.027, color: rim)
            mesh.cylBetween(V3(-0.18, 0.88, z), V3(0.08, 0.945, z), radius: 0.027, color: rim)
            mesh.cylBetween(V3(0.08, 0.945, z), V3(0.47, 0.54, z), radius: 0.027, color: rim)
        }
        mesh.torus(ring: 0.15, pipe: 0.024, at: 0, 0.47, 0.86, rx: 0.24, color: rim)
        return mesh.rkModel()
    }

    private static func makeSledHighlight() -> ModelEntity? {
        let mesh = MeshBuilder()
        let gold = solid(Pal.gold)
        mesh.raw(Gen.lathe([V2(0, -0.22), V2(0.145, 0), V2(0, 0.22)], segments: 4, smooth: false),
                 ry: .pi / 4, color: gold)
        for x: Float in [-0.31, 0.31] {
            mesh.raw(Gen.lathe([V2(0, -0.078), V2(0.047, 0), V2(0, 0.078)], segments: 4, smooth: false),
                     at: x, 0.07, 0, ry: .pi / 4, color: gold)
        }
        return RKKit.emissive(mesh, intensity: 1.55)
    }

    private static func makeTradeSign() -> Entity {
        let mesh = MeshBuilder()
        let trim = solid(Pal.woodLight)
        let agedWood = ao(Pal.woodDark, 0, 1.55, 0.72)
        for x: Float in [-0.49, 0.49] {
            mesh.box(0.14, 1.62, 0.15, r: 0.022, at: x, 0.71, -0.045, color: agedWood)
        }
        mesh.box(1.3, 0.71, 0.18, r: 0.075, at: 0, 1.22, 0, color: trim)
        mesh.box(1.18, 0.57, 0.083, r: 0.042, at: 0, 1.22, 0.079, color: solid(Pal.navy))
        mesh.box(1.3, 0.075, 0.19, r: 0.03, at: 0, 1.576, -0.019, color: solid(Pal.snow))

        // The saw blade and two timber ends mark Oren's trade stall.
        let blade = solid(Pal.gold)
        mesh.cyl(radius: 0.182, height: 0.047, at: -0.22, 1.22, 0.136,
                 rx: .pi / 2, segments: 12, color: blade)
        for i in 0..<8 {
            let angle = Float(i) * .pi / 4
            mesh.box(0.073, 0.085, 0.043, r: 0.014, at: -0.22 + sin(angle) * 0.177,
                     1.22 + cos(angle) * 0.177, 0.138, rz: -angle, color: blade)
        }
        mesh.cyl(radius: 0.045, height: 0.022, at: -0.22, 1.22, 0.166,
                 rx: .pi / 2, segments: 8, color: solid(Pal.navy))
        for y: Float in [1.135, 1.295] {
            mesh.box(0.32, 0.105, 0.048, r: 0.035, at: 0.24, y, 0.138, color: trim)
            mesh.cyl(radius: 0.022, height: 0.018, at: 0.34, y, 0.167,
                     rx: .pi / 2, segments: 6, color: solid(Pal.woodDark))
        }

        let root = Entity()
        if let model = mesh.rkModel() { root.addChild(model) }
        return root
    }

    private static func makeTracks(in camp: RKCamp) -> ModelEntity? {
        let mesh = MeshBuilder()
        let gold = solid(Pal.c(0xDDB16D))
        // Each pad and toe follows the packed snow beside the central trail.
        func pad(_ x: Float, _ z: Float, radius: Float, stretch: Float) {
            mesh.sphere(radius: radius, at: x, camp.height(x, z) + 0.035, z,
                        sy: 0.17, sz: stretch, segments: 8, color: gold)
        }
        for pair in 0..<3 {
            let step = Float(pair)
            let z = RKCamp.huntGate.y + 4.5 - step * 1.17
            for side: Float in [-1, 1] {
                let x = 1.1 - step * 0.12 + side * 0.247
                let heel = z + side * 0.24
                pad(x, heel, radius: 0.116, stretch: 1.13)
                for toe: Float in [-1.5, -0.5, 0.5, 1.5] {
                    pad(x + toe * 0.06, heel - 0.154 + abs(toe) * 0.021,
                        radius: 0.033, stretch: 1.27)
                }
            }
        }
        return RKKit.emissive(mesh, intensity: 0.75)
    }
}
