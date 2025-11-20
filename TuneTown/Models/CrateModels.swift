import Foundation

// MARK: - Crate Models
struct ArtistCrate: Codable, Identifiable {
    let id: Int
    let artistName: String
    let artistSpotifyId: String
    let price: Int
    let dropCount: Int
    let imageUrl: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case artistName = "artist_name"
        case artistSpotifyId = "artist_spotify_id"
        case price
        case dropCount = "drop_count"
        case imageUrl = "image_url"
    }
}

struct CratePurchase: Codable, Identifiable {
    let id: Int
    let crateId: Int
    let quantity: Int
    let remainingQuantity: Int?
    let pricePaid: Int
    let purchasedAt: String
    let artistImageUrl: String?
    let dropPoolGeneratedAt: String?
    let predeterminedDropData: PredeterminedDropData?
    let dropPoolData: [CrateDrop]?
    let isOpened: Bool
    let openedAt: String?
    let artistCrate: ArtistCrateInfo?
    
    enum CodingKeys: String, CodingKey {
        case id
        case crateId = "crate_id"
        case quantity
        case remainingQuantity = "remaining_quantity"
        case pricePaid = "price_paid"
        case purchasedAt = "purchased_at"
        case artistImageUrl = "artist_image_url"
        case dropPoolGeneratedAt = "drop_pool_generated_at"
        case predeterminedDropData = "predetermined_drop_data"
        case dropPoolData = "drop_pool_data"
        case isOpened = "is_opened"
        case openedAt = "opened_at"
        case artistCrate = "artist_crates"
    }
}

struct ArtistCrateInfo: Codable {
    let artistName: String
    let artistSpotifyId: String
    
    enum CodingKeys: String, CodingKey {
        case artistName = "artist_name"
        case artistSpotifyId = "artist_spotify_id"
    }
}

struct PredeterminedDropData: Codable {
    let id: Int?
    let trackId: String?
    let spotifyTrackId: String?
    let trackName: String?
    let albumName: String?
    let imageUrl: String?
    let rarityTier: String?
    let dropWeight: Int?
    let popularity: Int?
    let backgroundColor: String?
    let borderColor: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case trackId = "track_id"
        case spotifyTrackId = "spotify_track_id"
        case trackName = "track_name"
        case albumName = "album_name"
        case imageUrl = "image_url"
        case rarityTier = "rarity_tier"
        case dropWeight = "drop_weight"
        case popularity
        case backgroundColor = "background_color"
        case borderColor = "border_color"
    }
}

struct CrateDrop: Codable, Identifiable {
    let id: Int?
    let trackId: String?
    let spotifyTrackId: String?
    let trackName: String?
    let artistName: String?
    let albumName: String?
    let imageUrl: String?
    let rarityTier: String?
    let dropWeight: Int?
    let popularity: Int?
    let backgroundColor: String?
    let borderColor: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case trackId = "track_id"
        case spotifyTrackId = "spotify_track_id"
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case imageUrl = "image_url"
        case rarityTier = "rarity_tier"
        case dropWeight = "drop_weight"
        case popularity
        case backgroundColor = "background_color"
        case borderColor = "border_color"
    }
}

// UI Model for Purchased Crates
struct PurchasedCrate: Identifiable {
    let id: String
    let originalPurchaseId: Int?
    let crateId: Int
    let artistName: String
    let artistImage: String?
    let pricePaid: Int
    let quantity: Int
    let purchasedAt: String
    let unboxedQuantity: Int
    let dropPoolGeneratedAt: String?
    let isOpened: Bool
    let openedAt: String?
    let predeterminedDrop: PredeterminedDropData?
    let dropPool: [CrateDrop]
}

// Deezer API Response Models
struct DeezerArtistSearchResponse: Codable {
    let data: [DeezerArtist]?
    let total: Int?
}

struct DeezerArtist: Codable, Identifiable {
    let id: Int
    let name: String
    let pictureSmall: String?
    let pictureMedium: String?
    let pictureBig: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case pictureSmall = "picture_small"
        case pictureMedium = "picture_medium"
        case pictureBig = "picture_big"
    }
}

// RPC Response Models
struct GetOrCreateCrateResponse: Codable {
    let success: Bool
    let crateId: Int?
    let error: String?
    
    enum CodingKeys: String, CodingKey {
        case success
        case crateId = "crate_id"
        case error
    }
}

struct PurchaseCrateResponse: Codable {
    let success: Bool
    let remainingCurrency: AnyCodable?
    let error: String?
    
    enum CodingKeys: String, CodingKey {
        case success
        case remainingCurrency = "remaining_currency"
        case error
    }
}

struct PrepareCrateDropResponse: Codable {
    let success: Bool
    let error: String?
    
    enum CodingKeys: String, CodingKey {
        case success
        case error
    }
}

struct FinalizeCrateUnboxResponse: Codable {
    let success: Bool
    let drop: FinalizedDrop?
    let error: String?
    
    enum CodingKeys: String, CodingKey {
        case success
        case drop
        case error
    }
}

struct FinalizedDrop: Codable {
    let trackName: String?
    let artistName: String?
    
    enum CodingKeys: String, CodingKey {
        case trackName = "track_name"
        case artistName = "artist_name"
    }
}

