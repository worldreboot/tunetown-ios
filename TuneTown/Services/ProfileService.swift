import Foundation
import Supabase
import UIKit

// MARK: - Profile Service
class ProfileService {
    static let shared = ProfileService()
    
    private init() {}
    
    func fetchUserProfile(userId: String) async throws -> UserProfile {
        let profile: UserProfile = try await SupabaseManager.client
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .single()
            .execute()
            .value
        
        return profile
    }
    
    func updateAvatar(userId: String, imageData: Data) async throws -> String {
        let fileName = "\(userId)/\(Date().timeIntervalSince1970)_avatar.jpg"
        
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
            .eq("id", value: userId)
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

