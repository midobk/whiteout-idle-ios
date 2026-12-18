//
//  RKGame.swift
//  whiteout Idle
//
//  The playable camp. This is the game layer: it reads and writes the economy
//  (so saves stay compatible with the 2D game), builds the world that matches
//  the save, and turns movement and work orders into progress.
//

import UIKit
import RealityKit
import simd
import UserNotifications

/// A pine the Chief can chop: three planks, then it falls and regrows.
final class Tree {
    let pos: V2
    let stand: V2
    let yaw: Float
    let scale: Float
    var entity: Entity?
    var canopy: CampSolid?
    var stump: Entity?
    var stock = 3
    var alive = true
    var grow: Float = 1
    var shake: Float = 0
    var cuts = 0
    var notch: ModelEntity?
    var fall: Float = 0
    var regrowAt: Float = 0
    var ready: Bool { alive && grow >= 0.6 }

    init(pos: V2, stand: V2, yaw: Float, scale: Float) {
        self.pos = pos
        self.stand = stand
        self.yaw = yaw
        self.scale = scale
    }
}

/// A bear on the timberline.
final class RKBear {
    enum State { case roaming, fighting, dying, dead }
    let actor: RKActor
    var hp: Int
    var windingUp = false
    var warningStarted: Float = 0
    var warningDuration: Float = 0.92
    var dodged = false
    /// The first charges in a new camp wind up slowly with a Dodge prompt.
    var teaching = false
    var state: State = .roaming
    weak var fighter: RKActor?
    var respawnAt: Float = 0
    var trail = 0
    var waypoint = 1
    var outbound = false
    var waitUntil: Float = 0
    var lingerUntil: Float = 0
    var answering = false

    init(actor: RKActor, hp: Int) {
        self.actor = actor
        self.hp = hp
    }
}

/// A villager: waits by the fire, queues for a meal, then walks out again.
final class Customer {
    enum State { case camp, queued, leaving, away }
    let actor: RKActor
    var state: State
    var atSlot = -1
    var retryAt: Float = 0
    var goal: V2?

    init(actor: RKActor, state: State) {
        self.actor = actor
        self.state = state
    }
}

@MainActor
final class RKGame {
    /// Ground positions (x, z) in metres. Exported buildings stand with their
    /// front on the site and their body behind it.
    enum Site {
        static let fire = RKCamp.fire
        static let fireCentre = fire
        static let hearthScale: Float = 0.88
        static let fireStand = V2(0, 3.28)
        static let stall = V2(-2.45, 7.23)
        static let stallYaw: Float = 0.5
        // The two outer selling spots flank the lumber cash pad instead of
        // standing on it (it lies 1.9 m out along the stall's front axis).
        static let stallStands = [V2(-1.97, 8.11), V2(-1.01, 7.48), V2(-2.92, 8.61), V2(-0.09, 8.11), V2(-2.99, 9.69)]
        /// The lumber till's cash pad: square to the stall, just past its deck.
        static let lumberTill = stall + V2(sin(stallYaw), cos(stallYaw)) * 1.9
        static let block = V2(-6.69, 6.8)
        static let jackStands = [V2(-5.59, 6.55), V2(-6.61, 7.94), V2(-7.84, 6.76), V2(-6.78, 5.66)]
        static let mill = V2(-6.72, 1.82)
        static let millYaw: Float = 1.25
        static let townHall = V2(-6.62, -10.28)
        static let townHallYaw: Float = 0.3
        static let cookhouse = V2(5.3, -11.35)
        static let cookstation = V2(2.68, -8.96)
        static let cookstationYaw: Float = 0.35
        static let cookStand = V2(3.24, -7.93)
        static let ovenCrate = V2(4.25, -8.87)
        static let counter = V2(5.31, -8.42)
        static let serveStand = V2(5.31, -10.06)
        static let counterSide = V2(6.91, -8.74)
        /// Middle of the striped canopy over stove, crate and counter. Its two
        /// posts stand inside the stove's and the counter's footprints.
        static let kitchenCanopy = V2(4.1, -8.9)
        static let runnerRest = V2(2.12, -5.12)

        static let bearGround = V2(0, -24.8)
        static let hunterStand = V2(-2.75, -9.9)
        static let hunterLodge = V2(8.45, 2.33)
        static let hunterLodgeYaw: Float = -0.9
        static let supplyDepot = V2(-8.19, -3.54)
        static let supplyDepotYaw: Float = 1.38
        static let beacon = V2(9.02, -14.31)
        static let tentA = V2(10.68, -5.32)
        static let tentB = V2(8.89, 1.36)

        static func inHuntingGrounds(_ q: V2) -> Bool {
            q.y < RKCamp.huntGate.y - 0.62 && q.y >= RKCamp.huntMin.y
                && q.x >= RKCamp.huntMin.x && q.x <= RKCamp.huntMax.x
        }

        // A clear margin keeps the bears on the far side of the gate even
        // when lunging, chasing the Chief, or turning around at the posts.
        static func bearCanStand(_ q: V2) -> Bool {
            inHuntingGrounds(q) && q.y <= -19.3
        }

        static let spawn = V2(1.8, 17.5)
        static let exit = V2(-2.4, 16.5)
        static let selaStand = V2(3.36, 10.05)
        static let woodlot = [V2(3.85, 5.19), V2(6.59, 6.22), V2(4.57, 8.78)]
        /// Grows in when the camp expands, so a 12-plank pack doesn't wait on regrowth.
        static let expandPine = V2(7.3, 8.75)

        /// Where the pad for each camp step stands.
        static let pads: [String: V2] = [
            "fire": V2(0, 3.28), "hunt": V2(0, -6.1), "serve": V2(4.0, -5.94),
            "helper1": V2(-4.3, 1.58), "expand": V2(0.6, 4.6), "helper2": V2(-1.8, 3.6),
            "mega": V2(-0.2, 5.0), "hall": V2(-3.68, -4.56), "server": V2(3.74, -5.75),
            "runner": V2(-0.4, -5.4)
        ]
        /// Frontier projects rotate through these open spots.
        static let frontierPads = [V2(0.6, 4.6), V2(-2.2, -2.4), V2(-3.0, -3.4),
                                   V2(-1.8, 3.6), V2(2.2, 3.4), V2(-1.4, -4.6)]

        static func queueSlot(_ i: Int) -> V2 {
            // Fold the queue inside the dining yard. Even at capacity the
            // road to the north gate and the path around the fire stay open.
            let column = i / 6
            let row = column.isMultiple(of: 2) ? i % 6 : 5 - i % 6
            return V2(counter.x + Float(column) * 1.34, counter.y + 1.25 + 1.18 * Float(row))
        }

        /// The middle of a building whose front stands on `front` and whose
        /// body runs `depth` metres behind it.
        static func body(_ front: V2, _ yaw: Float, _ depth: Float) -> V2 {
            front - V2(sin(yaw), cos(yaw)) * (depth / 2)
        }
    }

    // MARK: - State

    let navigation = CampNavigation()
    var journey: RKJourney?
    private var structures: [String: CampSolid] = [:]
    private var lastInventory: CampInventory?
    var fish = 0 { didSet { if fish != oldValue { dirty = true } } }
    private var nextCatch: Float = 0
    private var serveAt: Float = 0
    var haptics: Bool { !UserDefaults.standard.bool(forKey: "reimagine.muteHaptics") }

    let stage: RKStage
    let camp: RKCamp
    let eco: Economy
    let hud = GameHUDModel()
    let commerce = CampCommerce()
    var stationVisit = StationVisit()
    let yard = Yard()
    let dogTeam = TrailDogTeam()
    let harvestFX = HarvestFX()
    lazy var rewards = RKRewards(game: self)
    /// Playtest log and one-time tips for the camp's first minutes.
    lazy var session = FirstSession(startingStep: eco.step)
    /// Lines waiting for the one on screen (see `sayNext`).
    var queuedLines: [(name: String, line: String, hold: Float)] = []
    /// Debug: keep the look chosen on the command line.
    var fixedLook = false
    /// Debug: play by itself, to soak-test the loop.
    var bot = false
    /// Debug: `-bot power` plays the engaged player and taps every Power chop.
    var botPower = false
    /// Debug: the bot is walking to a build or a cash pile.
    var botErrand = false
    var botErrandAt: Float = -100
    /// Debug: keep the camera where the launch arguments put it instead of
    /// letting it follow the Chief (the tests that tap fixed screen points).
    var staticCamera = false

    private(set) var actors: [RKActor] = []
    private(set) var trees: [Tree] = []
    var bears: [RKBear] = []
    weak var trackingBear: RKBear?
    var jacks: [RKActor] = []
    var customers: [Customer] = []
    /// Everyone heading for or standing in the counter queue, head first.
    var line: [Customer] = []
    private(set) var hunter: RKActor?
    private(set) var runner: RKActor?
    var runnerLoad = 0
    var chiefMeals = 0
    var chopping: Tree?
    var selling = false
    var waitingForPines = false
    var powerPending = false
    private var gateClosing = false
    private(set) var huntUnlocked = false
    private var wasOutside = false
    private var clashTime: Float = -1
    var finishingBlow: (point: V2, until: Float)?
    private var sparks: [(node: Entity, born: Float)] = []
    private var routePin: Entity?
    private var routeTime: Float = 0
    private var sela: RKActor?
    private(set) var chief: RKActor!
    private(set) var maren: RKActor!

    var planks = 0 { didSet { if planks != oldValue { changed() } } }
    var meat = 0 { didSet { if meat != oldValue { changed() } } }
    var larder = 0 { didSet { if larder != oldValue { dirty = true } } }
    var oven = 0 { didSet { if oven != oldValue { dirty = true; refreshStock() } } }
    var counterMeals = 0 { didSet { if counterMeals != oldValue { dirty = true; refreshStock() } } }
    var swipeDamage: Int { (eco.playerMaxHealth + 2) / 3 }
    var healAfter: Float = 0
    var health = 0 { didSet { if health != oldValue { dirty = true } } }

    var clock: Float = 0
    private var hudAt: Float = 0
    private var tagAt: Float = 0
    private var dirty = true
    private var lookName = ""
    var counterOpen = false
    private var marenServing = false
    var cooking = false
    /// Sela at the stove (after Hire Cook). Separate from the Chief's `cooking`.
    var staffCooking = false
    private var nextSpawn: Float = 0
    private var nextHunt: Float = 0
    private var sayToken = 0
    /// True while the player's thumb is steering the Chief.
    var driving = false
    /// The follow camera's first frame snaps to the Chief instead of easing to
    /// him, so the camp does not open with the lens sliding across it.
    private var cameraPlaced = false
    /// Where each popup on screen belongs in the world.
    private var popupWorld: [UUID: V3] = [:]
    private var stockNodes: [String: Entity] = [:]
    private var slots: [String: (id: String, entity: Entity)] = [:]
    private var popping: [(entity: Entity, t: Float, scale: Float)] = []
    private var fireLight: Entity?
    private var fireEmitter: Entity?

    private struct Alarm { let at: Float; let owner: RKActor?; let token: Int; let body: () -> Void }
    private struct Ticker {
        var next: Float
        let every: Float
        let owner: RKActor?
        let token: Int
        let body: () -> Void
        let until: () -> Bool
        let done: (() -> Void)?
    }
    private var alarms: [Alarm] = []
    private var tickers: [UUID: Ticker] = [:]

    init(stage: RKStage, camp: RKCamp) {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-testCamp") {
            let suite = "camera.whiteout3dtest.fixture"
            let defaults = UserDefaults(suiteName: suite)!
            if !RKGameViewController.restarting && args.contains("-newCamp") {
                defaults.removePersistentDomain(forName: suite)
                if let i = args.firstIndex(of: "-stage"), i + 1 < args.count,
                   let value = Int(args[i + 1]), (0...60).contains(value) {
                    defaults.set(min(value, 10), forKey: "arcade.step")
                    defaults.set(max(0, value - 10), forKey: "arcade.frontierStep")
                    defaults.set(3, forKey: "arcade.frontierScheduleVersion")
                    defaults.set(6, forKey: "arcade.regionalScheduleStart")
                    defaults.set(15, forKey: "arcade.serviceScheduleStart")
                    if args.contains("-away8h") {
                        defaults.set(Date().addingTimeInterval(-8 * 3600), forKey: "arcade.lastActive")
                    }
                }
            }
            eco = Economy(defaults: defaults)
            if !RKGameViewController.restarting && args.contains("-newCamp") && args.contains("-hornUsed") {
                eco.debugSpendFreeHorn()
            }
            if !RKGameViewController.restarting && args.contains("-newCamp") && args.contains("-packedCamp") {
                eco.campInventory = CampInventory(planks: 5, meat: 3, larder: 9, oven: 0, counter: 0, fish: 0, health: eco.playerMaxHealth)
            }
        } else {
            eco = .shared
        }
        #else
        eco = .shared
        #endif
        self.stage = stage
        self.camp = camp
        health = eco.playerMaxHealth
    }

    /// The 2D game's speeds are in points per second; the camp is about
    /// 48 points to the metre.
    func metres(_ points: CGFloat) -> Float { Float(points) / 48 }

    // MARK: - Start

    @discardableResult
    func makeActor(_ id: String, at p: V2, facing: V2? = nil, speed: Float) -> RKActor? {
        guard let a = RKActor(id, at: p, facing: facing, speed: speed, height: camp.walkingHeight, navigation: navigation) else { return nil }
        camp.root.addChild(a.rig.root)
        actors.append(a)
        a.play("idle")
        return a
    }

    func start() {
        session.watch(hud)
        hud.onLog = { [weak self] event in self?.session.mark(event) }
        hud.onReminder = { [weak self] wanted in self?.chooseReminder(wanted) }
        connectVillage()
        chief = makeActor("chr_chief", at: V2(-2.0, 2.12), facing: Site.fire, speed: metres(eco.chiefSpeed))
        maren = makeActor("chr_server", at: V2(1.9, 2.3), facing: Site.fire, speed: 2.3)
        guard chief != nil, maren != nil else {
            hud.objective = "The camp art did not load."
            return
        }
        for (id, p) in [("chr_villager_a", V2(3.5, -0.9)), ("chr_villager_b", V2(-3.6, 0.4))] {
            if let a = makeActor(id, at: p, facing: Site.fire, speed: metres(eco.villagerWalkSpeed)) {
                customers.append(Customer(actor: a, state: .camp))
            }
        }
        // A small gold ring keeps the Chief identifiable among the workers.
        if let ring = try? RKMesh.resource(Gen.torus(ring: 0.55, pipe: 0.038)) {
            let marker = ModelEntity(mesh: ring, materials: [RKMat.unlit(tint: UIColor(hex: 0xFFCB4A))])
            marker.position.y = 0.065
            marker.components.set(DynamicLightShadowComponent(castsShadow: false))
            chief.rig.root.addChild(marker)
        }
        yard.build(self)
        buildWoodlot()
        if let saved = eco.campInventory {
            planks = min(max(0, saved.planks), packLimit)
            meat = min(max(0, saved.meat), packLimit - planks)
            larder = max(0, saved.larder) + max(0, saved.meat - meat)
            oven = min(eco.cookedPileCapacity, max(0, saved.oven))
            counterMeals = min(eco.counterCapacity, max(0, saved.counter))
            fish = min(eco.counterCapacity - counterMeals, max(0, saved.fish))
            health = min(eco.playerMaxHealth, max(1, saved.health))
            updateLoad()
        }
        startCommerce()
        syncWorld(animated: false)
        refreshPad()

        hud.onYard = { [weak self] site in self?.routeYard(site) }
        hud.onYardUse = { [weak self] site in self?.useSite(site) }
        hud.onRide = { [weak self] in
            guard let self else { return }
            self.yard.toggleRide(self)
        }
        hud.onCamp = { [weak self] in self?.orderGo(Site.fireStand) }
        hud.onSellPack = { [weak self] in MainActor.assumeIsolated { self?.sellFromPack() } }
        hud.onStash = { [weak self] in MainActor.assumeIsolated { self?.storeFromPack() } }
        hud.onWork = { [weak self] work in MainActor.assumeIsolated { self?.performWork(work) } }
        hud.musicOn = RKSound.shared.music
        hud.onMusic = { on in MainActor.assumeIsolated { RKSound.shared.music = on } }
        hud.soundOn = RKSound.shared.enabled
        hud.onSound = { on in MainActor.assumeIsolated { RKSound.shared.enabled = on } }
        hud.onTap = { [weak self] p in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.tap(at: p, size: self.stage.view.bounds.size)
            }
        }

        let away = eco.claimOfflineLumberCash()
        if eco.step == 0, eco.money == 0, eco.paidIntoCurrentPad == 0 {
            say("Maren", "Stand by a pine to chop. Take your planks to the market.", hold: 6)
        } else if away > 0 {
            say("Maren", "While you were away, the lumberjacks earned \(money(away)).")
        } else {
            say("Maren", "Welcome back, Chief. The camp is as you left it.", hold: 5)
        }

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-auditRoutes") {
            auditRoutes()
        }
        #endif
        every(0.5) { [weak self] in self?.halfSecond() } until: { false }
        refreshHud()
    }

    /// Meals in transit have already left the oven. Settle their reserved
    /// counter slots on reload so a suspended delivery cannot duplicate food.
    var inventorySnapshot: CampInventory {
        CampInventory(planks: planks, meat: meat, larder: larder, oven: oven,
                      counter: counterMeals + runnerLoad + chiefMeals, fish: fish, health: health)
    }

    func saveInventory() {
        let state = inventorySnapshot
        if lastInventory != state {
            eco.campInventory = state
            lastInventory = state
        }
    }

    func suspend() {
        RKSound.shared.suspend()
        if driving { chief?.play("idle"); driving = false }
        hud.stick.end()
        saveInventory()
        session.exit(step: eco.step)
        eco.markCampInactive()
        scheduleMillReminder()
    }

    func resume() {
        if !rewards.presentingAd { RKSound.shared.resume(onTrail: onTrail) }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.millReminderID])
        center.removeDeliveredNotifications(withIdentifiers: [Self.millReminderID])
        let cash = eco.claimOfflineLumberCash()
        if cash > 0 {
            // Lead with what the time away bought.
            var line = "The mill earned \(money(cash)) while you were away."
            if let s = eco.currentStep, let need = eco.nextBuildShortfall, !onTrail {
                line += need == 0 ? " That pays for \(buildNoun(s))!" : " \(money(need)) more for \(buildNoun(s))."
            }
            say("Maren", line, hold: 9)
        }
        refreshHud()
    }

    // MARK: - Oren's forecast and reminder

    static let millReminderID = "frostwood.mill"

    /// The current build as a noun, for Oren's forecasts.
    func buildNoun(_ s: BuildStep) -> String {
        switch s.key {
        case "fire": return "the fire pit"
        case "hunt": return "the hunting gate"
        case "serve": return "the cookhouse"
        case "helper1", "helper2": return "a new lumberjack"
        case "expand": return "the camp expansion"
        case "mega": return "the bigger pack"
        case "hall": return "the Grand Cabin"
        default: return s.title.capitalized
        }
    }

    /// What Oren's mill buys while the player is away: words for the mill
    /// panel and the minutes until the current build is paid for.
    func millForecast() -> (text: String, minutes: Double?)? {
        guard eco.isBuilt("helper1"), !onTrail, let s = eco.currentStep, let need = eco.nextBuildShortfall else { return nil }
        let noun = buildNoun(s)
        if need == 0 { return ("You can already afford \(noun).", 0) }
        guard let minutes = eco.awayMinutes(toEarn: need) else {
            let hours = eco.campRewardsStatus().offlineCapHours
            return ("A full \(hours)-hour shift brings \(money(eco.fullShiftEarnings)) toward \(noun).", nil)
        }
        let span: String
        if minutes < 45 { span = "\(max(5, Int((minutes / 5).rounded()) * 5)) minutes" }
        else {
            let hours = Int((minutes / 60).rounded())
            span = hours == 1 ? "an hour" : "\(hours) hours"
        }
        return ("In about \(span) away, Oren’s mill pays for \(noun).", minutes)
    }

    /// Asked once, after the first sled with Oren hired.
    func offerReminder() {
        guard eco.reminderChoice == nil, eco.isBuilt("helper1"), eco.campRewardsStatus().sledClaimed else { return }
        hud.askReminder = true
    }

    private func chooseReminder(_ wanted: Bool) {
        hud.askReminder = false
        eco.setReminderChoice(wanted)
        session.mark(wanted ? "reminder.on" : "reminder.off")
        guard wanted else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        say("Oren", "Deal. I’ll send word when the mill has paid for your next build.")
    }

    /// One local notification per trip away, replaced on every exit.
    private func scheduleMillReminder() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.millReminderID])
        guard eco.reminderChoice == true, let s = eco.currentStep else { return }
        let content = UNMutableNotificationContent()
        content.title = "Frostwood"
        content.sound = .default
        // A build under way is the one reason to come back.
        if let ready = eco.buildReadyAt, ready.timeIntervalSinceNow > 30 {
            let noun = buildNoun(s)
            content.body = "\(noun.prefix(1).capitalized + noun.dropFirst()) is finished. Come and see it!"
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: ready.timeIntervalSinceNow, repeats: false)
            center.add(UNNotificationRequest(identifier: Self.millReminderID, content: content, trigger: trigger))
            return
        }
        guard let need = eco.nextBuildShortfall, need > 0, let forecast = millForecast() else { return }
        let delay: TimeInterval
        if let minutes = forecast.minutes {
            content.body = "Oren’s mill has paid for \(buildNoun(s)). Come build it!"
            delay = max(10 * 60, minutes * 60 + 60)
        } else {
            content.body = "Oren’s shift is over. \(money(eco.fullShiftEarnings)) is waiting at the mill."
            delay = TimeInterval(eco.campRewardsStatus().offlineCapHours * 3_600)
        }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        center.add(UNNotificationRequest(identifier: Self.millReminderID, content: content, trigger: trigger))
    }

    private func buildWoodlot() {
        for (i, p) in Site.woodlot.enumerated() { addPine(p, index: i, grown: true) }
    }

    /// A pine that isn't grown yet sprouts through the regrow animation.
    private func addPine(_ p: V2, index i: Int, grown: Bool) {
        let toCamp = simd_normalize(V2(0, 3) - p)
        let t = Tree(pos: p, stand: p + toCamp * 1.25, yaw: Float(i) * 2.1 + 0.4, scale: i == 0 ? 0.97 : 0.85)
        if grown {
            t.entity = camp.place(RKKit.pine(variant: 0, harvestable: true), p.x, p.y, yaw: t.yaw, scale: t.scale, sink: 0.06)
            if let entity = t.entity { t.canopy = CampSolid(entity) }
        } else {
            t.alive = false
        }
        trees.append(t)
    }

    #if DEBUG
    private let checkSteering = ProcessInfo.processInfo.arguments.contains("-checkSteering")
    private var invalidSteps = 0

    /// Exercise actual post-placement model bounds, including the current tiers.
    private func auditRoutes() {
        var stations = [Site.fireStand, Site.cookStand, Site.serveStand, Site.counterSide,
                        Site.hunterStand, Site.runnerRest, Site.selaStand, Site.spawn, Site.exit]
        stations += Site.stallStands + Site.jackStands + trees.map(\.stand)
        stations += (0..<eco.queueCapacity).map(Site.queueSlot)
        if let journey { stations += RKJourney.Stop.allCases.map(journey.stand) }
        var issues: [String] = []
        for point in stations {
            guard let path = navigation.path(from: chief.pos, to: point), let last = path.last else {
                issues.append("unreachable \(point)")
                continue
            }
            if simd_distance(point, last) > 0.01 { issues.append("blocked \(point) -> \(last)") }
            var prior = chief.pos
            for destination in path {
                if !navigation.clear(prior, destination) || !navigation.free(destination) {
                    issues.append("unsafe \(prior) -> \(destination)")
                }
                prior = destination
            }
        }
        // Audit the exact placed gate, including its posts and both rails.
        let gate = RKCamp.huntGate
        for other in [V2(0, -24.8), V2(-4, -24), V2(4, -24)] {
            for (a,b) in [(Site.cookStand, other), (other, Site.fireStand)] {
                var prior = a
                let path = navigation.path(from: a, to: b)
                if (path != nil) != huntUnlocked { issues.append("gate reachability \(a) -> \(b)") }
                var crossings = 0
                for q in path ?? [] {
                    if (prior.y < gate.y) != (q.y < gate.y) {
                        let cut = prior + (q - prior) * ((gate.y - prior.y) / (q.y - prior.y))
                        if abs(cut.x) > 1.21 { issues.append("gate bypass at \(cut)") }
                        crossings += 1
                    }
                    prior = q
                }
                if huntUnlocked && crossings != 1 { issues.append("wrong crossing count \(crossings)") }
            }
        }
        let report = ["\(stations.count) stations, \(issues.count) issues"] + issues
        try? report.joined(separator: "\n").write(to: URL.documentsDirectory.appending(path: "routes.txt"),
                                              atomically: true, encoding: .utf8)
        hud.lastPowerChop = report[0]
        say("Routes", report[0], hold: 20)
    }
    #endif

    // MARK: - Frame

    func update(_ dt: TimeInterval) {
        // The simulation pauses in sheets, but the sled and horn keep wall time.
        rewards.tick()
        session.tick(dt)
        guard !rewards.presentingAd else { return }
        // The camp keeps real time even when the device draws slowly: a long
        // frame is simulated in short steps instead of being cut short.
        // Freeze the quoted sale and combat timer while reading a sheet.
        guard let chief, maren != nil, hud.sheet == nil, !hud.showValley else { return }
        let village = hud.village
        let previousPosition = chief.pos
        chief.speed = metres(eco.chiefSpeed) * village.dogs.speedMultiplier * yard.speed * (eco.retirements > 0 && eco.trailblazer ? 1.15 : 1)
        var left = Float(min(max(dt, 0), 0.5))
        while left > 0.0001 {
            let d = min(left, 1.0 / 30.0)
            step(d)
            left -= d
        }
        if let hearth = slots["furnace"]?.entity, fireLight != nil {
            RKKit.animateHearth(hearth, time: clock)
        }
        let fight = bears.first { $0.state == .fighting && $0.fighter === chief }
        let guardPos = journey.flatMap { j in j.dueling.map { j.target($0) } }
        let opponent = fight?.actor.pos ?? guardPos
        if let shot = finishingBlow, shot.until <= clock || driving { finishingBlow = nil }
        updateCamera(dt, opponent: finishingBlow?.point ?? opponent)
        let other = opponent.flatMap { simd_distance(chief.pos, $0) < 5 ? $0 : nil }.map { V3($0.x, camp.height($0.x, $0.y) + 0.89, $0.y) }
        if let other, simd_distance(chief.rig.root.position, other) < 5 {
            if clock - clashTime >= 1 / 30, let point = project(other + V3(0, 1.16, 0), size: viewSize) {
                clashTime = clock
                let health: Float
                let charge: Float?
                if let fight {
                    health = Float(fight.hp) / Float(max(eco.bearMaxHealth, 1))
                    charge = fight.windingUp ? (clock - fight.warningStarted) / fight.warningDuration : nil
                } else {
                    health = Float(journey?.guardHP ?? 0) / Float(max(eco.expeditionGuardMaxHealth, 1))
                    charge = journey?.guardWarning?.progress
                }
                hud.clash = .init(point: point, health: clampf(health, 0, 1), charge: charge.map { clampf($0, 0, 1) },
                                  teach: fight?.teaching == true && fight?.windingUp == true)
            }
        } else if hud.clash != nil { hud.clash = nil }
        let chest = chief.rig.root.position + V3(0, 0.92, 0)
        let lens = stage.camera.position
        let elapsed = Float(min(max(dt, 0), 0.2))
        let travelled = simd_distance(previousPosition, chief.pos)
        if travelled < 5 {
            village.walked += travelled
            if village.walked >= 1 {
                let metres = Int(village.walked)
                village.walked -= Float(metres)
                village.board.record(.steps, metres)
            }
        }
        updateCommerce()
        updateConstruction()
        yard.tick(self, dt: elapsed)
        workWhereStanding()
        dogTeam.update(dogs: village.dogs, parent: camp.root, chief: chief.pos, dt: elapsed, height: camp.height)
        harvestFX.tick(elapsed, chief: chief.pos, camp: camp)
        let chiefDistance = simd_distance(chief.pos, RKCamp.huntGate)
        let hunterDistance = hunter.map { simd_distance($0.pos, RKCamp.huntGate) } ?? Float.infinity
        camp.huntingGate?.update(unlocked: huntUnlocked, distance: min(chiefDistance, hunterDistance), dt: elapsed)
        camp.huntingGate?.revealChief(at: chest, camera: lens, dt: elapsed)
        let outside = Site.inHuntingGrounds(chief.pos)
        if outside != wasOutside {
            wasOutside = outside
            RKSound.shared.play(.gate, volume: 0.38, gap: 2)
        }
        for a in actors where a.rig.root.isEnabled { a.updateCargo(elapsed, camera: stage.viewYaw) }
        for tree in trees where tree.ready { tree.canopy?.revealChief(at: chest, camera: lens, dt: elapsed, forceVisible: tree === chopping) }
        for solid in camp.solids { solid.revealChief(at: chest, camera: lens, dt: elapsed, opponent: other) }
        for solid in structures.values { solid.revealChief(at: chest, camera: lens, dt: elapsed, opponent: other) }
        if let emitter = fireEmitter, let hearth = structures["furnace"] {
            let visible = hearth.opacity > 0.25
            if emitter.isEnabled != visible { emitter.isEnabled = visible }
        }
        journey?.revealChief(at: chest, camera: lens, dt: elapsed, opponent: other)
        updateTrailEffects(elapsed)
        rewards.scenery.update(time: clock, reducedMotion: UIAccessibility.isReduceMotionEnabled)
        refreshPopups()
        if dirty || clock - hudAt >= 0.25 { refreshHud() }
        if clock - tagAt >= 0.05 { refreshPineHint(); refreshYard() }
    }

    /// Lead the Chief as in the 2D camp. The stage blends this wide view
    /// into a closer shot for a gesture or a fight.
    private func updateCamera(_ dt: TimeInterval, opponent: V2?) {
        guard !staticCamera, chief != nil else { return }
        let v = hud.stick.vector
        let lead = metres(60), above = metres(40)
        // Hold the work area in frame during short trips. Beyond the clearing,
        // follow fully so that the timberline and counter remain reachable.
        let x = chief.pos.x + Float(v.dx) * lead
        let z = chief.pos.y + Float(v.dy) * lead - above
        // On the pass, ease toward the next stretch of trail so the next
        // cache and dodge prompts remain above the bottom controls.
        let travel = smoothstep(11, 20, chief.pos.y)
        let campZ = mixf(z - clampf(z + 1.05, -2.6, 5.4) * 0.72, z - 1.1, smoothstep(7, 15, -z))
        var want = V3(mixf(0.52 + x - clampf(x, -2.3, 2.3) * 0.83, x * 0.52, travel),
                      stage.lookTarget.y,
                      mixf(campZ, clampf(z + 1.6, 19, 27.5), travel))
        let east = max(smoothstep(7,14,chief.pos.x), smoothstep(21,32,-chief.pos.y))
        want.x = mixf(want.x, x, east)
        want.z = mixf(want.z, z, east)
        let now = stage.lookTarget
        let f = cameraPlaced ? Float(1 - exp(-dt * 6)) : 1
        cameraPlaced = true
        stage.lookAt(V3(now.x + (want.x - now.x) * f, now.y, now.z + (want.z - now.z) * f),
                     hero: chief.pos, opponent: opponent, tree: chopping?.pos, cargo: planks + meat + chiefMeals, dt: dt)
    }

    /// Show the final walkable spot, including taps on a roof or fence.
    func markDestination(_ requested: V2) {
        let at = navigation.outside(requested, radius: 0.48)
        if routePin == nil, let mesh = try? RKMesh.resource(Gen.torus(ring: 0.42, pipe: 0.041)) {
            let pin = ModelEntity(mesh: mesh, materials: [RKMat.unlit(tint: UIColor(hex: 0x008774))])
            pin.components.set(DynamicLightShadowComponent(castsShadow: false))
            camp.root.addChild(pin)
            routePin = pin
        }
        routeTime = 0
        routePin?.position = V3(at.x, camp.height(at.x, at.y) + 0.09, at.y)
        routePin?.isEnabled = true
    }

    func clearDestination() { routePin?.isEnabled = false }

    /// A brief radial spray at contact, anchored in the scene so the camera
    /// can move through it. Share one mesh across every shard and encounter.
    private lazy var shard = ModelEntity(mesh: .generateBox(size: 1),
                                         materials: [RKMat.unlit(tint: UIColor(hex: 0xFFDC79))])

    func impact(at p: V2) {
        let burst = Entity()
        burst.position = V3(p.x, camp.height(p.x, p.y) + 1.23, p.y)
        for i in 0..<9 {
            let ray = shard.clone(recursive: false)
            ray.orientation = simd_quatf(angle: Float(i) * 2.4, axis: V3(0, 1, 0)) *
                simd_quatf(angle: Float(i % 4) * 0.48 + 0.53, axis: V3(1, 0, 0))
            ray.components.set(DynamicLightShadowComponent(castsShadow: false))
            burst.addChild(ray)
        }
        camp.root.addChild(burst)
        sparks.append((burst, clock))
    }

    private func updateTrailEffects(_ dt: Float) {
        sparks.removeAll { spark in
            let t = (clock - spark.born) / 0.24
            if t >= 1 { spark.node.removeFromParent(); return true }
            for ray in spark.node.children {
                ray.position = ray.orientation.act(V3(0, 0.32 + 0.79 * sqrt(t), 0))
                ray.scale = V3(0.059, 0.38, 0.059) * (1 - t)
            }
            return false
        }
        if let pin = routePin, pin.isEnabled {
            routeTime += dt
            pin.scale = V3(repeating: 1 + 0.12 * sin(7 * routeTime))
            if !chief.moving { clearDestination() }
        }
    }

    /// The camera follows the Chief, so a popup's screen point is not fixed:
    /// it is re-projected every frame to stay over the thing it belongs to.
    private func refreshPopups() {
        guard !hud.popups.isEmpty else { return }
        for i in hud.popups.indices {
            guard let w = popupWorld[hud.popups[i].id], let s = project(w, size: viewSize) else { continue }
            hud.popups[i].point = s
        }
    }

    private func step(_ d: Float) {
        clock += d
        driveChief(d)
        runSchedule()
        for a in actors where a.rig.root.isEnabled { a.update(d) }
        if chief.rig.footfall { RKSound.shared.play(.step, volume: 0.13, gap: 0.15) }
        #if DEBUG
        if checkSteering, !navigation.free(chief.pos) { invalidSteps += 1 }
        #endif
        journey?.update(d)
        if marenServing, !maren.moving, clock >= serveAt {
            serveAt = clock + Float(eco.serviceInterval) / Float(max(1, eco.automaticServerCount))
            if serveHead() {
                maren.play("serve")
                after(0.35, owner: maren, token: maren.token) { [weak self] in self?.maren.play("idle") }
            }
        }
        for t in trees { updateTree(t, d) }
        for b in bears where b.state == .dead && clock >= b.respawnAt { revive(b) }
        for (i, c) in line.enumerated() {
            let slot = Site.queueSlot(i)
            if c.goal != slot || (c.atSlot != i && !c.actor.moving && clock >= c.retryAt) {
                c.retryAt = clock + 1
                c.goal = slot
                c.atSlot = -1
                c.actor.walk(to: slot) {
                    c.atSlot = i
                    c.actor.face(Site.counter)
                }
            }
        }
        updatePopping(d)
        updateChips(d)
    }

    private func runSchedule() {
        let due = alarms.filter { $0.at <= clock }
        alarms.removeAll { $0.at <= clock }
        for a in due where a.owner == nil || a.owner!.token == a.token { a.body() }

        for (id, t) in Array(tickers) {
            if let owner = t.owner, owner.token != t.token { tickers[id] = nil; continue }
            if t.until() {
                tickers[id] = nil
                t.done?()
                continue
            }
            if t.next <= clock {
                if tickers[id] != nil { tickers[id]?.next = t.next + t.every }
                t.body()
            }
        }
    }

    /// Runs `body` once after `delay` seconds. With an owner, it only runs
    /// while that actor is still on the same command.
    func after(_ delay: Float, owner: RKActor? = nil, token: Int = 0, _ body: @escaping () -> Void) {
        alarms.append(Alarm(at: clock + delay, owner: owner, token: token, body: body))
    }

    /// Runs `body` every `interval` seconds until `until` is true (or, with an
    /// owner, until that actor takes a new command), then `done`.
    @discardableResult
    func every(_ interval: Float, owner: RKActor? = nil, token: Int = 0,
               _ body: @escaping () -> Void, until: @escaping () -> Bool = { false },
               done: (() -> Void)? = nil) -> UUID {
        let id = UUID()
        tickers[id] = Ticker(next: clock + interval, every: interval, owner: owner, token: token,
                             body: body, until: until, done: done)
        return id
    }

    func isBusy(_ a: RKActor) -> Bool {
        a.moving || alarms.contains { $0.owner === a } || tickers.values.contains { $0.owner === a }
    }

    private func halfSecond() {
        updateMigration()
        if gateClosing && chief.pos.y <= 19 { rebuildNavigation() }
        let fighting = bears.contains { $0.state == .fighting && $0.fighter === chief }
        if !fighting && !onTrail {
            let byFire = eco.isBuilt("fire") && simd_distance(chief.pos, Site.fireCentre) < 3
            if byFire || (clock >= healAfter && !Site.inHuntingGrounds(chief.pos)) {
                health = min(eco.playerMaxHealth, health + (byFire ? 2 : 1))
            }
        }
        if eco.fisheryUnlocked, counterRoom > 0, clock >= nextCatch, fish < eco.counterCapacity / 2 {
            fish += 1
            hud.village.board.record(.fish, 1)
            hud.village.workshop.gather(fish: 1)
            nextCatch = clock + Float(eco.fishCatchSeconds)
        }
        if counterOpen, clock >= nextSpawn {
            nextSpawn = clock + Float(eco.villagerSpawnSeconds)
            spawnCustomer()
        }
        if let h = hunter, eco.campHunterActive, clock >= nextHunt, !isBusy(h),
           bears.contains(where: { $0.state == .roaming }) {
            nextHunt = clock + Float(eco.campHunterInterval)
            huntStep(h)
        }
        if bot, !driving { botStep() }
    }

    // MARK: - World from the save

    /// Makes the world match the economy: every building, helper and animal
    /// that the save says exists. Called at start and after each purchase.
    func syncWorld(animated: Bool) {
        let e = eco
        let lit = e.isBuilt("fire")
        setSlot("market", id: lit ? "kit:market" : "kit:logs", at: Site.stall,
                yaw: Site.stallYaw, scale: 1.12, animated: animated,
                make: { _ in lit ? RKKit.market() : RKKit.logPile(length: 1.5) })
        setSlot("furnace", id: lit ? "kit:furnace-lit" : nil, at: Site.fire, scale: Site.hearthScale, animated: animated,
                make: { _ in RKKit.furnace(lit: lit) })
        setFire(lit)
        let grand = e.isBuilt("hall")
        setSlot("hall", id: grand ? "kit:grand" : nil, at: Site.townHall,
                yaw: Site.townHallYaw, animated: animated, make: { _ in RKKit.hall(upgraded: grand) })
        setSlot("tentA", id: lit ? "kit:tent-lit" : nil, at: Site.tentA, yaw: -0.45,
                scale: 1.13, make: { _ in RKKit.tent(lit: lit) })

        let lodge = e.frontierLevel(for: .huntersLodge)
        setSlot("tentB", id: lodge == 0 && e.isBuilt("expand") ? "kit:tent" : nil, at: Site.tentB, yaw: -1.15, scale: 1.1, make: { _ in RKKit.tent() })
        setSlot("lodge", id: lodge > 0 ? "bld_hunterlodge_t\(min(lodge, 3))" : nil, at: Site.hunterLodge,
                yaw: Site.hunterLodgeYaw, scale: 1.1, animated: animated)
        let depot = e.frontierLevel(for: .supplyDepot)
        setSlot("depot", id: depot > 0 ? "bld_supplydepot_t\(min(depot, 3))" : nil, at: Site.supplyDepot,
                yaw: Site.supplyDepotYaw, animated: animated)

        let hasMill = e.isBuilt("helper1")
        setSlot("block", id: hasMill ? "prp_pine_stump" : nil, at: Site.block, scale: 1.5, animated: animated)
        setSlot("mill", id: hasMill ? "bld_lumbermill_t\(1 + min(2, e.frontierLevel(for: .lumberDepot)))" : nil,
                at: Site.mill, yaw: Site.millYaw, scale: 1.06, animated: animated)

        let serve = e.isBuilt("serve")
        setSlot("cookhouse", id: serve ? "bld_cookhouse_t\(1 + min(2, e.frontierLevel(for: .fieldKitchen)))" : nil,
                at: Site.cookhouse, scale: 1.11, animated: animated)
        let racks = e.frontierLevel(for: .secondCounter) > 0
        setSlot("counter", id: serve ? (racks ? "prp_counter_t2" : "prp_counter_t1") : nil,
                at: Site.counter, animated: animated)
        if !cooking && !staffCooking {
            setSlot("cookstation", id: serve ? "prp_cookstation_idle" : nil, at: Site.cookstation,
                    yaw: Site.cookstationYaw, animated: animated)
        }
        setSlot("oven", id: serve ? "kit:crate" : nil, at: Site.ovenCrate, yaw: 0.2, animated: animated,
                make: { _ in RKKit.crate(0.6) })
        setSlot("beacon", id: e.beaconLevel > 0 ? "bld_beacon_on" : nil, at: Site.beacon,
                yaw: -0.25, animated: animated, make: { _ in RKKit.beacon(lit: e.beaconLevel > 0) })

        // The fence line: near at first, out once the camp has expanded.
        let far = e.isBuilt("expand")
        let fence = { RKKit.fence(length: 3.2) }
        setSlot("fenceL", id: far ? "far" : "near", at: far ? V2(-6.4, 14.2) : V2(-4.2, 12.6),
                yaw: far ? 0.3 : 0.12, make: { _ in fence() })
        setSlot("fenceR", id: far ? "far" : "near", at: far ? V2(7.0, 14.6) : V2(5.0, 13.2),
                yaw: far ? -0.3 : -0.2, make: { _ in fence() })

        if e.isBuilt("expand"), trees.count == Site.woodlot.count {
            addPine(Site.expandPine, index: Site.woodlot.count, grown: !animated)
        }

        // A project changes geometry immediately, even during its reveal animation.
        syncJourney()
        rebuildNavigation()
        // A new mill or cookhouse puts its empty cash platform down at once.
        refreshTills()

        // People and animals.
        chief.speed = metres(e.chiefSpeed)
        for j in jacks { j.speed = metres(e.helperSpeed) }
        for _ in jacks.count..<max(jacks.count, min(Site.jackStands.count, e.lumberjackCount)) { addJack() }
        let wantBears = e.isBuilt("hunt") ? e.maxBears : 0
        for _ in bears.count..<max(bears.count, wantBears) { addBear() }
        if e.isBuilt("hunt"), hunter == nil {
            hunter = makeActor("chr_hunter", at: Site.hunterStand, facing: Site.bearGround, speed: 3.2)
            hunter?.tool("hunter", true)
        }
        if e.isBuilt("expand"), sela == nil {
            sela = makeActor("chr_runner", at: Site.selaStand, facing: V2(1.8, 18), speed: 3.6)
        }
        if e.isBuilt("server") {
            if !marenServing {
                marenServing = true
                maren.walk(to: Site.serveStand) { [weak self] in
                    self?.maren.face(V2(Site.counter.x, Site.counter.y + 4))
                }
            }
        } else if marenServing {
            marenServing = false
            maren.walk(to: V2(1.9, 2.3)) { [weak self] in self?.maren.face(Site.fire) }
        }
        if e.isBuilt("runner"), runner == nil, let s = sela {
            runner = s
            every(0.6) { [weak self] in
                guard let self, let r = self.runner, !r.moving else { return }
                self.runnerStep()
            } until: { false }
        }
        if serve { openCounter() }

        let look = e.beaconLevel > 0 ? "night" : e.isBuilt("runner") ? "night" : e.isBuilt("hall") ? "dusk"
            : e.isBuilt("serve") ? "day" : "dawn"
        setLook(look, animated: animated)
        refreshStock()
    }

    func rebuildNavigation() {
        gateClosing = journey == nil && (chief?.pos.y ?? 0) > 19 && abs(chief?.pos.x ?? 0) < 2
        camp.setPassOpen(journey != nil || gateClosing)
        huntUnlocked = eco.isBuilt("hunt")
        var obstacles = camp.solids.flatMap(\.obstacles)
        if !huntUnlocked {
            obstacles.append(.box(center: RKCamp.huntGate, size: V2(4, 0.26)))
        }
        obstacles += structures.keys.sorted().flatMap { structures[$0]?.obstacles ?? [] }
        obstacles += trees.map { .disk(center: $0.pos, radius: 0.24 * $0.scale) }
        obstacles += BearRange.boundaries
        obstacles += yard.obstacles
        obstacles += journeyObstacles
        if navigation.replace(obstacles) {
            let walkingToJob = chief?.moving == true
            actors.forEach { $0.replan() }
            if walkingToJob, chief?.moving == false {
                chopping = nil
                selling = false
            }
        }
    }

    func setSlot(_ slot: String, id: String?, at: V2, yaw: Float = 0, scale: Float = 1,
                         animated: Bool = false, make: ((String) -> Entity?)? = nil) {
        if let cur = slots[slot], cur.id == id { return }
        slots[slot]?.entity.removeFromParent()
        slots[slot] = nil
        structures[slot] = nil
        guard let id, let entity = make?(id) ?? RKAssets.model(id) else { return }
        camp.place(entity, at.x, at.y, yaw: yaw, scale: scale)
        slots[slot] = (id, entity)
        let radius: Float? = slot == "furnace" ? 1.80 * scale : slot == "beacon" ? 1.6 * scale : nil
        structures[slot] = CampSolid(entity, trunk: radius, id: id)
        if animated {
            pop(entity, scale: scale)
            harvestFX.assemble(at: at, camp: camp)
        }
    }

    private func setFire(_ lit: Bool) {
        guard lit != (fireLight != nil) else { return }
        fireLight?.removeFromParent()
        fireEmitter?.removeFromParent()
        fireLight = nil
        fireEmitter = nil
        guard lit else { return }
        let c = Site.fireCentre
        let y = camp.height(c.x, c.y)
        let light = Entity()
        light.position = V3(c.x, y + 2.32 * Site.hearthScale, c.y)
        light.components.set(PointLightComponent(color: UIColor(hex: 0xFF9A4A), intensity: 9000,
                                                 attenuationRadius: 13))
        camp.root.addChild(light)
        fireLight = light

        let flames = Entity()
        flames.position = V3(c.x, y + 1.58 * Site.hearthScale, c.y)
        var p = ParticleEmitterComponent()
        p.emitterShape = .sphere
        p.emitterShapeSize = SIMD3(repeating: 0.53)
        p.birthLocation = .volume
        p.birthDirection = .world
        p.emissionDirection = V3(0, 1, 0)
        p.speed = 1.6
        p.speedVariation = 0.6
        p.mainEmitter.birthRate = 18
        p.mainEmitter.lifeSpan = 1.15
        p.mainEmitter.lifeSpanVariation = 0.2
        p.mainEmitter.size = 0.105
        p.mainEmitter.sizeVariation = 0.05
        p.mainEmitter.billboardMode = .billboard
        p.mainEmitter.isLightingEnabled = false
        p.mainEmitter.blendMode = .additive
        p.mainEmitter.opacityCurve = .linearFadeOut
        p.mainEmitter.color = .evolving(start: .single(UIColor(hex: 0xFFB347)),
                                        end: .single(UIColor(hex: 0xD9341A)))
        p.mainEmitter.image = RKTex.texture(Tex.softDot(size: 64).cgImage, mipmaps: false)
        p.isEmitting = true
        flames.components.set(p)
        camp.root.addChild(flames)
        fireEmitter = flames
    }

    private func setLook(_ name: String, animated: Bool) {
        guard !fixedLook, name != lookName else { return }
        lookName = name
        let looks: [String: Look] = ["dawn": .dawn, "day": .day, "dusk": .dusk, "night": .night]
        guard var look = looks[name] else { return }
        switch hud.village.workshop.landscape {
        case .amber:
            look.sunColor = UIColor(hex: 0xFFCC86)
            look.skyHorizon = UIColor(hex: 0xFFAE6C)
            look.fogColor = UIColor(hex: 0xFFD5A8)
            look.snowRate *= 0.18
        case .glacier:
            look.sunColor = UIColor(hex: 0xC7F9FF)
            look.skyHorizon = UIColor(hex: 0x8CEDEB)
            look.wind = V3(0.65,-0.82,0.12)
            look.snowRate *= 1.8
        case .lantern:
            look.skyTop = UIColor(hex: 0x37254F)
            look.skyHorizon = UIColor(hex: 0xEA7361)
            look.sunColor = UIColor(hex: 0xFFB08D)
            look.stars = 0.8
            look.snowRate *= 0.4
        case .frostwood: break
        }
        guard animated else { stage.apply(look); return }
        hud.flash = true
        after(0.4) { [weak self] in self?.stage.apply(look) }
        after(1.2) { [weak self] in self?.hud.flash = false }
    }

    private func pop(_ entity: Entity, scale: Float) {
        entity.scale = SIMD3(repeating: 0.01)
        popping.append((entity, 0, scale))
    }

    private func updatePopping(_ dt: Float) {
        for i in popping.indices.reversed() {
            let e = popping[i].entity
            guard e.parent != nil else { popping.remove(at: i); continue }
            popping[i].t += dt / 0.5
            let t = min(popping[i].t, 1)
            let u = t - 1
            let s = 1 + 2.70158 * u * u * u + 1.70158 * u * u
            e.scale = SIMD3(repeating: popping[i].scale * max(s, 0.01))
            if t >= 1 { popping.remove(at: i) }
        }
    }

    private func refreshStock() {
        guard counterOpen else {
            stockNodes["oven"]?.removeFromParent()
            stockNodes["oven"] = nil
            stockNodes["counter"]?.removeFromParent()
            stockNodes["counter"] = nil
            return
        }
        // Ads-style displays: the crate and the counter heap up with what is
        // really waiting, a few rows high, so a full kitchen looks full.
        fill("oven", count: oven, at: Site.ovenCrate, y: 0.7, z: 0, across: 0.19, perRow: 3,
             lift: 0.15, most: 12)
        fill("counter", count: counterMeals, at: Site.counter, y: 0.99, z: -0.42, across: 0.34, perRow: 4,
             lift: 0.14, most: 12)
        if kitchenCanopy == nil {
            let canopy = CampCommerce.kitchenCanopy()
            canopy.position = V3(Site.kitchenCanopy.x, camp.height(Site.kitchenCanopy.x, Site.kitchenCanopy.y),
                                 Site.kitchenCanopy.y)
            camp.root.addChild(canopy)
            kitchenCanopy = canopy
            pop(canopy, scale: 1)
        }
    }

    private var kitchenCanopy: Entity?

    private func fill(_ key: String, count: Int, at: V2, y: Float, z: Float,
                      across: Float, perRow: Int, lift: Float, most: Int) {
        let node: Entity
        if let n = stockNodes[key] {
            node = n
            node.children.forEach { $0.removeFromParent() }
        } else {
            node = Entity()
            node.position = V3(at.x, camp.height(at.x, at.y), at.y)
            camp.root.addChild(node)
            stockNodes[key] = node
        }
        let shown = min(count, most)
        for i in 0..<shown {
            guard let e = RKAssets.model("res_meat_cooked") else { continue }
            let row = i / perRow, col = i % perRow
            // Each row is one shorter at most, so the heap reads as a pyramid.
            let inRow = min(perRow, shown - row * perRow)
            e.position = V3((Float(col) - Float(inRow - 1) / 2) * across, y + Float(row) * lift, z)
            e.orientation = simd_quatf(angle: Float(i % 3) * 0.7, axis: V3(0, 1, 0))
            e.scale = SIMD3(repeating: 0.85)
            node.addChild(e)
        }
    }

    // Small chips fly away from the trunk on the frame of impact.
    private struct Chip {
        var model: ModelEntity
        var velocity: V3
        var age: Float = 0
    }
    private var chips: [Chip] = []
    private lazy var splinter = MeshResource.generateBox(size: V3(0.14, 0.05, 0.065))

    func scatterChips(at t: Tree, power: Bool) {
        let dir = simd_normalize(t.stand - t.pos)
        scatterChips(at: t.pos, toward: t.stand, count: power ? 13 : 5, height: 0.62)
        if t.notch == nil {
            let notch = ModelEntity(mesh: .generateBox(size: V3(0.21, 0.064, 0.045)),
                                    materials: [RKMat.unlit(tint: UIColor(hex: 0xFFC468))])
            let at = t.pos + dir * t.scale * 0.18
            notch.position = V3(at.x, camp.height(at.x, at.y) + 0.62, at.y)
            notch.orientation = simd_quatf(angle: atan2(dir.x, dir.y), axis: V3(0, 1, 0))
            camp.root.addChild(notch)
            t.notch = notch
        }
        let depth = min(1, Float(t.cuts) / Float(3 * Tuning.treeHits))
        t.notch?.scale = V3(0.82 + 0.53 * depth, 0.8 + 1.65 * depth, 1)
    }

    func scatterChips(at origin: V2, toward stand: V2, count: Int, height: Float) {
        let dir = simd_normalize(stand - origin)
        let pos = origin + dir * 0.21
        for i in 0..<count {
            let a = atan2(dir.y, dir.x) + Float.random(in: -1.6...1.6)
            let v = Float.random(in: 1.2...3.2)
            let model = ModelEntity(mesh: splinter, materials: [RKMat.unlit(tint:
                UIColor(hex: i.isMultiple(of: 2) ? 0xFFC467 : 0xB86A2A))])
            model.components.set(DynamicLightShadowComponent(castsShadow: false))
            model.position = V3(pos.x, camp.height(pos.x, pos.y) + height, pos.y)
            camp.root.addChild(model)
            chips.append(Chip(model: model, velocity: V3(cos(a)*v, Float.random(in: 0.4...2.6), sin(a)*v)))
        }
    }

    private func updateChips(_ d: Float) {
        for i in chips.indices.reversed() {
            chips[i].age += d
            chips[i].velocity.y -= 12 * d
            let c = chips[i]
            c.model.position += c.velocity * d
            c.model.orientation = simd_quatf(angle: c.age * 16, axis: V3(0, 0, 1))
            c.model.scale = SIMD3(repeating: max(0, 1 - c.age * 1.5))
            if c.model.position.y < 0.08 || c.age > 0.64 {
                c.model.removeFromParent()
                chips.remove(at: i)
            }
        }
    }

    private func updateTree(_ t: Tree, _ dt: Float) {
        if !t.alive {
            if t.fall > 0, let e = t.entity {
                t.fall += dt / 0.7
                let a = min(t.fall, 1)
                let away = simd_normalize(t.pos - t.stand)
                e.orientation = simd_quatf(angle: a * a * 1.48, axis: V3(away.y, 0, -away.x))
                    * simd_quatf(angle: t.yaw, axis: V3(0, 1, 0))
                e.scale = V3(repeating: t.scale * (1 - 0.86 * smoothstep(0.75, 1, a)))
                if a >= 1 {
                    e.removeFromParent()
                    t.canopy = nil
                    t.entity = nil
                    t.fall = 0
                }
            } else if t.entity == nil, clock >= t.regrowAt {
                t.alive = true
                t.stock = 3
                t.cuts = 0
                t.grow = 0
                t.stump?.removeFromParent()
                t.stump = nil
                t.entity = camp.place(RKKit.pine(variant: 0, harvestable: true), t.pos.x, t.pos.y, yaw: t.yaw, scale: 0.02, sink: 0.06)
            }
        } else if let e = t.entity {
            if t.grow < 1 {
                t.grow = min(1, t.grow + dt / 4)
                let g = t.grow * t.grow * (3 - 2 * t.grow)
                e.scale = SIMD3(repeating: t.scale * (0.08 + 0.92 * g))
                if t.grow >= 1 && t.canopy == nil { t.canopy = CampSolid(e) }
            }
            if t.shake > 0 {
                t.shake = max(0, t.shake - dt * 3.2)
                let roll = sin(clock * 42) * t.shake * 0.05
                e.orientation = simd_quatf(angle: t.yaw, axis: V3(0, 1, 0))
                    * simd_quatf(angle: roll, axis: V3(0, 0, 1))
            }
        }
    }

    // MARK: - Walk-on construction

    func padSite(_ s: BuildStep) -> V2 {
        if let p = Site.pads[s.key] { return p }
        return Site.frontierPads[max(0, eco.frontierStep) % Site.frontierPads.count]
    }

    private func refreshPad() {
        camp.deck?.root.removeFromParent()
        camp.deck = eco.currentStep.map {
            ProjectDeck(step: $0, center: padSite($0), paid: eco.paidIntoCurrentPad, camp: camp)
        }
        commerce.arrival = nil
        commerce.installment = 0
    }

    private func refreshPineHint() {
        tagAt = clock
        if onTrail { hud.hint = nil; return }
        // Mark just the next useful target. Never put a button on a scenery tree.
        var hint: CGPoint?
        if hud.work == .chop, let t = trees.first(where: { $0.ready }) {
            hint = project(V3(t.pos.x, camp.height(t.pos.x, t.pos.y) + 4.2, t.pos.y), size: viewSize)
        }
        if hud.hint != hint { hud.hint = hint }
    }

    private func canBuild(_ s: BuildStep) -> Bool {
        if s.frontierProject == .openFrontier, eco.unlockedExpeditionChapter != nil,
           eco.currentExpeditionRun?.phase != .rewarded { return false }
        if eco.padIsPaidOff { return eco.currentPadHasAllRequirements }
        if eco.frontierTrialActive && !eco.frontierTrialProgress.isReady { return false }
        return eco.money >= s.price - eco.paidIntoCurrentPad
    }

    /// Only a stationary Chief with both feet on the timbers funds a project.
    /// Recheck position each installment, including after a camera gesture.
    private func updateConstruction() {
        guard let deck = camp.deck, let s = eco.currentStep, s.key == deck.step.key,
              !onTrail, hud.clash == nil,
              !(eco.frontierTrialActive && !eco.frontierTrialProgress.isReady),
              !(s.frontierProject == .openFrontier && journeyWork != nil) else {
            commerce.arrival = nil
            return
        }
        // A paid project still finishes if the Chief steps off during the last
        // coin's flight, or the app was closed just after the payment was saved.
        if eco.currentPadHasAllRequirements {
            // From the Grand Cabin on, a paid project rises over real time.
            if clock >= commerce.installment {
                let wasWaiting = eco.buildReadyAt != nil
                if eco.buildIsReady() { finishConstruction(s) }
                else if !wasWaiting { startedTimedBuild(s) }
            }
            return
        }
        guard !isBusy(chief), !driving, !hud.stick.active, !selling, !cooking,
              !waitingForPines, chopping == nil, trackingBear == nil, chiefMeals == 0,
              deck.standing(at: chief.pos) else {
            commerce.arrival = nil
            return
        }
        if commerce.arrival == nil { commerce.arrival = clock }
        guard clock - (commerce.arrival ?? clock) >= 0.35, clock >= commerce.installment,
              eco.money > 0, !eco.padIsPaidOff else { return }
        let paid = eco.drainTowardPad(chunk: max(1, s.price / 8))
        guard paid > 0 else { return }
        let lastCoin = HarvestFX.depositDuration + Float(min(paid, 3) - 1) * HarvestFX.coinSpacing
        commerce.installment = clock + (eco.padIsPaidOff ? lastCoin : 0.3)
        let slot = deck.slot(awayFrom: chief.pos)
        chief.face(V2(slot.x, slot.z))
        harvestFX.deposit(from: chief.rig.root.position, to: slot, count: paid, camp: camp)
        deck.update(paid: eco.paidIntoCurrentPad)
        refreshScaffold()
        refreshHud()
    }

    /// The last coin is in and the crew starts work. Say once how long it
    /// takes and that a video (or today's free rush) can hurry it.
    private func startedTimedBuild(_ s: BuildStep) {
        session.mark("buildTimer.\(s.key)")
        refreshScaffold()
        RKSound.shared.play(.delivery)
        let minutes = Int((eco.currentBuildSeconds / 60).rounded())
        let span = minutes <= 1 ? "a minute" : "\(minutes) minutes"
        if session.once("tip.buildTimer") {
            say("Maren", "Paid! The crew needs \(span) to raise \(buildNoun(s)). Tap Speed up to rush it, or come back later.", hold: 9)
        } else {
            say("Maren", "Paid. \(buildNoun(s).prefix(1).capitalized + buildNoun(s).dropFirst()) will be ready in \(span).", hold: 6)
        }
        refreshHud()
    }

    /// A video or the free rush took time off the build under way.
    func buildRushed(free: Bool) {
        session.mark(free ? "buildRush.free" : "buildRush.ad")
        RKSound.shared.play(.upgrade, volume: 0.5)
        if haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        if let deck = camp.deck { harvestFX.assemble(at: deck.center, camp: camp) }
        refreshHud()
    }

    private func finishConstruction(_ s: BuildStep) {
        eco.completeCurrentPad()
        session.mark("build.\(s.key)")
        refreshScaffold()
        hud.village.board.record(.build, 1)
        if haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        RKSound.shared.play(.upgrade)
        for c in customers where c.state == .camp {
            let villager = c.actor
            villager.play("cheer")
            after(1.05, owner: villager, token: villager.token) {
                if c.state == .camp && !villager.moving { villager.play("idle") }
            }
        }
        syncWorld(animated: true)
        refreshPad()
        if s.key == "helper2" {
            // The Workshop opens now: the offcuts the lumberjacks left are
            // already at the sawmill, so the first boards take one tap.
            let shop = hud.village.workshop
            _ = shop.deliverOffcuts(shop.offcuts)
            if shop.stock(.wood) < 3 { shop.gather(wood: 3 - shop.stock(.wood)) }
        }
        if s.key == "helper1" { offerReminder() }
        let (name, line) = story(s)
        say(name, line, hold: 7)
        if let next = reveal(s),
           next.tab.map({ !hud.village.seenTabs.contains($0) }) ?? (eco.retirements == 0) {
            after(0.5) { [weak self] in
                guard let self, !self.onTrail else { return }
                self.session.mark("reveal.\(s.key)")
                self.sayNext(next.who, next.line, hold: 8)
            }
        }
        refreshHud()
    }

    /// A second line after a build that points at what it just opened: a tab
    /// the player hasn't opened yet, or a new verb before the first retirement.
    private func reveal(_ s: BuildStep) -> (who: String, line: String, tab: String?)? {
        switch s.key {
        case "fire": return ("Maren", "I pinned our first jobs on the camp board. Tap the map button at the top.", "Requests")
        case "serve": return ("Maren", "Cook meat at the stove, then carry the meals to the counter.", nil)
        case "expand": return ("Sela", "My map shows a pup stranded past the ridge. Open the village and tap Dogs.", "Dogs")
        case "helper2": return ("Maren", "Their offcuts are stacked in the Workshop. Turn them into boards for the pier.", "Workshop")
        case "hall": return ("Maren", "Meals sell for double in the Grand Cabin. Keep the stove busy.", nil)
        default: return nil
        }
    }

    private func story(_ s: BuildStep) -> (String, String) {
        switch s.key {
        case "fire": return ("Sela", "Someone saw our fire. My sled will be back in 20 minutes.")
        case "hunt": return ("Tuk", "Bears follow the forest trails to our gate. Walk out and meet one. Tap Dodge when it rears up.")
        case "serve": return ("Maren", "A cookhouse. Hunt, cook, and the trail will bring the hungry.")
        case "helper1": return ("Oren", "I'll work the mill while you're away. Up to 8 hours a shift.")
        case "expand": return ("Tuk", "More ground, more bears. I'll hunt the second one and bring its meat to your stove.")
        case "helper2": return ("Maren", "Two on the saws. The pile grows on its own now.")
        case "mega": return ("Maren", "Bigger packs for the whole crew. The lumberjacks carry 8 planks a trip, and your axe is sharper.")
        case "hall": return ("Maren", "The Grand Cabin. Now it looks like a camp that means to stay.")
        case "server": return ("Maren", "I'll take the counter. You keep the fire and the hunt.")
        case "runner": return ("Sela", "I'll take the stove. I cook what Tuk and you bring in, and carry it to the counter.")
        default:
            guard let p = s.frontierProject else { return ("Maren", "The camp grows.") }
            if p == .auroraBeacon { return ("Tuk", "The storm never put them out. Someone did.") }
            if p == .openFrontier { return ("Sela", "New land, Chief. The next beacon is dark.") }
            return ("Maren", "\(p.title.capitalized). \(p.benefit)")
        }
    }

    // MARK: - Words and numbers on screen

    func say(_ name: String, _ line: String, hold: Float = 7) {
        sayToken += 1
        let tk = sayToken
        hud.dialogue = .init(name: name, line: line)
        after(hold) { [weak self] in
            guard let self, self.sayToken == tk else { return }
            self.hud.dialogue = nil
            if self.onTrail { self.queuedLines.removeAll() }
            if let next = self.queuedLines.first {
                self.queuedLines.removeFirst()
                self.say(next.name, next.line, hold: next.hold)
            }
        }
    }

    /// Waits for the current line instead of replacing it, so a build's
    /// story, its reveal and an unlock announced at the same moment all show.
    func sayNext(_ name: String, _ line: String, hold: Float = 7) {
        if hud.dialogue == nil { say(name, line, hold: hold); return }
        guard queuedLines.count < 3, !queuedLines.contains(where: { $0.line == line }) else { return }
        queuedLines.append((name, line, hold))
    }

    func money(_ v: Int) -> String { "$" + v.formatted(.number) }

    private func changed() {
        dirty = true
        updateLoad()
    }

    func updateLoad() {
        guard chief != nil else { return }
        chief.cargo.set(wood: planks, raw: meat, cooked: chiefMeals)
    }

    func popup(_ text: String, at p: V2, lift: Float, gain: Bool = true) {
        let clearStack = simd_distance(p, chief.pos) < 0.9 && planks + meat + chiefMeals > 0
        let w = V3(p.x, camp.height(p.x, p.y) + (clearStack ? max(4.18, lift) : lift), p.y)
        guard let s = project(w, size: stage.view.bounds.size) else { return }
        let pop = GameHUDModel.Popup(text: text, point: s, gain: gain)
        popupWorld[pop.id] = w
        hud.popups.append(pop)
        after(1.1) { [weak self] in
            self?.popupWorld[pop.id] = nil
            self?.hud.popups.removeAll { $0.id == pop.id }
        }
    }

    private func put(_ field: inout String, _ value: String) {
        if field != value { field = value }
    }

    func refreshHud() {
        let village = hud.village
        village.decorate(camp)
        let unlocks = campUnlocks
        if !village.tracksSeenTabs {
            // A camp from before tabs were tracked has already seen what it has.
            let open = eco.step == 0 ? [] : Village.tabs.filter { unlocks.contains($0.unlock) }.map(\.name)
            village.startTrackingTabs(alreadySeen: open)
        }
        if hud.unlocks != unlocks { hud.unlocks = unlocks }
        let ready = unlocks.contains("requests") ? village.board.readyCount : 0
        let fresh = village.hasUnseenTab(in: unlocks)
        let badgeText = !unlocks.contains("village") ? "" : ready > 0 ? String(ready) : (fresh ? "!" : "")
        if hud.villageBadge != badgeText { hud.villageBadge = badgeText }
        dirty = false
        hudAt = clock
        #if DEBUG
        if checkSteering, let chief {
            put(&hud.lastPowerChop, "\(chief.pos.x),\(chief.pos.y),\(invalidSteps)")
        }
        #endif
        let e = eco
        let legacy = CampLegacy(runs: e.retirements, bonus: e.incomeBonusPercent, unlocked: e.canRetire,
            available: e.canRetire && !onTrail && !rewards.presentingAd && !bears.contains { $0.fighter === chief },
            trailblazer: e.trailblazer)
        if hud.legacy != legacy { hud.legacy = legacy }
        if hud.balance != e.wallet { hud.balance = e.wallet }
        put(&hud.chapter, e.step < Tuning.steps.count
            ? "\(hud.village.workshop.landscape.name) · \(e.step)/\(Tuning.steps.count)"
            : "\(e.regionTitle) · \(e.frontierProjectNumber)/\(e.frontierProjectCount)")
        if !onTrail { put(&hud.objective, objectiveText()) }
        let forecast = millForecast()?.text
        if hud.millForecast != forecast { hud.millForecast = forecast }
        let work = suggestedWork()
        if hud.work != work { hud.work = work }
        if work == .power { teachPowerChop() }
        let options = orders.filter { $0 != work }
        if hud.orders != options { hud.orders = options }
        let carried = planks + meat + chiefMeals
        let sale = planks > 0 ? "Sell \(planks) \(planks == 1 ? "plank" : "planks") · \(money(e.incomeQuote(planks * e.plankValue)))" : nil
        let store = meat + chiefMeals > 0 ? "Store food at camp · \(meat + chiefMeals)" : nil
        if hud.plankSale != sale { hud.plankSale = sale }
        if hud.stashLabel != store { hud.stashLabel = store }
        let load = "\(carried)/\(packLimit)"
        put(&hud.load, load)
        if !onTrail, let s = e.currentStep {
            let remaining = max(0, s.price - e.paidIntoCurrentPad)
            let ready = canBuild(s)
            let trial = (e.frontierTrialActive && !e.frontierTrialProgress.isReady)
                || (s.frontierProject == .openFrontier && journeyWork != nil)
            var b = GameHUDModel.Project(title: s.title, paid: e.paidIntoCurrentPad,
                                        available: trial ? 0 : min(remaining, e.money),
                                        price: s.price, ready: ready)
            if let ends = e.buildReadyAt, ends > Date() {
                b.building = .init(ends: ends, total: e.currentBuildSeconds,
                                   freeRush: e.freeRushAvailable())
            }
            if hud.project != b { hud.project = b }
        } else if !onTrail, hud.project != nil {
            hud.project = nil
        }
        put(&hud.badge, carried > 0 ? "\(carried)" : "")
        put(&hud.health, health < e.playerMaxHealth || Site.inHuntingGrounds(chief.pos) ? "\(health)/\(e.playerMaxHealth)" : "")
        var pack: [GameHUDModel.Stock] = [
            .init("Planks", "\(planks)/\(packLimit)", "tree.fill"),
            .init("Meat in pack", "\(meat)", "backpack.fill"),
            .init("Meals in pack", "\(chiefMeals)", "takeoutbag.and.cup.and.straw.fill"),
            .init("Larder", "\(larder)", "archivebox.fill"),
            .init("Oven", "\(oven)/\(e.cookedPileCapacity)", "flame.fill"),
            .init("Counter", "\(counterMeals + fish)/\(e.counterCapacity)", "fork.knife"),
            .init("Market cash", money(e.waiting(.lumber)), "banknote.fill"),
            .init("Counter cash", money(e.waiting(.meals)), "banknote.fill"),
            .init("Lumberjacks", "\(e.lumberjackCount)", "person.2.fill"),
            .init("Bears", "\(bears.filter { $0.state == .roaming || $0.state == .fighting }.count)/\(bears.count)", "pawprint.fill")
        ]
        if e.fisheryUnlocked { pack.append(.init("Smoked fish", "\(fish)", "fish.fill")) }
        if hud.pack != pack { hud.pack = pack }
        refreshJourneyHUD()
        rewards.refresh()
        saveInventory()
    }

    /// Menus arrive as the payoff of builds instead of all at once. Camps
    /// that already reached the frontier or retired see everything.
    var campUnlocks: Set<String> {
        let e = eco
        let all: Set<String> = ["village", "requests", "dogs", "explore", "workshop", "yard", "legacy"]
        if e.retirements > 0 || e.frontierStep > 0 || e.step >= Tuning.steps.count { return all }
        var open: Set<String> = []
        if e.isBuilt("fire") { open.formUnion(["village", "requests"]) }
        if e.isBuilt("expand") || hud.village.dogs.count > 0 { open.formUnion(["village", "dogs", "explore"]) }
        if e.isBuilt("helper2") { open.formUnion(["village", "workshop", "yard"]) }
        return open
    }

    /// One pulse and one line the first time Power chop is offered, and once
    /// more if the first three pines all came down the slow way.
    private func teachPowerChop() {
        guard eco.retirements == 0, eco.frontierStep == 0, eco.step <= 3,
              session.count("powerChop") == 0 else { return }
        let retry = session.count("tree.slow") >= 3
        guard session.once("tip.power") || (retry && session.once("tip.power.again")) else { return }
        say("Maren", "Tap Power chop to fell the whole pine in one swing.", hold: 6)
        session.mark("tip.power")
        hud.pulseWork = true
        after(6) { [weak self] in self?.hud.pulseWork = false }
    }

    private func objectiveText() -> String {
        guard let s = eco.currentStep else { return "" }
        if stationVisit.spot == .kitchen && oven > 0 && !cooking {
            return "Stand at the counter to serve meals"
        }
        if case .pine = stationVisit.spot, planks > 0 && packRoom == 0 {
            return "Pack full · Stand at the market to sell"
        }
        if let deck = camp.deck, !onTrail, hud.clash == nil,
           !(eco.frontierTrialActive && !eco.frontierTrialProgress.isReady),
           !(s.frontierProject == .openFrontier && journeyWork != nil) {
            if eco.currentPadHasAllRequirements {
                if let ready = eco.buildReadyAt, ready > Date() {
                    return "Building · ready at \(ready.formatted(date: .omitted, time: .shortened))"
                }
                return "Finishing construction…"
            }
            if commerce.arrival != nil && eco.money > 0 && !eco.padIsPaidOff { return "Funding · step off to pause" }
            if eco.money > 0 && !eco.padIsPaidOff {
                let d = deck.center - chief.pos
                let angle = atan2(d.x, -d.y) + stage.viewYaw
                let arrow = ["↑","↗","→","↘","↓","↙","←","↖"][(Int((angle / (.pi/4)).rounded()) + 8) % 8]
                return "\(arrow) Stand on the timber platform · \(Int(ceil(simd_length(d)))) m"
            }
        }
        let short = s.price - eco.paidIntoCurrentPad > eco.money
        if short && planks > 0 && !selling && chopping == nil { return "Stand at the market to sell planks" }
        switch s.key {
        case "fire": return short ? "Sell planks to light the fire" : "Light the fire"
        case "hunt": return short ? "Sell planks, then unlock the hunt" : "Open the timberline to the hunt"
        case "serve":
            if !short { return "Build the cookhouse" }
            return eco.chiefHasHunted ? "Sell planks to build the cookhouse" : "Try a hunt beyond the north gate"
        case "helper1": return "Hire a lumberjack for the mill"
        case "expand": return "More ground, and Tuk hunts too"
        case "helper2": return "Hire a second lumberjack"
        case "mega": return "Bigger packs for the whole crew"
        case "hall": return "Raise the Grand Cabin"
        case "server": return "Put someone on the counter"
        case "runner": return "Hire a cook for the stove"
        default:
            if eco.frontierTrialActive, !eco.frontierTrialProgress.isReady {
                let p = eco.frontierTrialProgress
                return "Trial  bears \(p.bears)/\(p.bearTarget) · meals \(p.meals)/\(p.mealTarget) · lumber \(p.lumberShipments)/\(p.lumberTarget)"
            }
            if s.frontierProject == .openFrontier, eco.frontierStep > 0, !eco.currentPadHasAllRequirements,
               s.price - eco.paidIntoCurrentPad <= 0 {
                return "Secure the last region first"
            }
            return s.frontierProject?.benefit ?? s.title
        }
    }

    // MARK: - Seeing the world through the camera

    var viewSize: CGSize { stage.view.bounds.size }

    /// 1 / tan(half the vertical field of view): the lens's focal length in
    /// units of the image height.
    private var lens: Float {
        1 / tan(stage.camera.camera.fieldOfViewInDegrees * .pi / 360)
    }

    func project(_ w: V3, size: CGSize) -> CGPoint? {
        let p = stage.camera.transformMatrix(relativeTo: nil).inverse * SIMD4<Float>(w.x, w.y, w.z, 1)
        guard p.z < -0.001 else { return nil }
        let f = lens
        let aspect = Float(size.width / size.height)
        let nx = f / aspect * p.x / -p.z
        let ny = f * p.y / -p.z
        return CGPoint(x: CGFloat(nx * 0.5 + 0.5) * size.width, y: CGFloat(0.5 - ny * 0.5) * size.height)
    }

    /// The ground point under a screen position.
    func groundPoint(_ p: CGPoint, size: CGSize) -> V2? {
        let f = lens
        let aspect = Float(size.width / size.height)
        let nx = Float(p.x / size.width) * 2 - 1
        let ny = 1 - Float(p.y / size.height) * 2
        let dir = stage.camera.orientation(relativeTo: nil).act(V3(nx * aspect / f, ny / f, -1))
        let o = stage.camera.position(relativeTo: nil)
        guard dir.y < -0.02 else { return nil }
        var t = (0 - o.y) / dir.y
        for _ in 0..<3 {
            let q = o + dir * t
            t = (camp.height(q.x, q.z) - o.y) / dir.y
        }
        let q = o + dir * t
        return V2(q.x, q.z)
    }

    /// Diagnostics: does the view's own projection agree with ours?
    func checkProjection() -> String {
        let test = V3(0, camp.height(0, 0.4) + 0.5, 0.4)
        func text(_ p: CGPoint?) -> String { p.map { "\(Int($0.x)),\(Int($0.y))" } ?? "nil" }
        return "PROJ ours=\(text(project(test, size: viewSize))) view=\(text(stage.view.project(test))) fov=\(stage.camera.camera.fieldOfViewInDegrees) size=\(Int(viewSize.width))x\(Int(viewSize.height))"
    }

    private enum Target { case tree(Tree), stall, fire, cook, counter, bear(RKBear), northGate, sled, mill }

    func tap(at p: CGPoint, size: CGSize) {
        // A finger on the joystick owns the Chief: no orders until it lifts.
        guard !hud.stick.active else { return }
        // A line on screen has been read: the first touch puts it away.
        if hud.dialogue != nil { hud.dialogue = nil }
        if tapJourney(at: p, size: size) { return }
        if chief.pos.x > 7, let q = groundPoint(p,size: size), q.x > 13.6 {
            if let station = YardSite.layout.first(where: {
                abs($0.point.x-q.x) < 2.78 && q.y > $0.point.y-3.9 && q.y < $0.point.y+2.32 || simd_distance(q,$0.stand) < 0.94
            }) { routeYard(station); return }
        }
        var best: Target?
        var bestD = CGFloat.greatestFiniteMagnitude
        func consider(_ t: Target, _ at: V2, lift: Float, radius: CGFloat) {
            guard let s = project(V3(at.x, camp.height(at.x, at.y) + lift, at.y), size: size) else { return }
            let d = hypot(s.x - p.x, s.y - p.y)
            if d < radius * CGFloat(stage.touchScale), d < bestD { best = t; bestD = d }
        }
        consider(.northGate, RKCamp.huntGate, lift: 2.42, radius: 48)
        if !onTrail, let route = hud.rewards.camp, hud.clash == nil {
            if !route.sledClaimed {
                consider(.sled, rewards.scenery.sledPoint, lift: 0.55, radius: 27)
            }
            if route.orenSignEarned {
                consider(.mill, rewards.scenery.signPoint, lift: 1.2, radius: 25)
            }
        }
        consider(.stall, Site.body(Site.stall, Site.stallYaw, 0.98), lift: 1.0, radius: 54)
        if eco.isBuilt("fire") { consider(.fire, Site.fireCentre, lift: 0.7, radius: 62) }
        if eco.isBuilt("serve") {
            consider(.cook, Site.cookhouse, lift: 1.7, radius: 65)
            consider(.cook, Site.body(Site.cookstation, Site.cookstationYaw, 1.3), lift: 0.7, radius: 46)
            consider(.counter, Site.body(Site.counter, 0, 0.9), lift: 0.5, radius: 48)
        }
        for t in trees where t.ready {
            consider(.tree(t), t.pos, lift: 1.2, radius: 44)
            consider(.tree(t), t.pos, lift: 2.65 * t.scale, radius: 34)
        }
        for b in bears where b.state == .roaming || b.state == .fighting {
            consider(.bear(b), b.actor.pos, lift: 0.7, radius: 58)
        }
        guard let hit = best else {
            if let g = groundPoint(p, size: size) { orderGo(g) }
            return
        }
        switch hit {
        case .sled: hud.sheet = .sled
        case .mill: hud.sheet = hud.rewards.camp?.orenHired == true ? .mill : .sled
        case .northGate:
            if huntUnlocked {
                orderGo(Site.inHuntingGrounds(chief.pos) ? V2(0, -14.3) : V2(0, -19.75))
            } else {
                say("Tuk", "Unlock the hunting grounds to open this gate.")
            }
        case .stall:
            if planks > 0 { orderSell() }
            else { orderGo(Site.stallStands[0]) }
        case .fire: orderRest()
        case .cook: orderGo(Site.cookStand)
        case .counter: orderGo(Site.counterSide)
        case .tree(let t): orderChop(t)
        case .bear(let b): orderHunt(b)
        }
    }

    func clampToCamp(_ p: V2) -> V2 {
        if let q = journeyClamp(p) { return q }
        if huntUnlocked && chief.pos.x < 11 && chief.pos.y < -18.2 && p.y < -17.6 {
            return simd_clamp(p, RKCamp.huntMin, RKCamp.huntMax)
        }
        if p.x > 13 || chief.pos.x > 13 {
            return simd_clamp(p,V2(-13,-41.25),V2(71.25,37.25))
        }
        if huntUnlocked && p.y < RKCamp.huntGate.y {
            return simd_clamp(p, RKCamp.huntMin, RKCamp.huntMax)
        }
        var lower = RKCamp.walkMin
        if huntUnlocked { lower.y = RKCamp.huntGate.y }
        var upper = RKCamp.walkMax
        if journey != nil && abs(p.x) < 1.3 { upper.y = 20.95 }
        else if chief.pos.y > upper.y { upper.y = chief.pos.y }
        return simd_clamp(p, lower, upper)
    }
}
