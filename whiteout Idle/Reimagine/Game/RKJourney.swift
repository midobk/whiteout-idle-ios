// The southern pass shares the camp terrain, camera and pathfinding.
// Economy owns every durable milestone, including the one-time payout.
import RealityKit
import UIKit
import simd

@MainActor
final class RKJourney {
    enum Stop: String, CaseIterable {
        case first = "cache.a", east = "guard.a", second = "cache.b"
        case west = "guard.b", third = "cache.c", gate

        var bear: Bool { self == .east || self == .west }
        var guardian: Stop? {
            switch self {
            case .second: return .east
            case .third: return .west
            default: return nil
            }
        }

        func cleared(in run: ExpeditionRun) -> Bool {
            bear ? run.defeatedGuardIDs.contains(rawValue) : run.claimedCacheIDs.contains(rawValue)
        }
    }

    static let arrival = V2(0, 20.95)
    let root = Entity()
    private var cover: [CampSolid] = []
    let id: String
    let mirror: Float
    // Reserve just the guards' short patrols in the Chief's navigation mesh.
    // Each bear uses the actual terrain, chests and gate as its own obstacles.
    private let terrain = CampNavigation()
    private var solids: [CampNavigation.Obstacle] = []
    var obstacles: [CampNavigation.Obstacle] {
        solids + [Stop.east, .west].map { stop in
            .disk(center: position(stop), radius: guards[stop] == nil ? 0.33 : 2.02)
        }
    }
    private var models: [Stop: Entity] = [:]
    private var guards: [Stop: RKActor] = [:]
    private var patrolAt: [Stop: Float] = [.east: 0.3, .west: 1.7]
    private var time: Float = 0
    private var windupStarted: Float?
    static let chargeTime: Float = 1.2
    private(set) var guardHP = 0
    var guardWarning: (center: V2, progress: Float)? {
        guard let stop = dueling, let bear = guards[stop], let started = windupStarted,
              !dodged else { return nil }
        return (bear.pos, min(1, (time - started) / Self.chargeTime))
    }
    private var halos: [Stop: Entity] = [:]
    var busy = false
    var insideGate = false
    var passedEntrance = false
    private(set) var dueling: Stop?
    var dodged = false

    func target(_ stop: Stop) -> V2 { guards[stop]?.pos ?? position(stop) }

    func position(_ stop: Stop) -> V2 {
        switch stop {
        case .first:  return V2(-3.1 * mirror, 22.6)
        case .east:   return V2(2.15 * mirror, 22.7)
        case .second: return V2(3.15 * mirror, 25.9)
        case .west:   return V2(-2.75 * mirror, 26.4)
        case .third:  return V2(-0.35 * mirror, 29.45)
        case .gate:   return V2(0, 20.37)
        }
    }

    func stand(_ stop: Stop) -> V2 {
        if stop == .gate { return Self.arrival }
        if stop.bear { return position(stop) + V2(stop == .east ? -2.56 : 2.56, 0) * mirror }
        return position(stop) + V2(0, 0.87)
    }

    init(run: ExpeditionRun, camp: RKCamp) {
        id = run.runID
        mirror = run.layoutSeed.isMultiple(of: 2) ? 1 : -1
        camp.root.addChild(root)
        buildTrailEdges(in: camp)
        // Landmark silhouettes identify each region even at night.
        let scenery: (String, String)
        switch FrontierRegion.from(id: run.regionID) ?? .frostwood {
        case .frostwood: scenery = ("frostwood_pinecluster", "frostwood_rangerlantern")
        case .icefallPass: scenery = ("icefall_iceshard", "icefall_iceshelf")
        case .auroraBasin: scenery = ("aurora_crystal", "aurora_surveyflag")
        case .whiteoutRidge: scenery = ("ridge_deadpines", "ridge_snowwall")
        case .glacialCrown: scenery = ("crown_frozenpillar", "crown_icearch")
        case .polarNight: scenery = ("polarnight_starcrystal", "polarnight_lanternpool")
        }
        for side: Float in [-1, 1] {
            for i in 0..<4 {
                let variant = i.isMultiple(of: 2) == (side > 0) ? scenery.0 : scenery.1
                guard let prop = RKAssets.model("exp_" + variant) else { continue }
                let point = V2(side * 5.35, 20.7 + Float(i) * 3.05)
                place(prop, at: point, in: camp)
                prop.orientation = simd_quatf(angle: -0.28 * side, axis: V3(0, 1, 0))
                let landmark = CampSolid(prop)
                solids.append(landmark.obstacle)
                cover.append(landmark)
            }
        }
        let ring = try? RKMesh.resource(Gen.torus(ring: 0.76, pipe: 0.035))
        for stop in Stop.allCases {
            let point = position(stop)
            if stop.bear {
                if !stop.cleared(in: run),
                   let bear = RKActor("enm_bear_storm", at: point, facing: stand(stop),
                                      height: camp.height, navigation: terrain) ??
                              RKActor("enm_bear", at: point, facing: stand(stop),
                                      height: camp.height, navigation: terrain) {
                    bear.rig.root.scale = SIMD3(repeating: 0.9)
                    root.addChild(bear.rig.root)
                    bear.play("idle")
                    guards[stop] = bear
                } else {
                    putLantern(at: stop, in: camp)
                }
            } else {
                let art = stop == .gate ? "exp_returngate" : "exp_cache"
                if let entity = RKAssets.model(art) {
                    entity.name = art
                    place(entity, at: point, in: camp)
                    models[stop] = entity
                    if stop == .gate {
                        // Only the piers block the trail. The full arch fades
                        // when the Chief walks under its lintel.
                        entity.scale = V3(1.50, 1.24, 1)
                        cover.append(CampSolid(entity))
                        for side: Float in [-1, 1] {
                            solids.append(.box(center: V2(side * 1.70, 20.05), size: V2(0.80, 0.82)))
                        }
                    } else {
                        solids.append(CampSolid(entity).obstacle)
                    }
                }
            }
            if let ring {
                let tint: UInt32 = stop.bear ? 0xFF7956 : stop == .gate ? 0x67FFC9 : 0xFFD25A
                let halo = ModelEntity(mesh: ring, materials: [RKMat.unlit(tint: UIColor(hex: tint))])
                halo.components.set(DynamicLightShadowComponent(castsShadow: false))
                place(halo, at: point - V2(0, stop.bear ? 0 : 0.38), in: camp)
                halo.position.y += 0.07
                halos[stop] = halo
            }
        }
        terrain.replace(solids)
        reflect(run, in: camp)
    }

    private func place(_ entity: Entity, at p: V2, in camp: RKCamp) {
        entity.position = V3(p.x, camp.height(p.x, p.y), p.y)
        root.addChild(entity)
    }

    private func buildTrailEdges(in camp: RKCamp) {
        // Share the northern edge with the village, leaving its gate open.
        let north = RKCamp.walkMax.y + 0.6
        let south: Float = 31.1
        let edge: Float = 4.8
        func rail(_ a: V2, _ b: V2) {
            let fence = RKCamp.snowFence(from: a, to: b)
            place(fence, at: (a + b) / 2, in: camp)
            solids.append(CampSolid(fence).obstacle)
        }
        for side: Float in [-1, 1] {
            let x = side * edge
            rail(V2(x, north), V2(x, south))
            // Keep the taller silhouettes outside both the walkable trail
            // and the sight line to the final cache.
            for i in 0..<5 {
                guard let pine = RKKit.pine(variant: (i + (side > 0 ? 1 : 0)) % 5) else { continue }
                let outer = i.isMultiple(of: 2)
                pine.scale = V3(repeating: outer ? 1.26 : 0.94)
                place(pine, at: V2(side * (outer ? 7.8 : 6.85), north + 2.8 * Float(i) + side * 0.7 + 1.3),
                      in: camp)
                cover.append(CampSolid(pine))
            }
        }
        rail(V2(-edge, south), V2(edge, south))
    }

    func revealChief(at chest: V3, camera: V3, dt: Float, opponent: V3?) {
        let foe = dueling.flatMap { guards[$0]?.rig.root.position }.map { $0 + V3(0, 0.85, 0) }
        for wall in cover {
            wall.revealChief(at: chest, camera: camera, dt: dt, opponent: foe ?? opponent)
        }
    }

    private func putLantern(at stop: Stop, in camp: RKCamp) {
        if let lantern = RKKit.lanternPost()?.model {
            place(lantern, at: position(stop), in: camp)
        }
    }

    func reflect(_ run: ExpeditionRun, in camp: RKCamp) {
        for stop in Stop.allCases {
            let locked = stop.guardian.map { !$0.cleared(in: run) } ?? false
            let done = stop.cleared(in: run)
            halos[stop]?.isEnabled = stop == .gate ? run.isSecured() : !done && !locked
            if stop.bear {
                if done, let bear = guards.removeValue(forKey: stop) {
                    bear.rig.root.removeFromParent()
                    putLantern(at: stop, in: camp)
                }
            } else if stop != .gate {
                let art = done ? "exp_cache_secured" : locked ? "exp_cache_locked" : "exp_cache"
                guard models[stop]?.name != art, let entity = RKAssets.model(art) else { continue }
                models[stop]?.removeFromParent()
                entity.name = art
                models[stop] = entity
                place(entity, at: position(stop), in: camp)
            }
        }
    }

    func update(_ dt: Float) {
        time += dt
        for (stop, bear) in guards {
            if stop != dueling, !bear.moving, bear.rig.current != "die", time >= patrolAt[stop, default: 0] {
                let home = position(stop)
                let direction: Float = bear.pos.y >= home.y ? -1 : 1
                bear.speed = 0.78
                bear.walk(to: home + V2(0, direction * 0.57))
                patrolAt[stop] = time + (stop == .east ? 4.1 : 3.55)
            }
            bear.update(dt)
            halos[stop]?.position = bear.rig.root.position + V3(0, 0.07, 0)
        }
    }

    func challenge(_ stop: Stop, health: Int) -> RKActor? {
        guard let bear = guards[stop] else { return nil }
        let contact = position(stop) + (stand(stop) - position(stop)) * 0.30
        bear.speed = 2.35
        guard bear.walk(to: contact) else { return nil }
        dueling = stop
        guardHP = health
        windupStarted = time
        return bear
    }

    func landCharge() { windupStarted = nil }

    func counter(_ damage: Int) {
        guardHP = max(0, guardHP - damage)
    }

    func inReach(_ bear: RKActor, _ hero: RKActor) -> Bool {
        let range = simd_distance(bear.pos, hero.pos)
        return range >= 1.32 && range <= 2.02 && terrain.clear(bear.pos, hero.pos, radius: 0.3)
    }

    func cancelAction() {
        if let stop = dueling, let bear = guards[stop], bear.rig.current != "die" {
            bear.halt()
            bear.speed = 1.4
            bear.walk(to: position(stop))
            patrolAt[stop] = time + 2.6
        }
        dueling = nil
        windupStarted = nil
        dodged = false
        busy = false
    }
}

extension RKGame {
    var onTrail: Bool { eco.expeditionLocation == .expedition && journey != nil }
    var journeyObstacles: [CampNavigation.Obstacle] { journey?.obstacles ?? [] }

    func syncJourney() {
        guard let run = eco.currentExpeditionRun, run.phase != .rewarded else {
            journey?.root.removeFromParent()
            journey = nil
            return
        }
        guard journey?.id != run.runID else { return }
        journey?.root.removeFromParent()
        journey = RKJourney(run: run, camp: camp)
        if onTrail { chief.relocate(to: RKJourney.arrival) }
    }

    func journeyClamp(_ p: V2) -> V2? {
        guard onTrail else { return nil }
        return simd_clamp(p, V2(-4.15, 19.55), V2(4.15, 30.45))
    }

    /// Walking through the arch uses the same persistent entry as the
    /// shortcut. Keep the stick active so the crossing is continuous.
    func checkTrailMovement() {
        guard driving, let journey else { return }
        if onTrail {
            if chief.pos.y > RKJourney.arrival.y + 0.5 { journey.passedEntrance = true }
            return
        }
        // Interrupting the return walk inside the opening should keep moving
        // toward camp. Re-arm only on the camp side of the gate.
        if chief.pos.y < 19.55 {
            journey.insideGate = false
        } else if !journey.insideGate, abs(chief.pos.x) < 1.3, eco.canEnterUnlockedExpedition {
            enterTrail()
        }
    }

    private func enterTrail() {
        guard eco.enterUnlockedExpedition() != nil else { return }
        journey?.passedEntrance = false
        RKSound.shared.resume(onTrail: true)
        RKSound.shared.play(.gate)
        if !driving { chief.face(V2(0, 26)) }
        say("Sela", "Open the glowing caches. Tap Dodge when a guard charges.")
        refreshHud()
    }

    /// Stop beside a chest or on the inner edge of a patrol to interact.
    /// Never pull the Chief across a guard or around a locked chest.
    func checkTrailRelease() {
        guard onTrail, let journey, !journey.busy, let run = eco.currentExpeditionRun else { return }
        if journey.passedEntrance, abs(chief.pos.x) < 1.3, chief.pos.y < RKJourney.arrival.y - 0.35 {
            returnFromJourney()
            return
        }
        for stop in RKJourney.Stop.allCases where stop != .gate && !stop.cleared(in: run) {
            let stand = journey.stand(stop)
            guard simd_distance(stand, chief.pos) < (stop.bear ? 1.35 : 0.85),
                  simd_distance(journey.position(stop), chief.pos) < (stop.bear ? 2.86 : 1.35),
                  navigation.clear(chief.pos, stand) else { continue }
            if let guardStop = stop.guardian, !guardStop.cleared(in: run) {
                say("Tuk", "A guard holds this key. Dodge when it charges.")
            } else {
                visit(stop)
            }
            break
        }
    }

    var journeyWork: Work? {
        guard let journey, let run = eco.currentExpeditionRun, run.phase != .rewarded else { return nil }
        if journey.guardWarning != nil { return .journey("Dodge now!") }
        if journey.dueling != nil {
            if journey.guardHP <= 0 { return .working("Guard defeated") }
            return .working("Guard  \(journey.guardHP)/\(eco.expeditionGuardMaxHealth)")
        }
        if journey.busy { return .working(chief.moving ? "On the trail…" : "Securing…") }
        if !onTrail { return .journey(run.isSecured() ? "Claim reward" : "Explore the pass") }
        let next = nextStop(in: run)
        if next == .gate { return .journey("Claim " + money(run.reward)) }
        return .journey(next.bear ? "Challenge guard" : "Open cache")
    }

    private func nextStop(in run: ExpeditionRun) -> RKJourney.Stop {
        RKJourney.Stop.allCases.first { !$0.cleared(in: run) } ?? .gate
    }

    func refreshJourneyHUD() {
        guard onTrail, let run = eco.currentExpeditionRun else { return }
        let text = run.isSecured() ? "Pass secured · Return to the gate"
            : "Caches \(run.claimedCacheIDs.count)/3    Guards \(run.defeatedGuardIDs.count)/2"
        if hud.objective != text { hud.objective = text }
        if hud.project != nil { hud.project = nil }
        if hud.hint != nil { hud.hint = nil }
    }

    func tapJourney(at p: CGPoint, size: CGSize) -> Bool {
        guard onTrail, let journey, let run = eco.currentExpeditionRun else { return false }
        var hit: RKJourney.Stop?
        var best: CGFloat = 43
        for stop in RKJourney.Stop.allCases where !stop.cleared(in: run) {
            let q = journey.target(stop)
            let w = V3(q.x, camp.height(q.x, q.y) + (stop == .gate ? 1.35 : 0.7), q.y - (stop.bear ? 0 : 0.4))
            guard let point = project(w, size: size) else { continue }
            let dist = hypot(p.x - point.x, p.y - point.y)
            if dist < best { hit = stop; best = dist }
        }
        if let hit {
            if hit == .gate { returnFromJourney() }
            else if hit == journey.dueling { performJourney() }
            else if let guardStop = hit.guardian, !guardStop.cleared(in: run) {
                say("Tuk", "A guard holds this key. Dodge when it charges.")
                visit(guardStop)
            } else { visit(hit) }
        } else if let point = groundPoint(p, size: size) { orderGo(point) }
        refreshHud()
        return true
    }

    func performJourney() {
        guard let journey, let run = eco.currentExpeditionRun, run.phase != .rewarded else { return }
        if let charge = journey.guardWarning {
            journey.dodged = true
            // An early tap commits the dodge, but the sidestep belongs at contact.
            let lead = max(0, (1 - charge.progress) * RKJourney.chargeTime - RKAction.evade.hit)
            after(lead, owner: chief, token: chief.token) { [weak self] in
                self?.chief.dodge()
            }
            if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            popup("Dodged!", at: chief.pos, lift: 2.35)
            RKSound.shared.play(.fireWhoosh)
            refreshHud()
            return
        }
        guard !journey.busy else { return }
        if !onTrail {
            travel(to: RKJourney.arrival) { game in game.enterTrail() }
        } else if run.isSecured() { returnFromJourney() }
        else { visit(nextStop(in: run)) }
    }

    /// Every action belongs to the Chief's current token. Steering away
    /// cancels a pending hit, unlock or return without awarding progress.
    private func travel(to point: V2, then: @escaping (RKGame) -> Void) {
        guard let journey else { return }
        let tk = begin()
        journey.busy = true
        let started = chief.walk(to: point) { [weak self] in
            guard let self, self.chief.token == tk, self.journey === journey else { return }
            guard simd_distance(self.chief.pos, point) < 0.12 else {
                journey.cancelAction()
                self.say("Sela", "Try another approach to the trail.")
                return
            }
            journey.busy = false
            self.chief.play("idle")
            then(self)
        }
        if !started {
            journey.cancelAction()
            say("Sela", "Try another approach to the trail.")
        }
    }

    private func visit(_ stop: RKJourney.Stop) {
        guard let journey, onTrail, let run = eco.currentExpeditionRun, !stop.cleared(in: run) else { return }
        travel(to: journey.stand(stop)) { game in
            let me = game.chief!
            me.face(journey.target(stop))
            journey.busy = true
            if stop.bear {
                game.challengeGuard(stop, in: journey)
                return
            }
            // Turn to the lock before starting the opening motion.
            game.after(0.18, owner: me, token: me.token) { [weak me] in me?.play("swing") }
            game.refreshHud()
            game.after(0.64, owner: me, token: me.token) { [weak game] in
                guard let game, game.journey === journey else { return }
                journey.cancelAction()
                me.play("idle")
                guard simd_distance(me.pos, journey.stand(stop)) < 0.15,
                      let result = game.eco.recordExpeditionCache(id: stop.rawValue) else { return }
                journey.reflect(result, in: game.camp)
                game.health = min(game.eco.playerMaxHealth, game.health + 1)
                game.popup("Cache secured", at: journey.position(stop), lift: 1.75)
                RKSound.shared.play(.cache)
                if result.isSecured() { game.say("Sela", "Pass secured! The reward is waiting at the gate.") }
                game.refreshHud()
            }
        }
    }

    private func challengeGuard(_ stop: RKJourney.Stop, in journey: RKJourney) {
        guard let bear = journey.challenge(stop, health: eco.expeditionGuardMaxHealth) else {
            journey.cancelAction()
            return
        }
        let me = chief!
        let tk = me.token
        me.tool("axe", true)
        if haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        RKSound.shared.play(.growl, volume: 0.35)
        refreshHud()

        // Keep the dodge, paw and damage on the same contact frame.
        after(RKJourney.chargeTime - RKAction.swipe.hit, owner: me, token: tk) { [weak self] in
            guard let self, self.journey === journey, journey.dueling == stop else { return }
            guard journey.inReach(bear, me) else { self.disengageGuard(journey); return }
            bear.halt()
            bear.face(me.pos)
            me.face(bear.pos)
            bear.bearSwipe()
        }
        after(RKJourney.chargeTime, owner: me, token: tk) { [weak self] in
            guard let self, self.journey === journey, journey.dueling == stop else { return }
            guard journey.inReach(bear, me) else { self.disengageGuard(journey); return }
            journey.landCharge()
            if !journey.dodged {
                me.recoil()
                self.impact(at: me.pos)
                if self.haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                let damage = self.eco.expeditionGuardDamage
                if self.health <= damage {
                    self.health = 1
                    self.say("Tuk", "Back to the fire, Chief. The caches are safe.")
                    self.returnFromJourney()
                    return
                }
                self.health -= damage
                self.popup("−\(damage) HP", at: me.pos, lift: 2.2, gain: false)
            }
            self.refreshHud()
            self.after(0.24, owner: me, token: tk) { [weak self] in
                self?.counterGuard(bear, at: stop, in: journey)
            }
        }
    }

    private func counterGuard(_ bear: RKActor, at stop: RKJourney.Stop, in journey: RKJourney,
                              spin: Bool = true) {
        guard self.journey === journey, journey.dueling == stop else { return }
        let me = chief!
        let tk = me.token
        guard journey.inReach(bear, me) else { disengageGuard(journey); return }
        me.face(bear.pos)
        me.strike(combo: !spin)
        after(RKAction.strike.hit, owner: me, token: tk) { [weak self] in
            guard let self, self.journey === journey, journey.dueling == stop else { return }
            guard journey.inReach(bear, me) else { self.disengageGuard(journey); return }
            let damage = min(journey.guardHP, self.eco.weaponDamage * (journey.dodged ? 2 : 1))
            journey.counter(damage)
            self.impact(at: bear.pos)
            if self.haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            RKSound.shared.play(.chop, volume: 0.37)
            if journey.guardHP > 0 {
                bear.recoil()
                self.popup("−\(damage)", at: bear.pos, lift: 1.75, gain: false)
                self.refreshHud()
                self.after(0.36, owner: me, token: tk) { [weak self] in
                    self?.counterGuard(bear, at: stop, in: journey, spin: !spin)
                }
                return
            }

            // Record the victory at impact. Only removal waits for the fall.
            // A new order can cancel the Chief's recovery, never the world change.
            guard self.eco.recordExpeditionGuardDefeat(id: stop.rawValue) != nil else {
                self.disengageGuard(journey)
                return
            }
            bear.play("die")
            self.popup("Key found", at: bear.pos, lift: 1.75)
            RKSound.shared.play(.delivery)
            self.refreshHud()
            self.after(0.48) { [weak self] in
                guard let self, self.journey === journey, let current = self.eco.currentExpeditionRun else { return }
                journey.reflect(current, in: self.camp)
                self.rebuildNavigation()
                if me.token == tk { self.disengageGuard(journey) }
            }
        }
    }

    private func disengageGuard(_ journey: RKJourney) {
        journey.cancelAction()
        chief.tool("axe", false)
        chief.play("idle")
        refreshHud()
    }

    func returnFromJourney() {
        guard onTrail else { return }
        travel(to: RKJourney.arrival) { game in
            game.journey?.insideGate = true
            game.eco.returnToCampFromExpedition()
            RKSound.shared.resume(onTrail: false)
            let reward = game.eco.claimExpeditionRewardIfEligible()
            if reward > 0 {
                game.syncJourney()
                game.rebuildNavigation()
                if game.haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                game.say("Sela", "Pass secured! \(game.money(reward)) earned. Your lumber crews now earn 4% more.")
                RKSound.shared.play(.cleared)
            } else { game.say("Sela", "Your route is marked. We'll pick up where you left off.") }
            game.chief.walk(to: V2(0.4, 5.75)) { [weak game] in
                game?.journey?.insideGate = false
            }
            game.refreshHud()
        }
    }
}
