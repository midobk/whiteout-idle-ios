import RealityKit
import simd

extension RKGame {
    var callingBears: Bool { hud.rewards.camp?.horn.isAttracting == true }

    func addBear() {
        let trail = bears.count % BearRange.routes.count
        let path = BearRange.routes[trail]
        guard let animal = makeActor("enm_bear",at:path[0],facing:path[1],speed:0.82) else { return }
        let b = RKBear(actor:animal,hp:eco.bearMaxHealth)
        // The long muzzle needs more clearance than the bear's terrain
        // footprint. Both movers sweep the same centre-to-centre distance.
        let separation: Float = 1.76
        if bears.isEmpty {
            chief.movingBodies = { [weak self] in
                self?.bears.compactMap { bear in
                    guard bear.state == .roaming || bear.state == .fighting else { return nil }
                    return .disk(center: bear.actor.pos, radius: separation - 0.48)
                } ?? []
            }
        }
        animal.movingBodies = { [weak self] in
            guard let chief = self?.chief else { return [] }
            return [.disk(center: chief.pos, radius: separation - 0.85)]
        }
        b.trail = trail
        if bears.count >= BearRange.routes.count || simd_distance(animal.pos, chief.pos) < separation {
            // Give the first animal on a shared trail a head start.
            b.state = .dead
            b.respawnAt = clock + 16
            animal.rig.root.isEnabled = false
        }
        bears.append(b)
    }

    func revive(_ b: RKBear) {
        let paths = BearRange.routes
        // Rotate entry points, avoiding visible spawns and occupied trailheads.
        let choices = (1...paths.count).map { (b.trail+$0)%paths.count }
        guard let index = choices.first(where: { i in
            let entry = paths[i][0]
            return simd_distance(entry,chief.pos) > 21 && !bears.contains {
                $0 !== b && $0.state != .dead && simd_distance(entry,$0.actor.pos) < 6
            }
        }) else { b.respawnAt = clock + 1; return }
        b.actor.token += 1
        b.actor.relocate(to: paths[index][0])
        b.actor.rig.root.isEnabled = true
        b.actor.play("idle")
        b.hp = eco.bearMaxHealth
        b.state = .roaming
        b.fighter = nil
        b.trail = index
        b.outbound = false
        b.waypoint = 1
        b.waitUntil = 0
        b.lingerUntil = 0
        b.answering = false
    }

    /// Only the rewarded-ad completion handler calls this. A saved reward
    /// continues to affect arrivals until the last rewarded hunt is completed.
    func attractBears() {
        guard eco.campRewardsStatus().horn.isAttracting else { return }
        for b in bears where b.state == .dead { revive(b) }
        say("Tuk","The bears heard you! Watch the tracks beyond the north gate.")
    }

    func updateMigration() {
        guard huntUnlocked else { return }
        let calling = callingBears
        for b in bears where b.state == .roaming {
            let path = BearRange.routes[b.trail]
            let animal = b.actor
            if b.answering != calling {
                b.answering = calling
                if calling {
                    animal.halt()
                    b.waitUntil = 0
                    b.lingerUntil = 0
                    b.outbound = false
                    let nearest = path.indices.min { simd_distance_squared(animal.pos,path[$0]) < simd_distance_squared(animal.pos,path[$1]) } ?? 0
                    b.waypoint = min(nearest+1,path.count-1)
                } else {
                    animal.speed = 0.85
                    b.lingerUntil = 0
                }
            }
            guard !animal.moving, clock >= b.waitUntil else { continue }
            if b.outbound && b.waypoint < 0 {
                // Walk back into the forest without popping out in front of the player.
                if simd_distance(chief.pos,animal.pos) < 21 || trackingBear === b {
                    b.waypoint = 1
                    b.outbound = false
                } else {
                    b.state = .dead
                    animal.rig.root.isEnabled = false
                    b.respawnAt = clock + 1.5
                    continue
                }
            }
            if b.waypoint >= path.count {
                if b.lingerUntil == 0 { b.lingerUntil = clock + Float.random(in: 24...42) }
                if !calling && clock >= b.lingerUntil && trackingBear !== b {
                    b.outbound = true
                    b.waypoint = path.count - 2
                    b.lingerUntil = 0
                } else {
                    b.waitUntil = clock + Float.random(in: 3...6)
                    let goal = path.last! + V2(Float.random(in: -2.6...2.6),Float.random(in: -2...1.8))
                    if Site.bearCanStand(goal), navigation.clear(animal.pos,goal,radius:0.85),
                       !bears.contains(where: { $0 !== b && $0.state != .dead && simd_distance(goal,$0.actor.pos) < 2.5 }) {
                        animal.speed = 0.65
                        animal.walk(to: goal)
                    } else { animal.face(Site.fire) }
                    continue
                }
            }
            let next = path[b.waypoint]
            animal.speed = calling ? 5.2 : (b.outbound ? 1.28 : 0.82 + Float(b.trail)*0.06)
            if animal.walk(to: next) {
                b.waypoint += b.outbound ? -1 : 1
            } else {
                b.waitUntil = clock + 1
            }
        }
        let focus = trackingBear ?? availableBear
        let label: String
        if let b = focus, !onTrail, !hud.inYard, hud.clash == nil {
            let d = Int(simd_distance(b.actor.pos,RKCamp.huntGate).rounded())
            label = d <= 9 ? "At gate" : (b.outbound ? "Leaving" : "\(d) m")
        } else { label = "" }
        if hud.bearDistance != label { hud.bearDistance = label }
    }
}
