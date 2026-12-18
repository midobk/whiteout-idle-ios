//
//  RKGameJobs.swift
//  whiteout Idle
//
//  The work itself: what the Chief does when tapped, and what the helpers,
//  villagers and bears do on their own.
//

import UIKit
import RealityKit
import simd

extension RKGame {

    // MARK: - Context action

    /// The same orders power both direct touches and the one-handed shortcut.
    enum Work: Hashable {
        case chop, power, sell, hunt, dodge, cook, serve, rest, working(String), journey(String), returnToCamp
        var title: String {
            switch self {
            case .chop: return "Chop pines"
            case .power: return "Power chop"
            case .sell: return "Sell planks"
            case .hunt: return "Hunt bear"
            case .dodge: return "Dodge now!"
            case .cook: return "Cook meat"
            case .serve: return "Serve meals"
            case .rest: return "Warm up"
            case .working(let text), .journey(let text): return text
            case .returnToCamp: return "Return to camp"
            }
        }

        var icon: String {
            switch self {
            case .chop: return "tree.fill"
            case .power: return "bolt.fill"
            case .sell: return "banknote.fill"
            case .hunt: return "pawprint.fill"
            case .dodge: return "bolt.shield.fill"
            case .cook: return "flame.fill"
            case .serve: return "fork.knife"
            case .rest: return "heart.fill"
            case .working: return "hourglass"
            case .journey: return "map.fill"
            case .returnToCamp: return "house.fill"
            }
        }
        var active: Bool {
            if case .working = self { return false }
            return true
        }
    }

    var packRoom: Int { max(0, packLimit - meat - planks - chiefMeals) }
    var counterRoom: Int { max(0, eco.counterCapacity - counterMeals - fish - runnerLoad - chiefMeals) }

    var availableBear: RKBear? {
        bears.filter { $0.state == .roaming }.min {
            simd_distance($0.actor.pos, chief.pos) < simd_distance($1.actor.pos, chief.pos)
        }
    }

    func suggestedWork() -> Work {
        if let b = trackingBear {
            let metres = Int(simd_distance(b.actor.pos,chief.pos))
            return .working("Tracking · \(metres) m")
        }
        if let b = bears.first(where: { $0.state == .fighting && $0.fighter === chief }) {
            if b.windingUp { return .dodge }
            if chief.moving {
                return .working(Site.inHuntingGrounds(chief.pos) ? "Tracking bear…" : "To the north gate…")
            }
            return .working("Bear  \(max(0, b.hp))/\(eco.bearMaxHealth)")
        }
        if let action = journeyWork, onTrail || journey?.busy == true || !isBusy(chief) { return action }
        if cooking { return .working("Cooking  ·  \(oven) ready") }
        if chiefMeals > 0 { return .working("Delivering  ·  \(chiefMeals)") }
        if selling { return .working("Selling  ·  \(money(eco.incomeQuote(planks * eco.plankValue)))") }
        if let t = chopping, t.ready, packRoom > 0 {
            return chief.moving ? .working("To the pines…") : .power
        }
        if waitingForPines { return .working("Pines regrowing…") }
        if isBusy(chief) { return .working(chief.moving ? "On the way…" : "Working…") }
        if planks > 0 { return .sell }
        if eco.isBuilt("serve") {
            if (oven > 0 && counterRoom > 0) || (counterMeals + fish > 0 && !eco.isBuilt("server") && !line.isEmpty) {
                return .serve
            }
            if meat + larder > 0 && oven < eco.cookedPileCapacity { return .cook }
        }
        // Without a stove a hunt pays only its bounty. Offer one to learn the
        // fight, then keep the Chief logging until the cookhouse is funded.
        if availableBear != nil, meat + larder < 9, eco.isBuilt("serve") || !eco.chiefHasHunted {
            return health <= swipeDamage ? .rest : .hunt
        }
        return nearestTree(to: chief.pos) == nil ? .working("Pines regrowing…") : .chop
    }

    /// Once the hunt opens the work sites can be several screens apart.
    /// Keep alternative orders within reach, even while logging automatically.
    var orders: [Work] {
        if onTrail { return [.returnToCamp] }
        var result: [Work] = []
        if planks > 0 && !selling { result.append(.sell) }
        if eco.isBuilt("hunt") {
            if chopping == nil && (packRoom > 0 || meat > 0) { result.append(.chop) }
            if availableBear != nil { result.append(.hunt) }
            if health < eco.playerMaxHealth { result.append(.rest) }
        }
        if eco.isBuilt("serve") {
            if !cooking && meat + larder > 0 && oven < eco.cookedPileCapacity { result.append(.cook) }
            if oven + counterMeals + fish > 0 && chiefMeals == 0 { result.append(.serve) }
        }
        if let action = journeyWork { result.append(action) }
        return result
    }

    func performWork(_ work: Work) {
        guard !hud.stick.active, chief != nil else { return }
        hud.dialogue = nil
        switch work {
        case .journey: performJourney()
        case .returnToCamp: returnFromJourney()
        case .chop:
            if let tree = trees.first(where: { $0.ready }) { orderChop(tree) }
        case .power:
            guard let t = chopping, !chief.moving, t.ready, packRoom > 0,
                  simd_distance(chief.pos, t.pos) < 1.85, !powerPending else { return }
            powerPending = true
            session.mark("powerChop")
            hud.pulseWork = false
            chief.chop(power: true)
            after(RKAction.powerChop.hit, owner: chief, token: chief.token) { [weak self] in
                guard let self, t.ready else { return }
                self.hitTree(t)
                self.harvest(t, count: t.stock)
                if self.haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
            }
        case .sell: if planks > 0 { orderSell() }
        case .dodge:
            guard let b = bears.first(where: { $0.windingUp && $0.fighter === chief }) else { return }
            b.windingUp = false
            b.dodged = true
            if b.teaching { b.teaching = false; hud.pulseWork = false }
            session.mark("dodge")
            // Accept early input immediately but time the sidestep to the paw.
            let lead = max(0, b.warningStarted + b.warningDuration - clock - RKAction.evade.hit)
            after(lead, owner: chief, token: chief.token) { [weak self] in
                guard let self, b.fighter === self.chief else { return }
                self.chief.dodge()
                self.popup("Dodged!", at: self.chief.pos, lift: 2.4)
            }
            RKSound.shared.play(.fireWhoosh, volume: 0.3)
            if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        case .hunt:
            if let b = availableBear { orderHunt(b) }
            else { say("Tuk", "The bears will be back soon.") }
        case .cook: orderCook()
        case .serve: orderCounter()
        case .rest: orderRest()
        case .working: break
        }
        refreshHud()
    }

    // MARK: - The Chief

    /// Starts a new Chief order: stands the bears down and drops the old one.
    func begin() -> Int {
        trackingBear = nil
        hud.yardTarget = nil
        journey?.cancelAction()
        if !hud.stick.active { driving = false }
        clearDestination()
        chief.halt()
        for b in bears where b.state == .fighting && b.fighter === chief { release(b) }
        chopping = nil
        selling = false
        waitingForPines = false
        powerPending = false
        // A change of destination puts an undelivered batch back on the oven.
        if chiefMeals > 0 {
            oven += chiefMeals
            chiefMeals = 0
        }
        chief.token += 1
        chief.tool("axe", false)
        if cooking {
            cooking = false
            if !staffCooking {
                setSlot("cookstation", id: eco.isBuilt("serve") ? "prp_cookstation_idle" : nil,
                        at: Site.cookstation, yaw: Site.cookstationYaw)
            }
        }
        updateLoad()
        return chief.token
    }

    func orderGo(_ p: V2) {
        _ = begin()
        let target = clampToCamp(p)
        let accepted = chief.walk(to: target) { [weak self] in
            self?.checkTrailRelease()
            self?.huntWithinReach()
        }
        if accepted { markDestination(target) }
        else { say("Maren", "That path is blocked. Try the other side.", hold: 2.5) }
    }

    // MARK: - The joystick

    /// Moves the Chief under the player's thumb. This is the 2D game's
    /// `updateChief`: the stick's vector is the velocity over the Chief's
    /// speed, applied as it stands, so the Chief starts and stops at once and
    /// a short drag is a slow walk. Sweep the same footprint used by tap orders.
    func driveChief(_ d: Float) {
        guard chief != nil else { return }
        let v = hud.stick.vector
        guard hypot(v.dx, v.dy) > 0.001 else {
            if driving {
                chief.halt()
                chief.play("idle")
                // Recentring the stick while it is still held is a pause.
                if !hud.stick.active {
                    driving = false
                    checkTrailRelease()
                    huntWithinReach()
                }
            }
            return
        }
        if !driving {
            hud.dialogue = nil
            driving = true
            _ = begin()      // drops whatever order the Chief was on
        }
        chief.halt()
        // The stick converts screen input into a world vector at the current camera yaw.
        let velocity = V2(Float(v.dx), Float(v.dy)) * chief.speed
        chief.steer(by: clampToCamp(chief.pos + velocity * d) - chief.pos)
        checkTrailMovement()
    }

    /// Back to the fire to get warm and get well.
    func orderRest() {
        let tk = begin()
        let me = chief!
        if health <= 0 {
            session.mark("knockout")
            // Rescue is immediate so steering cannot interrupt the knockout.
            me.relocate(to: Site.fireStand)
            me.face(Site.fire)
            me.play("idle")
            health = 1
            healAfter = clock + 6
            say("Maren", "That bear knocked you out! Rest by the fire. Tap Dodge when the bear charges.", hold: 6)
            saveInventory()
            refreshHud()
            return
        }
        me.walk(to: Site.fireStand) { [weak self] in
            guard let self, me.token == tk else { return }
            me.face(Site.fire)
            if self.health < self.eco.playerMaxHealth / 2 {
                self.say("Maren", "Easy, Chief. Warm your hands and go again.", hold: 5)
            }
        }
    }

    func orderChop(_ t: Tree, inPlace: Bool = false) {
        guard t.ready else { return }
        if chopping === t { performWork(.power); return }
        // Stow the catch before a logging trip, even if one pack slot remains.
        // Otherwise an early hunt can leave the Chief selling one plank at a time.
        if !inPlace { stashMeat() }
        if packRoom == 0 && planks > 0 {
            orderSell { [weak self] in self?.orderChop(t) }
            return
        }
        let tk = begin()
        chopping = t
        let me = chief!
        let accepted = me.walk(to: inPlace ? me.pos : t.stand) { [weak self] in
            guard let self, me.token == tk else { return }
            me.face(t.pos)
            me.tool("axe", true)
            var hits = 0
            self.every(Float(self.eco.chopInterval), owner: me, token: tk) { [weak self] in
                guard let self, !self.powerPending, t.ready else { return }
                me.chop(power: false)
                self.after(RKAction.chop.hit, owner: me, token: tk) { [weak self] in
                    guard let self, t.alive, !self.powerPending else { return }
                    hits += 1
                    self.hitTree(t)
                    // Three swings to the plank, three planks to the tree.
                    if hits % Tuning.treeHits == 0 {
                        self.harvest(t, count: 1)
                    }
                }
            } until: { [weak self] in
                guard let self else { return true }
                return !t.alive || self.packRoom == 0
            } done: { [weak self] in
                guard let self else { return }
                // Let the follow-through land before leaving the stump.
                self.after(0.21, owner: me, token: tk) { [weak self] in
                    guard let self else { return }
                    me.tool("axe", false)
                    self.chopping = nil
                    if inPlace { me.play("idle"); return }
                    if self.packRoom == 0 {
                        self.orderSell { [weak self] in self?.continueLogging() }
                    } else {
                        self.continueLogging()
                    }
                }
            }
        }
        if !accepted { chopping = nil }
    }

    private func continueLogging() {
        if let next = nearestTree(to: chief.pos) {
            orderChop(next)
        } else {
            // A depleted grove is not a full pack. Wait for a pine to regrow
            // unless the player redirects the Chief or explicitly sells early.
            waitingForPines = true
            chief.play("idle")
            after(0.35, owner: chief, token: chief.token) { [weak self] in self?.continueLogging() }
        }
    }

    private func harvest(_ t: Tree, count: Int) {
        let n = min(packRoom, count, t.stock)
        guard n > 0 else { return }
        planks += n
        hud.village.board.record(.planks, n)
        hud.village.workshop.gather(wood: n)
        harvestFX.pickup(at: t.pos, count: n, camp: camp, cargo: chief.cargo)
        if powerPending {
            hud.lastPowerChop = "Power chop: \(n) \(n == 1 ? "plank" : "planks")"
        }
        t.stock -= n
        popup("+\(n) \(n == 1 ? "plank" : "planks")", at: t.stand, lift: 2.2)
        if t.stock == 0 { fellTree(t) }
    }

    private func hitTree(_ t: Tree) {
        t.shake = 1
        t.cuts += 1
        scatterChips(at: t, power: powerPending)
        RKSound.shared.play(.chop, volume: 0.52)
    }

    private func fellTree(_ t: Tree) {
        if !powerPending { session.mark("tree.slow") }
        RKSound.shared.play(.falling, volume: 0.23, gap: 0.5)
        t.alive = false
        t.notch?.removeFromParent()
        t.notch = nil
        t.entity?.components.remove(OpacityComponent.self)
        t.fall = 0.001
        t.regrowAt = clock + 3.5
        t.stump = camp.place("prp_pine_stump", t.pos.x, t.pos.y, scale: 1.3)
    }

    private func nearestTree(to p: V2) -> Tree? {
        trees.filter(\.ready).min { simd_distance($0.pos, p) < simd_distance($1.pos, p) }
    }

    func orderSell(then: (() -> Void)? = nil) {
        let tk = begin()
        let me = chief!
        selling = me.walk(to: Site.stallStands[0]) { [weak self] in
            guard let self, me.token == tk else { return }
            me.face(Site.stall)
            self.selling = false
            self.sellPlanks()
            self.after(0.3, owner: me, token: tk) {
                if let then { then() } else { me.play("idle") }
            }
        }
        if !selling {
            // A changed building can invalidate the market stand. Complete
            // the same requested sale without leaving the automatic trip stuck.
            sellPlanks(atMarket: false)
            then?()
        }
    }

    /// The pack is a guaranteed exit even if a route changes mid-order.
    /// Reuse normal pricing, trial credit and the same inventory transaction.
    func sellFromPack() {
        guard planks > 0 else { return }
        if selling || chopping != nil || waitingForPines {
            _ = begin()
            chief.play("idle")
        }
        sellPlanks(atMarket: false)
        refreshHud()
    }

    private func stashMeat() {
        guard meat > 0 else { return }
        larder += meat
        meat = 0
    }

    func storeFromPack() {
        if chiefMeals > 0 {
            _ = begin() // return the batch to the oven and cancel its delivery
            chief.play("idle")
        }
        stashMeat()
        refreshHud()
    }

    func sellPlanks(atMarket: Bool = true) {
        guard planks > 0 else { return }
        session.mark("sale")
        eco.earn(planks * eco.plankValue)
        hud.village.board.record(.sold, planks)
        hud.village.dogs.recordDelivery(planks)
        harvestFX.sale()
        eco.recordTrialLumberShipment()
        RKSound.shared.play(.delivery, gap: 0.3)
        if atMarket {
            chief.cargo.handOver(.wood, to: V3(Site.stall.x, 1.28, Site.stall.y), in: camp.root)
        }
        planks = 0
        if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        hud.lastPowerChop = ""
    }

    /// Walking up to wildlife is enough to start an encounter, as in the 2D
    /// game. Releasing the stick never pulls the Chief toward a distant target.
    private func huntWithinReach() {
        guard huntUnlocked, !onTrail, !hud.stick.active, Site.inHuntingGrounds(chief.pos),
              let b = availableBear, simd_distance(chief.pos, b.actor.pos) <= 2.6,
              navigation.clear(chief.pos, b.actor.pos) else { return }
        orderHunt(b)
    }

    func orderHunt(_ b: RKBear) {
        if b.fighter === chief, b.windingUp { performWork(.dodge); return }
        guard huntUnlocked, b.state == .roaming, !onTrail else { return }
        let token = begin()
        trackingBear = b
        closeOnBear(b, token: token)
    }

    // The animal continues down its trail until the Chief is close enough.
    // A steering gesture or another job cancels the pursuit via the order token.
    private func closeOnBear(_ b: RKBear, token: Int) {
        guard chief.token == token, trackingBear === b else { return }
        guard b.state == .roaming else {
            trackingBear = nil
            chief.halt()
            return
        }
        if simd_distance(b.actor.pos, chief.pos) < 5.5 {
            trackingBear = nil
            chief.halt()
            chief.tool("axe", true)
            engage(b, chief)
            return
        }
        let spot = chief.approach(b.actor.pos, distance: 2.09, allowed: Site.inHuntingGrounds)
        guard chief.walk(to: spot) else {
            trackingBear = nil
            say("Tuk", "The trail is blocked. Try another path.")
            return
        }
        after(0.8,owner: chief,token: token) { [weak self] in self?.closeOnBear(b,token:token) }
    }

    /// Check actual positions rather than the chosen stand. An upgrade can
    /// put a wall between the two actors during a windup.
    private func canReach(_ b: RKBear, from fighter: RKActor) -> Bool {
        let d = simd_distance(fighter.pos, b.actor.pos)
        return huntUnlocked && Site.inHuntingGrounds(fighter.pos) && Site.bearCanStand(b.actor.pos)
            && d >= 1.86 && d <= 2.28 && navigation.clear(fighter.pos, b.actor.pos)
    }

    /// The Chief and the hired hunter use the same approach and timing.
    /// Reserve a target before walking so the crew cannot steal a hunt.
    private func engage(_ b: RKBear, _ fighter: RKActor) {
        let bear = b.actor
        let tk = fighter.token
        b.state = .fighting
        b.fighter = fighter
        b.windingUp = false
        b.dodged = false
        bear.token += 1
        bear.halt()
        bear.play("idle")
        bear.face(fighter.pos)
        if !canReach(b, from: fighter) {
            let stand = fighter.approach(bear.pos, distance: 2.09, allowed: Site.inHuntingGrounds)
            let backing = simd_distance(fighter.pos, bear.pos) < 1.86
            guard Site.inHuntingGrounds(stand), simd_distance(stand, bear.pos) > 1.4,
                  fighter.walk(to: stand, backingFrom: backing ? bear.pos : nil) else {
                abandonHunt(b, fighter)
                return
            }
        }

        // Close the last stretch together. Move the bear only inside its
        // clearing, with a clear route wide enough for its larger body.
        var closing = false
        let deadline = clock + 12 + simd_distance(bear.pos, fighter.pos) / max(1, fighter.speed)
        every(0.12, owner: fighter, token: tk) { [weak self] in
            guard let self, !closing else { return }
            bear.face(fighter.pos)
            let delta = fighter.pos - bear.pos
            let distance = simd_length(delta)
            guard distance > 2.4, distance < 4.9,
                  self.navigation.clear(fighter.pos, bear.pos) else { return }
            let direction = delta / distance
            let step = bear.pos + direction * min(0.92, (distance - 2.09) * 0.34)
            let stand = step + direction * 2.09
            guard Site.inHuntingGrounds(fighter.pos), Site.bearCanStand(step),
                  Site.inHuntingGrounds(stand), self.navigation.clear(fighter.pos, stand),
                  self.navigation.clear(bear.pos, step, radius: 0.85) else { return }
            closing = true
            bear.speed = 2.15
            bear.walk(to: step)
            fighter.walk(to: stand)
        } until: { [weak self] in
            guard let self else { return true }
            return b.fighter !== fighter || self.clock >= deadline || (!bear.moving && !fighter.moving)
        } done: { [weak self] in
            guard let self, b.fighter === fighter else { return }
            guard !bear.moving, !fighter.moving, self.canReach(b, from: fighter) else {
                self.abandonHunt(b, fighter)
                return
            }
            fighter.face(bear.pos)
            bear.face(fighter.pos)
            self.after(RKAction.strike.duration - RKAction.strike.hit + 0.035, owner: fighter, token: tk) { [weak self] in
                self?.strike(b, fighter, combo: false)
            }
        }
    }

    private func abandonHunt(_ b: RKBear, _ fighter: RKActor) {
        guard b.fighter === fighter else { return }
        release(b)
        fighter.halt()
        fighter.play("idle")
        if fighter === chief {
            fighter.tool("axe", false)
            say("Tuk", "The path is blocked. Try another angle.", hold: 2.5)
        } else {
            fighter.walk(to: Site.hunterStand) { fighter.face(Site.bearGround) }
        }
    }

    /// A single opening hit, then pairs of counterattacks between swipes.
    /// Every phase belongs to the current command so steering cancels it.
    private func strike(_ b: RKBear, _ fighter: RKActor, combo: Bool) {
        guard b.fighter === fighter else { return }
        guard canReach(b, from: fighter) else { abandonHunt(b, fighter); return }
        let player = fighter === chief
        let tk = fighter.token
        fighter.face(b.actor.pos)
        fighter.strike(combo: combo)
        after(RKAction.strike.hit, owner: fighter, token: tk) { [weak self] in
            guard let self, b.fighter === fighter else { return }
            guard self.canReach(b, from: fighter) else { self.abandonHunt(b, fighter); return }
            let contact = fighter.pos + (b.actor.pos - fighter.pos) * 0.48
            self.impact(at: contact)
            RKSound.shared.play(.chop, volume: player ? 0.34 : 0.15, gap: 0.14)
            if player && self.haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            let damage = player ? self.eco.weaponDamage : self.eco.campHunterAttackDamage
            self.hurtBear(b, damage, by: fighter)
            self.after(RKAction.strike.duration - RKAction.strike.hit + 0.035, owner: fighter, token: tk) { [weak self] in
                guard let self else { return }
                if b.state == .dying {
                    fighter.play("idle")
                    if player { fighter.tool("axe", false) }
                    else { self.returnHunter(fighter) }
                } else if combo { self.strike(b, fighter, combo: false) }
                else { self.bearAttack(b, fighter) }
            }
        }
    }

    func orderCook(inPlace: Bool = false) {
        guard eco.isBuilt("serve") else { return }
        if meat + larder == 0 && oven == 0 { say("Maren", "Hunt a bear to bring back meat."); return }
        let tk = begin()
        let me = chief!
        me.walk(to: inPlace ? me.pos : Site.cookStand) { [weak self] in
            guard let self, me.token == tk else { return }
            me.face(Site.cookstation)
            self.cooking = true
            self.setSlot("cookstation", id: "prp_cookstation", at: Site.cookstation, yaw: Site.cookstationYaw)
            self.every(Float(self.eco.cookSeconds), owner: me, token: tk) { [weak self] in
                guard let self, self.meat + self.larder > 0 else { return }
                if self.meat > 0 { self.meat -= 1 } else { self.larder -= 1 }
                self.oven += 1
                self.hud.village.workshop.gather(food: 1)
                me.play("swing")
            } until: { [weak self] in
                guard let self else { return true }
                return self.meat + self.larder == 0 || self.oven >= self.eco.cookedPileCapacity
            } done: { [weak self] in
                guard let self else { return }
                self.cooking = false
                if self.oven > 0 { RKSound.shared.play(.cook, volume: 0.32) }
                self.setSlot("cookstation", id: "prp_cookstation_idle", at: Site.cookstation,
                             yaw: Site.cookstationYaw)
                me.play("idle")
                if !inPlace, self.oven > 0 || self.counterMeals > 0 { self.orderCounter() }
            }
        }
    }

    /// Fetches cooked meals from the oven and serves whoever is at the counter.
    func orderCounter() {
        if packRoom == 0 && chiefMeals == 0 && oven > 0 && counterRoom > 0 {
            stashMeat()
            if packRoom == 0 { orderSell { [weak self] in self?.orderCounter() }; return }
        }
        guard eco.isBuilt("serve") else { return }
        if oven + counterMeals + chiefMeals + fish == 0 {
            if meat + larder > 0 { orderCook() }
            else { say("Maren", "Hunt a bear, then cook the meat for the queue.") }
            return
        }
        let tk = begin()
        let me = chief!
        let staffed = eco.isBuilt("server")

        func serve() {
            me.face(V2(Site.counter.x, Site.counter.y + 4))
            guard !staffed else { me.play("idle"); return }
            every(max(0.45, Float(eco.serviceInterval)), owner: me, token: tk) { [weak self] in
                guard let self, self.serveHead(byChief: true) else { return }
                me.play("swing")
            } until: { [weak self] in
                guard let self else { return true }
                return self.counterMeals + self.fish == 0 || self.line.isEmpty
            } done: { [weak self] in
                guard let self else { return }
                me.play("idle")
                if self.oven > 0, self.counterMeals == 0, !self.line.isEmpty { self.orderCounter() }
            }
        }

        let room = counterRoom
        if oven > 0, room > 0 {
            me.walk(to: Site.cookStand) { [weak self] in
                guard let self, me.token == tk else { return }
                me.face(Site.cookstation)
                let n = min(self.oven, self.counterRoom, self.packRoom)
                self.chiefMeals = n
                self.oven -= n
                self.updateLoad()
                self.after(0.2, owner: me, token: tk) { [weak self] in
                    guard let self, me.token == tk else { return }
                    me.walk(to: staffed ? Site.counterSide : Site.serveStand) { [weak self] in
                        guard let self, me.token == tk else { return }
                        self.chiefMeals = 0
                        self.counterMeals += n
                        self.updateLoad()
                        serve()
                    }
                }
            }
        } else {
            me.walk(to: staffed ? Site.counterSide : Site.serveStand) {
                guard me.token == tk else { return }
                serve()
            }
        }
    }

    // MARK: - Bears

    private func bearAttack(_ b: RKBear, _ fighter: RKActor) {
        guard b.fighter === fighter else { return }
        guard canReach(b, from: fighter) else { abandonHunt(b, fighter); return }
        let player = fighter === chief
        let tk = fighter.token
        b.actor.face(fighter.pos)
        b.actor.play("idle")
        fighter.play("idle")
        b.warningStarted = clock
        b.warningDuration = player ? 0.92 : 0.54
        b.teaching = false
        if player, eco.retirements == 0, eco.frontierStep == 0, session.count("teach.dodge") < 2 {
            session.mark("teach.dodge")
            b.teaching = true
            b.warningDuration = 1.85
            hud.pulseWork = true
        }
        #if DEBUG
        if player, !b.dodged, ProcessInfo.processInfo.arguments.contains("-slowDodge") {
            b.warningDuration = 3
        }
        #endif
        b.windingUp = player
        if player {
            RKSound.shared.play(.growl, volume: 0.32, gap: 1)
            refreshHud()
        }
        // The paw reaches the defender just as the warning expires.
        after(b.warningDuration - RKAction.swipe.hit, owner: fighter, token: tk) { [weak self] in
            guard let self, b.fighter === fighter else { return }
            guard self.canReach(b, from: fighter) else { self.abandonHunt(b, fighter); return }
            b.actor.bearSwipe()
            if !player {
                self.after(RKAction.swipe.hit - RKAction.evade.hit, owner: fighter, token: tk) {
                    fighter.dodge()
                }
            }
        }
        after(b.warningDuration, owner: fighter, token: tk) { [weak self] in
            guard let self, b.fighter === fighter else { return }
            if b.teaching { b.teaching = false; self.hud.pulseWork = false }
            guard self.canReach(b, from: fighter) else { self.abandonHunt(b, fighter); return }
            if b.windingUp {
                b.windingUp = false
                fighter.recoil()
                self.impact(at: fighter.pos)
                let loss = min(self.health, self.swipeDamage)
                self.health -= loss
                self.healAfter = self.clock + 8
                self.popup("−\(loss) HP", at: fighter.pos, lift: 2.2, gain: false)
                if self.haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                if self.health <= 0 { self.orderRest(); return }
                self.refreshHud()
            }
            self.after(0.25, owner: fighter, token: tk) { [weak self] in
                self?.strike(b, fighter, combo: true)
            }
        }
    }

    private func hurtBear(_ b: RKBear, _ damage: Int, by fighter: RKActor) {
        b.hp -= max(1, damage)
        guard b.hp <= 0 else {
            b.actor.recoil()
            return
        }
        let player = fighter === chief
        let bounty = player ? eco.bearBounty : eco.campHunterBounty
        let bonus = b.dodged && player ? bounty : 0
        b.windingUp = false
        b.state = .dying
        b.fighter = nil
        b.actor.token += 1
        b.actor.halt()
        b.actor.play("die")
        RKSound.shared.play(.fireWhoosh)
        if bonus > 0 { popup("Perfect!", at: b.actor.pos, lift: 1.9) }
        if player {
            session.mark(bonus > 0 ? "hunt.perfect" : "hunt.win")
            finishingBlow = (b.actor.pos, clock + 0.58)
            // Reserve a plank slot until a cookhouse can consume meat.
            let into = min(eco.bearMeatDrop, max(0, packRoom - (eco.isBuilt("serve") ? 0 : 1)))
            meat += into
            if into > 0 { harvestFX.pickup(at: b.actor.pos, count: into, kind: .raw, camp: camp, cargo: chief.cargo) }
            larder += eco.bearMeatDrop - into
            let reward = eco.recordChiefHuntWin(cash: bounty + bonus, inventory: inventorySnapshot)
            larder = reward.inventory.larder
            if reward.bonusMeat > 0 {
                popup("Horn · +1 meat", at: b.actor.pos, lift: 3.1)
            }
            rewards.refresh()
        } else {
            eco.earn(bounty)
            session.mark("hunt.tuk")
            // Bank the catch as soon as it's won so relaunching mid-delivery
            // keeps it. Tuk carries it to the kitchen, never to the Chief.
            larder += eco.campHunterMeat
            fighter.cargo.set(raw: eco.campHunterMeat)
        }
        after(1.15, owner: b.actor, token: b.actor.token) { [weak self] in
            guard let self else { return }
            b.state = .dead
            b.actor.rig.root.isEnabled = false
            b.respawnAt = self.clock + (self.callingBears ? 1.5 : Float(self.eco.bearRespawnSeconds))
        }
    }

    private func release(_ b: RKBear) {
        guard b.state == .fighting else { return }
        if b.teaching { b.teaching = false; hud.pulseWork = false }
        b.state = .roaming
        b.windingUp = false
        b.dodged = false
        b.fighter = nil
        b.actor.token += 1
        b.actor.halt()
        b.actor.play("idle")
        b.waitUntil = clock + 0.7
    }

    // MARK: - Villagers at the counter

    func openCounter() {
        guard !counterOpen else { return }
        counterOpen = true
        for c in customers where c.state == .camp { joinLine(c) }
    }

    private func joinLine(_ c: Customer) {
        c.state = .queued
        c.atSlot = -1
        c.goal = nil
        c.actor.rig.root.isEnabled = true
        line.append(c)
    }

    func spawnCustomer() {
        let cap = eco.queueCapacity
        guard line.count < cap else { return }
        var c = customers.first { $0.state == .away }
        if c == nil, customers.count < cap + 2 {
            let id = Bool.random() ? "chr_villager_a" : "chr_villager_b"
            if let a = makeActor(id, at: Site.spawn, facing: Site.fire, speed: metres(eco.villagerWalkSpeed)) {
                let made = Customer(actor: a, state: .away)
                customers.append(made)
                c = made
            }
        }
        if let c { c.actor.relocate(to: Site.spawn); joinLine(c) }
    }

    /// Sells one meal to the villager at the head of the queue.
    @discardableResult
    func serveHead(byChief: Bool = false) -> Bool {
        guard counterMeals + fish > 0, let c = line.first, c.atSlot == 0 else { return false }
        let premium = fish > 0 && (counterMeals == 0 || Double.random(in: 0..<1) < eco.fishCustomerChance)
        if premium { fish -= 1 } else { counterMeals -= 1 }
        let price = premium ? eco.fishPrice : eco.mealPrice
        session.mark(byChief ? "meal.chief" : "meal.staff")
        hud.village.board.record(.meals, 1)
        hud.village.dogs.recordDelivery(1)
        eco.recordCampMealServed(cash: price, inventory: inventorySnapshot, leaveAtCounter: !byChief)
        RKSound.shared.play(.serve, volume: 0.27, gap: 0.4)
        refreshTills()
        // Staff leave the takings on the meal pad; the Chief pockets his own.
        if !byChief { flyCash(from: c.actor.pos, to: .meals) }
        line.removeFirst()
        c.state = .leaving
        c.goal = nil
        let a = c.actor
        a.token += 1
        a.play("cheer")
        after(0.42, owner: a, token: a.token) {
            // Peel off toward the clearing instead of walking back through
            // the entire line. Hide the guest only when beyond the gate.
            @MainActor func leave() {
                a.walk(to: Site.exit) { c.state = .away; a.rig.root.isEnabled = false }
            }
            let side = Site.counter + V2(-1.42, 1.72)
            if !a.walk(to: side, then: leave) { leave() }
        }
        return true
    }

    // MARK: - Lumberjacks

    func addJack() {
        let i = jacks.count
        guard i < Site.jackStands.count,
              let a = makeActor("chr_lumberjack", at: Site.jackStands[i], facing: Site.block,
                                speed: metres(eco.helperSpeed)) else { return }
        jacks.append(a)
        // Separate the beats on loaded camps where all crews spawn together.
        after(Float(i) * 0.43, owner: a, token: a.token) { [weak self] in self?.jackLoop(a) }
    }

    /// Splits wood at the block until the arms are full, sells at the stall,
    /// and goes back for more.
    private func jackLoop(_ a: RKActor) {
        a.token += 1
        let tk = a.token
        let index = jacks.firstIndex { $0 === a } ?? 0
        let accepted = a.walk(to: Site.jackStands[index]) { [weak self] in
            guard let self, a.token == tk else { return }
            a.face(Site.block)
            a.tool("axe", true)
            a.cargo.set()
            var made = 0, hits = 0
            let cap = self.eco.workerCarryCapacity
            self.every(Float(Tuning.chopInterval), owner: a, token: tk) { [weak self] in
                a.chop(power: false)
                self?.after(RKAction.chop.hit, owner: a, token: tk) { [weak self] in
                    self?.scatterChips(at: Site.block, toward: a.pos, count: 2, height: 0.64)
                    RKSound.shared.play(.chop, volume: 0.16, gap: 0.25)
                    hits += 1
                    if hits % Tuning.treeHits == 0 {
                        made += 1
                        a.cargo.set(wood: made)
                    }
                }
            } until: { made >= cap } done: { [weak self] in
                self?.after(0.18, owner: a, token: tk) { [weak self] in
                    a.tool("axe", false)
                    self?.deliverLumber(a, index: index, count: made)
                }
            }
        }
        if !accepted { after(1, owner: a, token: tk) { [weak self] in self?.jackLoop(a) } }
    }

    private func deliverLumber(_ a: RKActor, index: Int, count: Int) {
        let tk = a.token
        let accepted = a.walk(to: Site.stallStands[index + 1]) { [weak self] in
            guard let self, a.token == tk else { return }
            a.face(Site.stall)
            self.after(0.16, owner: a, token: tk) { [weak self] in
                guard let self else { return }
                // Each visible worker represents a crew when the mill grows.
                let crew = 1 + (self.eco.lumberjackCount - 1 - index) / max(1, self.jacks.count)
                let value = self.eco.workerIncome(forPlanks: count) * crew
                self.eco.recordTrialLumberShipment()
                let paid = self.eco.depositLumber(value)
                self.hud.village.workshop.leaveOffcuts(count)
                if index == 0 { self.rewards.firstDelivery(value: paid) }
                self.session.mark("lumber.delivery")
                self.refreshTills()
                self.flyCash(from: a.pos, to: .lumber)
                a.cargo.set()
                self.after(0.19, owner: a, token: tk) { [weak self] in self?.jackLoop(a) }
            }
        }
        if !accepted {
            after(1, owner: a, token: tk) { [weak self] in self?.deliverLumber(a, index: index, count: count) }
        }
    }

    // MARK: - The hunter (Tuk)

    func huntStep(_ h: RKActor) {
        // Tuk only takes arrivals near camp. Leave the incoming wildlife visible
        // and reserve the animal the player is following.
        let free = bears.filter { $0.state == .roaming && $0 !== trackingBear
            && simd_distance($0.actor.pos, RKCamp.huntGate) < 10 }
        if rewards.markedHunts && free.count <= 1 { return }
        if eco.frontierTrialActive, eco.frontierTrialProgress.bears < eco.frontierTrialProgress.bearTarget,
           free.count <= 1 { return }
        guard let b = free.min(by: {
            simd_distance(h.pos, $0.actor.pos) < simd_distance(h.pos, $1.actor.pos)
        }) else { return }
        // Before Hunter Patrol, Tuk takes a bear only if another stays for
        // the Chief: one roaming or already in a fight with him.
        if eco.campHunterLeavesChiefABear,
           !bears.contains(where: { $0 !== b && ($0.state == .roaming || $0.fighter === chief) }) {
            return
        }
        h.token += 1
        engage(b, h)
    }

    private func returnHunter(_ h: RKActor) {
        let tk = h.token
        func patrol() {
            h.cargo.set()
            h.walk(to: Site.hunterStand) { h.face(Site.bearGround) }
        }
        guard eco.isBuilt("serve") else { patrol(); return }
        let accepted = h.walk(to: Site.cookStand) { [weak self] in
            guard let self, h.token == tk else { return }
            h.face(Site.cookstation)
            self.after(0.28, owner: h, token: tk) {
                RKSound.shared.play(.delivery, volume: 0.24, gap: 0.4)
                patrol()
            }
        }
        if !accepted { patrol() }
    }

    // MARK: - The runner (Sela)

    /// Carries cooked meals from the oven to the counter, one trip at a time.
    func runnerStep() {
        guard let r = runner, !isBusy(r) else { return }
        if runnerLoad > 0 {
            r.walk(to: Site.counterSide) { [weak self] in
                r.face(Site.counter)
                self?.after(0.20, owner: r, token: r.token) { [weak self] in
                    guard let self else { return }
                    self.counterMeals += self.runnerLoad
                    self.runnerLoad = 0
                    r.cargo.set()
                }
            }
            return
        }
        // As the camp's cook, Sela keeps the counter stocked first, then
        // cooks whatever meat is in the larder while the Chief is away.
        let counterLow = counterMeals + fish < 3
        let canCook = larder > 0 && oven < eco.cookedPileCapacity && !cooking && !staffCooking
        if oven > 0, counterRoom > 0, counterLow || !canCook {
            r.walk(to: Site.cookStand) { [weak self] in
                r.face(Site.cookstation)
                self?.after(0.20, owner: r, token: r.token) { [weak self] in
                    guard let self else { return }
                    let n = min(self.oven, self.counterRoom, 6)
                    self.oven -= n
                    self.runnerLoad = n
                    r.cargo.set(cooked: n)
                }
            }
            return
        }
        if canCook {
            staffCook(r)
            return
        }
        if simd_distance(r.pos, Site.runnerRest) > 0.3 {
            r.walk(to: Site.runnerRest) { r.face(Site.cookstation) }
        }
    }

    /// Sela cooks up to four meals from the larder, then goes back to
    /// carrying. She steps aside the moment the Chief takes the stove.
    private func staffCook(_ r: RKActor) {
        r.token += 1
        let tk = r.token
        r.walk(to: Site.cookStand) { [weak self] in
            guard let self, r.token == tk, !self.cooking else { return }
            r.face(Site.cookstation)
            self.staffCooking = true
            self.setSlot("cookstation", id: "prp_cookstation", at: Site.cookstation, yaw: Site.cookstationYaw)
            var made = 0
            self.every(Float(self.eco.cookSeconds), owner: r, token: tk) { [weak self] in
                guard let self, self.larder > 0, !self.cooking else { return }
                self.larder -= 1
                self.oven += 1
                made += 1
                self.session.mark("cook.sela")
                self.hud.village.workshop.gather(food: 1)
                r.play("swing")
            } until: { [weak self] in
                guard let self else { return true }
                return made >= 4 || self.larder == 0 || self.cooking || self.oven >= self.eco.cookedPileCapacity
            } done: { [weak self] in
                guard let self else { return }
                self.staffCooking = false
                if made > 0 { RKSound.shared.play(.cook, volume: 0.24) }
                if !self.cooking {
                    self.setSlot("cookstation", id: "prp_cookstation_idle", at: Site.cookstation,
                                 yaw: Site.cookstationYaw)
                }
                r.play("idle")
            }
        }
    }

    // MARK: - Autopilot (debug)

    /// Plays the game the way a patient player would: used to soak-test the
    /// loop without a finger on the screen.
    func botStep() {
        guard let s = eco.currentStep else { return }
        let trial = eco.frontierTrialActive && !eco.frontierTrialProgress.isReady
        let fighting = bears.contains { $0.state == .fighting && $0.fighter === chief }
        // The Chief keeps logging on his own, so leave the woods for an
        // affordable build instead of waiting for him to stand idle.
        let free = !fighting && !onTrail && journeyWork == nil
        // A build under way finishes by itself: take today's free rush the
        // way a player would, then go back to work while the crew builds.
        let underWay = eco.buildReadyAt != nil
        if underWay, eco.freeRushAvailable(), eco.claimFreeRush() { session.mark("buildRush.free") }
        if !trial, free, !underWay, let deck = camp.deck,
           eco.padIsPaidOff || eco.money >= s.price - eco.paidIntoCurrentPad {
            if !deck.standing(at: chief.pos), !(botErrand && chief.moving) {
                botErrand = true
                orderGo(deck.center)
            }
            return
        }
        // Walk over a cash pile when it's worth the trip, as a player would.
        if free, let till = Economy.Till.allCases.max(by: { eco.waiting($0) < eco.waiting($1) }) {
            let waiting = eco.waiting(till)
            if waiting >= 40 || (waiting > 0 && eco.money + waiting >= s.price - eco.paidIntoCurrentPad) {
                if !(botErrand && chief.moving), clock - botErrandAt > 8 {
                    botErrand = true
                    botErrandAt = clock
                    orderGo(CampCommerce.point(till))
                }
                if chief.moving { return }
            }
        }
        botErrand = false
        if botPower, suggestedWork() == .power { performWork(.power); return }
        guard !isBusy(chief) else { return }
        if journeyWork != nil { performJourney(); return }
        if planks > 0, packRoom == 0 { orderSell(); return }
        if eco.isBuilt("serve") {
            if meat + larder > 0, oven < eco.cookedPileCapacity { orderCook(); return }
            if oven > 0, counterMeals < eco.counterCapacity, !line.isEmpty || counterMeals == 0 {
                orderCounter()
                return
            }
        }
        // Like the work button: one hunt before the stove, then logging.
        if eco.isBuilt("hunt"), eco.isBuilt("serve") || !eco.chiefHasHunted, planks < 3, meat + larder < 3,
           let b = bears.first(where: { $0.state == .roaming }) {
            orderHunt(b)
            return
        }
        if let t = nearestTree(to: chief.pos) { orderChop(t) }
    }
}
