import Foundation

// MARK: - Crate Models
struct ArtistCrate: Codable, Identifiable {
    let id: Int
    let artistName: String
    let artistSpotifyId: String
    let provider: String?
    let providerArtistId: String?
    let canonicalArtistId: String?
    let mappingStatus: String?
    let price: Int
    let dropCount: Int
    let imageUrl: String?

    init(
        id: Int,
        artistName: String,
        artistSpotifyId: String,
        provider: String? = nil,
        providerArtistId: String? = nil,
        canonicalArtistId: String? = nil,
        mappingStatus: String? = nil,
        price: Int,
        dropCount: Int,
        imageUrl: String?
    ) {
        self.id = id
        self.artistName = artistName
        self.artistSpotifyId = artistSpotifyId
        self.provider = provider
        self.providerArtistId = providerArtistId
        self.canonicalArtistId = canonicalArtistId
        self.mappingStatus = mappingStatus
        self.price = price
        self.dropCount = dropCount
        self.imageUrl = imageUrl
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case artistName = "artist_name"
        case artistSpotifyId = "artist_spotify_id"
        case provider
        case providerArtistId = "provider_artist_id"
        case canonicalArtistId = "canonical_artist_id"
        case mappingStatus = "mapping_status"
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
    let predeterminedUserDropId: Int?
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
        case predeterminedUserDropId = "predetermined_user_drop_id"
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
    let id: String?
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
    let craftNumber: Int?
    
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
        case craftNumber = "craft_number"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if let stringId = try? container.decodeIfPresent(String.self, forKey: .id) {
            id = stringId
        } else if let intId = try? container.decodeIfPresent(Int.self, forKey: .id) {
            id = String(intId)
        } else {
            id = nil
        }

        trackId = try container.decodeIfPresent(String.self, forKey: .trackId)
        spotifyTrackId = try container.decodeIfPresent(String.self, forKey: .spotifyTrackId)
        trackName = try container.decodeIfPresent(String.self, forKey: .trackName)
        albumName = try container.decodeIfPresent(String.self, forKey: .albumName)
        imageUrl = try container.decodeIfPresent(String.self, forKey: .imageUrl)
        rarityTier = try container.decodeIfPresent(String.self, forKey: .rarityTier)
        dropWeight = try container.decodeIfPresent(Int.self, forKey: .dropWeight)
        popularity = try container.decodeIfPresent(Int.self, forKey: .popularity)
        backgroundColor = try container.decodeIfPresent(String.self, forKey: .backgroundColor)
        borderColor = try container.decodeIfPresent(String.self, forKey: .borderColor)
        craftNumber = try container.decodeIfPresent(Int.self, forKey: .craftNumber)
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
struct PurchasedCrate: Identifiable, Codable {
    let id: String
    let originalPurchaseId: Int?
    let crateId: Int
    let artistName: String
    let artistSpotifyId: String?
    let artistImage: String?
    let pricePaid: Int
    let quantity: Int
    let purchasedAt: String
    let unboxedQuantity: Int
    let dropPoolGeneratedAt: String?
    let isOpened: Bool
    let openedAt: String?
    let predeterminedDrop: PredeterminedDropData?
    let predeterminedUserDropId: Int?
    let generatedCardDesign: GeneratedCardDesign?
    let dropPool: [CrateDrop]

    var isGeneratedCardReady: Bool {
        generatedCardDesign?.isCompleted == true
    }

    var isPreparingGeneratedCard: Bool {
        predeterminedUserDropId != nil && !isGeneratedCardReady
    }

    var purchaseIdForOpening: Int? {
        if let originalPurchaseId {
            return originalPurchaseId
        }
        if let parsedId = Int(id) {
            return parsedId
        }
        return id.components(separatedBy: "_").first.flatMap(Int.init)
    }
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

struct CrateSearchResponse: Codable {
    let artists: [ArtistCrate]
}

struct CratePurchaseFacadeRequest: Codable {
    let provider: String
    let providerArtistId: String
    let artistName: String
    let imageUrl: String?
    let quantity: Int
    let price: Int
    let dropCount: Int
}

struct CratePurchaseFacadeResponse: Codable {
    let status: String
    let purchaseId: Int?
    let crateId: Int?
    let remainingCurrency: AnyCodable?
    let remainingQuantity: Int?
    let syncStatus: String?
    let code: String?
    let message: String?
}

struct CrateOpenRequest: Codable {
    let purchaseId: Int
}

struct CrateOpenCard: Codable, Identifiable {
    let trackId: String
    let title: String
    let artistName: String?
    let albumName: String?
    let coverUrl: String?
    let rarity: String?
    let rarityScore: Double?
    let rank: Double?
    let backgroundColor: String?
    let borderColor: String?
    let isDrop: Bool?
    let craftNumber: Int?
    
    var id: String { trackId }
}

struct CrateOpenResponse: Codable {
    let status: String
    let artistId: String?
    let artistSpotifyId: String?
    let openingId: Int?
    let userDropId: Int?
    let remainingQuantity: Int?
    let winner: CrateOpenCard?
    let cards: [CrateOpenCard]?
    let craftNumber: Int?
    let dropTrackId: String?
    let retryAfterMs: Int?
    let message: String?
    let code: String?
    let retryable: Bool?
    let dailyLimit: Int?
    let opensToday: Int?
    let isPro: Bool?
}

struct PrepareCrateDropResponse: Codable {
    let success: Bool?
    let error: String?
    
    enum CodingKeys: String, CodingKey {
        case success
        case error
    }
    
    // Computed property to determine if the operation was successful
    var isSuccessful: Bool {
        if let success = success {
            return success
        }
        // If success field is not present, treat absence of error as success
        return error == nil
    }
}

struct PreparedGeneratedCrateDropResponse: Codable {
    let success: Bool?
    let reused: Bool?
    let reservedUserDropId: Int?
    let albumKey: String?
    let albumTemplate: AlbumCardTemplate?
    let predeterminedDrop: PredeterminedDropData?
    let dropPool: [AnyCodable]?
    let remainingQuantity: Int?
    let design: GeneratedCardDesign?
    let isReady: Bool?
    let status: String?
    let message: String?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case success
        case reused
        case reservedUserDropId = "reserved_user_drop_id"
        case albumKey = "album_key"
        case albumTemplate = "album_template"
        case predeterminedDrop = "predetermined_drop"
        case dropPool = "drop_pool"
        case remainingQuantity = "remaining_quantity"
        case design
        case isReady = "is_ready"
        case status
        case message
        case error
    }

    var isSuccessful: Bool {
        success == true && error == nil
    }

    var completedDesign: GeneratedCardDesign? {
        guard design?.isCompleted == true else { return nil }
        return design
    }
}

struct FinalizeCrateUnboxResponse: Codable {
    let success: Bool?
    let drop: FinalizedDrop?
    let dropId: Int?
    let generatedImageUrl: String?
    let error: String?
    let dailyLimit: Int?
    let opensToday: Int?
    let isPro: Bool?
    
    enum CodingKeys: String, CodingKey {
        case success
        case drop
        case dropId = "drop_id"
        case generatedImageUrl = "generated_image_url"
        case error
        case dailyLimit = "daily_limit"
        case opensToday = "opens_today"
        case isPro = "is_pro"
    }
    
    // Computed property to determine if the operation was successful
    var isSuccessful: Bool {
        if let success = success {
            return success
        }
        // If success field is not present, treat absence of error as success
        return error == nil
    }
}

struct FinalizedDrop: Codable {
    let id: Int?
    let trackName: String?
    let artistName: String?
    let albumName: String?
    let rarityTier: String?
    let imageUrl: String?
    let craftNumber: Int?
    let generatedImageUrl: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case rarityTier = "rarity_tier"
        case imageUrl = "image_url"
        case craftNumber = "craft_number"
        case generatedImageUrl = "generated_image_url"
    }
}

// MARK: - Open Lootbox Models
struct OpenLootboxResponse: Codable {
    let openingId: Int?
    let craftNumber: Int?
    let dropTrackId: String?
    let dropPayload: [String: AnyCodable]?
    let cards: [AnyCodable]? // Changed from [LootboxCard]? to [AnyCodable]? to avoid strict decoding issues
    let userDropId: Int?
    let remainingQuantity: Int?
    
    // Helper to check if discography sync was triggered
    var isDiscographySyncTriggered: Bool {
        guard let payload = dropPayload,
              let status = payload["status"]?.value as? String else {
            return false
        }
        return status == "discography_sync_triggered"
    }
    
    // Get artist deezer ID from payload if sync was triggered
    var artistDeezerId: String? {
        guard isDiscographySyncTriggered,
              let payload = dropPayload,
              let artistId = payload["artist_deezer_id"]?.value else {
            return nil
        }
        return String(describing: artistId)
    }
    
    // Get crate ID from payload if sync was triggered
    var crateId: Int? {
        guard isDiscographySyncTriggered,
              let payload = dropPayload,
              let crateId = payload["crate_id"]?.value else {
            return nil
        }
        if let id = crateId as? Int {
            return id
        } else if let idString = crateId as? String, let id = Int(idString) {
            return id
        }
        return nil
    }
    
    enum CodingKeys: String, CodingKey {
        case openingId = "opening_id"
        case craftNumber = "craft_no"  // Updated for open_lootbox_v3
        case dropTrackId = "drop_track"  // Updated for open_lootbox_v3
        case dropPayload = "drop_payload"
        case cards = "cards_payload"  // Updated for open_lootbox_v3
        case userDropId = "inserted_drop_id"  // Updated for open_lootbox_v3
        case remainingQuantity = "remaining_after"  // Updated for open_lootbox_v3
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        // Debug: Log all available keys
        let allKeys = container.allKeys
        let keyNames = allKeys.map { $0.stringValue }.joined(separator: ", ")
        print("🔍 Available keys in response: \(keyNames)")
        
        openingId = try? container.decode(Int.self, forKey: .openingId)
        craftNumber = try? container.decode(Int.self, forKey: .craftNumber)
        dropTrackId = try? container.decode(String.self, forKey: .dropTrackId)
        dropPayload = try? container.decode([String: AnyCodable].self, forKey: .dropPayload)
        userDropId = try? container.decode(Int.self, forKey: .userDropId)
        remainingQuantity = try? container.decode(Int.self, forKey: .remainingQuantity)
        
        // Custom decoding for cards to handle JSONB array
        // RETURNS TABLE defines column as 'cards', PostgreSQL uses that name in result
        if container.contains(.cards) {
            print("🔍 Found 'cards' key in container")
            do {
                cards = try container.decode([AnyCodable].self, forKey: .cards)
                print("✅ Successfully decoded cards with \(cards?.count ?? 0) items")
            } catch {
                print("⚠️ Failed to decode cards as [AnyCodable]: \(error)")
                print("⚠️ Error details: \(error.localizedDescription)")
                // Try as optional to see if it's NULL or a different type
                if let rawValue = try? container.decodeIfPresent(AnyCodable.self, forKey: .cards) {
                    if rawValue.value is NSNull {
                        print("⚠️ cards is NULL in response - function may have failed to build cards_payload")
                        cards = nil
                    } else {
                        print("🔍 Raw cards value type: \(type(of: rawValue.value))")
                        if let arrayValue = rawValue.value as? [Any] {
                            print("🔍 Converting raw array to AnyCodable array...")
                            cards = arrayValue.map { AnyCodable($0) }
                            print("✅ Converted cards with \(cards?.count ?? 0) items")
                        } else {
                            print("⚠️ cards is not an array, it's: \(type(of: rawValue.value))")
                            cards = nil
                        }
                    }
                } else {
                    cards = nil
                }
            }
        } else {
            let keyNames = allKeys.map { $0.stringValue }.joined(separator: ", ")
            print("⚠️ 'cards' key not found in container. Available keys: \(keyNames)")
            print("⚠️ The database function's cards column is missing from the response.")
            print("⚠️ This suggests cards_payload variable in the function may be NULL or not set.")
            print("⚠️ Check the function logic that builds cards_payload.")
            cards = nil
        }
    }
}

struct LootboxCard: Codable, Identifiable {
    let trackId: String
    let title: String
    let rank: Double?
    let duration: Int?
    let albumId: String?
    let albumTitle: String?
    let previewUrl: String?
    let coverUrl: String?
    let backgroundColor: String?
    let borderColor: String?
    let isDrop: Bool?
    let craftNumber: Int?
    
    var id: String { trackId }
    
    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case title
        case rank
        case duration
        case albumId = "album_id"
        case albumTitle = "album_title"
        case previewUrl = "preview_url"
        case coverUrl = "cover_url"
        case backgroundColor = "background_color"
        case borderColor = "border_color"
        case isDrop = "is_drop"
        case craftNumber = "craft_number"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        // Handle trackId (String or Int)
        if let idInt = try? container.decode(Int.self, forKey: .trackId) {
            trackId = String(idInt)
        } else {
            trackId = try container.decode(String.self, forKey: .trackId)
        }
        
        // Handle title
        title = try container.decode(String.self, forKey: .title)
        
        // Handle optional fields
        rank = try? container.decode(Double.self, forKey: .rank)
        duration = try? container.decode(Int.self, forKey: .duration)
        
        // Handle albumId (String or Int)
        if let albumIdInt = try? container.decode(Int.self, forKey: .albumId) {
            albumId = String(albumIdInt)
        } else {
            albumId = try? container.decode(String.self, forKey: .albumId)
        }
        
        albumTitle = try? container.decode(String.self, forKey: .albumTitle)
        previewUrl = try? container.decode(String.self, forKey: .previewUrl)
        coverUrl = try? container.decode(String.self, forKey: .coverUrl)
        backgroundColor = try? container.decode(String.self, forKey: .backgroundColor)
        borderColor = try? container.decode(String.self, forKey: .borderColor)
        isDrop = try? container.decode(Bool.self, forKey: .isDrop)
        craftNumber = try? container.decode(Int.self, forKey: .craftNumber)
    }
}
