import Foundation
import AppsFlyerLib

/// Service for handling AppsFlyer SDK integration
/// Provides attribution tracking and user analytics
class AppsFlyerService: NSObject {
    static let shared = AppsFlyerService()
    
    // AppsFlyer Configuration
    private let devKey = "RRX94sE6M8cESRJAKuQ9x"
    private let appID = "6745362633"
    
    // OneLink Configuration
    // Template ID from AppsFlyer Dashboard > Engagement > OneLink Management
    private let oneLinkTemplateID: String? = "ZHxo"
    private let oneLinkSubdomain = "tune64.onelink.me" // From entitlements
    
    private var isInitialized = false
    
    private override init() {
        super.init()
    }
    
    /// Initialize AppsFlyer SDK
    /// Call this in the app's initialization (TuneTownApp.init or AppDelegate)
    func initialize() {
        guard !isInitialized else {
            print("⚠️ [AppsFlyerService] SDK already initialized")
            return
        }
        
        // Configure AppsFlyer
        AppsFlyerLib.shared().appsFlyerDevKey = devKey
        AppsFlyerLib.shared().appleAppID = appID
        
        // ✅ CRITICAL: Set OneLink template ID for invite link generation
        // This allows AppsFlyerShareInviteHelper to generate proper OneLink URLs
        if let templateID = oneLinkTemplateID, !templateID.isEmpty {
            AppsFlyerLib.shared().appInviteOneLinkID = templateID
            print("✅ [AppsFlyerService] OneLink template ID configured: \(templateID)")
            print("✅ [AppsFlyerService] AppsFlyerShareInviteHelper will now generate proper OneLink URLs")
        } else {
            print("⚠️ [AppsFlyerService] OneLink template ID not set - links may use raw AppsFlyer URLs")
            print("📋 [AppsFlyerService] Configure in AppsFlyerService.swift > oneLinkTemplateID")
        }
        
        // Enable debug mode for testing (disable in production)
        #if DEBUG
        AppsFlyerLib.shared().isDebug = true
        #endif
        
        // Set delegate for attribution callbacks (optional but recommended)
        AppsFlyerLib.shared().delegate = self
        // Unified deep linking: tells us which invite link opened or installed the app.
        AppsFlyerLib.shared().deepLinkDelegate = self

        isInitialized = true
        print("✅ [AppsFlyerService] AppsFlyer SDK initialized")
        print("📱 [AppsFlyerService] Dev Key: \(devKey)")
        print("📱 [AppsFlyerService] App ID: \(appID)")
    }
    
    /// Start AppsFlyer SDK tracking
    /// Call this after requesting ATT permission
    func start() {
        guard isInitialized else {
            print("⚠️ [AppsFlyerService] SDK not initialized. Call initialize() first.")
            return
        }
        
        AppsFlyerLib.shared().start()
        print("✅ [AppsFlyerService] AppsFlyer SDK started")
    }
    
    /// Set customer user ID (Supabase user ID)
    /// This maps your internal user ID to AppsFlyer for better attribution
    /// - Parameter customerUserId: The Supabase user ID
    func setCustomerUserId(_ customerUserId: String) {
        AppsFlyerLib.shared().customerUserID = customerUserId
        print("✅ [AppsFlyerService] Customer User ID set: \(customerUserId)")
    }
    
    /// Log an in-app event
    /// - Parameters:
    ///   - eventName: Name of the event
    ///   - values: Optional dictionary of event parameters
    func logEvent(_ eventName: String, withValues values: [String: Any]? = nil) {
        AppsFlyerLib.shared().logEvent(eventName, withValues: values)
        print("📊 [AppsFlyerService] Event logged: \(eventName)")
    }
    
    /// Log a purchase event
    /// - Parameters:
    ///   - revenue: The purchase revenue amount
    ///   - currency: Currency code (e.g., "USD")
    ///   - transactionId: Optional transaction identifier
    ///   - additionalParameters: Optional additional event parameters
    func logPurchase(revenue: Double, currency: String, transactionId: String? = nil, additionalParameters: [String: Any]? = nil) {
        var eventValues: [String: Any] = [
            "af_revenue": revenue,
            "af_currency": currency
        ]
        
        if let transactionId = transactionId {
            eventValues["af_transaction_id"] = transactionId
        }
        
        if let additionalParameters = additionalParameters {
            eventValues.merge(additionalParameters) { (_, new) in new }
        }
        
        AppsFlyerLib.shared().logEvent("af_purchase", withValues: eventValues)
        print("💰 [AppsFlyerService] Purchase logged: \(revenue) \(currency)")
    }
    
    /// Get AppsFlyer UID (unique identifier)
    /// - Returns: The AppsFlyer UID, or nil if not available
    func getAppsFlyerUID() -> String? {
        return AppsFlyerLib.shared().getAppsFlyerUID()
    }
    
    /// Check if AppsFlyer SDK is ready
    var isReady: Bool {
        return isInitialized
    }
    
    // MARK: - Invite Link Generation
    
    /// Generate an AppsFlyer invite link using AppsFlyerShareInviteHelper (RECOMMENDED)
    /// Uses AppsFlyer's OneLink infrastructure for best tracking and iMessage previews
    /// Requires OneLink template to be configured in AppsFlyer dashboard
    /// - Parameters:
    ///   - referrerUserId: The Supabase user ID of the person sharing the invite
    ///   - completion: Completion handler with the generated URL (or nil if failed)
    func generateInviteLinkWithHelper(referrerUserId: String, completion: @escaping (URL?) -> Void) {
        // Check if OneLink template is configured
        guard let templateID = oneLinkTemplateID else {
            print("⚠️ [AppsFlyerService] OneLink template ID not configured. Using AppsFlyerShareInviteHelper fallback.")
            // Fall back to helper method (may generate raw URLs)
            AppsFlyerShareInviteHelper.generateInviteUrl(linkGenerator: { (generator: AppsFlyerLinkGenerator) in
                generator.setChannel("in_app_invite")
                generator.setCampaign("referral_2025")
                generator.addParameterValue(referrerUserId, forKey: "referrer_id")
                generator.addParameterValue(referrerUserId, forKey: "deep_link_value")
                generator.addParameterValue(referrerUserId, forKey: "af_sub1")
                generator.setAppleAppID(self.appID)
                return generator
            }, completionHandler: { url in
                completion(url)
            })
            return
        }
        
        // ✅ Now that appInviteOneLinkID is set, use AppsFlyerShareInviteHelper
        // This will generate proper OneLink URLs with correct encoding and short links
        AppsFlyerShareInviteHelper.generateInviteUrl(linkGenerator: { (generator: AppsFlyerLinkGenerator) in
            // Sets &af_channel=in_app_invite
            // Note: Helper automatically sets pid (Media Source) to "af_app_invites" by default
            // This is AppsFlyer's standard for referral invites
            generator.setChannel("in_app_invite")
            
            // Sets &c=referral_2025
            generator.setCampaign("referral_2025")
            
            // CUSTOM PARAMS: Store referrer ID in multiple places for reliability
            generator.addParameterValue(referrerUserId, forKey: "referrer_id")
            generator.addParameterValue(referrerUserId, forKey: "deep_link_value") // Primary
            generator.addParameterValue(referrerUserId, forKey: "af_sub1") // Backup
            
            // For visual previews in iMessage
            generator.setAppleAppID(self.appID)
            
            // Optional: If you want to override the default pid from "af_app_invites" to something else:
            // generator.addParameterValue("in_app_invite", forKey: "pid")
            // (Not recommended - keep standard "af_app_invites" for consistency)
            
            return generator
        }, completionHandler: { url in
            if let url = url {
                // Verify the link is using OneLink format (not raw app.appsflyer.com)
                let urlString = url.absoluteString
                if urlString.contains("app.appsflyer.com") {
                    print("⚠️ [AppsFlyerService] WARNING: Generated link is using raw AppsFlyer URL:")
                    print("⚠️ [AppsFlyerService] \(urlString)")
                    print("⚠️ [AppsFlyerService] Expected format: https://tune64.onelink.me/\(templateID)/...")
                    print("⚠️ [AppsFlyerService] Check: appInviteOneLinkID was set correctly in initialize()")
                    // Fallback to manual generation if Helper fails
                    let fallbackLink = self.generateOneLinkInvite(referrerUserId: referrerUserId, oneLinkTemplateId: templateID)
                    completion(URL(string: fallbackLink))
                } else {
                    print("✅ [AppsFlyerService] Generated OneLink invite: \(urlString)")
                    
                    // Log invite link generation event
                    self.logEvent("invite_link_generated", withValues: [
                        "referrer_user_id": referrerUserId,
                        "link_type": "onelink_helper",
                        "template_id": templateID
                    ])
                    
                    completion(url)
                }
            } else {
                print("❌ [AppsFlyerService] Helper returned nil - using manual fallback")
                // Fallback to manual generation if Helper returns nil
                let fallbackLink = self.generateOneLinkInvite(referrerUserId: referrerUserId, oneLinkTemplateId: templateID)
                completion(URL(string: fallbackLink))
            }
        })
    }
    
    /// Generate an AppsFlyer invite link with user referral data (FALLBACK)
    /// Uses manual OneLink URL generation as a fallback path
    /// Uses AppsFlyer best practices: deep_link_value (primary) and af_sub1 (backup)
    /// These parameters survive the deferred deep link jump through App Store
    /// - Parameter referrerUserId: The Supabase user ID of the person sharing the invite
    /// - Returns: A formatted invite link with AppsFlyer tracking
    func generateInviteLink(referrerUserId: String) -> String {
        let templateId = oneLinkTemplateID ?? ""
        let baseUrl = "https://\(oneLinkSubdomain)/\(templateId)/invite"
        // Use deep_link_value as primary (AppsFlyer's standard deep link parameter)
        // Use af_sub1 as backup (custom parameter slot for reporting)
        let inviteLink = "\(baseUrl)?pid=af_app_invites&af_channel=in_app_invite&c=referral_2025&deep_link_value=\(referrerUserId)&af_sub1=\(referrerUserId)&referrer_id=\(referrerUserId)"
        
        // Log invite link generation event
        logEvent("invite_link_generated", withValues: [
            "referrer_user_id": referrerUserId,
            "link_type": "manual_url"
        ])
        
        print("🔗 [AppsFlyerService] Generated manual invite link for user: \(referrerUserId)")
        
        return inviteLink
    }
    
    /// Generate an AppsFlyer OneLink URL with custom parameters
    /// Uses AppsFlyer best practices: deep_link_value + af_sub1
    /// For more advanced tracking, you can use OneLink templates from AppsFlyer dashboard
    /// - Parameters:
    ///   - referrerUserId: The Supabase user ID of the referrer
    ///   - oneLinkTemplateId: Optional OneLink template ID from AppsFlyer dashboard
    /// - Returns: OneLink URL with tracking parameters
    func generateOneLinkInvite(referrerUserId: String, oneLinkTemplateId: String? = nil) -> String {
        // Use provided template ID or fall back to configured one
        let templateId = oneLinkTemplateId ?? self.oneLinkTemplateID
        
        // If you have a OneLink template configured in AppsFlyer dashboard, use it
        if let templateId = templateId {
            // ✅ BEST PRACTICE: Manual OneLink URL construction (Fallback only)
            // REQUIRED: pid (Media Source) - AppsFlyer standard for referrals is "af_app_invites"
            // REQUIRED: af_channel - Set to "in_app_invite" to match Helper's setChannel() behavior
            // RECOMMENDED: c (Campaign) - helps with campaign tracking
            // This matches the Helper's default behavior for consistent analytics
            // Format: https://tune64.onelink.me/{templateId}/invite?pid=af_app_invites&af_channel=in_app_invite&c=referral_2025&deep_link_value={userId}&af_sub1={userId}&referrer_id={userId}
            let link = "https://\(oneLinkSubdomain)/\(templateId)/invite?pid=af_app_invites&af_channel=in_app_invite&c=referral_2025&deep_link_value=\(referrerUserId)&af_sub1=\(referrerUserId)&referrer_id=\(referrerUserId)"
            print("🔗 [AppsFlyerService] Generated OneLink invite (manual fallback): \(link)")
            return link
        }
        
        // Fallback to standard invite link (won't work with Universal Links but will track)
        print("⚠️ [AppsFlyerService] No OneLink template ID - using fallback URL")
        return generateInviteLink(referrerUserId: referrerUserId)
    }
    
    /// Log that a user shared an invite link
    /// - Parameter referrerUserId: The Supabase user ID who shared the invite
    /// - Parameter shareMethod: How the invite was shared (e.g., "sms", "share_sheet", "instagram")
    func logInviteShared(referrerUserId: String, shareMethod: String) {
        logEvent("invite_shared", withValues: [
            "referrer_user_id": referrerUserId,
            "share_method": shareMethod
        ])
        print("📤 [AppsFlyerService] Invite shared by user: \(referrerUserId) via \(shareMethod)")
    }
    
    /// Log that a user accepted an invite (called when invite link is clicked and user installs)
    /// This should be called when attribution data indicates an invite referral
    /// - Parameter referrerUserId: The Supabase user ID of the referrer
    /// - Parameter newUserId: The Supabase user ID of the new user who was invited
    func logInviteAccepted(referrerUserId: String, newUserId: String) {
        logEvent("invite_accepted", withValues: [
            "referrer_user_id": referrerUserId,
            "new_user_id": newUserId
        ])
        print("✅ [AppsFlyerService] Invite accepted - Referrer: \(referrerUserId), New User: \(newUserId)")
    }
    
    /// Extract referrer user ID from AppsFlyer deep link data
    /// Uses AppsFlyer best practices: Checks deep_link_value first (primary), then af_sub1 (backup)
    /// - Parameter attributionData: Attribution data from AppsFlyer
    /// - Returns: Referrer user ID if found, nil otherwise
    func extractReferrerId(from attributionData: [AnyHashable: Any]) -> String? {
        // ✅ PRIMARY: Check deep_link_value first (AppsFlyer standard parameter)
        // This is the recommended parameter that survives deferred deep linking
        if let deepLinkValue = attributionData["deep_link_value"] as? String {
            // If deep_link_value contains just the UUID (direct value), use it
            let trimmed = deepLinkValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && UUID(uuidString: trimmed) != nil {
                return trimmed
            }
            
            // Otherwise, try parsing from query string format (backward compatibility)
            if deepLinkValue.contains("referrerId=") {
                let components = deepLinkValue.components(separatedBy: "referrerId=")
                if components.count > 1 {
                    let referrerId = components[1].components(separatedBy: "&").first?.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let referrerId = referrerId, !referrerId.isEmpty {
                        return referrerId
                    }
                }
            }
        }
        
        // ✅ BACKUP: Check af_sub1 (custom parameter slot - reliable backup)
        if let afSub1 = attributionData["af_sub1"] as? String {
            let trimmed = afSub1.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && UUID(uuidString: trimmed) != nil {
                return trimmed
            }
        }
        
        // ✅ LEGACY: Check direct referrerId parameter (backward compatibility)
        if let referrerId = attributionData["referrerId"] as? String {
            let trimmed = referrerId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && UUID(uuidString: trimmed) != nil {
                return trimmed
            }
        }
        
        // ✅ LEGACY: Check campaign parameter (for old links)
        if let campaign = attributionData["campaign"] as? String {
            if campaign.contains("referrerId=") {
                let components = campaign.components(separatedBy: "referrerId=")
                if components.count > 1 {
                    let referrerId = components[1].components(separatedBy: "&").first?.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let referrerId = referrerId, !referrerId.isEmpty {
                        return referrerId
                    }
                }
            }
        }
        
        return nil
    }

    @discardableResult
    func processConversionAttribution(_ conversionInfo: [AnyHashable: Any], shouldLogEvent: Bool = true) -> String? {
        guard let status = conversionInfo["af_status"] as? String,
              status == "Non-organic" else {
            print("📱 [AppsFlyerService] Organic install - no referral attribution")
            return nil
        }

        if let mediaSource = conversionInfo["media_source"] as? String {
            print("📱 [AppsFlyerService] Non-organic install from: \(mediaSource)")
        }

        guard let referrerId = extractReferrerId(from: conversionInfo) else {
            print("📱 [AppsFlyerService] Non-organic install but no referral ID found")
            return nil
        }

        print("🎯 [AppsFlyerService] AppsFlyer attribution detected invite referral - Referrer ID: \(referrerId)")
        UserDefaults.standard.set(referrerId, forKey: "pending_referrer_id")

        if shouldLogEvent {
            logEvent("invite_clicked", withValues: [
                "referrer_user_id": referrerId
            ])
        }

        print("✅ [AppsFlyerService] Referrer ID stored from AppsFlyer attribution data")
        print("🎉 [AppsFlyerService] Invite install confirmed via AppsFlyer - Referrer: \(referrerId)")
        claimPendingReferralIfSignedIn()
        return referrerId
    }

    /// Claims a stored invite referral now if the player is signed in.
    ///
    /// AppsFlyer starts after the tracking prompt, which comes after sign-in, so its install data
    /// (and the referrer in it) arrives a few seconds after the sign-in check has already run.
    /// Claiming here as well means a new install doesn't have to wait for its next launch.
    func claimPendingReferralIfSignedIn() {
        Task {
            guard InviteTrackingService.shared.getPendingReferrerId() != nil else { return }
            let userId: String
            if let customerUserId = AppsFlyerLib.shared().customerUserID, !customerUserId.isEmpty {
                userId = customerUserId
            } else if let session = try? await SupabaseManager.client.auth.session {
                userId = session.user.id.uuidString
            } else {
                print("ℹ️ [AppsFlyerService] Not signed in yet - the referral is claimed at sign-in")
                return
            }
            await processReferralIfLoggedIn(userId: userId)
        }
    }
}

// MARK: - AppsFlyerLibDelegate
extension AppsFlyerService: AppsFlyerLibDelegate {
    /// Called when AppsFlyer attribution data is received
    func onConversionDataSuccess(_ conversionInfo: [AnyHashable : Any]) {
        print("✅ [AppsFlyerService] Conversion data received:")
        
        // Log key attribution data
        if let status = conversionInfo["af_status"] as? String {
            print("   Status: \(status)")
        }
        if let mediaSource = conversionInfo["media_source"] as? String {
            print("   Media Source: \(mediaSource)")
        }
        if let campaign = conversionInfo["campaign"] as? String {
            print("   Campaign: \(campaign)")
        }
        if let afPrt = conversionInfo["af_prt"] as? String {
            print("   Partner: \(afPrt)")
        }
        
        processConversionAttribution(conversionInfo)
    }
    
    /// Called when AppsFlyer attribution data request fails
    func onConversionDataFail(_ error: Error) {
        print("❌ [AppsFlyerService] Conversion data failed: \(error.localizedDescription)")
    }
    
    /// Called when deep link data is received
    /// This handles BOTH scenarios:
    /// 1. New install (Deferred Deep Link) - triggered after onConversionDataSuccess
    /// 2. Existing install (Direct Deep Link) - when user already has app installed
    func onAppOpenAttribution(_ attributionData: [AnyHashable : Any]) {
        print("🔗 [AppsFlyerService] Deep link attribution data (Direct/Deferred):")
        
        if let deepLinkValue = attributionData["deep_link_value"] as? String {
            print("   Deep Link Value: \(deepLinkValue)")
        }
        if let mediaSource = attributionData["media_source"] as? String {
            print("   Media Source: \(mediaSource)")
        }
        
        // Check for referrer ID in deep link
        if let referrerId = extractReferrerId(from: attributionData) {
            print("🎯 [AppsFlyerService] Referrer ID from deep link: \(referrerId)")
            
            // Store referrer ID for processing (either on sign-up or immediately if already logged in)
            UserDefaults.standard.set(referrerId, forKey: "pending_referrer_id")
            
            // Log invite click event
            logEvent("invite_link_opened", withValues: [
                "referrer_user_id": referrerId
            ])
            
            // Already signed in (the app was installed when the link was tapped): claim now.
            claimPendingReferralIfSignedIn()
        }
        
        // Handle deep linking here if needed
    }
    
    /// Process referral if user is already logged in
    /// Called from onAppOpenAttribution when user clicks invite link in existing install
    private func processReferralIfLoggedIn(userId: String) async {
        InviteTrackingService.shared.processInviteReferral(currentUserId: userId) { success, referrerId in
            if success {
                print("✅ [AppsFlyerService] Referral processed immediately for logged-in user")
            } else {
                print("⚠️ [AppsFlyerService] Referral processing failed - will retry on next login")
            }
        }
    }
    
    /// Called when deep link attribution request fails
    func onAppOpenAttributionFailure(_ error: Error) {
        print("❌ [AppsFlyerService] Deep link attribution failed: \(error.localizedDescription)")
    }
    
}

// MARK: - Unified deep linking
extension AppsFlyerService: DeepLinkDelegate {
    /// Which invite link opened the app: a tap with the app installed, or (isDeferred) the tap
    /// that led to this install. Unlike the conversion data, this also resolves a deferred link
    /// that AppsFlyer matched without the install counting as non-organic.
    func didResolveDeepLink(_ result: DeepLinkResult) {
        switch result.status {
        case .found:
            guard let deepLink = result.deepLink else { return }
            var data: [AnyHashable: Any] = deepLink.clickEvent
            if let value = deepLink.deeplinkValue { data["deep_link_value"] = value }
            if let sub1 = deepLink.afSub1 { data["af_sub1"] = sub1 }
            guard let referrerId = extractReferrerId(from: data) else {
                print("🔗 [AppsFlyerService] Deep link without a referrer")
                return
            }
            print("🎯 [AppsFlyerService] Referrer from deep link (deferred: \(deepLink.isDeferred)): \(referrerId)")
            UserDefaults.standard.set(referrerId, forKey: "pending_referrer_id")
            logEvent("invite_link_opened", withValues: [
                "referrer_user_id": referrerId,
                "deferred": deepLink.isDeferred
            ])
            claimPendingReferralIfSignedIn()
        case .notFound:
            print("🔗 [AppsFlyerService] No deep link")
        case .failure:
            print("❌ [AppsFlyerService] Deep link resolution failed: \(result.error?.localizedDescription ?? "unknown")")
        @unknown default:
            break
        }
    }
}
