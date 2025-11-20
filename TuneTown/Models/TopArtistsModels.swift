import Foundation

// MARK: - Top Artists Models
struct TopArtist: Codable, Identifiable {
    let id: String
    let name: String
    let imageUrl: String?
    let xp: Int
    let hasBadge: Bool
    let badgeId: Int?
    let level: Int
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case imageUrl = "image_url"
        case xp
        case hasBadge = "has_badge"
        case badgeId = "badge_id"
        case level
    }
}

struct ArtistBadge: Codable, Identifiable {
    let id: Int
    let artistId: String
    let userId: String
    let badgeType: String
    let createdAt: String
    
    enum CodingKeys: String, CodingKey {
        case id
        case artistId = "artist_id"
        case userId = "user_id"
        case badgeType = "badge_type"
        case createdAt = "created_at"
    }
}

// RPC Response for Top Artists
struct TopArtistsRPCResponse: Codable {
    let artistId: String
    let artistName: String
    let totalXp: Int
    
    enum CodingKeys: String, CodingKey {
        case artistId = "artist_id"
        case artistName = "artist_name"
        case totalXp = "total_xp"
    }
}

