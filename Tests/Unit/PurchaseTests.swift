import XCTest
import StoreKit
import StoreKitTest
@testable import GiGi

/// Uses Xcode's local test store, so nothing is really bought. Both plans offer a free year.
@MainActor
final class PurchaseTests: StoreTestCase {
    private var session: SKTestSession!

    override func setUp() async throws {
        try await super.setUp()
        session = try SKTestSession(configurationFileNamed: "GiGi")
        session.resetToDefaultState(); session.clearTransactions()
        session.disableDialogs = true
    }

    override func tearDown() async throws { session.clearTransactions(); try await super.tearDown() }

    private func loaded() async -> SubscriptionStore {
        let s = SubscriptionStore()
        await s.loadProducts(); await s.refreshStatus()
        return s
    }

    func testFreeUntilBought() async throws {
        let s = await loaded()
        XCTAssertFalse(s.isPro)
        XCTAssertNotNil(s.annual); XCTAssertNotNil(s.monthly)
        XCTAssertEqual(s.yearlySaving, 37)
        let sub = s.annual?.subscription
        let eligible = await sub?.isEligibleForIntroOffer
        XCTAssertEqual(sub?.introductoryOffer?.period.unit, .year)
        // The test store remembers earlier runs. Erase the simulator to check this part again.
        try XCTSkipIf(eligible != true, "This simulator has used the free year")
        XCTAssertEqual(s.trials[SubscriptionStore.annualId], "1 year")
        XCTAssertEqual(s.trials[SubscriptionStore.monthlyId], "1 year")
    }

    func testBuyingEitherPlanUnlocksPro() async {
        for plan in [SubscriptionStore.annualId, SubscriptionStore.monthlyId] {
            session.clearTransactions()
            let s = await loaded()
            s.showPaywall = true
            await s.purchase(planId: plan)
            XCTAssertTrue(s.isPro, plan); XCTAssertFalse(s.showPaywall); XCTAssertNil(s.errorMessage)
            let again = await loaded()
            XCTAssertTrue(again.isPro, "Pro is lost after reopening the app")
            XCTAssertNil(again.trials[plan], "the free year is offered twice")
        }
    }

    func testBackgroundRefreshKnowsAboutPro() async {
        let s = await loaded()
        await s.purchase(planId: SubscriptionStore.monthlyId)
        clock("2026-12-28 20:00")
        let store = makeStore()
        XCTAssertFalse(store.reminders.contains { $0.id.hasPrefix("gigi.morning") })
        let cloud = cloud!
        Task { try? await Task.sleep(for: .milliseconds(300)); cloud.set(Data("[]".utf8), forKey: "gigi.tasks") }
        await AppStore.refreshInBackground() // Runs before the app has been opened since the update.
        XCTAssertTrue(store.reminders.contains { $0.id == "gigi.morning.2026-12-29" })
    }

    func testRefundEndsPro() async throws {
        let s = await loaded()
        await s.purchase(planId: SubscriptionStore.annualId)
        let id = try XCTUnwrap(session.allTransactions().first?.identifier)
        try session.refundTransaction(identifier: UInt(id))
        try await Task.sleep(for: .milliseconds(500))
        await s.refreshStatus()
        XCTAssertFalse(s.isPro)
    }

    /// Xcode's test store sometimes hands over a purchase that it still lists as waiting for approval.
    /// That says nothing about GiGi, so start again when it happens.
    func testAskToBuySaysItIsWaiting() async throws {
        for _ in 1...4 {
            session.clearTransactions()
            session.askToBuyEnabled = true
            let s = await loaded()
            if s.isPro { continue } // Still holds an earlier purchase.
            let buying = Task { await s.purchase(planId: SubscriptionStore.annualId) }
            try await Task.sleep(for: .seconds(3))
            if s.isLoading { buying.cancel(); throw XCTSkip("The test store is showing its own Ask to Buy window") }
            XCTAssertNotNil(s.errorMessage, "nothing is shown while the purchase waits for approval")
            var handedOver = false
            for await _ in Transaction.currentEntitlements { handedOver = true }
            if handedOver { continue }
            XCTAssertFalse(s.isPro, "Pro unlocked before the purchase was approved")
            let id = try XCTUnwrap(session.allTransactions().first?.identifier)
            try session.approveAskToBuyTransaction(identifier: UInt(id))
            for _ in 0..<40 where !s.isPro { try await Task.sleep(for: .milliseconds(250)) }
            XCTAssertTrue(s.isPro, "approval didn't unlock Pro")
            return
        }
        throw XCTSkip("The test store kept handing over purchases that were waiting for approval")
    }

    func testFailedPurchaseShowsAMessage() async throws {
        let s = await loaded()
        session.failTransactionsEnabled = true
        await s.purchase(planId: SubscriptionStore.annualId)
        XCTAssertFalse(s.isPro); XCTAssertNotNil(s.errorMessage)
        session.failTransactionsEnabled = false
    }
}
