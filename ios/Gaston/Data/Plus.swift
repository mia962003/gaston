import Foundation
import StoreKit
import SwiftData

/// Gaston Plus: the subscription, read from the App Store (or Xcode's fake store when run from Xcode).
@MainActor @Observable
final class Plus {
    static let shared = Plus()
    static let yearlyID = "com.miapellegrini.gaston.plus.yearly"
    static let monthlyID = "com.miapellegrini.gaston.plus.monthly"
    /// Words a free account can save itself (Gaston packs don't count, they're Plus only).
    static let freeWords = 5

    enum State: Equatable { case free, trial, active, cancelled, billingIssue }

    private(set) var products: [Product] = []
    private(set) var state: State = .free
    /// End of the trial or of the current period.
    private(set) var renewsOn: Date?
    private(set) var plan: String?           // product id
    private(set) var trialEligible = true
    private var updates: Task<Void, Never>?

    var isPlus: Bool {
        if let forced = ScreenshotMode.plusState { return forced != .free }
        return state != .free
    }
    var shownState: State { ScreenshotMode.plusState ?? state }

    var yearly: Product? { products.first { $0.id == Self.yearlyID } }
    var monthly: Product? { products.first { $0.id == Self.monthlyID } }

    private init() {}

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let t) = update { await t.finish() }
                await self?.refresh()
            }
        }
        Task { await load(); await refresh() }
    }

    func load() async {
        guard products.isEmpty else { return }
        products = (try? await Product.products(for: [Self.yearlyID, Self.monthlyID])) ?? []
        if let sub = yearly?.subscription { trialEligible = await sub.isEligibleForIntroOffer }
    }

    /// Reads the current entitlement and renewal state.
    func refresh() async {
        var newState: State = .free
        var date: Date?
        var id: String?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.productType == .autoRenewable, t.revocationDate == nil else { continue }
            id = t.productID
            date = t.expirationDate
            newState = t.offer?.paymentMode == .freeTrial ? .trial : .active
        }
        if newState != .free, let product = products.first(where: { $0.id == id }) ?? yearly,
           let sub = product.subscription, let status = (try? await sub.status)?.first {
            if case .verified(let info) = status.renewalInfo {
                if !info.willAutoRenew { newState = .cancelled }
                if info.isInBillingRetry || status.state == .inGracePeriod { newState = .billingIssue }
            }
        }
        state = newState
        renewsOn = date
        plan = id
        if let sub = yearly?.subscription { trialEligible = await sub.isEligibleForIntroOffer }
    }

    enum PurchaseResult { case done, cancelled, pending, failed }

    func purchase(_ product: Product) async -> PurchaseResult {
        do {
            switch try await product.purchase() {
            case .success(.verified(let t)):
                await t.finish()
                await refresh()
                return .done
            case .success(.unverified):
                return .failed
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    func restore() async -> Bool {
        try? await AppStore.sync()
        await refresh()
        return isPlus
    }

    /// Words the user saved themselves (Gaston packs excluded).
    static func ownWords(_ words: [SavedWord]) -> Int { words.filter { $0.source != "pack" }.count }

    /// True when a free user has used up their 5 words.
    func atWordLimit(_ words: [SavedWord]) -> Bool { !isPlus && Self.ownWords(words) >= Self.freeWords }
    func atWordLimit(context: ModelContext) -> Bool {
        atWordLimit((try? context.fetch(FetchDescriptor<SavedWord>())) ?? [])
    }
}

/// Prices as the paywall shows them, from the App Store, or the US prices when it hasn't answered.
struct PlusPrices {
    let yearly: String
    let yearlyMonthly: String
    let monthly: String
    let savePercent: Int

    @MainActor init(_ plus: Plus = .shared) {
        if let y = plus.yearly, let m = plus.monthly {
            yearly = y.displayPrice
            monthly = m.displayPrice
            yearlyMonthly = (y.price / 12).formatted(y.priceFormatStyle) + "/mo"
            let full = m.price * 12
            savePercent = full > 0 ? Int(NSDecimalNumber(decimal: (full - y.price) / full * 100).doubleValue.rounded()) : 50
        } else {
            yearly = "$29.99"; monthly = "$4.99"; yearlyMonthly = "$2.50/mo"; savePercent = 50
        }
    }
}
