import UIKit

/// A single view snapshot keeps the horn quote and the saved reward in sync.
struct CampRewardsUI: Equatable {
    var camp: CampRewardsStatus?
    var inCamp = false
    var hornAvailable = false
    var time = Date()
    var ad: HornAds.Status = .disabled
    var privacyOptions = false
    var reportDetails: String?
    var brassOwned = false
    var brassBusy = false
    var brassMessage: String?
    var notice: String?
}

enum CampRewardAction {
    case claimSled, acknowledgeReceipt(String), previewBuild, claimBrassMarks, freeCall
    case loadAd, watchAd, restoreBrass, privacyOptions, huntNormally
    case rushBuild
}

@MainActor
final class RKRewards {
    private unowned let game: RKGame
    private var eco: Economy { game.eco }
    private var hud: GameHUDModel { game.hud }
    private let store = BrassHornStore()
    private var ads: HornAds?
    let scenery: RKRewardScenery
    private var notice: String?
    private var announceDelivery = false
    private var nextRefresh = Date.distantPast
    private(set) var presentingAd = false
    var markedHunts: Bool { (hud.rewards.camp?.horn.marksRemaining ?? 0) > 0 }

    init(game: RKGame) {
        self.game = game
        scenery = RKRewardScenery(camp: game.camp)
        announceDelivery = !game.eco.isBuilt("helper1")
    }

    func connect(presenter: UIViewController) {
        let video = HornAds(presenter: presenter)
        ads = video
        video.onChange = { [weak self] in self?.refresh() }
        store.onChange = { [weak self] in self?.refresh() }
        hud.onReward = { [weak self] action in self?.handle(action) }
    }

    func tick() {
        guard Date() >= nextRefresh else { return }
        refresh()
    }

    func refresh() {
        let now = Date()
        nextRefresh = now.addingTimeInterval(1)
        let camp = eco.isBuilt("fire") ? eco.campRewardsStatus(now: now) : nil
        let previous = hud.rewards.camp
        let atHome = !game.onTrail
        let inFight = game.bears.contains { $0.fighter === game.chief && $0.state == .fighting }
        let available = atHome && !inFight && game.journey?.busy != true &&
            !game.selling && !game.cooking && game.chiefMeals == 0 && !hud.stick.active
        if previous != camp || hud.rewards.inCamp != atHome {
            scenery.sync(showSled: camp?.sledClaimed == false, ready: camp?.sledIsReady == true,
                         sign: camp?.orenSignEarned == true, horn: camp?.horn.isAttracting == true)
            if let previous, let camp, atHome {
                if !previous.orenSignEarned && camp.orenSignEarned {
                    game.say("Oren", "We found the trail! Look for my new sign at the mill.")
                } else if !previous.horn.isUnlocked && camp.horn.isUnlocked {
                    game.sayNext("Tuk", "The Bear Horn is ready. Your first call is free. Tap the horn beside Hunt.")
                } else if !previous.sledIsReady && camp.sledIsReady {
                    game.say("Sela", "The sled is home. There's a letter inside.")
                }
            }
        }
        let snapshot = CampRewardsUI(camp: camp, inCamp: atHome, hornAvailable: available,
            time: Date(timeIntervalSince1970: floor(now.timeIntervalSince1970)),
            ad: ads?.status ?? .disabled, privacyOptions: ads?.privacyOptionsRequired == true,
            reportDetails: ads?.reportDetails, brassOwned: store.owned,
            brassBusy: store.busy, brassMessage: store.message, notice: notice)
        if snapshot != hud.rewards { hud.rewards = snapshot }
    }

    func firstDelivery(value: Int) {
        guard announceDelivery else { return }
        announceDelivery = false
        guard !game.onTrail, hud.clash == nil else { return }
        game.say("Oren", "First load sold for \(game.money(value)). Walk over the cash by the market. I'll keep the mill going while you're away.")
    }

    private func handle(_ action: CampRewardAction) {
        guard !presentingAd else { return }
        notice = nil
        defer { refresh() }
        switch action {
        case .claimSled:
            guard !game.onTrail, eco.claimSled() > 0 else { return }
            RKSound.shared.play(.delivery)
            game.offerReminder()
            game.refreshHud()
        case .acknowledgeReceipt(let id):
            eco.acknowledgeOfflineReceipt(id: id)
        case .previewBuild:
            guard !game.onTrail, let next = eco.currentStep else { return }
            hud.sheet = nil
            game.markDestination(game.padSite(next))
            let amount = max(0, next.price - eco.paidIntoCurrentPad)
            game.say("Oren", "\(next.title.capitalized) · \(game.money(amount)) left to pay. Stand on the timber platform to pay.")
        case .huntNormally:
            hud.sheet = nil
            if !game.onTrail { game.performWork(.hunt) }
        case .freeCall:
            guard !game.onTrail, hud.rewards.hornAvailable, eco.claimFreeHornCall() else { return }
            game.session.mark("horn.free")
            celebrateCall()
        case .claimBrassMarks:
            guard store.owned, hud.rewards.hornAvailable, eco.claimBrassMarks() else { return }
            hud.sheet = nil
            game.say("Tuk", "Three marked hunts. Take the north gate when you're ready.")
            game.refreshHud()
        case .loadAd:
            guard canOfferVideo else { return }
            ads?.prepare()
        case .watchAd:
            guard canOfferVideo, let ads, ads.status == .ready else { return }
            showVideo(ads)
        case .restoreBrass: store.restore()
        case .privacyOptions: ads?.presentPrivacyOptions()
        case .rushBuild:
            guard !game.onTrail, eco.buildReadyAt.map({ $0 > Date() }) == true else { return }
            if eco.claimFreeRush() { game.buildRushed(free: true); return }
            guard let ads else { return }
            if ads.status == .ready { showRushVideo(ads) } else { ads.prepare() }
        }
    }

    /// A rewarded video takes 15 minutes off the build under way. The time
    /// is committed on earn; closing early takes nothing off.
    private func showRushVideo(_ ads: HornAds) {
        presentingAd = true
        game.saveInventory()
        RKSound.shared.suspend()
        let economy = eco
        var earned = false
        ads.show(onEarn: {
            guard !earned else { return }
            earned = economy.rushBuild()
        }, onClose: { [weak self] in
            guard let self else { return }
            self.presentingAd = false
            if UIApplication.shared.applicationState == .active {
                RKSound.shared.resume(onTrail: self.game.onTrail)
            }
            if earned { self.game.buildRushed(free: false) }
            else { self.notice = "No time taken off. The crew keeps working." }
            self.refresh()
        })
    }

    private var canOfferVideo: Bool {
        let horn = eco.campRewardsStatus().horn
        return hud.rewards.hornAvailable && horn.isUnlocked
    }

    private func showVideo(_ ads: HornAds) {
        let token = UUID().uuidString
        guard eco.reserveHornReward(token: token) else { return }
        presentingAd = true
        game.saveInventory()
        RKSound.shared.suspend()
        // The grant is committed on earn, before the ad closes or the scene
        // can go away. Audio and the sheet wait for dismissal.
        let economy = eco
        var earned = false
        ads.show(onEarn: { [weak self] in
            if economy.earnHornReward(token: token) {
                earned = true
                self?.game.session.mark("horn.ad")
            }
        }, onClose: { [weak self] in
            if !earned { economy.cancelHornReward(token: token) }
            guard let self else { return }
            self.presentingAd = false
            if UIApplication.shared.applicationState == .active {
                RKSound.shared.resume(onTrail: self.game.onTrail)
            }
            if earned { self.celebrateCall() }
            else { self.notice = "No call used. You can hunt as usual." }
            self.refresh()
        })
    }

    private func celebrateCall() {
        hud.sheet = nil
        RKSound.shared.play(.horn, volume: 0.58)
        if game.haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        if !UIAccessibility.isReduceMotionEnabled { game.impact(at: game.chief.pos) }
        refresh()
        game.attractBears()
        game.refreshHud()
    }
}
