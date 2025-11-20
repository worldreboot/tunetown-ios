import Foundation
import Supabase
import Darwin

// MARK: - Top Artists Service
class TopArtistsService {
    static let shared = TopArtistsService()
    
    private init() {}
    
    func fetchTopArtists(userId: String) async throws -> [TopArtist] {
        // Call RPC to get top artists by XP
        let rpcResponse: [TopArtistsRPCResponse] = try await SupabaseManager.client
            .rpc("get_user_top_artists_by_xp", params: ["p_user_id": userId])
            .execute()
            .value
        
        // Fetch artist images and badges
        let artistIds = rpcResponse.map { $0.artistId }
        
        struct ArtistImageResponse: Codable {
            let id: String
            let imageUrl: String?
            
            enum CodingKeys: String, CodingKey {
                case id
                case imageUrl = "image_url"
            }
        }
        
        var artistImages: [String: String] = [:]
        if !artistIds.isEmpty {
            let artists: [ArtistImageResponse] = try await SupabaseManager.client
                .from("artists")
                .select()
                .in("id", values: artistIds)
                .execute()
                .value
            
            for artist in artists {
                if let imageUrl = artist.imageUrl {
                    artistImages[artist.id] = imageUrl
                }
            }
        }
        
        // Fetch user badges
        let badges: [ArtistBadge] = try await SupabaseManager.client
            .from("artist_badges")
            .select()
            .eq("user_id", value: userId)
            .in("artist_id", values: artistIds)
            .execute()
            .value
        
        var badgeMap: [String: ArtistBadge] = [:]
        for badge in badges {
            badgeMap[badge.artistId] = badge
        }
        
        // Calculate levels and create TopArtist objects
        var topArtists: [TopArtist] = []
        
        for rpcItem in rpcResponse {
            let level = getLevelFromXP(rpcItem.totalXp)
            let badge = badgeMap[rpcItem.artistId]
            
            let topArtist = TopArtist(
                id: rpcItem.artistId,
                name: rpcItem.artistName,
                imageUrl: artistImages[rpcItem.artistId],
                xp: rpcItem.totalXp,
                hasBadge: badge != nil,
                badgeId: badge?.id,
                level: level
            )
            
            topArtists.append(topArtist)
        }
        
        // Sort by level and badges
        topArtists.sort { first, second in
            if first.hasBadge != second.hasBadge {
                return first.hasBadge
            }
            return first.level > second.level
        }
        
        return topArtists
    }
    
    private func getLevelFromXP(_ xp: Int) -> Int {
        // Level calculation: level = floor(sqrt(xp / 100))
        return Int(sqrt(Double(xp) / 100.0))
    }
}

