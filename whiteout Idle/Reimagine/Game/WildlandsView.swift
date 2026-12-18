import SwiftUI
import RealityKit
import Combine

/// Each completed crossing founds one permanent trading outpost. Only the active
/// valley needs a save slot. Its terrain and rewards derive from the trail number.
private struct Valley: Codable {
    var number = 1
    var visited = Set<Int>()
    /// New camps put the first valley's rescue at the nearest stop, so the
    /// first dog is a short walk away. Absent on older saves, which keep
    /// their layout mid-valley.
    var rescueFirst: Bool? = true
    var complete: Bool { visited.count == 6 }
    var region: Int { (number - 1) % 4 }
    var title: String {
        ["Cloudberry Vale", "Mirror Lake", "Copper Pass", "Aurora Reach"][region]
    }
    var sites: [Site] {
        var rng = SplitMix(seed: UInt64(number))
        var goods = ["berries", "ore", "fish", "rescue", ["berries","fish","ore","rescue"][region], "coins"]
        goods.shuffle(using: &rng)
        if number == 1, rescueFirst == true, let r = goods.firstIndex(of: "rescue") { goods.swapAt(0, r) }
        return goods.enumerated().map { i, kind in
            let x = Float.random(in: 2.2...2.8, using: &rng) * (i.isMultiple(of: 2) ? -1 : 1)
            let z = Float(4 - (i / 2) * 4) + Float.random(in: -0.45...0.45, using: &rng)
            let count = kind == "rescue" ? 1 : kind == "coins" ? 15 : Int.random(in: 2...4, using: &rng)
            return Site(point: V2(x,z), kind: kind, count: count)
        }
    }

    struct Site {
        let point: V2
        let kind: String
        let count: Int
        var action: String {
            switch kind {
            case "rescue": "Guide survivor & sled dog"
            case "fish": "Fish through the ice"
            case "ore": "Gather iron ore"
            case "berries": "Pick cloudberries"
            default: "Open supply cache"
            }
        }
    }
}

@MainActor
private final class WildlandsTrip: ObservableObject {
    private static let key = "frostwood.wildlands.v1"
    @Published private(set) var valley: Valley
    @Published var message = "Tap a golden marker to clear the snow"
    @Published var walking = false
    let village: Village
    let reward: (String, Int) -> Void
    weak var scene: WildlandsScene?
    init(_ village: Village, _ reward: @escaping (String, Int) -> Void) {
        self.village = village
        self.reward = reward
        valley = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Valley.self, from: $0) } ?? Valley()
        if valley.complete { message = "Trading post established" }
    }
    private func save() {
        if let data = try? JSONEncoder().encode(valley) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
    func collect(_ i: Int) {
        walking = false
        guard valley.visited.insert(i).inserted else { return }
        let site = valley.sites[i]
        save()
        let dogsBefore = village.dogs.count
        reward(site.kind, site.count)
        if site.kind == "rescue" {
            message = village.dogs.count > dogsBefore
                ? "\(village.dogs.name(dogsBefore)) is safe  ·  +1 pack slot"
                : "Survivor safe  ·  +$15 to camp"
        } else {
            message = "+\(site.count) \(site.kind) sent to camp"
        }
        if valley.complete {
            let bonus = 25 + min(75, valley.number * 3)
            reward("coins", bonus)
            message += "  ·  Post founded +\(bonus)"
        }
        if !UserDefaults.standard.bool(forKey: "reimagine.muteHaptics") {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
    func advance() {
        guard valley.complete else { return }
        valley = Valley(number: valley.number + 1)
        message = "Follow the gold markers"
        save()
    }
}

struct WildlandsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var trip: WildlandsTrip
    init(village: Village, onReward: @escaping (String, Int) -> Void) {
        _trip = StateObject(wrappedValue: WildlandsTrip(village, onReward))
    }

    var body: some View {
        let valley = trip.valley
        let next = (0..<6).first { !valley.visited.contains($0) }
        ZStack {
            WildlandsMap(trip: trip).id(valley.number).ignoresSafeArea()
            VStack(spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("TRAIL \(valley.number)   •   \(valley.number - (valley.complete ? 0 : 1)) POSTS")
                            .font(.caption2.bold()).tracking(1.5).foregroundStyle(.mint)
                        Text(valley.title).font(.title2.bold())
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline)
                            .frame(width: 44, height: 44).background(.white.opacity(0.13), in: Circle())
                    }.accessibilityLabel("Return to camp").accessibilityIdentifier("trailClose")
                }
                HStack(spacing: 5) {
                    ForEach(0..<6, id: \.self) { i in
                        Capsule().fill(i < valley.visited.count ? Color.mint : .white.opacity(0.2)).frame(height: 5)
                    }
                }
                Spacer()
                Text(trip.message).font(.subheadline.bold()).multilineTextAlignment(.center)
                    .padding(.vertical, 9).padding(.horizontal, 14)
                    .background(Color.black.opacity(0.6), in: Capsule())
                Button {
                    if let next { trip.scene?.visit(next) }
                    else { trip.advance() }
                } label: {
                    Label(trip.walking ? "Crossing the snow…" : next.map { valley.sites[$0].action } ?? "Continue to next valley",
                          systemImage: next == nil ? "arrow.right" : "figure.hiking")
                        .frame(maxWidth: .infinity).padding(.vertical, 15)
                        .foregroundStyle(Color(red: 0.09, green: 0.16, blue: 0.2))
                        .background(Color(red: 1, green: 0.79, blue: 0.36), in: RoundedRectangle(cornerRadius: 18))
                }.disabled(trip.walking).accessibilityIdentifier("trailAction")
            }.padding(16).font(.headline).foregroundStyle(.white)
                .background(LinearGradient(stops: [
                    .init(color: .black.opacity(0.82), location: 0),
                    .init(color: .clear, location: 0.24),
                    .init(color: .clear, location: 0.75),
                    .init(color: .black.opacity(0.72), location: 1)
                ], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false))
        }
    }
}

private struct WildlandsMap: UIViewRepresentable {
    let trip: WildlandsTrip
    func makeCoordinator() -> WildlandsScene { WildlandsScene(trip) }
    func makeUIView(context: Context) -> ARView {
        trip.scene = context.coordinator
        return context.coordinator.view
    }
    func updateUIView(_ uiView: ARView, context: Context) {}
    static func dismantleUIView(_ uiView: ARView, coordinator: WildlandsScene) {
        coordinator.token?.cancel()
        uiView.scene.anchors.removeAll()
    }
}

@MainActor
private final class WildlandsScene: NSObject {
    let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
    let world = AnchorEntity(world: .zero)
    let trip: WildlandsTrip
    let sites: [Valley.Site]
    let navigation = CampNavigation()
    var chief: RKActor?
    var token: (any Cancellable)?
    var markers = [Int: Entity]()
    var snow = [Int: Entity]()
    var scenery = [Int: Entity]()
    var clock: Float = 0
    var distance: Float = 0
    let post = Entity()
    private let team = TrailDogTeam()

    init(_ trip: WildlandsTrip) {
        self.trip = trip
        sites = trip.valley.sites
        super.init()
        view.contentScaleFactor = min(2, view.contentScaleFactor)
        view.environment.background = .color(UIColor(hex: 0xCAE3F4))
        view.renderOptions = [.disableMotionBlur, .disableDepthOfField, .disableCameraGrain]
        view.scene.addAnchor(world)
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 47
        world.addChild(camera)
        camera.look(at: .zero, from: V3(0,19,13), relativeTo: nil)
        let sun = Entity()
        sun.components.set(DirectionalLightComponent(color: UIColor(hex: 0xFFEDD4), intensity: 3900))
        sun.components.set(DirectionalLightComponent.Shadow(shadowProjection: .automatic(maximumDistance: 40), depthBias: 1))
        world.addChild(sun)
        sun.look(at: .zero, from: V3(-8,12,6), relativeTo: nil)
        buildTerrain()
        for (i, site) in sites.enumerated() { buildSite(i, site) }
        navigation.replace(sites.map { .disk(center: $0.point, radius: 0.76) })
        chief = RKActor("chr_chief", at: V2(0,4.8), speed: 4.5, height: { _,_ in 0 }, navigation: navigation)
        if let chief { world.addChild(chief.rig.root); chief.play("idle") }
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap(_:))))
        token = view.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.tick(min(0.06, Float(event.deltaTime)))
        }
    }

    @objc func tap(_ sender: UITapGestureRecognizer) {
        let point = sender.location(in: view)
        var best: CGFloat = 58
        var index: Int?
        for i in markers.keys {
            let p = sites[i].point
            for height: Float in [0.3,1.2,2.1] {
                guard let q = view.project(V3(p.x, height, p.y)) else { continue }
                let d = hypot(point.x - q.x, point.y - q.y)
                if d < best { best = d; index = i }
            }
        }
        if let index { visit(index); return }
        guard !trip.walking, let ray = view.ray(through: point), ray.direction.y < -0.01 else { return }
        let ground = ray.origin - ray.direction * (ray.origin.y / ray.direction.y)
        let target = V2(clampf(ground.x, -3.6,3.6),clampf(ground.z,-5.1,5.4))
        chief?.walk(to: navigation.outside(target, radius: 0.48))
    }

    func visit(_ index: Int) {
        guard !trip.walking, markers[index] != nil else { return }
        let site = sites[index]
        trip.message = site.action
        trip.walking = true
        let target = site.point + V2(site.point.x < 0 ? 1.35 : -1.35, 0.4)
        if chief?.walk(to: target, then: { [weak self] in self?.finish(index) }) != true {
            // Art can fail to load on low-memory devices. Still allow supply recovery.
            finish(index)
        }
    }

    func finish(_ i: Int) {
        chief?.face(sites[i].point)
        markers.removeValue(forKey: i)?.removeFromParent()
        if let drift = snow.removeValue(forKey: i) {
            var end = drift.transform
            end.scale = .init(repeating: 0.001)
            drift.move(to: end, relativeTo: world, duration: 0.55, timingFunction: .easeInOut)
        }
        trip.collect(i)
        if sites[i].kind == "rescue" || sites[i].kind == "coins" {
            scenery[i]?.removeFromParent()
            let p = sites[i].point
            place(RKKit.tent(lit: true), p.x,p.y,0.67)
        }
        if trip.valley.complete {
            post.isEnabled = true
            let end = post.transform
            post.scale = V3(repeating: 0.01)
            post.move(to: end, relativeTo: world, duration: 0.7, timingFunction: .easeOut)
        }
    }

    func tick(_ dt: Float) {
        clock += dt
        for (i, marker) in markers {
            marker.position.y = 2.05 + 0.12 * sin(clock * 3 + Float(i))
            marker.orientation = simd_quatf(angle: clock * 2, axis: V3(0,1,0))
        }
        guard let chief else { return }
        let start = chief.pos
        chief.speed = 4.5 * trip.village.dogs.speedMultiplier * trip.village.workshop.speedMultiplier
        chief.update(dt)
        team.update(dogs: trip.village.dogs, parent: world, chief: chief.pos, dt: dt, height: { _, _ in 0 })
        distance += simd_distance(start, chief.pos)
        if distance >= 1 {
            let n = Int(distance)
            distance -= Float(n)
            trip.reward("steps", n)
        }
    }
}

private extension WildlandsScene {
    func place(_ entity: Entity?, _ x: Float, _ z: Float, _ scale: Float = 1, y: Float = 0) {
        guard let entity else { return }
        entity.position = V3(x,y,z)
        entity.scale = V3(repeating: scale)
        world.addChild(entity)
    }

    func buildTerrain() {
        let valley = trip.valley
        var rng = SplitMix(seed: UInt64(valley.number) + 78)
        let ground = MeshBuilder()
        let tint = [Pal.snow,Pal.ice,Pal.snowShade,Pal.snowBlue][valley.region]
        ground.box(60,0.4,60,at: 0,-0.2,0,color: solid(tint))
        for j in -20...20 {
            let z = Float(j) * 0.5
            let x = 0.38 * sin(z * 0.6)
            ground.sphere(radius: 0.99, at: x,-0.04,z, sx: 1.16, sy: 0.055,segments: 10,
                          color: solid(mixc(tint,Pal.woodLight,0.27)))
            ground.sphere(radius: 0.12, at: x + (j.isMultiple(of: 2) ? 0.13 : -0.13),0.02,z,
                          sy: 0.04, sz: 1.4, segments: 8, color: solid(Pal.snowBlue))
        }
        for sign: Float in [-1,1] {
            for j in -6...6 {
                let x = sign * Float.random(in: 5.4...7.3, using: &rng)
                let z = Float(j) * 1.9
                let h = Float.random(in: 2.3...5.5, using: &rng)
                if valley.region == 2 || j.isMultiple(of: 3) {
                    ground.cone(top: 0.25,bottom: 2.7,height: h,at: x, h/2,z, segments: 7,color: ao(Pal.steelDark,0,h))
                    ground.cone(top: 0.18,bottom: 1.26,height: h*0.42,at: x,h*0.81,z, segments: 7,color: solid(Pal.snow))
                } else {
                    place(RKKit.pine(variant: abs(j) % 3),x,z,h / 4)
                }
            }
            place(RKKit.lanternPost()?.model,sign * 1.3,-6,0.85)
            place(RKKit.fence(length: 2.3),sign * 3,-6.3)
            place(RKKit.tent(lit: valley.complete),sign * 3.3,-7.8,0.9)
        }
        place(ground.rkModel(),0,0)
        for i in -5...5 {
            place(RKKit.pine(variant: abs(i) % 3),Float(i) * 1.7,-11,Float.random(in: 0.85...1.45,using: &rng))
        }
        if let hall = RKKit.hall(upgraded: valley.number > 3) { post.addChild(hall) }
        place(post,0,-7.8,0.81)
        post.isEnabled = valley.complete
    }

    func buildSite(_ i: Int, _ site: Valley.Site) {
        let p = site.point
        let done = trip.valley.visited.contains(i)
        let b = MeshBuilder()
        switch site.kind {
        case "berries":
            for j in 0..<6 {
                let a = Float(j) * 1.047
                let x = 0.54 * cos(a), z = 0.54 * sin(a)
                b.sphere(radius: 0.59, at: x,0.44,z, segments: 10, color: ao(Pal.pineLight,0,1))
                for k in 0..<3 {
                    b.sphere(radius: 0.145,at: x + 0.19 * Float(k-1),1,z,segments: 8,
                             color: solid(k == 1 ? Pal.fire : Pal.chiefRed))
                }
            }
        case "ore":
            for j in 0..<5 {
                let a = Float(j) * 1.256
                let x = 0.51 * cos(a), z = 0.51 * sin(a)
                b.raw(Gen.icosphere(subdiv: 0),at: x,0.26,z,ry: a,sx: 0.65,sy: 0.7,sz: 0.65,
                      color: ao(Pal.steelDark,0,1))
                b.box(0.31,0.9,0.32,at: x,0.83,z,rx: 0.4 * sin(a),rz: -0.48 * cos(a),
                      color: ao(Pal.ember,0.4,1.35))
            }
        case "fish":
            b.cyl(radius: 1.17,height: 0.07,at: 0,0.03,0,segments: 24,color: solid(Pal.ice))
            b.cyl(radius: 0.88,height: 0.08,at: 0,0.04,0,segments: 24,color: solid(Pal.iceDeep))
            b.sphere(radius: 0.19,at: 0,0.22,0,sy: 1.45,color: solid(Pal.chiefRed))
            b.cylBetween(V3(-0.74,0,-0.55),V3(0,1.43,0),radius: 0.055,color: solid(Pal.woodDark))
            b.cylBetween(V3(0,1.43,0),V3(0,0.3,0),radius: 0.017,color: solid(Pal.navy))
        case "rescue":
            if !done, let survivor = RKActor("chr_villager_a",at: p,height: { _,_ in 0 },navigation: navigation) {
                survivor.play("idle")
                scenery[i] = survivor.rig.root
                world.addChild(survivor.rig.root)
            } else { place(RKKit.tent(lit: true),p.x,p.y,0.67) }
        default:
            if done { place(RKKit.tent(lit: true),p.x,p.y,0.67) }
            else {
                b.box(1.65,1.15,1.1,r: 0.12,at: 0,0.58,0,color: ao(Pal.woodDark,0,1.2))
                for x: Float in [-0.48,0.48] {
                    b.box(0.16,1.19,1.16,at: x,0.6,0,color: solid(Pal.ember))
                }
                b.box(0.34,0.37,0.1,at: 0,0.74,0.56,color: solid(Pal.ember))
            }
        }
        if let model = b.rkModel() {
            place(model,p.x,p.y)
            scenery[i] = model
        }
        guard !done else { return }
        let drift = MeshBuilder()
        for j in 0..<7 {
            let a = Float(j) * 0.897
            drift.sphere(radius: 0.71,at: 0.75*cos(a),0,0.75*sin(a),sy: 0.71,segments: 10,
                         color: ao(Pal.snow,0,0.5,0.79))
        }
        let diamond = MeshBuilder()
        diamond.cone(top: 0.31,bottom: 0.01,height: 0.43,at: 0,-0.215,0,segments: 5,color: solid(Pal.fire))
        diamond.cone(top: 0.01,bottom: 0.31,height: 0.31,at: 0,0.155,0,segments: 5,color: solid(Pal.ember))
        let marker = diamond.rkModel() ?? Entity()
        markers[i] = marker
        place(marker,p.x,p.y,y: 2.05)
        snow[i] = drift.rkModel()
        place(snow[i],p.x,p.y)
    }
}
