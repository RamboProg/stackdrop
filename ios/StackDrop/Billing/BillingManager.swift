import Foundation
import StoreKit

/** `BillingManager.Listener` in Kotlin. Swift 5 can't nest a protocol in a class, so it lives here. */
protocol BillingManagerListener: AnyObject {
    /** Called on every launch once the App Store answers, and after a purchase. */
    func onPremiumChanged(_ owned: Bool)

    /** The localized price, e.g. "$2.99", or nil when the product is not available. */
    func onPrice(_ price: String?)

    func onMessage(_ message: String)
}

/**
 * StoreKit 2 for the one-time "premium" product (no banner or between-run ads, and the gold app
 * icon). The App Store is the source of truth: ownership is re-checked on every launch and every
 * return to the app, so reinstalls, new phones, refunds and Ask to Buy purchases that complete in
 * the background are handled. All listener calls arrive on the main thread.
 * Port of `BillingManager.kt` (Google Play Billing).
 */
final class BillingManager {

    typealias Listener = BillingManagerListener

    /** Held weakly: the listener is the view controller that owns this manager. */
    private weak var listener: Listener?

    private var product: Product? = nil
    private var started = false
    private var ended = false
    private var loadingProduct = false
    private var restoring = false
    private var updates: Task<Void, Never>? = nil

    /** The last answer given to the listener, so an explicit restore can say "already active". */
    private var lastOwned: Bool? = nil

    init(_ listener: Listener) {
        self.listener = listener
    }

    func start() {
        if ended || started { return }
        started = true
        // Purchases finished outside the purchase sheet: Ask to Buy approvals, purchases on another
        // device, refunds and revocations.
        updates = Task { @MainActor [weak self] in
            for await result in Transaction.updates {
                guard let self = self, !self.ended else { return }
                self.onTransactionUpdate(result)
            }
        }
        loadProduct()
        restore()
    }

    func buy() {
        guard let details = product else {
            listener?.onMessage("Premium isn't available right now")
            loadProduct()
            return
        }
        Task { @MainActor [weak self] in
            let result: Product.PurchaseResult
            do {
                result = try await details.purchase()
            } catch {
                Log.w(BillingManager.TAG, "Purchase failed", error)
                self?.listener?.onMessage("Purchase didn't go through")
                return
            }
            guard let self = self, !self.ended else { return }
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    self.handle(transaction)
                    await transaction.finish()
                case .unverified(let transaction, let error):
                    // StoreKit couldn't vouch for it, so premium stays locked.
                    Log.w(BillingManager.TAG, "Unverified purchase \(transaction.id)", error)
                    self.listener?.onMessage("Purchase didn't go through")
                }
            case .pending:
                self.listener?.onMessage("Purchase pending. Premium unlocks once it completes")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        }
    }

    /** On returning to the app: picks up purchases that completed meanwhile, or retries setup. */
    func refresh() {
        if !started { return start() }
        if product == nil { loadProduct() }
        restore()
    }

    /**
     * The Restore Purchases control App Store review asks for: syncs with the App Store (which may
     * ask the player to sign in), then checks ownership again and says what it found.
     */
    func restorePurchases() {
        Task { @MainActor [weak self] in
            do {
                try await AppStore.sync()
            } catch {
                // Backing out of the App Store sign-in needs no message.
                if case .userCancelled? = error as? StoreKitError { return }
                Log.w(BillingManager.TAG, "Restore failed", error)
                self?.listener?.onMessage("Couldn't restore purchases. Try again")
                return
            }
            guard let self = self, !self.ended else { return }
            let before = self.lastOwned
            self.restore { owned in
                if owned == nil { return }
                if owned == false {
                    self.listener?.onMessage("No premium purchase found for this Apple ID")
                } else if before == true {
                    self.listener?.onMessage("Premium is already active")
                }
            }
        }
    }

    func end() {
        ended = true
        updates?.cancel()
        updates = nil
    }

    private func onTransactionUpdate(_ result: VerificationResult<Transaction>) {
        guard case .verified(let transaction) = result else {
            Log.w(BillingManager.TAG, "Unverified transaction update")
            return
        }
        if transaction.productID == BillingManager.PREMIUM_ID {
            if transaction.revocationDate != nil {
                // Refunded or revoked: entitlements decide, as on every return to the app.
                restore()
            } else {
                handle(transaction)
            }
        }
        Task { await transaction.finish() }
    }

    private func loadProduct() {
        if loadingProduct || ended { return }
        loadingProduct = true
        Task { @MainActor [weak self] in
            let products: [Product]
            do {
                products = try await Product.products(for: [BillingManager.PREMIUM_ID])
            } catch {
                self?.loadingProduct = false
                Log.i(BillingManager.TAG, "Product details unavailable: \(error)")
                return
            }
            guard let self = self else { return }
            self.loadingProduct = false
            if self.ended { return }
            self.product = products.first
            self.listener?.onPrice(self.product?.displayPrice)
        }
    }

    /**
     * Reads the current entitlements. Only a definite answer may take premium away: an entitlement
     * StoreKit couldn't verify leaves it as it was. [done] gets the answer, nil when there was none.
     */
    private func restore(_ done: ((Bool?) -> Void)? = nil) {
        if restoring && done == nil { return }
        restoring = true
        Task { @MainActor [weak self] in
            var owned = false
            var uncertain = false
            for await result in Transaction.currentEntitlements {
                switch result {
                case .verified(let transaction):
                    if transaction.productID == BillingManager.PREMIUM_ID && transaction.revocationDate == nil {
                        owned = true
                    }
                case .unverified(let transaction, let error):
                    if transaction.productID == BillingManager.PREMIUM_ID {
                        Log.w(BillingManager.TAG, "Unverified entitlement", error)
                        uncertain = true
                    }
                }
            }
            guard let self = self else { return }
            self.restoring = false
            if self.ended { return }
            if !owned && uncertain {
                done?(nil)
                return
            }
            self.report(owned)
            done?(owned)
        }
    }

    private func handle(_ transaction: Transaction) {
        if transaction.productID != BillingManager.PREMIUM_ID { return }
        if transaction.revocationDate == nil { report(true) }
    }

    private func report(_ owned: Bool) {
        lastOwned = owned
        listener?.onPremiumChanged(owned)
    }

    /** Create a non-consumable in-app purchase with exactly this product ID in App Store Connect. */
    static let PREMIUM_ID = "premium"
    private static let TAG = "Billing"
}
