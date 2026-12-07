import Foundation
import StoreKit

extension Notification.Name {
    /// Posted when a sync changed the account's Pro or Boost access on the server.
    static let subscriptionAccessDidChange = Notification.Name("TuneTown.subscriptionAccessDidChange")
}

/// Tells the server which Pro and Boost subscriptions this Apple ID owns, so they unlock right
/// away instead of only when Superwall's webhook arrives (it was paused for months without anyone
/// noticing, and purchases unlocked nothing in that time).
///
/// Sends Apple's signed transactions to the `sync-subscriptions` edge function, which verifies
/// them and ties each subscription to the first account that syncs it. Runs after a paywall
/// closes, after Restore Purchases, on sign-in, when the app comes to the foreground and when
/// StoreKit reports a renewal. Nothing is sent when the device has no subscriptions.
@MainActor
final class SubscriptionSyncService {
    static let shared = SubscriptionSyncService()

    /// Must match SUBSCRIPTION_PRODUCTS in the sync-subscriptions edge function.
    static let productIds: Set<String> = [
        "com.liglius.tunetown.lifetime",
        "com.liglius.tunetown.pro.monthly",
        "com.liglius.tunetown.pro.weekly",
        "com.liglius.tunetown.pro.yearly",
        "com.liglius.tunetown.pro.annual",
        "com.liglius.tunetown.boost.weekly",
        "com.liglius.tunetown.boost.monthly",
    ]

    /// Foreground syncs closer together than this are skipped; purchase and restore syncs always run.
    private let minimumInterval: TimeInterval = 60
    private var lastSyncAt: Date?

    private init() {}

    /// - Parameter force: Run even if a sync happened recently (after a purchase or restore).
    func sync(force: Bool = false) async {
        let now = Date()
        if !force, let lastSyncAt, now.timeIntervalSince(lastSyncAt) < minimumInterval {
            return
        }
        lastSyncAt = now

        guard (try? await SupabaseManager.client.auth.session) != nil else { return }

        var signedTransactions: [String] = []
        for await result in Transaction.currentEntitlements {
            // The server checks Apple's signature itself, so unverified results are sent too.
            guard Self.productIds.contains(result.unsafePayloadValue.productID) else { continue }
            signedTransactions.append(result.jwsRepresentation)
        }
        guard !signedTransactions.isEmpty else { return }
        _ = await send(signedTransactions)
    }

    struct SyncResult: Decodable {
        let productId: String?
        let applied: Bool
        let status: String?
        let reason: String?
    }

    /// Sends signed transactions to the server. Returns its verdict on each, or nil when the
    /// server couldn't be reached (so the caller knows not to treat them as dealt with).
    @discardableResult
    func send(_ signedTransactions: [String]) async -> [SyncResult]? {
        guard !signedTransactions.isEmpty else { return [] }

        struct SyncRequest: Encodable {
            let signedTransactions: [String]
        }
        struct SyncResponse: Decodable {
            let results: [SyncResult]
        }

        do {
            let response: SyncResponse = try await EdgeFunctionClient.call(
                "sync-subscriptions",
                body: SyncRequest(signedTransactions: signedTransactions)
            )
            for result in response.results {
                print("🔄 [SubscriptionSync] \(result.productId ?? "?"): applied=\(result.applied) status=\(result.status ?? "-") reason=\(result.reason ?? "-")")
            }
            if response.results.contains(where: { $0.applied }) {
                NotificationCenter.default.post(name: .subscriptionAccessDidChange, object: nil)
            }
            return response.results
        } catch {
            // Tried again on the next launch, foreground or purchase.
            print("⚠️ [SubscriptionSync] Sync failed: \(error)")
            return nil
        }
    }
}
