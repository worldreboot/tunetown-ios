import Foundation
import SuperwallKit
import Supabase

/// Manager class for handling Superwall paywall presentations and subscription status
///
/// ## Usage Examples:
///
/// ### Present a paywall:
/// ```swift
/// SuperwallManager.shared.presentPaywall(placement: "premiumFeatureAccess") {
///     // Code to execute after paywall is dismissed or if user has access
///     print("User has access to premium feature")
/// }
/// ```
///
/// ### Check subscription status:
/// ```swift
/// if SuperwallManager.shared.hasActiveSubscription() {
///     // User has active subscription
/// }
/// ```
///
/// ### Identify a user:
/// ```swift
/// SuperwallManager.shared.identify(userId: user.id)
/// ```
///
/// ### Set user attributes:
/// ```swift
/// SuperwallManager.shared.setUserAttributes([
///     "name": user.name,
///     "email": user.email
/// ])
/// ```
class SuperwallManager {
    static let shared = SuperwallManager()

    private let startupPaywallPlacement = "campaign_trigger"
    private let startupPaywallLastAttemptKey = "TuneTown_StartupPaywallLastAttemptAt"
    private let startupPaywallChance = 0.25
    private let startupPaywallCooldown: TimeInterval = 60 * 60 * 24 * 3
    private var didAttemptStartupPaywallThisLaunch = false
    
    private init() {}
    
    /// Present a paywall at a specific placement
    /// - Parameters:
    ///   - placement: The placement identifier configured in Superwall dashboard
    ///   - completion: Closure executed after paywall is dismissed or if user has access
    func presentPaywall(placement: String, completion: @escaping () -> Void) {
        if Self.showNative(placement: placement, completion: completion) { return }
        Self.notePaywallAttempt()
        Superwall.shared.register(placement: placement) {
            completion()
            Self.syncSubscriptionsAfterPaywall()
        }
    }

    /// Sends any subscription bought on the paywall to the server right away, so Pro or Boost
    /// works without waiting for Superwall's webhook. Does nothing if nothing was bought.
    /// With the `native_paywalls` flag on, the app's own paywall is shown in place of Superwall's.
    /// Returns false (and does nothing) while the flag is off.
    private static func showNative(placement: String, completion: (() -> Void)?) -> Bool {
        guard Thread.isMainThread else { return false }
        return MainActor.assumeIsolated {
            guard NativePaywalls.isOn else { return false }
            NativePaywallPresenter.present(placement: placement, completion: completion)
            return true
        }
    }

    private static var nativeIsOn: Bool {
        guard Thread.isMainThread else { return false }
        return MainActor.assumeIsolated { NativePaywalls.isOn }
    }

    private static func syncSubscriptionsAfterPaywall() {
        Task { @MainActor in
            await SubscriptionSyncService.shared.sync(force: true)
        }
    }

    /// Keeps the App Store rating prompt from landing on top of a paywall.
    private static func notePaywallAttempt() {
        Task { @MainActor in
            AppReviewPrompt.notePaywallShown()
        }
    }

    /// Registers a placement only the first time it happens on this install, for one-off moments
    /// like the first crate opened ("first_crate_opened") or the first finished rhythm run
    /// ("first_run_finished"). A paywall shows only if a Superwall campaign uses the placement
    /// and the user matches its audience.
    func registerFirstTime(placement: String) {
        if Self.nativeIsOn {
            MainActor.assumeIsolated { NativePaywallPresenter.presentFirstTime(placement: placement) }
            return
        }
        let key = "superwall.firstTimePlacement.\(placement)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        Self.notePaywallAttempt()
        Superwall.shared.register(placement: placement)
    }
    
    /// Force present a paywall at a specific placement, bypassing subscription checks
    /// This is useful when you want to show a paywall even if Superwall thinks user has subscription
    /// (e.g., when backend says user doesn't have pro but Superwall hasn't synced)
    /// 
    /// IMPORTANT: For this to work, configure the placement in Superwall dashboard:
    /// - Set entitlement to "For All Users" (not just unsubscribed)
    /// - This allows the paywall to show even if Superwall thinks user has subscription
    /// 
    /// - Parameters:
    ///   - placement: The placement identifier configured in Superwall dashboard
    ///   - completion: Closure executed after paywall is dismissed
    func forcePresentPaywall(placement: String, completion: @escaping () -> Void) {
        if Self.showNative(placement: placement, completion: completion) { return }
        print("🎯 Force presenting paywall for placement: \(placement)")
        print("📊 Current subscription status: \(Superwall.shared.subscriptionStatus)")
        
        // Use register() to present the paywall
        // Note: If placement is configured to only show for unsubscribed users,
        // it will skip if Superwall thinks user has subscription
        // Configure placement in dashboard to "For All Users" to force show
        Self.notePaywallAttempt()
        Superwall.shared.register(placement: placement) {
            print("✅ Paywall register() completed for placement: \(placement)")
            completion()
            Self.syncSubscriptionsAfterPaywall()
        }
    }
    
    /// Check if the user has an active subscription
    /// - Returns: True if user has active subscription, false otherwise
    func hasActiveSubscription() -> Bool {
        switch Superwall.shared.subscriptionStatus {
        case .active:
            return true
        case .inactive:
            return false
        @unknown default:
            return false
        }
    }
    
    /// Restores subscriptions bought on this Apple ID (Settings > Restore Purchases).
    @discardableResult
    func restorePurchases() async -> RestorationResult {
        if await NativePaywalls.isOn {
            await SubscriptionStore.shared.restore()
            return .restored
        }
        let result = await Superwall.shared.restorePurchases()
        await SubscriptionSyncService.shared.sync(force: true)
        return result
    }
    
    /// Get the current subscription status
    /// - Returns: The current subscription status
    func getSubscriptionStatus() -> SubscriptionStatus {
        return Superwall.shared.subscriptionStatus
    }
    
    /// Set user attributes for personalization
    /// - Parameter attributes: Dictionary of user attributes
    func setUserAttributes(_ attributes: [String: Any]) {
        Superwall.shared.setUserAttributes(attributes)
    }
    
    /// Identify a user with a unique identifier
    /// - Parameter userId: The unique user identifier
    func identify(userId: String) {
        Superwall.shared.identify(userId: userId)
    }
    
    /// Reset the user session and clear all local state
    /// This is useful for testing to clear subscription status
    func reset() {
        Superwall.shared.reset()
        print("✅ Superwall SDK reset - subscription status cleared")
    }
    
    /// Clear active purchase state for testing
    /// Note: This resets Superwall's local state, but StoreKit transactions persist
    /// For complete reset, delete and reinstall the app
    /// - Parameter userId: Optional user ID to re-identify after reset
    func clearPurchaseState(userId: String? = nil) {
        // Reset Superwall SDK state
        Superwall.shared.reset()
        
        // Re-identify user if provided (this forces a fresh subscription check)
        if let userId = userId {
            Superwall.shared.identify(userId: userId)
        }
        
        print("✅ Purchase state cleared. Subscription status: \(Superwall.shared.subscriptionStatus)")
        print("⚠️  Note: StoreKit transactions persist. Delete/reinstall app for complete reset.")
    }
    
    /// Clear purchase state for the currently authenticated user
    /// This automatically gets the current user ID and clears their purchase state
    func clearCurrentUserPurchaseState() async {
        do {
            // Get current user ID
            let userId = try await SupabaseManager.client.auth.session.user.id.uuidString
            clearPurchaseState(userId: userId)
        } catch {
            print("⚠️ Could not get current user ID: \(error)")
            // Still reset Superwall even if we can't get user ID
            clearPurchaseState()
        }
    }
    
    /// Identify the current user with their Supabase user ID
    /// Call this after user logs in to ensure webhooks map correctly
    /// - Parameters:
    ///   - supabaseUserId: The UUID from Supabase auth.users.id
    ///   - resetFirst: If true, reset Superwall before identifying (use this when switching accounts)
    func identifyUser(supabaseUserId: String, resetFirst: Bool = false) {
        // Reset first if requested (important when switching accounts or after account deletion)
        if resetFirst {
            Superwall.shared.reset()
            print("🔄 Superwall reset before identifying new user")
        }
        
        // Use the Supabase user ID directly as Superwall's originalAppUserId
        // This ensures webhooks can map back to the correct user
        Superwall.shared.identify(userId: supabaseUserId)
        print("✅ Superwall identified user: \(supabaseUserId)")
    }

    @MainActor
    func maybePresentStartupPaywall() {
        guard !didAttemptStartupPaywallThisLaunch else { return }
        didAttemptStartupPaywallThisLaunch = true

        // The flags decide which paywall this is, so they are read first.
        guard FeatureFlagService.shared.hasLoaded else {
            didAttemptStartupPaywallThisLaunch = false
            Task { @MainActor in
                await FeatureFlagService.shared.load()
                self.maybePresentStartupPaywall()
            }
            return
        }
        if NativePaywalls.isOn {
            NativePaywallPresenter.maybePresentAtStartup(placement: startupPaywallPlacement)
            return
        }

        guard !hasActiveSubscription() else { return }

        let now = Date()
        if let lastAttempt = UserDefaults.standard.object(forKey: startupPaywallLastAttemptKey) as? Date,
           now.timeIntervalSince(lastAttempt) < startupPaywallCooldown {
            return
        }

        guard Double.random(in: 0..<1) < startupPaywallChance else { return }

        UserDefaults.standard.set(now, forKey: startupPaywallLastAttemptKey)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [startupPaywallPlacement] in
            SuperwallManager.shared.presentPaywall(placement: startupPaywallPlacement) {}
        }
    }
}
