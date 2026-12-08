import Foundation
import StoreKit
import SwiftUI
import UIKit

/// Whether the app shows its own paywalls and makes its own purchases, and the settings that used
/// to live in Superwall's dashboard. Read from the `native_paywalls` server flag.
@MainActor
enum NativePaywalls {
    /// Dev builds: Settings can switch the native paywalls on for this device only.
    static let localOverrideKey = "TuneTown_NativePaywallsLocalOverride"

    static var isOn: Bool {
        FeatureFlagService.shared.isOn(AppFlag.nativePaywalls)
            || UserDefaults.standard.bool(forKey: localOverrideKey)
    }

    /// A label recorded on every paywall event, for comparing versions later.
    static var variant: String {
        FeatureFlagService.shared.string(AppFlag.nativePaywalls, "variant") ?? "a"
    }

    static var startupChance: Double {
        FeatureFlagService.shared.number(AppFlag.nativePaywalls, "startup_chance", fallback: 0.25)
    }

    static var startupCooldown: TimeInterval {
        FeatureFlagService.shared.number(AppFlag.nativePaywalls, "startup_cooldown_days", fallback: 3) * 86_400
    }

    /// Offer Pro after a pack is opened, once per launch. Off unless the flag's config says
    /// `"after_drop": 1`.
    static var afterDrop: Bool {
        FeatureFlagService.shared.number(AppFlag.nativePaywalls, "after_drop", fallback: 0) > 0
    }

    /// One-off moments that offer the Pro paywall the first time they happen.
    static var firstTimePlacements: [String] {
        let listed = FeatureFlagService.shared.strings(AppFlag.nativePaywalls, "first_time_placements")
        return listed.isEmpty ? ["first_crate_opened", "first_run_finished"] : listed
    }

    static func productIds(for kind: PaywallKind) -> [String] {
        let listed = FeatureFlagService.shared.strings(
            AppFlag.nativePaywalls, kind == .pro ? "pro_products" : "boost_products"
        ).filter { SubscriptionSyncService.productIds.contains($0) }
        if !listed.isEmpty { return listed }
        switch kind {
        case .pro:
            return [
                "com.liglius.tunetown.pro.yearly",
                "com.liglius.tunetown.pro.annual",
                "com.liglius.tunetown.pro.monthly",
                "com.liglius.tunetown.pro.weekly",
                "com.liglius.tunetown.lifetime",
            ]
        case .boost:
            return ["com.liglius.tunetown.boost.monthly", "com.liglius.tunetown.boost.weekly"]
        }
    }
}

enum PaywallKind: String {
    case pro
    case boost
}

/// Buys Pro and Boost with StoreKit, the way `CoinStoreService` buys coins: the purchase carries
/// the account's id, the server checks Apple's signature and turns the access on, and the
/// transaction is finished only once the server has seen it.
@MainActor
final class SubscriptionStore: ObservableObject {
    static let shared = SubscriptionStore()

    enum Outcome: Equatable {
        /// Paid, and the server has turned the access on.
        case purchased
        /// Paid, but the server hasn't confirmed yet. It is retried by itself.
        case awaitingServer
        /// Ask to Buy, or a payment that needs action.
        case pending
        case cancelled
        /// The server refused it (for example, this Apple ID's plan belongs to another account).
        case refused(String)
    }

    enum StoreError: LocalizedError {
        case notSignedIn

        var errorDescription: String? { "Please sign in again." }
    }

    @Published private(set) var purchasingProductId: String?
    private var settling: Set<UInt64> = []

    private init() {}

    /// The products, in the order asked for. Ones the App Store doesn't return are left out.
    func products(for ids: [String]) async -> [Product] {
        guard let loaded = try? await Product.products(for: ids) else { return [] }
        return ids.compactMap { id in loaded.first { $0.id == id } }
    }

    func purchase(_ product: Product) async throws -> Outcome {
        guard let userId = try? await SupabaseManager.client.auth.session.user.id else {
            throw StoreError.notSignedIn
        }

        purchasingProductId = product.id
        defer { purchasingProductId = nil }

        // appAccountToken ties the purchase to this account; the server rejects a mismatch.
        let result = try await product.purchase(options: [.appAccountToken(userId)])
        switch result {
        case .success(let verification):
            return await settle(verification)
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    /// Tells the server about a subscription transaction and finishes it once the server has
    /// answered. Left unfinished when the server can't be reached, so StoreKit hands it back on
    /// the next launch.
    @discardableResult
    func settle(_ verification: VerificationResult<StoreKit.Transaction>) async -> Outcome {
        let transaction = verification.unsafePayloadValue
        // A purchase call and the updates listener can both see the same transaction.
        guard !settling.contains(transaction.id) else { return .awaitingServer }
        settling.insert(transaction.id)
        defer { settling.remove(transaction.id) }

        guard let results = await SubscriptionSyncService.shared.send([verification.jwsRepresentation]) else {
            return .awaitingServer
        }
        // The server has given its verdict, whatever it was: nothing more to send for this one.
        await transaction.finish()

        guard let result = results.first else { return .awaitingServer }
        if result.applied { return .purchased }
        switch result.reason {
        case "lifetime_kept", "newer_period_kept", "other_product_active":
            // Access is already on from something that outranks this purchase.
            return .purchased
        default:
            return .refused(result.reason ?? "unknown")
        }
    }

    /// Restore Purchases: asks the App Store for this Apple ID's purchases again and syncs them.
    func restore() async {
        try? await AppStore.sync()
        await SubscriptionSyncService.shared.sync(force: true)
    }
}

/// Shows the app's own paywalls, under the rules Superwall's dashboard used to hold.
@MainActor
enum NativePaywallPresenter {
    private static let startupLastAttemptKey = "TuneTown_StartupPaywallLastAttemptAt"
    private static var didAttemptStartupThisLaunch = false
    private static var isShowing = false
    /// A Pro paywall has been shown since the app was launched, from any placement.
    private static var proShownThisLaunch = false
    private static var afterDropPending = false

    static func kind(for placement: String) -> PaywallKind {
        placement == "boost_trigger" ? .boost : .pro
    }

    /// Shows the paywall for a placement now. `completion` runs when it closes.
    static func present(placement: String, completion: (() -> Void)? = nil) {
        guard !isShowing, let top = topViewController() else {
            completion?()
            return
        }
        isShowing = true
        if kind(for: placement) == .pro { proShownThisLaunch = true }
        AppReviewPrompt.notePaywallShown()

        var host: UIViewController?
        let view = NativePaywallView(kind: kind(for: placement), placement: placement) {
            host?.dismiss(animated: true) {
                isShowing = false
                completion?()
            }
        }
        let controller = UIHostingController(rootView: view)
        controller.modalPresentationStyle = .fullScreen
        host = controller
        top.present(controller, animated: true)
    }

    /// One-off moments (the first pack opened, the first run finished): offered once per install,
    /// to players without Pro.
    static func presentFirstTime(placement: String) {
        let key = "superwall.firstTimePlacement.\(placement)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        guard NativePaywalls.firstTimePlacements.contains(placement) else { return }
        Task { @MainActor in
            guard await !hasPro() else { return }
            present(placement: placement)
        }
    }

    /// After a pack is opened: offers Pro to a player without it, once per launch, and not at all
    /// if a Pro paywall was already shown this launch. True when this rule is on (it then stands
    /// in for the first-pack offer).
    @discardableResult
    static func presentAfterDrop() -> Bool {
        guard NativePaywalls.isOn, NativePaywalls.afterDrop else { return false }
        guard !proShownThisLaunch, !afterDropPending else { return true }
        afterDropPending = true
        Task { @MainActor in
            defer { afterDropPending = false }
            guard await !hasPro(), !proShownThisLaunch else { return }
            present(placement: "crate_opened")
        }
        return true
    }

    /// At launch: sometimes offers Pro to a player who doesn't have it, with a cooldown.
    static func maybePresentAtStartup(placement: String) {
        guard !didAttemptStartupThisLaunch else { return }
        didAttemptStartupThisLaunch = true

        let now = Date()
        if let last = UserDefaults.standard.object(forKey: startupLastAttemptKey) as? Date,
           now.timeIntervalSince(last) < NativePaywalls.startupCooldown {
            return
        }
        guard Double.random(in: 0..<1) < NativePaywalls.startupChance else { return }

        Task { @MainActor in
            guard await !hasPro() else { return }
            UserDefaults.standard.set(now, forKey: startupLastAttemptKey)
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            present(placement: placement)
        }
    }

    /// When the server can't say, assume Pro: better to skip an offer than to nag a subscriber.
    private static func hasPro() async -> Bool {
        (try? await EntitlementService.shared.hasProAccess()) ?? true
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.flatMap(\.windows).first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
