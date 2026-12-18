//
//  RKHost.swift
//  whiteout Idle
//
//  Hosts the RealityKit game view. Launch arguments (all optional):
//    -look N        start with look N (1 dawn, 2 day, 3 dusk, 4 night, 5 storm) and keep it
//    -cam a,b,c,d,e,f,g   camera position, target, field of view
//    -zoom N / -orbit N   initial magnification and orbit in degrees
//    -nopost        draw the scene without the post chain
//    -nosun / -noibl / -noshadow / -sunx X / -amb X   lighting diagnostics
//    -hud 0         hide the HUD
//    -fresh 1       start from an empty save
//    -bot 1         let the autopilot play (soak test)
//    -staticcam 1   keep the camera where -cam put it instead of following the Chief
//    -pace          write a pace line to Documents/rk_pace.txt every five seconds
//    -shot name     save a JPEG of the screen to Documents once the frame is ready
//    -storyboard 1  (in GameViewController) shows the SceneKit storyboard instead
//    -classic 1     (in GameViewController) shows the original 2D game
//

import UIKit
import RealityKit
import SwiftUI
import simd

final class RKGameViewController: UIViewController {
    #if DEBUG
    static var restarting = false
    #endif
    private var stage: RKStage!
    private var camp: RKCamp!
    private var game: RKGame?
    private var hudHost: UIHostingController<GameHUD>?
    private var loading: UIView?
    private var log: [String] = []
    private var frames = 0
    private var built = false
    private var readyFrame = 0
    private var shotName: String?
    private var postSeen = false
    private var paceOn = false
    /// Debug: money handed to the camp each second (`-cash N`), to see late stages.
    private var cashDrip = 0
    private var cashAt = 0.0
    private var paceAt = 0.0
    private var pace: [String] = []
    private let startedAt = ProcessInfo.processInfo.systemUptime
    private var tStage = 0.0, tApply = 0.0, tBuild = 0.0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        #else
        let a: [String] = []
        #endif
        NotificationCenter.default.addObserver(self, selector: #selector(resign(_:)), name: UIScene.willDeactivateNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(activate(_:)), name: UIScene.didActivateNotification, object: nil)
        func flag(_ name: String) -> Bool { a.contains(name) }
        func value(_ name: String, _ fallback: String) -> String {
            guard let i = a.firstIndex(of: name), i + 1 < a.count else { return fallback }
            return a[i + 1]
        }
        func now() -> Double { ProcessInfo.processInfo.systemUptime - startedAt }
        #if DEBUG
        paceOn = flag("-pace")
        let checkCamera = flag("-checkCamera")
        cashDrip = Int(value("-cash", "0")) ?? 0

        // -fresh starts from an empty save, so it has to run before the
        // economy is read for the first time.
        if !Self.restarting && flag("-fresh") {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("arcade.") {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }

        #endif
        stage = RKStage(frame: view.bounds)
        stage.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(stage.view)
        tStage = now()

        let looks: [Look] = [.dawn, .day, .dusk, .night, .storm]
        let n = Int(value("-look", "1")) ?? 1
        stage.debugNoSun = flag("-nosun")
        stage.debugNoIBL = flag("-noibl")
        stage.debugNoShadow = flag("-noshadow")
        stage.debugSunMultiplier = Float(value("-sunx", "1")) ?? 1
        stage.ambientExponentOverride = Float(value("-amb", ""))
        stage.ambientSaturation = Float(value("-ambsat", "\(stage.ambientSaturation)")) ?? stage.ambientSaturation
        stage.fogScale = Float(value("-fogscale", "1")) ?? 1
        stage.fogWarm = Float(value("-fogwarm", "0")) ?? 0
        stage.snowRate = Float(value("-snowrate", "3")) ?? 3
        stage.snowScale = Float(value("-snow", "1.05")) ?? 1.05
        stage.apply(looks[min(max(n, 1), 5) - 1])
        if flag("-nopost") { stage.postEnabled = false }
        tApply = now()

        // The static test view has calibrated touch points. The playable view
        // starts lower, closer to the original SceneKit opening composition.
        let staticCamera = value("-staticcam", "0") != "0"
        let initial = staticCamera ? "0,21,29,0,0.8,-3.2,34" : "0,28.5,34.4,0,0.8,-3.2,36"
        let cam = value("-cam", initial).split(separator: ",").compactMap { Float($0) }
        if cam.count == 7 {
            stage.setCamera(pos: V3(cam[0], cam[1], cam[2]), target: V3(cam[3], cam[4], cam[5]), fov: cam[6])
        }

        showLoading()
        camp = RKCamp()
        let fixedLook = a.contains("-look")
        let bot = flag("-bot")
        let botPower = bot && value("-bot", "1") == "power"
        #if DEBUG
        if !staticCamera, flag("-zoom") || flag("-orbit") {
            let zoom = Float(value("-zoom", "1")) ?? 1
            let degrees = Float(value("-orbit", "0")) ?? 0
            stage.adjustView(scale: zoom, turn: degrees * .pi / 180)
        }
        #endif
        let wantsHud = value("-hud", "1") != "0"
        Task { [weak self] in
            guard let self else { return }
            await self.camp.build()
            self.stage.world.addChild(self.camp.root)
            let g = RKGame(stage: self.stage, camp: self.camp)
            g.fixedLook = fixedLook
            g.bot = bot
            g.botPower = botPower
            g.staticCamera = staticCamera
            if !staticCamera { g.hud.stick.camera = self.stage }
            g.hud.stick.onCameraTakeover = { [weak g] in
                // The second finger takes over a steering gesture. Don't
                // interpret that handoff as a release beside a work site.
                guard let g, g.driving else { return }
                g.driving = false
                g.chief?.halt()
                g.chief?.play("idle")
            }
            g.rewards.connect(presenter: self)
            g.start()
            self.game = g
            g.hud.onRetire = { [weak self] fast in self?.startNextCamp(fast: fast) }
            #if DEBUG
            #if targetEnvironment(simulator)
            if flag("-testCamp") && flag("-newCamp") && flag("-cashPiles") && Bundle.main.bundleIdentifier == "camera.whiteout3dtest" {
                g.eco.depositLumber(12)
                g.eco.recordCampMealServed(cash: 5, inventory: g.inventorySnapshot, leaveAtCounter: true)
                g.refreshTills()
                g.refreshHud()
            }
            if flag("-testCamp") && flag("-newCamp") && Bundle.main.bundleIdentifier == "camera.whiteout3dtest" {
                if flag("-workProbe") { self.runWorkProbe(g) }
                if let amount = Int(value("-walletAmount", "")), amount > 0 {
                    g.eco.grantCash(amount)
                    g.refreshHud()
                }
            }
            if flag("-testCamp") && flag("-newCamp") && flag("-platformProbe") && Bundle.main.bundleIdentifier == "camera.whiteout3dtest" {
                self.runPlatformProbe(g)
            }
            if flag("-testCamp") && flag("-commerceProbe") && Bundle.main.bundleIdentifier == "camera.whiteout3dtest" {
                g.runCommerceProbe()
            }
            #endif
            if flag("-testCamp") && flag("-legacyProbe") {
                self.runLegacyProbe(g)
            }
            if flag("-testCamp") && flag("-bearProbe") { self.runBearProbe(g) }
            if flag("-testCamp") && flag("-yardProbe") {
                self.runYardProbe(g)
            }
            #endif
            if self.suspended { g.suspend() }
            else { RKSound.shared.resume(onTrail: g.onTrail) }
            if wantsHud { self.installHUD(g.hud) }
            self.hideLoading()
            self.tBuild = now()
            self.built = true
            self.readyFrame = self.frames + 40
        }

        #if DEBUG
        stage.onPost = { [weak self] ctx in
            guard let self, !self.postSeen else { return }
            self.postSeen = true
            let s = ctx.sourceColorTexture, d = ctx.targetColorTexture
            self.log.append("POST src=\(s.width)x\(s.height) fmt=\(s.pixelFormat.rawValue) dst=\(d.width)x\(s.height) fmt=\(d.pixelFormat.rawValue) depth=\(ctx.sourceDepthTexture.pixelFormat.rawValue)")
        }
        #endif
        stage.onUpdate = { [weak self] _, dt in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard !self.suspended else { return }
                self.game?.update(dt)
                #if DEBUG
                self.frames += 1
                let now = ProcessInfo.processInfo.systemUptime - self.startedAt
                if checkCamera, self.frames.isMultiple(of: 3), let g = self.game, let chief = g.chief {
                    // Read the real lens orientation independently of the yaw used for steering.
                    let back = self.stage.camera.transform.matrix.columns.2
                    let yaw = atan2(back.x, back.z)
                    let pitch = atan2(back.y, hypot(back.x, back.z))
                    let held = g.hud.stick.active || g.driving
                    let sample = "\(self.stage.zoom),\(yaw),\(pitch),\(chief.pos.x),\(chief.pos.y),\(chief.token),\(held ? 1 : 0)"
                    if g.hud.lastPowerChop != sample { g.hud.lastPowerChop = sample }
                }
                if self.built, self.cashDrip > 0, now >= self.cashAt {
                    self.cashAt = now + 0.5
                    self.game?.eco.earn(self.cashDrip)
                }
                if self.built, self.paceOn, now >= self.paceAt {
                    self.paceAt = now + 5
                    self.writePace(now)
                }
                if self.built, self.frames == self.readyFrame {
                    self.writeDiagnostics()
                    if let name = self.shotName { self.takeShot(name) }
                }
                #endif
            }
        }

        let shot = value("-shot", "")
        shotName = shot.isEmpty ? nil : shot
    }

    // Called once the confirmation sheet is off screen. Retire the whole
    // simulation so delayed deliveries cannot write to the new camp.
    private func startNextCamp(fast: Bool) {
        guard let parent, let game, !suspended, !game.onTrail, !game.rewards.presentingAd,
              !game.bears.contains(where: { $0.fighter === game.chief }),
              game.eco.retireCamp(trailblazer: fast) else {
            game?.say("Maren", "No handover yet. Try again in camp when the coast is clear.")
            return
        }
        game.hud.village.workshop.handOver()
        suspended = true
        NotificationCenter.default.removeObserver(self)
        stage.onUpdate = nil
        #if DEBUG
        Self.restarting = true
        #endif
        let next = RKGameViewController()
        parent.addChild(next)
        next.view.frame = parent.view.bounds
        next.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        parent.view.addSubview(next.view)
        next.didMove(toParent: parent)
        willMove(toParent: nil)
        view.removeFromSuperview()
        removeFromParent()
    }

    private var suspended = false

    @objc private func resign(_ note: Notification) {
        guard let scene = note.object as? UIScene, scene === view.window?.windowScene, !suspended else { return }
        suspended = true
        game?.suspend()
    }

    @objc private func activate(_ note: Notification) {
        guard let scene = note.object as? UIScene, scene === view.window?.windowScene, suspended else { return }
        game?.resume()
        suspended = false
    }

    // MARK: - HUD and loading

    private func installHUD(_ model: GameHUDModel) {
        let host = UIHostingController(rootView: GameHUD(m: model))
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.frame = view.bounds
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-testCamp"), let i = args.firstIndex(of: "-hudWidth"), i + 1 < args.count,
           let width = Int(args[i + 1]), (320...430).contains(width) {
            host.view.frame.size.width = CGFloat(width)
        }
        #endif
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        hudHost = host
    }

    private func showLoading() {
        let mark = UIImageView(image: UIImage(systemName: "flame.fill"))
        mark.preferredSymbolConfiguration = .init(pointSize: 48, weight: .bold)
        mark.tintColor = UIColor(hex: 0xFFBE57)
        let title = UILabel()
        title.text = "FROSTWOOD"
        title.font = .systemFont(ofSize: 25, weight: .heavy)
        title.textColor = UIColor(white: 1, alpha: 0.85)
        title.textAlignment = .center
        let sub = UILabel()
        sub.text = "Waking the camp…"
        sub.font = .systemFont(ofSize: 14, weight: .medium)
        sub.textColor = UIColor(white: 1, alpha: 0.55)
        sub.textAlignment = .center
        let spin = UIActivityIndicatorView(style: .medium)
        spin.color = UIColor(white: 1, alpha: 0.7)
        spin.startAnimating()
        let stack = UIStackView(arrangedSubviews: [mark, title, sub, spin])
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false

        let cover = UIView(frame: view.bounds)
        cover.backgroundColor = UIColor(red: 0.07, green: 0.09, blue: 0.14, alpha: 1)
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: cover.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: cover.centerYAnchor)
        ])
        view.addSubview(cover)
        loading = cover
    }

    private func hideLoading() {
        guard let cover = loading else { return }
        loading = nil
        UIView.animate(withDuration: 0.5, animations: { cover.alpha = 0 }, completion: { _ in
            cover.removeFromSuperview()
        })
    }

    #if DEBUG
    // MARK: - Diagnostics

    /// Device capture: `devicectl` cannot screenshot, so the app writes the frame.
    private func takeShot(_ name: String) {
        let bounds = view.bounds
        stage.view.snapshot(saveToHDR: false) { [weak self] image in
            guard let self, let image else { return }
            let full = UIGraphicsImageRenderer(bounds: bounds).image { _ in
                image.draw(in: bounds)
                if let hud = self.hudHost?.view {
                    hud.drawHierarchy(in: hud.frame, afterScreenUpdates: false)
                }
            }
            guard let data = full.jpegData(compressionQuality: 0.9) else { return }
            let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? data.write(to: dir.appendingPathComponent(name))
        }
    }

    /// A line every few seconds: frame rate against game time and progress.
    /// Only written when the app is started with `-pace`.
    private func runLegacyProbe(_ g: RKGame) {
        Task { @MainActor [weak self] in
            guard self != nil else { return }
            let file = URL.documentsDirectory.appending(path: "legacy-check.txt")
            try? await Task.sleep(for: .seconds(2))
            if Self.restarting {
                let paid = g.eco.earn(20)
                let result = "runs=\(g.eco.retirements) step=\(g.eco.step) frontier=\(g.eco.frontierStep) paid=\(paid) speed=\(g.eco.trailblazer) bears=\(g.bears.count)"
                try? result.write(to: file, atomically: true, encoding: .utf8)
                return
            }
            guard g.eco.canRetire else { return }
            g.hud.openLegacy = true
            g.hud.sheet = .village
            try? await Task.sleep(for: .seconds(2))
            g.hud.pendingRetirement = true
            g.hud.sheet = nil
        }
    }

    #if targetEnvironment(simulator)
    /// Simulator-only, fresh stage 3. Walk to ground points and steer with
    /// the stick. Never call a work button or a station action directly.
    private func runWorkProbe(_ g: RKGame) {
        guard let chief = g.chief, let pine = g.trees.first else { return }
        let output = URL.documentsDirectory.appending(path: "station-check.txt")
        let shop = g.hud.village.workshop
        let origin = CGPoint(x: 180, y: 490)
        let starting = g.eco.money
        var sold = 0
        var report = ""
        var part = 0
        var since: Float = 0
        g.hud.dialogue = nil
        g.every(0.05) { [weak self, weak g] in
            guard let self, let g else { return }
            let elapsed = g.clock - since
            @MainActor func log(_ event: String) {
                report += "\(part) \(event) t=\(g.clock) pos=\(chief.pos) planks=\(g.planks) meat=\(g.meat) oven=\(g.oven) counter=\(g.counterMeals) money=\(g.eco.money) boards=\(shop.stock(.boards)) trades=\(shop.trades)\n"
                try? report.write(to: output, atomically: true, encoding: .utf8)
                part += 1
                since = g.clock
            }
            switch part {
            case 0 where elapsed > 1:
                log("start")
                g.orderGo(pine.stand)
            case 1 where !chief.moving && simd_distance(chief.pos, pine.stand) < 0.15:
                g.hud.stick.begin(at: origin)
                g.hud.stick.move(to: CGPoint(x: 181, y: 490))
                log("holding stick by pine")
            case 2 where elapsed > 0.65:
                log(g.chopping == nil && g.planks == 0 ? "release" : "FAILED while steering")
                g.hud.stick.end()
            case 3 where g.planks == 1:
                self.takeShot("stand-pine.jpg")
                log("chopped")
                g.hud.stick.begin(at: origin)
                g.hud.stick.move(to: CGPoint(x: 115, y: 490))
            case 4 where simd_distance(chief.pos, pine.pos) > 2.4:
                g.hud.stick.end()
                log("left pine")
            case 5 where elapsed > 1.4:
                log(g.chopping == nil && g.planks == 1 ? "stopped" : "FAILED extra swing")
                g.orderGo(RKGame.Site.stallStands[0])
            case 6 where g.eco.money > starting && g.planks == 0:
                sold = g.eco.money
                log("sold a partial load")
            case 7 where elapsed > 0.36:
                self.takeShot("stand-market.jpg")
                g.meat = 2
                g.orderGo(RKGame.Site.cookStand)
                log("going to stove")
            case 8 where g.oven == 2 && !g.cooking:
                log("cooked")
            case 9 where elapsed > 0.85:
                log(!chief.moving && g.oven == 2 ? "waited by stove" : "FAILED left stove")
                g.orderGo(RKGame.Site.counterSide)
            case 10 where g.eco.money > sold && g.oven + g.counterMeals == 0:
                log(g.eco.money == sold + 2 * g.eco.mealPrice ? "served exactly two" : "FAILED payout")
                g.orderGo(YardSite.make(.boards).stand)
            case 11 where shop.stock(.boards) >= 2:
                log("sawmill")
                g.orderGo(YardSite.merchant.stand)
            case 12 where shop.trades > 0:
                log("merchant")
            case 13 where elapsed > 1:
                log(shop.trades == 1 ? "one delivery" : "FAILED merchant repeated")
                g.orderGo(YardSite.garage.stand)
            case 14 where g.yard.riding:
                log("mounted")
            case 15 where elapsed > 1.5:
                self.takeShot("stand-garage.jpg")
                log(g.yard.riding && !report.contains("FAILED") ? "PASS" : "FAILED")
            default:
                if elapsed > 20 { log("FAILED timeout"); part = 16 }
            }
        } until: { part == 16 }
    }

    /// Isolated launch: -testCamp -newCamp -platformProbe. Exercise the same
    /// movement, payment and rendering paths as a player, including stepping off.
    private func runPlatformProbe(_ g: RKGame) {
        guard let deck = g.camp.deck, let chief = g.chief else { return }
        let output = URL.documentsDirectory.appending(path: "platform-check.txt")
        let hold = deck.root.transform.matrix
        var report = ""
        var part = 0
        var since: Float = 0
        var paused = 0
        var maxDrift: Float = 0
        var minClearance: Float = .infinity
        g.eco.grantCash(deck.step.price + 7)
        let starting = g.eco.money
        g.hud.dialogue = nil
        g.every(0.05) { [weak g, weak self] in
            guard let self, let g else { return }
            let age = g.clock - since
            if deck.root.parent != nil {
                let delta = deck.root.transform.matrix - hold
                for j in 0..<4 { maxDrift = max(maxDrift, simd_length(delta[j])) }
                if deck.standing(at: chief.pos) {
                    minClearance = min(minClearance, chief.rig.root.position.y - deck.top)
                }
            }
            let paid = g.eco.paidIntoCurrentPad
            @MainActor func log(_ note: String) {
                report += "\(note) time=\(g.clock) start=\(starting) step=\(g.eco.step) paid=\(paid) wallet=\(g.eco.money) drift=\(maxDrift) clearance=\(minClearance) feet=\(chief.pos)\n"
                try? report.write(to: output, atomically: true, encoding: .utf8)
                part += 1
                since = g.clock
            }
            switch part {
            case 0 where age > 2:
                self.takeShot("deck-start.jpg")
                log("initial")
                g.stage.adjustView(scale: 1.45, turn: 0.38)
            case 1 where age > 1.4:
                self.takeShot("deck-orbit.jpg")
                guard let point = g.project(V3(deck.center.x, deck.top, deck.center.y), size: g.viewSize) else { return }
                g.tap(at: point, size: g.viewSize)
                log(g.eco.money == starting && paid == 0 ? "orbit and terrain tap" : "FAILED tap")
            case 2 where paid > 0 && age > 0.6:
                self.takeShot("deck-pouring.jpg")
                log("standing")
            case 3 where age > 0.78:
                paused = paid
                g.hud.stick.begin(at: CGPoint(x: 120, y: 480))
                g.hud.stick.move(to: CGPoint(x: 50,y: 480))
                log("leaving")
            case 4 where simd_distance(chief.pos,deck.center) > 2.15:
                g.hud.stick.end()
                log("off")
                g.stage.resetView()
            case 5 where age > 1.7:
                self.takeShot("deck-partial.jpg")
                log(paid == paused && paid > 0 ? "paused" : "FAILED pause")
                g.orderGo(deck.center)
            case 6 where paid == deck.step.price:
                g.hud.stick.begin(at: CGPoint(x: 120, y: 480))
                g.hud.stick.move(to: CGPoint(x: 50, y: 480))
                log("last coin")
            case 7 where g.camp.deck !== deck:
                g.hud.stick.end()
                log(!deck.standing(at: chief.pos) ? "complete after leaving" : "FAILED still standing")
            case 8 where age > 1.5:
                self.takeShot("deck-finished.jpg")
                let ok = maxDrift < 0.00001 && minClearance > 0 && minClearance < 0.1 &&
                         g.eco.money == starting - deck.step.price && !report.contains("FAILED")
                log(ok ? "PASS" : "FAILED")
            default:
                if age > 12 { log("FAILED timeout"); part = 9 }
            }
        } until: { part == 9 }
    }
    #endif

    private func runBearProbe(_ g: RKGame) {
        Task { @MainActor [weak self] in
            guard let self, let chief = g.chief, let b = g.bears.first else { return }
            let file = URL.documentsDirectory.appending(path: "bear-check.txt")
            self.view.isUserInteractionEnabled = false
            defer { self.view.isUserInteractionEnabled = true }
            var report = ""
            @MainActor func record(_ s: String) {
                let h = g.eco.campRewardsStatus().horn
                report += "\(s) t=\(g.clock) bear=\(b.actor.pos) speed=\(b.actor.speed) chief=\(chief.pos) hp=\(g.health) marks=\(h.marksRemaining) cash=\(g.eco.money)\n"
                try? report.write(to:file,atomically:true,encoding:.utf8)
            }
            chief.relocate(to: V2(0,-19.75))
            record("spawn")
            try? await Task.sleep(for: .seconds(3))
            record("natural")
            g.hud.onReward?(.loadAd)
            try? await Task.sleep(for: .seconds(1))
            g.hud.onReward?(.watchAd)
            try? await Task.sleep(for: .seconds(2))
            record("ad")
            guard g.callingBears else { return }
            for _ in 0..<60 {
                if simd_distance(b.actor.pos,RKCamp.huntGate) < 9 { break }
                try? await Task.sleep(for: .milliseconds(250))
            }
            record("arrival")
            self.takeShot("bear-gate.jpg")
            try? await Task.sleep(for: .seconds(1))
            b.actor.halt()
            b.waitUntil = g.clock + 5
            chief.relocate(to: b.actor.pos + V2(0,2.4))
            for _ in 0..<50 { chief.steer(by: V2(0,-0.08)) }
            record("collision")
            g.orderHunt(b)
            var captured = false
            for _ in 0..<100 {
                try? await Task.sleep(for: .milliseconds(100))
                if b.windingUp && !captured {
                    captured = true
                    record("windup")
                    self.takeShot("bear-fight.jpg")
                }
                if b.state == .dying { break }
            }
            record("win")
            for _ in 0..<120 {
                try? await Task.sleep(for: .milliseconds(200))
                if b.state == .roaming {
                    b.actor.halt()
                    b.waitUntil = g.clock + 4
                    chief.relocate(to: b.actor.pos + V2(0,2.09))
                    record("second")
                    g.orderHunt(b)
                    break
                }
            }
            for _ in 0..<80 {
                try? await Task.sleep(for: .milliseconds(100))
                if chief.pos.y > 0 { break }
            }
            record(simd_distance(chief.pos, RKGame.Site.fireStand) < 0.5 && g.health <= 3 ? "rescue" : "FAILED")
        }
    }

    private func runYardProbe(_ g: RKGame) {
        Task { @MainActor [weak self] in
            guard let self, let chief = g.chief else { return }
            let file = URL.documentsDirectory.appending(path: "valley-check.txt")
            var report = ""
            func record(_ s: String) {
                report += s + "\n"
                try? report.write(to: file,atomically: true,encoding: .utf8)
            }
            let model = g.hud.village.workshop
            let routes = YardSite.layout.filter { g.navigation.path(from: chief.pos,to: $0.stand) != nil }
            record("Reachable \(routes.count)/15")
            try? await Task.sleep(for: .seconds(1))
            for site in [YardSite.make(.boards),.merchant,.garage,.make(.berries),.make(.fish)] {
                g.routeYard(site)
                for _ in 0..<280 {
                    try? await Task.sleep(for: .milliseconds(120))
                    if g.hud.yardTarget == nil { break }
                }
                if site == .garage { g.yard.toggleRide(g) }
                try? await Task.sleep(for: .seconds(1))
                record("\(site.title) at \(chief.pos), boards \(model.stock(.boards)), trades \(model.trades), berries \(model.stock(.berries)), fish \(model.stock(.fish)), riding \(g.yard.riding)")
                self.takeShot("valley-\(site.index).jpg")
                try? await Task.sleep(for: .seconds(1))
            }
            record("Done")
        }
    }

    private func writePace(_ now: Double) {
        guard let g = game else { return }
        let c = g.chief?.pos
        let cam = g.stage.lookTarget
        pace.append(String(format: "t=%.0f frames=%d fps=%.1f clock=%.1f step=%d money=%d planks=%d jacks=%d bears=%d chief=%.2f,%.2f cam=%.2f,%.2f fire=%d",
                          now, frames, Double(frames) / max(now, 0.001), g.clock, g.eco.step, g.eco.money,
                          g.planks, g.jacks.count, g.bears.count, c?.x ?? 0, c?.y ?? 0, cam.x, cam.z,
                          g.eco.isBuilt("fire") ? 1 : 0))
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? pace.joined(separator: "\n").write(to: dir.appendingPathComponent("rk_pace.txt"),
                                                atomically: true, encoding: .utf8)
    }

    private func writeDiagnostics() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let timing = String(format: "TIME stage=%.2f apply=%.2f build=%.2f ready=%.2f frames=%d rigs=%d",
                            tStage, tApply, tBuild, ProcessInfo.processInfo.systemUptime - startedAt,
                            frames, game?.actors.count ?? 0)
        let shader = PostFX.compileError.map { "SHADER COMPILE ERROR\n\($0)" } ?? "SHADER ok"
        var lines = [timing, shader, "BUILD " + camp.timings.joined(separator: " ")] + log
        if let g = game {
            lines.append(g.checkProjection())
            lines.append("VIEW zoom=\(stage.zoom) yaw=\(stage.viewYaw) lens=\(stage.camera.position)")
            lines.append("AURORA ribbons=\(stage.auroraCount)")
            lines.append("GAME step=\(g.eco.step) money=\(g.eco.money) planks=\(g.planks) meat=\(g.meat) larder=\(g.larder) oven=\(g.oven) counter=\(g.counterMeals) bears=\(g.bears.count) jacks=\(g.jacks.count) line=\(g.line.count) trees=\(g.trees.filter(\.alive).count)")
        }
        try? lines.joined(separator: "\n").write(to: dir.appendingPathComponent("rk_probe.txt"),
                                                 atomically: true, encoding: .utf8)
    }
    #endif
}
