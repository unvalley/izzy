import StoreKit
import StoreKitTest
import XCTest
@testable import Izzy

@MainActor final class PurchaseStoreTests: XCTestCase {
    private func session() throws -> SKTestSession {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Izzy", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        session.storefront = "JPN"
        session.locale = Locale(identifier: "ja_JP")
        // StoreKitTest setters may only log failures when the test service is
        // unavailable. Do not continue into a real Apple account dialog.
        return try XCTUnwrap(session.disableDialogs ? session : nil,
                             "StoreKit test configuration was not applied. Run in a working Xcode StoreKit environment; no purchase was attempted.")
    }

    func testPurchaseRelaunchRestoreAndRefund() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let store = PurchaseStore()
        await store.start()
        XCTAssertFalse(store.hasFullAccess)
        XCTAssertNil(store.ticket, "the free plan has no ticket")
        XCTAssertFalse(store.isChecking)
        let product = try XCTUnwrap(store.product)
        XCTAssertEqual(product.id, AccessPolicy.productID)
        XCTAssertEqual(product.price, 1_900)
        XCTAssertEqual(product.type, .nonConsumable)
        await store.purchase()
        XCTAssertTrue(store.hasFullAccess)
        guard case .owned(let since?, let paid?) = store.ticket else { return XCTFail("a purchase prints its date and amount") }
        XCTAssertEqual(since.timeIntervalSinceNow, 0, accuracy: 60)
        XCTAssertEqual(paid.filter(\.isNumber), "1900")
        let relaunched = PurchaseStore()
        await relaunched.start()
        XCTAssertTrue(relaunched.hasFullAccess)
        XCTAssertEqual(relaunched.ticket, store.ticket, "the ticket reads the same after a relaunch or on another device")
        await relaunched.restore()
        XCTAssertEqual(relaunched.notice, .restored)
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: transaction.identifier)
        for _ in 0..<30 {
            if !store.hasFullAccess && !relaunched.hasFullAccess { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertFalse(store.hasFullAccess, "Transaction updates must revoke access without relaunch.")
        XCTAssertNil(store.ticket, "a refund takes the ticket back")
        XCTAssertFalse(relaunched.hasFullAccess)
        await relaunched.restore()
        XCTAssertEqual(relaunched.notice, .nothingToRestore)
    }

    /// The moment before the App Store has answered, so it needs no StoreKit session.
    func testAnOwnersAppOpensWithProBeforeTheAppStoreAnswers() throws {
        let suite = "PurchaseStoreTests.remembered"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertFalse(PurchaseStore(defaults: defaults).hasFullAccess)

        let bought = Date.now.addingTimeInterval(-90 * 86_400)
        defaults.set(ProRecord(purchase: .init(on: bought, paid: "¥1,900")).saved, forKey: PurchaseStore.recordKey)
        let owner = PurchaseStore(defaults: defaults)
        XCTAssertTrue(owner.isPurchased)
        XCTAssertEqual(owner.ticket, .owned(since: bought, paid: "¥1,900"))
        XCTAssertTrue(owner.isChecking, "the App Store is still asked")

        let yesterday = Date.now.addingTimeInterval(-86_400)
        defaults.set(ProRecord(trialStarted: yesterday).saved, forKey: PurchaseStore.recordKey)
        let trying = PurchaseStore(defaults: defaults)
        XCTAssertTrue(trying.isTrialing)
        XCTAssertEqual(trying.ticket, .trial(starts: yesterday, ends: AccessPolicy.trialEnd(startedAt: yesterday)))

        defaults.set(ProRecord(trialStarted: .distantPast).saved, forKey: PurchaseStore.recordKey)
        XCTAssertFalse(PurchaseStore(defaults: defaults).hasFullAccess, "an ended trial opens nothing")
    }

    func testTheTrialOpensProOnceAndBuyingStaysOpen() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let store = PurchaseStore()
        await store.start()
        XCTAssertEqual(store.trialProduct?.price, 0)
        XCTAssertTrue(store.canStartTrial)
        let started = Date.now
        await store.startTrial()
        XCTAssertTrue(store.hasFullAccess)
        XCTAssertTrue(store.isTrialing)
        XCTAssertFalse(store.isPurchased)
        XCTAssertFalse(store.canStartTrial, "one trial per Apple Account")
        let ends = try XCTUnwrap(store.trialEnds)
        XCTAssertEqual(ends.timeIntervalSince(started), TimeInterval(AccessPolicy.trialDays) * 86_400, accuracy: 60)
        guard case .trial(let starts, ends) = store.ticket else { return XCTFail("the trial has a pass of its own") }
        XCTAssertEqual(starts.timeIntervalSince(started), 0, accuracy: 60)

        // A trial restored on another device keeps its original dates, and is not a purchase to restore.
        let relaunched = PurchaseStore()
        await relaunched.start()
        XCTAssertTrue(relaunched.isTrialing)
        XCTAssertEqual(relaunched.trialEnds, store.trialEnds)
        let purchasedAfterTrial = await relaunched.refresh(now: ends.addingTimeInterval(1))
        XCTAssertFalse(purchasedAfterTrial)
        XCTAssertFalse(relaunched.hasFullAccess, "an ended trial opens nothing")
        XCTAssertFalse(relaunched.isTrialing)
        XCTAssertFalse(relaunched.canStartTrial, "an ended trial is not offered again")

        await store.purchase()
        XCTAssertTrue(store.isPurchased)
        XCTAssertFalse(store.isTrialing)
        guard case .owned = store.ticket else { return XCTFail("buying during the trial replaces the pass with the ticket") }
    }

    func testPendingPurchaseUnlocksOnlyAfterApproval() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        session.askToBuyEnabled = true
        let store = PurchaseStore()
        await store.start()
        await store.purchase()
        XCTAssertFalse(store.hasFullAccess)
        XCTAssertEqual(store.notice, .pending)
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.approveAskToBuyTransaction(identifier: transaction.identifier)
        for _ in 0..<30 {
            if store.hasFullAccess { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertTrue(store.hasFullAccess)
    }
}
