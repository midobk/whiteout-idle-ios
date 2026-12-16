//
//  RKStage.swift
//  whiteout Idle
//
//  The RealityKit stage: a non-AR ARView with a perspective camera, the sun and
//  its shadows, image-based ambient and background from the sky gradient, stars,
//  aurora, falling snow and the Metal post-process chain. It owns the look of a
//  scene; the camp adds its content under `world`.
//

import UIKit
import RealityKit
import Combine
import Metal
import simd

final class RKStage {
    /// The looks are written for SceneKit, where a directional light of
    /// intensity I adds 0.001 * I * N.L * albedo. Measured on RealityKit, a
    /// directional light of intensity R adds albedo * N.L * R / 4515, so the
    /// same picture needs R = 4.5 * I. The storyboard's tone curve pulls the
    /// highlights down a little, so the sun is set slightly under that.
    static let sunScale: Float = 4.3
    /// Ambient level, measured against the storyboard's shadow colour on snow:
    /// the sky gradient at `ambientSaturation` lights an upward white surface
    /// to 0.2 at exponent 0, and dawn wants about 0.37.
    static let ambientScale: Float = 1.73

    let view: ARView
    let world: AnchorEntity
    let camera = PerspectiveCamera()
    let sun = Entity()
    /// Stars and aurora, kept centred on the camera.
    let sky = Entity()
    let snow = Entity()

    private let stars = Entity()
    private let aurora = Entity()
    let post: PostFX
    /// Debug switches for isolating the lighting; the game leaves them alone.
    var debugNoSun = false
    var debugNoIBL = false
    var debugNoShadow = false
    var debugSunMultiplier: Float = 1
    /// Debug override of the ambient intensity exponent.
    var ambientExponentOverride: Float?
    /// How much of the sky's saturation reaches the ambient light. The storyboard's
    /// rig tints its shadows with 0.6; less leaves the snow plain white.
    var ambientSaturation: Float = 0.6
    private var updateToken: (any Cancellable)?
    private var starModels: [(model: ModelEntity, texture: TextureResource, level: Float)] = []
    private var auroraModels: [(model: ModelEntity, texture: TextureResource)] = []
    /// Tuning for the haze and the snowfall; 1 keeps the Look's own values.
    var fogScale: Float = 1
    var fogWarm: Float = 0
    var snowScale: Float = 1
    var snowRate: Float = 1
    private var focus = V3(0, 1, 0)
    /// Keep the wide follow point separate from the close shot. The follow
    /// spring keeps running during combat so pulling back never jerks the map.
    private(set) var lookTarget = V3(0, 1, 0)
    private var lensOffset = V3(0, 0, 1)
    private var wideFOV: Float = 36
    private var baseYaw: Float = 0
    private var desiredZoom: Float = 1
    private var desiredYaw: Float = 0
    private var manualView = false
    private var fightYaw: Float?
    private var motion = RKCameraMotion()
    private(set) var zoom: Float = 1
    private(set) var viewYaw: Float = 0
    /// Scale world targets without shrinking them below a comfortable tap.
    var touchScale: Float { clampf(zoom, 0.82, 1.7) }
    /// How many aurora ribbons were built (diagnostics).
    var auroraCount: Int { auroraModels.count }
    private var clock: TimeInterval = 0
    private(set) var look = Look.day

    /// Per-frame hook for the game layer: (seconds since start, frame delta).
    var onUpdate: ((TimeInterval, TimeInterval) -> Void)?
    /// Called once per rendered frame, before the post chain runs.
    var onPost: ((ARView.PostProcessContext) -> Void)?
    /// Debug switch: draw the scene without fog, depth of field, bloom and grade.
    var postEnabled = true {
        didSet {
            guard postEnabled != oldValue else { return }
            view.renderCallbacks.postProcess = postEnabled ? { [weak self] ctx in self?.runPost(ctx) } : nil
        }
    }

    init(frame: CGRect) {
        view = ARView(frame: frame, cameraMode: .nonAR, automaticallyConfigureSession: false)
        // Keep the scene at two samples per point on high-density phones.
        // The SwiftUI HUD remains at native scale.
        view.contentScaleFactor = min(view.contentScaleFactor, 2)
        world = AnchorEntity(world: .zero)
        // Every iOS device and simulator this runs on has a Metal device.
        post = PostFX(device: MTLCreateSystemDefaultDevice()!)

        view.renderOptions = [.disableCameraGrain, .disableMotionBlur, .disableDepthOfField,
                              .disablePersonOcclusion, .disableFaceMesh,
                              .disableAREnvironmentLighting, .disableGroundingShadows]
        view.environment.background = .color(.black)
        view.renderCallbacks.postProcess = { [weak self] ctx in self?.runPost(ctx) }

        camera.camera.near = 0.5
        camera.camera.far = 4000
        world.addChild(camera)
        world.addChild(sun)
        sky.addChild(stars)
        sky.addChild(aurora)
        world.addChild(sky)
        world.addChild(snow)
        view.scene.addAnchor(world)

        buildStars()
        buildAurora()
        updateToken = view.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.tick(event.deltaTime)
        }
        // The owner applies a look before the first frame.
    }

    private func runPost(_ ctx: ARView.PostProcessContext) {
        onPost?(ctx)
        post.render(ctx)
    }

    /// The background sky image as generated (diagnostics).
    func debugSkyImage(glow: Bool) -> CGImage? {
        skyImage(look, glow: glow, saturation: 1, width: 512)
    }

    // MARK: - Camera and content

    func setCamera(pos: V3, target: V3, fov: Float) {
        camera.look(at: target, from: pos, relativeTo: nil)
        camera.camera.fieldOfViewInDegrees = fov
        focus = target
        lookTarget = target
        lensOffset = pos - target
        wideFOV = fov
        baseYaw = atan2(lensOffset.x, lensOffset.z)
        viewYaw = baseYaw
        motion = RKCameraMotion()
        resetView()
    }

    /// Pinch and twist deltas start from the currently visible shot, including
    /// mid-transition. A double tap with two fingers restores automatic framing.
    func adjustView(scale: Float, turn: Float) {
        guard scale.isFinite, scale > 0, turn.isFinite else { return }
        if !manualView {
            motion.takeControl()
            desiredZoom = zoom
            desiredYaw = viewYaw
            manualView = true
        }
        desiredZoom = clampf(desiredZoom * scale, 0.72, 4.0)
        desiredYaw = wrapped(desiredYaw + turn)
    }

    func resetView() {
        manualView = false
        desiredZoom = 1
        desiredYaw = baseYaw
    }

    private func wrapped(_ angle: Float) -> Float { atan2(sin(angle), cos(angle)) }

    /// For an encounter, shoot across the line between the two actors.
    /// Choose the side closest to the current camera and hold it through
    /// lunges and dodges to avoid swinging around the Chief on each hit.
    private func duelAngle(hero: V2, opponent: V2) -> Float {
        let back = hero - opponent
        let axis = atan2(back.x, back.y)
        let left = wrapped(axis - 1.04 - baseYaw)
        let right = wrapped(axis + 1.04 - baseYaw)
        let side = abs(left) < abs(right) ? left : right
        return baseYaw + clampf(side, -1.34, 1.34)
    }

    func lookAt(_ target: V3, hero: V2, opponent: V2?, tree: V2?, cargo: Int, dt: TimeInterval) {
        lookTarget = target
        let seconds = Float(min(max(dt, 0), 0.1))
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let automatic = !manualView && !reduceMotion
        // Begin moving on approach. Keep the same side throughout each duel.
        let range = opponent.map { simd_distance(hero, $0) } ?? .infinity
        if range > 6.5 { fightYaw = nil }
        if range < 5.8, fightYaw == nil, let opponent {
            fightYaw = duelAngle(hero: hero, opponent: opponent)
        }
        let duel = smoothstep(5.8, 2.55, range)
        let distanceToTree = tree.map { simd_distance(hero, $0) } ?? .infinity
        // Adjacent trees share one shot, even as the work order switches.
        let grove = smoothstep(6.5, 4.25, distanceToTree) * (1 - duel)
        let autoScale = 1 + 2.08 * duel + 1.43 * grove - 0.16 * smoothstep(10, 19, hero.x)
        let autoYaw = baseYaw + ((fightYaw ?? baseYaw) - baseYaw) * duel - 0.54 * grove
        let lens = motion.lens(zoom: zoom, yaw: viewYaw,
                               to: automatic ? autoScale : desiredZoom,
                               angle: automatic ? autoYaw : desiredYaw,
                               manual: manualView, dt: seconds)
        zoom = lens.x
        viewYaw = lens.y

        // Track the point of contact progressively. On a change of tree,
        // follow the Chief until the next trunk comes within arm's reach.
        var middle = hero
        if let opponent { middle += (opponent - hero) * (0.5 * duel) }
        if let tree {
            let reach = smoothstep(3.0, 1.35, distanceToTree)
            middle += (tree - hero) * (0.48 * reach * grove)
        }
        let near = smoothstep(1, 3.4, zoom)
        let stackLift = smoothstep(2, 7, Float(cargo)) * 0.45
        let height = mixf(1.22 + stackLift, 1.55 + stackLift * 0.45, grove)
        let anchor = V3(middle.x, height, middle.y)
        let weight = max(smoothstep(1, 2.35, zoom), abs(sin((viewYaw - baseYaw) * 0.5)))
        let tracked = motion.track(anchor, dt: seconds)
        focus = mix3(target, tracked, weight)

        // A real dolly descends toward eye level, revealing mountain and sky
        // parallax. Compensate for the wider lens so a 2x pinch doubles scale.
        let distance = simd_length(lensOffset)
        let widePitch = atan2(lensOffset.y, hypot(lensOffset.x, lensOffset.z))
        let pitch = mixf(widePitch, 11 * .pi / 180, near) + 0.18 * smoothstep(1, 0.72, zoom)
        let fov = mixf(wideFOV, 50, near)
        let radius = distance * tan(wideFOV * .pi / 360) / (zoom * tan(fov * .pi / 360))
        let offset = V3(sin(viewYaw) * cos(pitch), sin(pitch), cos(viewYaw) * cos(pitch)) * radius
        if camera.camera.fieldOfViewInDegrees != fov { camera.camera.fieldOfViewInDegrees = fov }
        camera.look(at: focus, from: focus + offset, relativeTo: nil)
    }

    @discardableResult
    func add(_ entity: Entity, at p: V3, yaw: Float = 0, scale: Float = 1) -> Entity {
        entity.position = p
        entity.orientation = simd_quatf(angle: yaw, axis: V3(0, 1, 0))
        entity.scale = SIMD3(repeating: scale)
        world.addChild(entity)
        return entity
    }

    /// Call every frame from the game layer with the point the lens focuses on.
    func setFocus(_ p: V3) { focus = p }

    // MARK: - Look

    func apply(_ l: Look) {
        look = l

        // A directional light shines along its local -Z, so +Z points at the sun.
        let dir = simd_normalize(l.sunDir)
        sun.orientation = simd_quatf(from: V3(0, 0, 1), to: dir)
        sun.components.set(DirectionalLightComponent(color: l.sunColor,
                                                     intensity: debugNoSun ? 0
                                                        : Float(l.sunIntensity) * RKStage.sunScale * debugSunMultiplier))
        if debugNoShadow {
            sun.components.remove(DirectionalLightComponent.Shadow.self)
        } else {
            sun.components.set(DirectionalLightComponent.Shadow(shadowProjection: .automatic(maximumDistance: 95),
                                                                depthBias: 1))
        }

        if let image = skyImage(l, glow: true, saturation: 1, width: 384),
           let env = try? EnvironmentResource(equirectangular: image) {
            view.environment.background = .skybox(env)
        }
        if debugNoIBL {
            view.environment.lighting.resource = nil
        } else if let image = lightingImage(l, width: 256),
                  let env = try? EnvironmentResource(equirectangular: image) {
            view.environment.lighting.resource = env
            let level = Float(l.envIntensity) * RKStage.ambientScale
            // Night is the one look lit by the moon and the lamps: a little under
            // its own level deepens the shadows and lets the windows glow.
            let trim: Float = l.aurora > 0 ? -0.28 : 0
            view.environment.lighting.intensityExponent = ambientExponentOverride ?? (log2(max(level, 0.01)) + trim)
        }

        RKKitShade.windowGlow = Float(l.windowGlow) * 2
        RKKitShade.lampGlow = 2.6

        stars.isEnabled = l.stars > 0
        for s in starModels {
            let tint = UIColor(white: CGFloat(s.level * l.stars), alpha: 1)
            s.model.model?.materials = [RKMat.unlit(tint: tint, texture: s.texture, opacity: 1,
                                                    writesDepth: false)]
        }
        aurora.isEnabled = l.aurora > 0
        for (model, texture) in auroraModels {
            let tint = UIColor(white: CGFloat(l.aurora * 0.9), alpha: 1)
            model.model?.materials = [RKMat.unlit(tint: tint, texture: texture, opacity: 0.999,
                                                  writesDepth: false, repeatS: true)]
        }

        snow.components.set(snowComponent(l))

        var p = PostParams()
        // The haze is drawn on the surfaces themselves (`haze(_:)`), so the post chain's
        // own fog is left out of range of everything it could reach.
        p.fog = SIMD4(1e5, 1.1e5, l.fogPower, 0)
        RKMat.haze = RKStage.haze(l, scale: fogScale * l.hazeScale, warm: max(fogWarm, l.hazeWarm))
        if let h = RKMat.haze { haze(world, h) }
        p.bloom = SIMD4(Float(l.bloomThreshold), 0.4, Float(l.bloom), 0)
        p.grade = SIMD4(1, Float(l.saturation), Float(l.contrast), 0.25)
        // Wider aperture (smaller f-number) means more blur, as on a real lens.
        let aperture = Float(5.6 / max(l.fStop, 0.1))
        p.dof = SIMD4(30, 60, min(5 * aperture, 16), 18)
        p.tilt = SIMD4(0.5, 0.2, 0.3, 0)
        post.params = p
    }

    /// The haze: every lit surface fades into the haze colour with its distance from
    /// the lens. It is drawn on the surfaces rather than over the screen because the
    /// screen pass needs a depth buffer, which the simulator does not provide.
    static func haze(_ l: Look, scale: Float, warm: Float) -> CustomMaterial.SurfaceShader? {
        let f = l.fogColor.lin3
        // The haze takes some of the sky's horizon tint, as the storyboard's does.
        let hor = l.skyHorizon.lin3
        let c = f + (hor - f) * warm
        let span = max(l.fogEnd - l.fogStart, 0.001) * scale
        let source = """
        #include <metal_stdlib>
        #include <RealityKit/RealityKit.h>

        [[visible]] void haze_surface(realitykit::surface_parameters params) {
            float3 viewPos = (params.surface().world_to_view() * float4(params.surface().world_position(), 1.0)).xyz;
            float amount = pow(saturate((length(viewPos) - \(l.fogStart * scale)) / \(span)), \(l.fogPower));
            params.surface().set_color(mix(params.surface().color(), float4(\(c.x), \(c.y), \(c.z), 1.0), amount));
        }
        """
        guard let device = MTLCreateSystemDefaultDevice(),
              let library = try? device.makeLibrary(source: source, options: nil) else { return nil }
        return CustomMaterial.SurfaceShader(named: "haze_surface", in: library)
    }

    /// Gives every lit surface already in the scene the current haze; surfaces made
    /// after this pick it up as they are made (`RKMat.haze`).
    private func haze(_ entity: Entity, _ shader: CustomMaterial.SurfaceShader) {
        if let model = entity as? ModelEntity, let materials = model.model?.materials {
            var hazed = false
            var updated: [any Material] = []
            for material in materials {
                updated.append(material)
                if material is CustomMaterial, let m = try? CustomMaterial(from: material, surfaceShader: shader) {
                    updated[updated.count - 1] = m
                    hazed = true
                }
            }
            if hazed { model.model?.materials = updated }
        }
        for child in entity.children { haze(child, shader) }
    }

    private func tick(_ dt: TimeInterval) {
        clock += dt
        onUpdate?(clock, dt)
        let cp = camera.position(relativeTo: nil)
        sky.position = cp
        snow.position = V3(focus.x, 15, focus.z)
        var p = post.params
        p.dof.x = max(simd_distance(cp, focus), 1)
        post.params = p
    }

    /// Equirectangular image of the sky gradient (top row is up).
    private func skyImage(_ l: Look, glow: Bool, saturation: Float, width: Int) -> CGImage? {
        let height = width / 2
        return RKTex.image(width: width, height: height) { x, y in
            let lon = (Float(x) + 0.5) / Float(width) * 2 * .pi - .pi
            let lat = (0.5 - (Float(y) + 0.5) / Float(height)) * .pi
            let d = V3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
            var c = skyColor(d, l, glow: glow)
            // Below the horizon the sky shows wherever the ground runs out, which a level
            // lens sees. There it reads as snow in the distance, not as the dark ground
            // tone the gradient uses.
            if d.y < 0 {
                c = mix3(c, UIColor(hex: 0xA8B4DC).lin3, smoothstep(0, -0.06, d.y) * 0.9)
            }
            if saturation != 1 {
                let lum = simd_dot(c, V3(0.2126, 0.7152, 0.0722))
                c = lum + (c - lum) * saturation
            }
            return V4(c.x, c.y, c.z, 1)
        }
    }

    /// The image that lights the scene. RealityKit's ambient term is wider than
    /// a pure cosine lobe, so the sky's own below-horizon gradient would leak a
    /// warm, bright band into every shadow. The lower hemisphere is the sky
    /// mirrored and dimmed instead: the light snow throws back up.
    private func lightingImage(_ l: Look, width: Int) -> CGImage? {
        let height = width / 2
        return RKTex.image(width: width, height: height) { x, y in
            let lon = (Float(x) + 0.5) / Float(width) * 2 * .pi - .pi
            let lat = (0.5 - (Float(y) + 0.5) / Float(height)) * .pi
            let d = V3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
            var c = skyColor(V3(d.x, abs(d.y), d.z), l, glow: false)
            if d.y < 0 { c *= 0.8 }
            let lum = simd_dot(c, V3(0.2126, 0.7152, 0.0722))
            c = max(lum + (c - lum) * ambientSaturation, V3(repeating: 0))
            return V4(c.x, c.y, c.z, 1)
        }
    }

    // MARK: - Sky

    /// 520 stars in three brightness classes (dim, medium, bright), each a
    /// camera-facing quad carrying a soft dot.
    private func buildStars() {
        guard let texture = RKTex.texture(Tex.softDot(size: 32, hardness: 0.55).cgImage, mipmaps: false) else { return }
        var rng = SplitMix(seed: 42)
        var p: [[V3]] = [[], [], []], n: [[V3]] = [[], [], []]
        var uv: [[V2]] = [[], [], []], idx: [[UInt32]] = [[], [], []]
        let R: Float = 1300
        for _ in 0..<520 {
            let az = Float.random(in: 0..<(2 * .pi), using: &rng)
            let el = Float.random(in: 0.03..<1.25, using: &rng)
            let d = V3(cos(el) * sin(az), sin(el), -cos(el) * cos(az))
            let t = simd_normalize(simd_cross(d, V3(0, 1, 0)))
            let bt = simd_cross(d, t)
            let big = Float.random(in: 0...1, using: &rng) < 0.07
            let s = Float.random(in: 0.8...1.9, using: &rng) * (big ? 2.0 : 1.0)
            let br = Float.random(in: 0.35...1.0, using: &rng)
            let cls = big ? 2 : (br > 0.68 ? 1 : 0)
            let q = Gen.quad(center: d * R, right: t * s * 2.2, up: bt * s * 2.2)
            let base = UInt32(p[cls].count)
            p[cls] += q.p
            n[cls] += q.n
            uv[cls] += [V2(0, 0), V2(1, 0), V2(0, 1), V2(1, 1)]
            idx[cls] += q.i.map { $0 + base }
        }
        let levels: [Float] = [0.55, 0.95, 1.5]
        for cls in 0..<3 where !idx[cls].isEmpty {
            guard let mesh = try? RKMesh.resource(positions: p[cls], normals: n[cls], indices: idx[cls],
                                                  uvs: uv[cls], name: "stars") else { continue }
            let model = ModelEntity(mesh: mesh, materials: [RKMat.unlit(texture: texture, writesDepth: false)])
            model.components.set(DynamicLightShadowComponent(castsShadow: false))
            stars.addChild(model)
            starModels.append((model, texture, levels[cls]))
        }
    }

    private func buildAurora() {
        let ribbons: [(a0: Float, a1: Float, R: Float, y: Float, H: Float, seed: Int)] = [
            (-0.85, 0.7, 1000, 150, 420, 1),
            (-0.2, 1.2, 1150, 240, 380, 2),
            (-1.3, -0.05, 1250, 300, 330, 3)
        ]
        for r in ribbons {
            var rng = SplitMix(seed: UInt64(r.seed * 97))
            let ph1 = Float.random(in: 0...6.28, using: &rng)
            let ph2 = Float.random(in: 0...6.28, using: &rng)
            let S = 56
            // Enough rows for the ribbon's bright lower edge and its fade upward to be
            // read from the texture; three rows smeared the whole height into one band.
            let rows: [Float] = [0, 0.04, 0.1, 0.18, 0.3, 0.45, 0.65, 1]
            var pos: [V3] = [], uv: [V2] = [], nrm: [V3] = [], idx: [UInt32] = []
            for s in 0...S {
                let t = Float(s) / Float(S)
                let a = mixf(r.a0, r.a1, t) + 0.1 * sin(t * 9 + ph1)
                let rad = r.R * (1 + 0.08 * sin(t * 6 + ph2))
                let yb = r.y + 45 * sin(t * 5 + ph2)
                for v in rows {
                    pos.append(V3(rad * sin(a), yb + v * r.H, -rad * cos(a)))
                    uv.append(V2(t * 2, v))          // flipped for RealityKit: its textures read the other way up
                    nrm.append(V3(0, 1, 0))
                }
            }
            let rc = UInt32(rows.count)
            for s in 0..<UInt32(S) {
                for k in 0..<UInt32(rc - 1) {
                    let a = s * rc + k, b = a + 1, c = a + rc, d = c + 1
                    idx += [a, b, c, b, d, c]
                }
            }
            var desc = MeshDescriptor(name: "aurora")
            desc.positions = MeshBuffers.Positions(pos)
            desc.normals = MeshBuffers.Normals(nrm)
            desc.textureCoordinates = MeshBuffers.TextureCoordinates(uv)
            desc.primitives = .triangles(idx)
            guard let mesh = try? MeshResource.generate(from: [desc]),
                  let texture = RKTex.texture(Tex.aurora(seed: r.seed, alpha: true).cgImage) else { continue }
            let model = ModelEntity(mesh: mesh, materials: [RKMat.unlit(texture: texture, writesDepth: false)])
            model.components.set(DynamicLightShadowComponent(castsShadow: false))
            aurora.addChild(model)
            auroraModels.append((model, texture))
        }
    }

    // MARK: - Snow

    private func snowComponent(_ l: Look) -> ParticleEmitterComponent {
        var p = ParticleEmitterComponent()
        p.emitterShape = .box
        p.emitterShapeSize = SIMD3(48, 0.1, 48)
        p.birthLocation = .surface
        p.birthDirection = .world
        p.emissionDirection = simd_normalize(l.wind)
        p.speed = Float(l.snowSpeed)
        p.speedVariation = 0.5
        p.mainEmitter.birthRate = Float(l.snowRate) * snowRate
        p.mainEmitter.lifeSpan = 11
        p.mainEmitter.lifeSpanVariation = 2
        p.mainEmitter.size = 0.09 * snowScale
        // An absolute spread in metres, not a fraction: 0.45 would make flakes
        // up to half a metre wide.
        p.mainEmitter.sizeVariation = 0.045 * snowScale
        p.mainEmitter.spreadingAngle = 10 * .pi / 180
        p.mainEmitter.acceleration = V3(l.wind.x * 0.18, -0.1, l.wind.z * 0.18)
        p.mainEmitter.billboardMode = .billboard
        p.mainEmitter.isLightingEnabled = false
        p.mainEmitter.blendMode = .alpha
        p.mainEmitter.opacityCurve = .constant
        p.mainEmitter.sortOrder = .increasingDepth
        p.mainEmitter.color = .constant(.single(UIColor(white: 1, alpha: 0.92)))
        p.mainEmitter.image = RKTex.texture(Tex.softDot(size: 64).cgImage, mipmaps: false)
        p.timing = .repeating(warmUp: 11, emit: .init(duration: 86_400), idle: nil)
        p.isEmitting = l.snowRate > 0
        return p
    }
}
