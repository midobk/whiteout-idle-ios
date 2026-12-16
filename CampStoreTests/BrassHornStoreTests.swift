#if DEBUG && targetEnvironment(simulator)
import StoreKit
import StoreKitTest
import XCTest
@testable import Whiteout3DTest

/// The test app owns its own StoreKit test session. All simulated purchases
/// and refunds go through SKTestSession.
final class BrassHornStoreTests: XCTestCase {
    @MainActor
    func testLocalCatalogMatchesThePermanentUpgrade() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Frostwood", withExtension: "storekit"))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let products = try XCTUnwrap(root["products"] as? [[String: Any]])
        XCTAssertEqual(products.count, 1)
        let horn = try XCTUnwrap(products.first)
        XCTAssertEqual(horn["productID"] as? String, BrassHornStore.productID)
        XCTAssertEqual(horn["type"] as? String, "NonConsumable")
        XCTAssertEqual(horn["displayPrice"] as? String, "4.99")
    }

    @MainActor
    func testLocalPurchaseReopenAndRefund() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Frostwood", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true
        // Some simulator runtimes reject every SKTestSession mutation from
        // xcodebuild (FB22237318). Never fall back to a live App Store flow.
        let os = ProcessInfo.processInfo.operatingSystemVersion
        if os.majorVersion == 26, (3...5).contains(os.minorVersion), !session.disableDialogs {
            throw XCTSkip("The simulator rejected local StoreKit configuration. Run in an Xcode debug session with StoreKit testing available.")
        }
        XCTAssertTrue(session.disableDialogs)
        session.clearTransactions()
        defer {
            session.clearTransactions()
            session.resetToDefaultState()
        }

        let store = BrassHornStore()
        store.load()
        try await waitUntil { !store.busy }
        XCTAssertFalse(store.owned)

        let sale = try await session.buyProduct(identifier: BrassHornStore.productID)
        XCTAssertNotNil(store.price, store.message ?? "No local StoreKit price")
        try await waitUntil { store.owned }
        let reopened = BrassHornStore()
        try await waitUntil { reopened.owned }
        try session.refundTransaction(identifier: UInt(sale.id))
        try await waitUntil { !reopened.owned }
    }

    @MainActor
    private func waitUntil(file: StaticString = #filePath, line: UInt = #line,
                           _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(15)
        while !condition() {
            guard Date() < deadline else {
                XCTFail("Timed out waiting for StoreKit", file: file, line: line)
                return
            }
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}
#endif
