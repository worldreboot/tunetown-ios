import Foundation

// MARK: - Drop Models
struct Drop: Codable, Identifiable {
    let id: Int
    let userId: String
    let spotifyTrackId: String?
    let trackName: String
    let artistName: String
    let albumName: String?
    let imageUrl: String?
    let spotifyPopularity: Int?
    let rarityTier: String
    let sourceData: [String: AnyCodable]?
    let droppedAt: String
    let isOpened: Bool
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case spotifyTrackId = "spotify_track_id"
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case imageUrl = "image_url"
        case spotifyPopularity = "spotify_popularity"
        case rarityTier = "rarity_tier"
        case sourceData = "source_data"
        case droppedAt = "dropped_at"
        case isOpened = "is_opened"
    }
}

struct UnopenedDrop: Codable, Identifiable {
    let id: Int
    let userId: String
    let spotifyTrackId: String?
    let trackName: String
    let artistName: String
    let albumName: String?
    let imageUrl: String?
    let spotifyPopularity: Int?
    let rarityTier: String
    let sourceData: [String: AnyCodable]?
    let droppedAt: String
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case spotifyTrackId = "spotify_track_id"
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case imageUrl = "image_url"
        case spotifyPopularity = "spotify_popularity"
        case rarityTier = "rarity_tier"
        case sourceData = "source_data"
        case droppedAt = "dropped_at"
    }
}

struct OpenedDrop: Codable, Identifiable {
    let id: Int
    let userId: String
    let spotifyTrackId: String?
    let trackName: String
    let artistName: String
    let albumName: String?
    let imageUrl: String?
    let spotifyPopularity: Int?
    let rarityTier: String
    let craftNumber: Int?
    let sourceData: [String: AnyCodable]?
    let droppedAt: String
    let openedAt: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case spotifyTrackId = "spotify_track_id"
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case imageUrl = "image_url"
        case spotifyPopularity = "spotify_popularity"
        case rarityTier = "rarity_tier"
        case craftNumber = "craft_number"
        case sourceData = "source_data"
        case droppedAt = "dropped_at"
        case openedAt = "opened_at"
    }
}
