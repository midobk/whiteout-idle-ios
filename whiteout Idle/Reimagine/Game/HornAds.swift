@preconcurrency import GoogleMobileAds
@preconcurrency import UserMessagingPlatform
import UIKit

@MainActor
final class HornAds: NSObject {
    enum Status: Equatable {
        case idle
        case preparing
        case ready
        case showing
        case unavailable(String)
        case disabled
    }

    private final class Presentation {
        let ad: RewardedAd?
        var onEarn: (() -> Void)?
        let onClose: () -> Void
        var dismissed = false

        init(ad: RewardedAd?, onEarn: @escaping () -> Void, onClose: @escaping () -> Void) {
            self.ad = ad
            self.onEarn = onEarn
            self.onClose = onClose
        }
    }

    private static let privacyOptionsKey = "frostwood.adPrivacyOptionsRequired"
    private static let noVideo = "A bonus video is unavailable right now. You can try again."
    private static let testPublisher = "ca-app-pub-3940256099942544"
    private static let inactivePublisher = "ca-app-pub-0000000000000000"

    private weak var presenter: UIViewController?
    private let adUnitID: String?
    private var loadedAd: RewardedAd?
    private var loadedAt: TimeInterval = 0
    private var presentation: Presentation?
    private var consentChecked = false
    private static var sdkStarted = false

    #if DEBUG
    private enum TestResult: String {
        case earned, dismissed, unavailable, duplicate, lateEarned, failed
    }

    private let testResult: TestResult?
    #endif

    var onChange: (() -> Void)?
    private(set) var status: Status {
        didSet { if oldValue != status { onChange?() } }
    }
    private(set) var privacyOptionsRequired = false {
        didSet { if oldValue != privacyOptionsRequired { onChange?() } }
    }
    private(set) var reportDetails: String? {
        didSet { if oldValue != reportDetails { onChange?() } }
    }

    init(presenter: UIViewController) {
        self.presenter = presenter
        adUnitID = Self.configuredAdUnit(in: .main)
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-testCamp") {
            let value = arguments.firstIndex(of: "-horn-ad-result")
                .flatMap { arguments.dropFirst($0 + 1).first }
            // Only explicit fixture runs simulate callbacks. Ordinary debug
            // launches use Google's test ad and its actual reward handler.
            testResult = value.flatMap(TestResult.init(rawValue:))
        } else {
            testResult = nil
        }
        status = testResult != nil || adUnitID != nil ? .idle : .disabled
        #else
        status = adUnitID == nil ? .disabled : .idle
        #endif
        super.init()

        #if DEBUG
        if testResult != nil { return }
        #endif
        if adUnitID != nil {
            privacyOptionsRequired = UserDefaults.standard.bool(forKey: Self.privacyOptionsKey)
        }
    }

    /// Call only after the player requests a bonus video.
    func prepare() {
        switch status {
        case .idle, .unavailable: break
        case .preparing, .ready, .showing, .disabled: return
        }

        #if DEBUG
        if let testResult {
            status = testResult == .unavailable ? .unavailable(Self.noVideo) : .ready
            return
        }
        #endif

        guard let adUnitID else { return }
        status = .preparing
        Task { [weak self] in
            await self?.loadVideo(adUnitID: adUnitID)
        }
    }

    func show(onEarn: @escaping () -> Void, onClose: @escaping () -> Void) {
        guard status == .ready else {
            onClose()
            return
        }

        #if DEBUG
        if let testResult {
            let active = Presentation(ad: nil, onEarn: onEarn, onClose: onClose)
            presentation = active
            status = .showing
            simulate(testResult, in: active)
            return
        }
        #endif

        guard ConsentInformation.shared.canRequestAds,
              let loadedAd,
              ProcessInfo.processInfo.systemUptime - loadedAt < 50 * 60,
              let presenter = visiblePresenter else {
            self.loadedAd = nil
            status = .unavailable(Self.noVideo)
            onClose()
            return
        }
        self.loadedAd = nil
        do {
            try loadedAd.canPresent(from: presenter)
        } catch {
            status = .unavailable(Self.noVideo)
            onClose()
            return
        }

        let active = Presentation(ad: loadedAd, onEarn: onEarn, onClose: onClose)
        presentation = active
        loadedAd.fullScreenContentDelegate = self
        status = .showing
        loadedAd.present(from: presenter) { [weak self, weak active] in
            Task { @MainActor in
                guard let active else { return }
                self?.earn(active)
            }
        }
    }

    func presentPrivacyOptions() {
        guard privacyOptionsRequired, status != .preparing, status != .showing else { return }
        loadedAd = nil
        status = .preparing
        Task { [weak self] in
            await self?.showPrivacyChoices()
        }
    }

    private var visiblePresenter: UIViewController? {
        guard let controller = presenter, let window = controller.viewIfLoaded?.window else {
            return nil
        }

        var top = window.rootViewController ?? controller
        while let next = top.presentedViewController {
            guard !next.isBeingDismissed, !next.isBeingPresented else { return nil }
            top = next
        }
        return top.viewIfLoaded?.window == nil ? nil : top
    }

    private func updateConsent() async throws {
        if !consentChecked {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters())
            consentChecked = true
        }
        refreshPrivacyOption()
    }

    private func refreshPrivacyOption() {
        let requirement = ConsentInformation.shared.privacyOptionsRequirementStatus
        guard requirement != .unknown else { return }
        let required = requirement == .required
        UserDefaults.standard.set(required, forKey: Self.privacyOptionsKey)
        privacyOptionsRequired = required
    }

    private func loadVideo(adUnitID: String) async {
        do {
            try await updateConsent()
            guard let presenter = visiblePresenter else {
                status = .unavailable(Self.noVideo)
                return
            }
            try await ConsentForm.loadAndPresentIfRequired(from: presenter)
            refreshPrivacyOption()
        } catch {
            refreshPrivacyOption()
            status = .unavailable("Couldn’t check ad privacy settings. You can try again.")
            return
        }

        guard ConsentInformation.shared.canRequestAds else {
            status = .unavailable("A bonus video isn’t available with your current ad privacy settings.")
            return
        }

        if !Self.sdkStarted {
            MobileAds.shared.disableSDKCrashReporting()
            MobileAds.shared.disableMediationInitialization()
            _ = await MobileAds.shared.start()
            Self.sdkStarted = true
        }

        do {
            let request = Request()
            let extras = Extras()
            extras.additionalParameters = ["npa": "1"]
            request.register(extras)
            loadedAd = try await RewardedAd.load(with: adUnitID, request: request)
            loadedAt = ProcessInfo.processInfo.systemUptime
            status = .ready
        } catch {
            status = .unavailable(Self.noVideo)
        }
    }

    private func showPrivacyChoices() async {
        do {
            try await updateConsent()
            guard privacyOptionsRequired, let presenter = visiblePresenter else {
                status = .idle
                return
            }
            try await ConsentForm.presentPrivacyOptionsForm(from: presenter)
            refreshPrivacyOption()
            status = .idle
        } catch {
            refreshPrivacyOption()
            status = .unavailable("Couldn’t open ad privacy settings. You can try again.")
        }
    }

    private func earn(_ active: Presentation) {
        guard presentation === active, let onEarn = active.onEarn else { return }
        active.onEarn = nil
        onEarn()
        if active.dismissed { finish(active, next: .idle) }
    }

    private func dismiss(_ active: Presentation) {
        guard presentation === active, !active.dismissed else { return }
        active.dismissed = true
        if active.onEarn == nil {
            finish(active, next: .idle)
            return
        }

        // Direct AdMob pays before dismissal. Allow a reordered callback to reach the
        // main actor before releasing the game's reservation.
        Task { [weak self, weak active] in
            try? await Task.sleep(for: .seconds(1))
            guard let active else { return }
            self?.finish(active, next: .idle)
        }
    }

    private func finish(_ active: Presentation, next: Status) {
        guard presentation === active else { return }
        presentation = nil
        status = next
        active.onClose()
    }

    #if DEBUG
    private func simulate(_ result: TestResult, in active: Presentation) {
        Task { [weak self, weak active] in
            try? await Task.sleep(for: .milliseconds(100))
            guard let self, let active, presentation === active else { return }

            switch result {
            case .earned:
                earn(active)
                dismiss(active)
            case .duplicate:
                earn(active)
                earn(active)
                dismiss(active)
            case .lateEarned:
                dismiss(active)
                earn(active)
            case .dismissed:
                dismiss(active)
            case .failed, .unavailable:
                finish(active, next: .unavailable(Self.noVideo))
            }
        }
    }
    #endif

    private static func configuredAdUnit(in bundle: Bundle) -> String? {
        guard let app = bundle.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String,
              let unit = bundle.object(forInfoDictionaryKey: "FrostwoodRewardedAdUnitID") as? String else {
            return nil
        }

        #if DEBUG
        guard app == "\(testPublisher)~1458002511", unit == "\(testPublisher)/1712485313" else {
            return nil
        }
        #else
        guard app.range(of: #"^ca-app-pub-[0-9]{16}~[0-9]{10}$"#, options: .regularExpression) != nil,
              unit.range(of: #"^ca-app-pub-[0-9]{16}/[0-9]{10}$"#, options: .regularExpression) != nil,
              let publisher = app.split(separator: "~").first,
              publisher != testPublisher, publisher != inactivePublisher,
              unit.split(separator: "/").first == publisher else {
            return nil
        }
        #endif
        return unit
    }
}

extension HornAds: FullScreenContentDelegate {
    func adDidRecordImpression(_ ad: FullScreenPresentingAd) {
        guard let active = presentation, let rewardedAd = active.ad, rewardedAd === ad else { return }
        let response = rewardedAd.responseInfo
        let network = response.loadedAdNetworkResponseInfo?.adNetworkClassName ?? "AdMob"
        let responseID = response.responseIdentifier ?? "Unavailable"
        let time = Date.now.formatted(date: .abbreviated, time: .standard)
        reportDetails = """
        Frostwood Bear Horn ad
        Time: \(time)
        Network: \(network)
        Response ID: \(responseID)
        """
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        guard let active = presentation, let rewardedAd = active.ad, rewardedAd === ad else { return }
        finish(active, next: .unavailable(Self.noVideo))
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        guard let active = presentation, let rewardedAd = active.ad, rewardedAd === ad else { return }
        dismiss(active)
    }
}
