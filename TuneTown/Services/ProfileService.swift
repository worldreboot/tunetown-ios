import Foundation
import Supabase
import UIKit

// MARK: - Profile Service
class ProfileService {
    static let shared = ProfileService()
    
    private init() {}
    
    func fetchUserProfile(userId: String) async throws -> UserProfile {
        do {
            let profile: UserProfile = try await SupabaseManager.client
                .from("profiles")
                .select()
                .eq("id", value: userId)
                .single()
                .execute()
                .value
            
            return profile
        } catch {
            // If profile doesn't exist (PGRST116 error code or "not found" message), create a default one
            // This is a fallback for when the database trigger fails
            let errorDescription = error.localizedDescription.lowercased()
            if errorDescription.contains("pgrst116") || 
               errorDescription.contains("not found") ||
               errorDescription.contains("no rows") {
                print("⚠️ [ProfileService] Profile not found, creating default profile")
                return try await upsertDefaultProfile(userId: userId)
            }
            throw error
        }
    }
    
    /// Creates a default profile if one doesn't exist (fallback for trigger failures)
    /// Matches what handle_new_user trigger does: creates profile and usage_limits
    private func upsertDefaultProfile(userId: String) async throws -> UserProfile {
        // Insert profile - defaults will handle aux_rating (1000) and subscription_tier ('free')
        // This matches the handle_new_user trigger behavior
        let newProfile: UserProfile = try await SupabaseManager.client
            .from("profiles")
            .insert([
                "id": AnyCodable(userId)
            ])
            .select()
            .single()
            .execute()
            .value
        
        // Also create usage_limits record (matching handle_new_user trigger)
        try? await SupabaseManager.client
            .from("usage_limits")
            .insert([
                "user_id": AnyCodable(userId),
                "request_count": AnyCodable(0)
            ])
            .execute()
        
        return newProfile
    }
    
    func updateAvatar(userId: String, imageData: Data) async throws -> String {
        // Get the authenticated user's ID from the session to ensure it matches auth.uid()
        let session = try await SupabaseManager.client.auth.session
        let authenticatedUserId = session.user.id.uuidString.lowercased()
        
        // Ensure the userId parameter matches the authenticated user
        guard userId.lowercased() == authenticatedUserId else {
            throw NSError(domain: "ProfileServiceError", code: -1, userInfo: [NSLocalizedDescriptionKey: "User ID mismatch"])
        }
        
        // Use the authenticated user's ID for the path to match RLS policy
        let fileName = "\(authenticatedUserId)/\(Date().timeIntervalSince1970)_avatar.jpg"
        
        // Upload to Supabase storage
        try await SupabaseManager.client.storage
            .from("avatars")
            .upload(path: fileName, file: imageData, options: FileOptions(contentType: "image/jpeg", upsert: true))
        
        // Get public URL
        let publicUrl = try SupabaseManager.client.storage
            .from("avatars")
            .getPublicURL(path: fileName)
        
        // Update profile
        try await SupabaseManager.client
            .from("profiles")
            .update(["avatar_url": publicUrl.absoluteString])
            .eq("id", value: authenticatedUserId)
            .execute()
        
        return publicUrl.absoluteString
    }
    
    func checkLastfmConnection(userId: String) async throws -> Bool {
        let profile: UserProfile = try await SupabaseManager.client
            .from("profiles")
            .select("lastfm_username")
            .eq("id", value: userId)
            .single()
            .execute()
            .value
        
        return profile.lastfmUsername != nil && !profile.lastfmUsername!.isEmpty
    }
}

