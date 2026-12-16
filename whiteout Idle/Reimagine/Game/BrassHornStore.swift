import Foundation
import StoreKit

/// StoreKit-backed access to the permanent Brass Horn upgrade.
///
/// `owned` is granted only by a verified, non-revoked StoreKit transaction. The
/// current entitlement is re-read on launch, after purchases/restores, and when
/// StoreKit reports transaction changes so access also works offline once the
/// device has a locally available verified entitlement.
@MainActor
final class BrassHornStore {
    static let productID = "camera.whiteout-Idle.brasshorn"

    var onChange: (() -> Void)?
    private(set) var owned = false
    private(set) var price: String?
    private(set) var busy = false
    private(set) var message: String?

    private var product: Product?
    private var updatesTask: Task<Void, Never>?

    init() {
        // Existing owners can skip a video without opening the shop or
        // loading prices. StoreKit caches verified entitlements on device.
        Task { [weak self] in await self?.refreshOwnership() }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.process(result)
            }
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    /// Loads the localized StoreKit price and the verified current entitlement.
    func load() {
        guard !busy, product == nil, !owned else { return }
        setBusy(true)
        Task { [weak self] in
            guard let self else { return }
            defer { self.setBusy(false) }
            await self.loadProduct()
            await self.refreshOwnership()
        }
    }

    /// Starts a purchase flow. Cancellation and pending approval are reported
    /// without changing access; access comes only from verified transactions.
    func purchase() {
        guard !busy, !owned else { return }
        setBusy(true)
        Task { [weak self] in
            guard let self else { return }
            defer { self.setBusy(false) }
            do {
                let selectedProduct = try await self.getProduct()
                let result = try await selectedProduct.purchase()
                switch result {
                case .success(let verification):
                    await self.process(verification)
                    if !self.owned {
                        self.setMessage("Purchase could not be verified.")
                    }
                case .userCancelled:
                    self.setMessage(nil)
                case .pending:
                    self.setMessage("Purchase approval is pending.")
                @unknown default:
                    self.setMessage("The purchase could not be completed.")
                }
            } catch {
                self.setMessage("The Brass Horn is unavailable right now. Try again when you’re online.")
            }
        }
    }

    /// Synchronizes with the App Store, then re-reads verified entitlements.
    func restore() {
        guard !busy else { return }
        setBusy(true)
        Task { [weak self] in
            guard let self else { return }
            defer { self.setBusy(false) }
            do {
                try await AppStore.sync()
                await self.refreshOwnership()
                self.setMessage(self.owned ? "Brass Horn restored." : "No Brass Horn purchase was found.")
            } catch {
                // Preserve the last verified entitlement when the device is
                // offline or StoreKit cannot complete synchronization.
                await self.refreshOwnership()
                self.setMessage("Couldn’t restore purchases. Check your connection and try again.")
            }
        }
    }

    private func loadProduct() async {
        do {
            let loaded = try await Product.products(for: [Self.productID])
            guard let brassHorn = loaded.first(where: { $0.id == Self.productID }) else {
                product = nil
                price = nil
                setMessage("Brass Horn is not available right now.")
                return
            }
            product = brassHorn
            price = brassHorn.displayPrice
            setMessage(nil)
            onChange?()
        } catch {
            // Keep price unset until StoreKit can provide its localized value.
            setMessage("Price unavailable. Connect to the App Store and try again.")
        }
    }

    private func getProduct() async throws -> Product {
        if let product { return product }
        let loaded = try await Product.products(for: [Self.productID])
        guard let brassHorn = loaded.first(where: { $0.id == Self.productID }) else {
            throw StoreError.productUnavailable
        }
        product = brassHorn
        price = brassHorn.displayPrice
        onChange?()
        return brassHorn
    }

    private func refreshOwnership() async {
        var hasEntitlement = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == Self.productID,
                  transaction.revocationDate == nil else { continue }
            hasEntitlement = true
            break
        }
        setOwned(hasEntitlement)
    }

    private func process(_ result: VerificationResult<Transaction>) async {
        switch result {
        case .verified(let transaction):
            guard transaction.productID == Self.productID else { return }
            await refreshOwnership()
            await transaction.finish()
        case .unverified:
            // Unverified transactions never grant the paid benefit.
            await refreshOwnership()
            setMessage("Purchase could not be verified.")
        }
    }

    private func setOwned(_ value: Bool) {
        guard owned != value else { return }
        owned = value
        onChange?()
    }

    private func setBusy(_ value: Bool) {
        guard busy != value else { return }
        busy = value
        onChange?()
    }

    private func setMessage(_ value: String?) {
        guard message != value else { return }
        message = value
        onChange?()
    }

    private enum StoreError: Error {
        case productUnavailable
    }
}
