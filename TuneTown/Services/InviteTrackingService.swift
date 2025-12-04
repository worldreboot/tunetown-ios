import Foundation
import Supabase

/// Service for tracking user invites and referrals
/// Uses AppsFlyer attribution exclusively - no IP matching or in-house logic
class InviteTrackingService {
    static let shared = InviteTrackingService()
    
    private init() {}
    
    /// Get the pending referrer ID from AppsFlyer attribution
    /// This is set when a user installs via an invite link
    /// - Returns: Referrer user ID if available, nil otherwise
    func getPendingReferrerId() -> String? {
        return UserDefaults.standard.string(forKey: "pending_referrer_id")
    }
    
    /// Clear the pending referrer ID after it's been processed
    func clearPendingReferrerId() {
        UserDefaults.standard.removeObject(forKey: "pending_referrer_id")
    }
    
    /// Process invite referral when user signs up or logs in
    /// Uses secure edge function to prevent referral spoofing
    /// Safe cleanup: Only removes pending_referrer_id after successful server response
    /// - Parameters:
    ///   - currentUserId: The newly signed up/logged in user's ID
    ///   - completion: Completion handler called with success status and referrer ID (if found)
    func processInviteReferral(currentUserId: String, completion: @escaping (Bool, String?) -> Void) {
        guard let referrerId = getPendingReferrerId() else {
            print("📱 [InviteTrackingService] No pending referrer ID from AppsFlyer attribution")
            completion(false, nil)
            return
        }
        
        // Don't allow self-referral (client-side check, server will also validate)
        guard referrerId != currentUserId else {
            print("⚠️ [InviteTrackingService] Self-referral detected, ignoring")
            clearPendingReferrerId()
            completion(false, nil)
            return
        }
        
        #if DEBUG
        print("🎯 [InviteTrackingService] Processing AppsFlyer referral securely - Referrer: \(referrerId), New User: \(currentUserId)")
        #else
        print("🎯 [InviteTrackingService] Processing AppsFlyer referral securely")
        #endif
        
        Task {
            do {
                // Get AppsFlyer UID for additional validation (optional)
                let appsflyerUid = AppsFlyerService.shared.getAppsFlyerUID()
                
                // Log the AppsFlyer event (for analytics)
                AppsFlyerService.shared.logInviteAccepted(
                    referrerUserId: referrerId,
                    newUserId: currentUserId
                )
                
                // Call secure edge function to create referral (prevents spoofing)
                struct ClaimReferralRequest: Codable {
                    let referrer_user_id: String
                    let appsflyer_uid: String?
                    let install_timestamp: String?
                }
                
                struct ClaimReferralResponse: Codable {
                    let success: Bool
                    let already_existing: Bool?
                    let referrer_user_id: String?
                    let referral: ReferralData?
                    let error: String?
                    let error_code: String? // ✅ For detecting specific error types
                    let message: String?
                    
                    struct ReferralData: Codable {
                        let id: Int
                        let referrer_user_id: String
                        let referred_user_id: String
                        let attributed_at: String
                    }
                }
                
                let request = ClaimReferralRequest(
                    referrer_user_id: referrerId,
                    appsflyer_uid: appsflyerUid,
                    install_timestamp: ISO8601DateFormatter().string(from: Date())
                )
                
                let response: ClaimReferralResponse = try await SupabaseManager.client
                    .functions
                    .invoke("claim-appsflyer-referral", options: FunctionInvokeOptions(
                        body: request
                    ))
                
                if response.success {
                    print("✅ [InviteTrackingService] Secure referral created via edge function")
                    if let alreadyExisting = response.already_existing, alreadyExisting {
                        print("ℹ️ [InviteTrackingService] Referral already existed")
                    }
                    // ✅ ONLY DELETE ON SUCCESS (prevents data loss on network failure)
                    clearPendingReferrerId()
                    completion(true, response.referrer_user_id ?? referrerId)
                } else {
                    print("❌ [InviteTrackingService] Failed to create referral: \(response.error ?? "Unknown error")")
                    
                    let errorMessage = response.error?.lowercased() ?? ""
                    
                    // Handle "already referred" case - safe to delete even on error
                    // This prevents infinite retry loops
                    if errorMessage.contains("already") || 
                       errorMessage.contains("duplicate") || 
                       errorMessage.contains("exists") {
                        print("ℹ️ [InviteTrackingService] User already referred - clearing pending ID")
                        clearPendingReferrerId()
                        completion(true, referrerId) // Treat as success (already counted)
                        return
                    }
                    
                    // ✅ FINAL POLISH: Handle "self-referral" error - delete to prevent retry loops
                    // If user clicks their own link, server will reject it, and we should clear it
                    // This prevents app from hammering server every launch
                    if response.error_code == "self_referral" ||
                       errorMessage.contains("self") || 
                       errorMessage.contains("refer yourself") || 
                       errorMessage.contains("cannot refer") {
                        print("ℹ️ [InviteTrackingService] Self-referral detected - clearing pending ID")
                        clearPendingReferrerId()
                        completion(false, nil) // Treat as handled (don't retry)
                        return
                    }
                    
                    // ❌ DO NOT DELETE on other failures (network errors, etc.) - allows retry on next login
                    completion(false, referrerId)
                }
                
            } catch {
                print("❌ [InviteTrackingService] Error calling secure referral function: \(error)")
                
                // Check if it's a duplicate/self-referral error (network failure but server processed it)
                let errorString = error.localizedDescription.lowercased()
                if errorString.contains("duplicate") || 
                   errorString.contains("already") ||
                   errorString.contains("self") ||
                   errorString.contains("refer yourself") {
                    // Server might have processed it or rejected self-referral - safe to clear
                    print("ℹ️ [InviteTrackingService] Possible duplicate/self-referral - clearing pending ID")
                    clearPendingReferrerId()
                    completion(false, nil)
                    return
                }
                // ❌ DO NOT DELETE on network errors - allows retry on next login
                completion(false, referrerId)
            }
        }
    }
    
    /// Get the number of users a specific user has invited
    /// Queries the referrals table directly - simple and reliable
    /// - Parameter userId: The referrer's user ID
    /// - Returns: Number of successful invites
    func getInviteCount(for userId: String) async throws -> Int {
        struct Referral: Codable {
            let id: Int
        }
        
        let response: [Referral] = try await SupabaseManager.client
            .from("referrals")
            .select("id")
            .eq("referrer_user_id", value: userId)
            .execute()
            .value
        
        let count = response.count
        #if DEBUG
        print("📊 [InviteTrackingService] Found \(count) referrals for user: \(userId)")
        #else
        print("📊 [InviteTrackingService] Found \(count) referrals")
        #endif
        return count
    }
    
    /// Get invite statistics for a user
    /// - Parameter userId: The referrer's user ID
    /// - Returns: Tuple with (totalInvites, successfulInvites, pendingInvites)
    /// Note: Since we use AppsFlyer attribution, all referrals are successful (no pending state)
    func getInviteStats(for userId: String) async throws -> (total: Int, successful: Int, pending: Int) {
        let successful = try await getInviteCount(for: userId)
        // With AppsFlyer attribution, there's no "pending" state - either attributed or not
        return (total: successful, successful: successful, pending: 0)
    }
}

