import Foundation
import Supabase

/// Service for checking user entitlements from Superwall subscriptions
struct UserCurrentAccess: Codable {
    let userId: UUID
    let isPro: Bool
    let boostExpiresAt: String?
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case isPro = "is_pro"
        case boostExpiresAt = "boost_expires_at"
    }
    
    /// Check if boost is currently active (not expired)
    var hasActiveBoost: Bool {
        guard let expiresAtString = boostExpiresAt else { return false }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let expiresAt = formatter.date(from: expiresAtString) else {
            // Try without fractional seconds
            let fallbackFormatter = ISO8601DateFormatter()
            guard let fallbackDate = fallbackFormatter.date(from: expiresAtString) else {
                return false
            }
            return fallbackDate > Date()
        }
        return expiresAt > Date()
    }
}

class EntitlementService {
    static let shared = EntitlementService()
    
    private init() {}
    
    /// Check if the current user has pro access
    /// - Returns: True if user has active pro entitlement
    func hasProAccess() async throws -> Bool {
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            return false
        }
        
        let access: UserCurrentAccess? = try await SupabaseManager.client
            .from("user_current_access")
            .select()
            .eq("user_id", value: user.id)
            .single()
            .execute()
            .value
        
        return access?.isPro ?? false
    }
    
    /// Check if the current user has active boost
    /// - Returns: True if user has active boost that hasn't expired
    func hasActiveBoost() async throws -> Bool {
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            return false
        }
        
        let access: UserCurrentAccess? = try await SupabaseManager.client
            .from("user_current_access")
            .select()
            .eq("user_id", value: user.id)
            .single()
            .execute()
            .value
        
        return access?.hasActiveBoost ?? false
    }
    
    /// Get full access status for the current user
    /// - Returns: UserCurrentAccess object with pro and boost status, or nil if not authenticated
    func getAccessStatus() async throws -> UserCurrentAccess? {
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            return nil
        }
        
        let access: UserCurrentAccess? = try await SupabaseManager.client
            .from("user_current_access")
            .select()
            .eq("user_id", value: user.id)
            .single()
            .execute()
            .value
        
        return access
    }
}

