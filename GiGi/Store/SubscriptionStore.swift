import StoreKit
import Foundation
import Observation

@Observable
final class SubscriptionStore {

    static let monthlyId = "com.johnnassar.GiGi.pro.monthly"
    static let annualId  = "com.johnnassar.GiGi.pro.annual"

    var isPro: Bool = false
    var isProStatusLoaded: Bool = false
    var monthly: Product?
    var annual: Product?
    /// Length of the free trial, e.g. "6 months", by product ID. Only offers this user is eligible for.
    var trials: [String: String] = [:]
    var isLoading: Bool = false
    var errorMessage: String?
    var showPaywall: Bool = false

    private var transactionListener: Task<Void, Never>?

    init() {
        transactionListener = listenForTransactions()
        Task {
            await loadProducts()
            await refreshStatus()
        }
    }

    deinit { transactionListener?.cancel() }

    @MainActor
    func loadProducts() async {
        do {
            let products = try await Product.products(for: [Self.monthlyId, Self.annualId])
            monthly = products.first { $0.id == Self.monthlyId }
            annual  = products.first { $0.id == Self.annualId }
        } catch {
            // Products unavailable in sandbox or simulator without StoreKit config
        }
        await loadTrials()
    }

    @MainActor
    private func loadTrials() async {
        var found: [String: String] = [:]
        for product in [monthly, annual].compactMap({ $0 }) {
            guard let sub = product.subscription,
                  let offer = sub.introductoryOffer, offer.paymentMode == .freeTrial,
                  await sub.isEligibleForIntroOffer else { continue }
            found[product.id] = Self.lengthText(offer.period, count: offer.periodCount)
        }
        trials = found
    }

    private static func lengthText(_ period: Product.SubscriptionPeriod, count: Int) -> String? {
        let n = period.value * count
        var parts = DateComponents()
        switch period.unit {
        case .day:   parts.day = n
        case .week:  parts.weekOfMonth = n
        case .month: parts.month = n
        case .year:  parts.year = n
        @unknown default: return nil
        }
        let f = DateComponentsFormatter()
        f.unitsStyle = .full
        f.allowedUnits = [.day, .weekOfMonth, .month, .year]
        return f.string(from: parts)
    }

    @MainActor
    func refreshStatus() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let tx) = result else { continue }
            if (tx.productID == Self.monthlyId || tx.productID == Self.annualId),
               tx.revocationDate == nil {
                active = true
            }
        }
        isPro = active
        isProStatusLoaded = true
    }

    /// Buys a plan, fetching it first if the App Store couldn't be reached earlier.
    @MainActor
    func purchase(planId: String) async {
        errorMessage = nil
        if [monthly, annual].allSatisfy({ $0?.id != planId }) {
            isLoading = true
            await loadProducts()
            isLoading = false
        }
        guard let product = [monthly, annual].compactMap({ $0 }).first(where: { $0.id == planId }) else {
            errorMessage = String(localized: "Couldn't reach the App Store. Check your connection and try again.")
            return
        }
        await purchase(product)
    }

    @MainActor
    func purchase(_ product: Product) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard case .verified(let tx) = verification else { return }
                await tx.finish()
                await refreshStatus()
                await loadTrials()
                if isPro { showPaywall = false }
            case .userCancelled: break
            case .pending: break
            @unknown default: break
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    func restore() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        await refreshStatus()
        if isPro { showPaywall = false }
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task.detached { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let tx) = result else { continue }
                await tx.finish()
                await self?.refreshStatus()
            }
        }
    }
}
