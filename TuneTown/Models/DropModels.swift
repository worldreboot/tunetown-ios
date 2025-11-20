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
        case sourceData = "source_data"
        case droppedAt = "dropped_at"
        case openedAt = "opened_at"
    }
}

// Helper for decoding Any type from JSON
struct AnyCodable: Codable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            value = array.map { $0.value }
        } else if let dictionary = try? container.decode([String: AnyCodable].self) {
            value = dictionary.mapValues { $0.value }
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "AnyCodable value cannot be decoded")
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        switch value {
        case let bool as Bool:
            try container.encode(bool)
        case let int as Int:
            try container.encode(int)
        case let double as Double:
            try container.encode(double)
        case let string as String:
            try container.encode(string)
        case let array as [Any]:
            try container.encode(array.map { AnyCodable($0) })
        case let dictionary as [String: Any]:
            try container.encode(dictionary.mapValues { AnyCodable($0) })
        default:
            throw EncodingError.invalidValue(value, EncodingError.Context(codingPath: container.codingPath, debugDescription: "AnyCodable value cannot be encoded"))
        }
    }
}

