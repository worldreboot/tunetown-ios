import Foundation
import Supabase

struct ReferralInvitePreview: Identifiable, Codable, Equatable {
    let id: String
    let username: String?
    let fullName: String?
    let avatarUrl: String?

    var displayInitial: String {
        let source = username ?? fullName ?? "?"
        return String(source.prefix(1)).uppercased()
    }

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case fullName = "full_name"
        case avatarUrl = "avatar_url"
    }
}

/// Service for tracking user invites and referrals
/// Uses AppsFlyer attribution exclusively - no IP matching or in-house logic
class InviteTrackingService {
    static let shared = InviteTrackingService()
    
    private init() {}

    /// Several AppsFlyer callbacks and sign-in can each try to claim the same referral; only one
    /// request runs at a time.
    private let claimLock = NSLock()
    private var claimInFlight = false

    private func beginClaim() -> Bool {
        claimLock.lock()
        defer { claimLock.unlock() }
        if claimInFlight { return false }
        claimInFlight = true
        return true
    }

    private func endClaim() {
        claimLock.lock()
        claimInFlight = false
        claimLock.unlock()
    }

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
        
        guard beginClaim() else {
            print("ℹ️ [InviteTrackingService] A referral claim is already in progress")
            completion(false, referrerId)
            return
        }

        print("🎯 [InviteTrackingService] Processing AppsFlyer referral securely - Referrer: \(referrerId), New User: \(currentUserId)")

        Task {
            defer { endClaim() }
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
                    let referrerUserId: String
                    let appsflyerUid: String?
                    let installTimestamp: String?
                }
                
                struct ClaimReferralResponse: Codable {
                    let success: Bool
                    let alreadyExisting: Bool?
                    let referrerUserId: String?
                    let referrerReferralCount: Int?
                    /// Months of Pro granted to the referrer by this claim (one per qualified referral).
                    let proMonthsGranted: Int?
                    let referral: ReferralData?
                    let error: String?
                    let errorCode: String?
                    let message: String?
                    
                    struct ReferralData: Codable {
                        let id: Int
                        let referrerUserId: String
                        let referredUserId: String
                        let attributedAt: String
                    }
                }
                
                let request = ClaimReferralRequest(
                    referrerUserId: referrerId,
                    appsflyerUid: appsflyerUid,
                    installTimestamp: ISO8601DateFormatter().string(from: Date())
                )
                
                // Call through Cloudflare proxy instead of direct Supabase
                let response: ClaimReferralResponse = try await EdgeFunctionClient.call(
                    "claim-appsflyer-referral",
                    body: request
                )
                
                if response.success {
                    print("✅ [InviteTrackingService] Secure referral created via edge function")
                    if let alreadyExisting = response.alreadyExisting, alreadyExisting {
                        print("ℹ️ [InviteTrackingService] Referral already existed")
                    }
                    if let referralCount = response.referrerReferralCount {
                        print("📊 [InviteTrackingService] Referrer now has \(referralCount) referrals")
                    }
                    if let months = response.proMonthsGranted, months > 0 {
                        print("👑 [InviteTrackingService] Referrer earned \(months) month(s) of Pro from referrals")
                    }
                    // ✅ ONLY DELETE ON SUCCESS (prevents data loss on network failure)
                    clearPendingReferrerId()
                    completion(true, response.referrerUserId ?? referrerId)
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
                    if response.errorCode == "self_referral" ||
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
    
    enum InviterClaimResult: Equatable {
        /// The referral is recorded (or the player already had one).
        case claimed
        /// No player has that username.
        case notFound
        /// Not recorded for another reason (feature off, own username, account too old, network):
        /// nothing for the player to fix, so sign-up carries on.
        case skipped
    }

    /// "Who invited you?": records the referral from the inviter's username, typed by the new
    /// player. Works without AppsFlyer, so it catches invites the link didn't.
    func claimInviter(username: String) async -> InviterClaimResult {
        struct Request: Encodable { let referrerUsername: String }
        struct Response: Decodable { let success: Bool }
        guard beginClaim() else { return .skipped }
        defer { endClaim() }
        do {
            let response: Response = try await EdgeFunctionClient.call(
                "claim-appsflyer-referral",
                body: Request(referrerUsername: username)
            )
            if response.success {
                clearPendingReferrerId()
                EventLogger.log("referral_claimed", ["source": .string("username")])
                return .claimed
            }
            return .skipped
        } catch EdgeFunctionError.httpError(let status, let data) {
            let code = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error_code"] as? String
            if status == 404 || code == "referrer_not_found" { return .notFound }
            print("ℹ️ [InviteTrackingService] Inviter not recorded (\(status), \(code ?? "no code"))")
            return .skipped
        } catch {
            print("⚠️ [InviteTrackingService] Inviter claim failed: \(error)")
            return .skipped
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
        print("📊 [InviteTrackingService] Found \(count) referrals for user: \(userId)")
        return count
    }
    
    /// Get up to three users successfully referred by a referrer.
    /// Used for the invite reward preview UI.
    /// - Parameter userId: The referrer's user ID
    /// - Returns: Profile previews for referred users, newest first when attribution dates are available
    func getReferredUserPreviews(for userId: String) async throws -> [ReferralInvitePreview] {
        struct ReferralRow: Codable {
            let referredUserId: String

            enum CodingKeys: String, CodingKey {
                case referredUserId = "referred_user_id"
            }
        }

        let referrals: [ReferralRow] = try await SupabaseManager.client
            .from("referrals")
            .select("referred_user_id")
            .eq("referrer_user_id", value: userId)
            .order("attributed_at", ascending: false)
            .limit(3)
            .execute()
            .value

        let referredUserIds = referrals.map(\.referredUserId)
        guard !referredUserIds.isEmpty else {
            return []
        }

        let profiles: [ReferralInvitePreview] = try await SupabaseManager.client
            .from("profiles")
            .select("id, username, full_name, avatar_url")
            .in("id", values: referredUserIds)
            .execute()
            .value

        let profilesById = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id.lowercased(), $0) })
        return referredUserIds.compactMap { profilesById[$0.lowercased()] }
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
