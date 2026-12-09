import Foundation
import StoreKit
import Supabase

extension Notification.Name {
    /// Posted after the server credits a coin purchase. `userInfo["balance"]` holds the new balance.
    static let coinBalanceDidChange = Notification.Name("TuneTown.coinBalanceDidChange")
}

/// Sells coin packs and the one-time starter pack with StoreKit 2.
///
/// Coins are credited by the `redeem-coin-purchase` edge function, which checks Apple's signed
/// transaction and credits each transaction once. A transaction is finished only after the server
/// confirms it (or says retrying can never work), so coins aren't lost if the app is killed or the
/// network drops mid-purchase: the transaction comes back through `Transaction.unfinished` or
/// `Transaction.updates` and is redeemed then.
///
/// This service only touches its own product ids. Subscriptions stay with Superwall.
@MainActor
final class CoinStoreService: ObservableObject {
    static let shared = CoinStoreService()

    static let starterPackId = "com.liglius.tunetown.starterpack"

    /// Coins credited per product. Must match COIN_PRODUCTS in the edge function.
    static let coinsByProduct: [String: Int] = [
        "com.liglius.tunetown.coins.300": 300,
        "com.liglius.tunetown.coins.1100": 1100,
        "com.liglius.tunetown.coins.4000": 4000,
        "com.liglius.tunetown.coins.9000": 9000,
        starterPackId: 1000,
    ]

    @Published private(set) var coinPacks: [Product] = []
    @Published private(set) var starterPack: Product?
    @Published private(set) var ownsStarterPack = false
    @Published private(set) var isLoading = false
    @Published private(set) var purchasingProductId: String?

    private var updatesTask: Task<Void, Never>?
    private var redeemingTransactionIds = Set<UInt64>()

    private init() {}

    enum PurchaseOutcome {
        case credited(coins: Int, balance: Int)
        case alreadyCredited
        case pending
        case cancelled
    }

    enum CoinStoreError: LocalizedError {
        case notSignedIn
        case redeemFailed(String)

        var errorDescription: String? {
            switch self {
            case .notSignedIn:
                return "Sign in to buy coins."
            case .redeemFailed(let reason):
                return "We couldn't add your coins yet (\(reason)). If you were charged, they'll be added automatically next time you open the app."
            }
        }
    }

    // MARK: - Setup

    /// Starts listening for transactions that finish outside a purchase call (Ask to Buy approvals,
    /// purchases interrupted by a crash, purchases made on another device) and redeems any left over
    /// from earlier launches. Call once at launch; calling again does nothing.
    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(result)
            }
        }
        Task { await redeemUnfinished() }
    }

    /// Redeems coin transactions that were paid for but never confirmed by the server.
    /// Also call this after sign-in, since redeeming needs the signed-in user.
    func redeemUnfinished() async {
        for await result in Transaction.unfinished {
            await handle(result)
        }
    }

    func loadProducts() async {
        guard coinPacks.isEmpty || starterPack == nil else {
            await refreshStarterPackOwnership()
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let products = try await Product.products(for: Array(Self.coinsByProduct.keys))
            starterPack = products.first { $0.id == Self.starterPackId }
            coinPacks = products
                .filter { $0.id != Self.starterPackId }
                .sorted { (Self.coinsByProduct[$0.id] ?? 0) < (Self.coinsByProduct[$1.id] ?? 0) }
        } catch {
            print("❌ [CoinStore] Failed to load products: \(error)")
        }
        await refreshStarterPackOwnership()
    }

    /// Re-reads what this Apple ID owns, after Restore Purchases.
    func refreshOwnership() async {
        await refreshStarterPackOwnership()
    }

    private func refreshStarterPackOwnership() async {
        if case .verified = await Transaction.latest(for: Self.starterPackId) {
            ownsStarterPack = true
        }
    }

    // MARK: - Purchase

    func purchase(_ product: Product) async throws -> PurchaseOutcome {
        guard let userId = try? await SupabaseManager.client.auth.session.user.id else {
            throw CoinStoreError.notSignedIn
        }

        purchasingProductId = product.id
        defer { purchasingProductId = nil }
        EventLogger.log("coin_purchase_started", ["product": .string(product.id)])

        // appAccountToken ties the purchase to this account; the server rejects a mismatch.
        let result = try await product.purchase(options: [.appAccountToken(userId)])

        switch result {
        case .success(let verification):
            return try await redeem(verification, userId: userId)
        case .pending:
            // Ask to Buy or a payment that needs action. Transaction.updates delivers it later.
            return .pending
        case .userCancelled:
            EventLogger.log("coin_purchase_cancelled", ["product": .string(product.id)])
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    // MARK: - Redeeming

    private func handle(_ verification: VerificationResult<Transaction>) async {
        let transaction = verification.unsafePayloadValue
        // Subscription renewals and Ask to Buy approvals: Superwall finishes these; we only tell
        // the server so Pro or Boost stays on without waiting for the webhook.
        if SubscriptionSyncService.productIds.contains(transaction.productID) {
            if NativePaywalls.isOn {
                // Our own purchases: nobody else finishes them, so it is done here once the
                // server has seen the transaction.
                await SubscriptionStore.shared.settle(verification)
            } else {
                await SubscriptionSyncService.shared.sync(force: true)
            }
            return
        }
        guard Self.coinsByProduct[transaction.productID] != nil else { return }
        guard let userId = try? await SupabaseManager.client.auth.session.user.id else { return }
        // Bought while signed in to a different account: leave it for that account to redeem.
        if let token = transaction.appAccountToken, token != userId { return }
        _ = try? await redeem(verification, userId: userId)
    }

    private func redeem(_ verification: VerificationResult<Transaction>, userId: UUID) async throws -> PurchaseOutcome {
        let transaction = verification.unsafePayloadValue

        // A purchase call and the updates listener can both see the same transaction.
        guard !redeemingTransactionIds.contains(transaction.id) else { return .alreadyCredited }
        redeemingTransactionIds.insert(transaction.id)
        defer { redeemingTransactionIds.remove(transaction.id) }

        struct RedeemRequest: Encodable {
            let signedTransaction: String
        }
        struct RedeemResponse: Decodable {
            let credited: Bool
            let coins: Int
            let balance: Int?
        }
        struct RedeemError: Decodable {
            let error: String?
            let final: Bool?
        }

        do {
            // The server checks Apple's signature itself, so the raw JWS is sent even if the
            // local check failed; the server then rejects it as final.
            let response: RedeemResponse = try await EdgeFunctionClient.call(
                "redeem-coin-purchase",
                body: RedeemRequest(signedTransaction: verification.jwsRepresentation)
            )
            await transaction.finish()
            if response.credited {
                EventLogger.log("coin_purchase_completed", [
                    "product": .string(transaction.productID),
                    "coins": .number(Double(response.coins)),
                ])
            }

            if transaction.productID == Self.starterPackId {
                ownsStarterPack = true
            }
            if let balance = response.balance {
                NotificationCenter.default.post(
                    name: .coinBalanceDidChange,
                    object: nil,
                    userInfo: ["balance": balance]
                )
            }
            print("✅ [CoinStore] \(transaction.productID): credited=\(response.credited) coins=\(response.coins)")
            if response.credited {
                logRevenue(for: transaction, coins: response.coins)
            }
            return response.credited
                ? .credited(coins: response.coins, balance: response.balance ?? 0)
                : .alreadyCredited
        } catch EdgeFunctionError.httpError(_, let data) {
            let decoded = try? JSONDecoder().decode(RedeemError.self, from: data)
            let reason = decoded?.error ?? "server_error"
            if decoded?.final == true {
                // Retrying can never succeed (refunded, wrong account, unknown product...).
                await transaction.finish()
                print("⚠️ [CoinStore] Finished unredeemable transaction \(transaction.id): \(reason)")
            }
            throw CoinStoreError.redeemFailed(reason)
        } catch {
            // Network or decoding trouble: keep the transaction unfinished so it's retried.
            throw CoinStoreError.redeemFailed(error.localizedDescription)
        }
    }

    // MARK: - Attribution

    /// Reports a coin purchase to AppsFlyer as real revenue. Called only when the server credits
    /// the transaction, which happens once per transaction, so a purchase is never counted twice.
    private func logRevenue(for transaction: Transaction, coins: Int) {
        // Sandbox and TestFlight purchases cost nothing.
        guard transaction.environment == .production else { return }
        guard let price = transaction.price, let currency = transaction.currency?.identifier else {
            print("⚠️ [CoinStore] No price on transaction \(transaction.id); revenue not logged")
            return
        }
        AppsFlyerService.shared.logPurchase(
            revenue: NSDecimalNumber(decimal: price).doubleValue,
            currency: currency,
            transactionId: String(transaction.id),
            additionalParameters: [
                "af_content_id": transaction.productID,
                "af_content_type": "coin_pack",
                "af_quantity": 1,
                "coins": coins
            ]
        )
    }

    // MARK: - Display helpers

    static func coins(for product: Product) -> Int {
        coinsByProduct[product.id] ?? 0
    }
}
