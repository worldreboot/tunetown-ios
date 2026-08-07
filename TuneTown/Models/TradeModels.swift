import Foundation

// MARK: - Trade Listing Models
struct TradeListingBundle: Codable, Identifiable, Hashable {
    let id: String
    let listerUserId: String
    let wantsDescription: String?
    let createdAt: String?
    let isActive: Bool
    let updatedAt: String?
    let profiles: ProfileStub?
    let tradeListingItems: [ListingItem]
    
    enum CodingKeys: String, CodingKey {
        case id
        case listerUserId = "lister_user_id"
        case wantsDescription = "wants_description"
        case createdAt = "created_at"
        case isActive = "is_active"
        case updatedAt = "updated_at"
        case profiles
        case tradeListingItems = "trade_listing_items"
    }
}

struct ProfileStub: Codable, Hashable {
    let username: String?
    let avatarUrl: String?
    let fullName: String?
    
    enum CodingKeys: String, CodingKey {
        case username
        case avatarUrl = "avatar_url"
        case fullName = "full_name"
    }
}

struct ListingItem: Codable, Hashable, Identifiable {
    let id: Int
    let userDropId: Int?
    let userInventoryId: Int?
    let drop: DropDetails?
    let inventoryItem: InventoryItemDetails?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userDropId = "user_drop_id"
        case userInventoryId = "user_inventory_id"
        case drop
        case inventoryItem = "inventory_item"
    }
}

struct DropDetails: Codable, Hashable, Identifiable {
    let id: Int
    let userId: String?
    let trackName: String?
    let artistName: String?
    let imageUrl: String?
    let rarityTier: String?
    let mintNumber: Int?
    let craftNumber: Int?
    let albumArtPalettes: AlbumArtPalettes?
    
    // Direct columns (prioritized over relation)
    private let backgroundColor: String?
    private let borderColor: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case trackName = "track_name"
        case artistName = "artist_name"
        case imageUrl = "image_url"
        case rarityTier = "rarity_tier"
        case mintNumber = "mint_number"
        case craftNumber = "craft_number"
        case albumArtPalettes = "album_art_palettes"
        case backgroundColor = "background_color"
        case borderColor = "border_color"
    }
    
    init(
        id: Int,
        userId: String?,
        trackName: String?,
        artistName: String?,
        imageUrl: String?,
        rarityTier: String?,
        mintNumber: Int?,
        craftNumber: Int?,
        albumArtPalettes: AlbumArtPalettes?
    ) {
        self.id = id
        self.userId = userId
        self.trackName = trackName
        self.artistName = artistName
        self.imageUrl = imageUrl
        self.rarityTier = rarityTier
        self.mintNumber = mintNumber
        self.craftNumber = craftNumber
        self.albumArtPalettes = albumArtPalettes
        self.backgroundColor = albumArtPalettes?.backgroundColor
        self.borderColor = albumArtPalettes?.borderColor
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = try container.decode(Int.self, forKey: .id)
        userId = try container.decodeIfPresent(String.self, forKey: .userId)
        trackName = try container.decodeIfPresent(String.self, forKey: .trackName)
        artistName = try container.decodeIfPresent(String.self, forKey: .artistName)
        imageUrl = try container.decodeIfPresent(String.self, forKey: .imageUrl)
        rarityTier = try container.decodeIfPresent(String.self, forKey: .rarityTier)
        mintNumber = try container.decodeIfPresent(Int.self, forKey: .mintNumber)
        craftNumber = try container.decodeIfPresent(Int.self, forKey: .craftNumber)
        backgroundColor = try container.decodeIfPresent(String.self, forKey: .backgroundColor)
        borderColor = try container.decodeIfPresent(String.self, forKey: .borderColor)
        
        // Prioritize direct columns, fallback to relation
        if let bgColor = backgroundColor, let borderCol = borderColor {
            // Use direct columns if available
            albumArtPalettes = AlbumArtPalettes(backgroundColor: bgColor, borderColor: borderCol)
        } else {
            // Handle album_art_palettes which can be an array, a single object, or null
            if container.contains(.albumArtPalettes) {
                if let palettesArray = try? container.decode([AlbumArtPalettes].self, forKey: .albumArtPalettes) {
                    // It's an array - take the first one
                    albumArtPalettes = palettesArray.first
                } else if let singlePalette = try? container.decode(AlbumArtPalettes.self, forKey: .albumArtPalettes) {
                    // It's a single object
                    albumArtPalettes = singlePalette
                } else {
                    // It's null or couldn't decode
                    albumArtPalettes = nil
                }
            } else {
                albumArtPalettes = nil
            }
        }
    }
}

struct InventoryItemDetails: Codable, Hashable, Identifiable {
    let id: Int
    let metadata: [String: AnyCodable]?
    let baseItem: BaseItem
    
    enum CodingKeys: String, CodingKey {
        case id
        case metadata
        case baseItem = "base_item"
    }
}

struct BaseItem: Codable, Hashable {
    let name: String
    let imageUrl: String?
    let category: String?
    
    enum CodingKeys: String, CodingKey {
        case name
        case imageUrl = "image_url"
        case category
    }
}

// MARK: - Inventory Selection Models
struct InventorySelectionItem: Codable, Identifiable, Hashable {
    let id: Int
    let metadata: [String: AnyCodable]?
    let baseItem: BaseItem
    
    enum CodingKeys: String, CodingKey {
        case id
        case metadata
        case baseItem = "base_item"
    }
}

struct SimpleDropDetails: Codable, Identifiable, Hashable {
    let id: Int
    let trackName: String?
    let artistName: String?
    let imageUrl: String?
    let rarityTier: String?
    let craftNumber: Int?
    let albumArtPalettes: AlbumArtPalettes?
    
    enum CodingKeys: String, CodingKey {
        case id
        case trackName = "track_name"
        case artistName = "artist_name"
        case imageUrl = "image_url"
        case rarityTier = "rarity_tier"
        case craftNumber = "craft_number"
        case albumArtPalettes = "album_art_palettes"
    }
}

// MARK: - Selected Trade Card
enum SelectedTradeCardType: String, Codable {
    case inventory
    case drop
}

struct SelectedTradeCard: Identifiable, Hashable {
    let id: Int
    let type: SelectedTradeCardType
    let inventoryItem: InventorySelectionItem?
    let dropItem: SimpleDropDetails?
    
    var imageUrl: String? {
        switch type {
        case .inventory:
            return inventoryItem?.baseItem.imageUrl
        case .drop:
            return dropItem?.imageUrl
        }
    }
    
    var title: String {
        switch type {
        case .inventory:
            return inventoryItem?.baseItem.name ?? "Unknown Item"
        case .drop:
            return dropItem?.trackName ?? "Unknown Track"
        }
    }
    
    var artist: String {
        switch type {
        case .inventory:
            return getInventoryMetadataValue(metadata: inventoryItem?.metadata, keys: ["artist_name", "artist"], fallback: "Inventory Item")
        case .drop:
            return dropItem?.artistName ?? "Unknown Artist"
        }
    }
    
    var rarity: String {
        switch type {
        case .inventory:
            return getInventoryMetadataValue(metadata: inventoryItem?.metadata, keys: ["rarity_tier", "rarity"], fallback: inventoryItem?.baseItem.category ?? "common")
        case .drop:
            return dropItem?.rarityTier ?? "common"
        }
    }
    
    var craftNumber: Int? {
        switch type {
        case .inventory:
            return nil
        case .drop:
            return dropItem?.craftNumber ?? dropItem?.id
        }
    }
    
    var albumArtPalettes: AlbumArtPalettes? {
        switch type {
        case .inventory:
            return nil
        case .drop:
            return dropItem?.albumArtPalettes
        }
    }
    
    init(inventoryItem: InventorySelectionItem) {
        self.id = inventoryItem.id
        self.type = .inventory
        self.inventoryItem = inventoryItem
        self.dropItem = nil
    }
    
    init(dropItem: SimpleDropDetails) {
        self.id = dropItem.id
        self.type = .drop
        self.inventoryItem = nil
        self.dropItem = dropItem
    }
}

// MARK: - Helper Functions
func getInventoryMetadataValue(metadata: [String: AnyCodable]?, keys: [String], fallback: String) -> String {
    guard let metadata = metadata else { return fallback }
    
    for key in keys {
        if let value = metadata[key]?.value as? String, !value.isEmpty {
            return value
        }
    }
    
    return fallback
}

func getCardColorsFromPalettes(_ palettes: AlbumArtPalettes?) -> (backgroundColor: String?, borderColor: String?) {
    guard let palettes = palettes else {
        return (nil, nil)
    }
    
    let backgroundColor = palettes.backgroundColor
    let borderColor = palettes.borderColor
    
    return (backgroundColor, borderColor)
}

// MARK: - AnyCodable for flexible JSON decoding
struct AnyCodable: Codable, Hashable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if container.decodeNil() {
            value = NSNull()
        } else if let bool = try? container.decode(Bool.self) {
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
        case is NSNull:
            try container.encodeNil()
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
    
    static func == (lhs: AnyCodable, rhs: AnyCodable) -> Bool {
        // Simple equality check - for Hashable conformance
        return String(describing: lhs.value) == String(describing: rhs.value)
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(String(describing: value))
    }
}

// MARK: - Time Helper
func getTimeAgo(_ dateString: String) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    
    var date = formatter.date(from: dateString)
    if date == nil {
        formatter.formatOptions = [.withInternetDateTime]
        date = formatter.date(from: dateString)
    }
    
    guard let date = date else {
        return "unknown"
    }
    
    let now = Date()
    let timeInterval = now.timeIntervalSince(date)
    
    if timeInterval < 60 {
        return "just now"
    } else if timeInterval < 3600 {
        let minutes = Int(timeInterval / 60)
        return "\(minutes)m ago"
    } else if timeInterval < 86400 {
        let hours = Int(timeInterval / 3600)
        return "\(hours)h ago"
    } else if timeInterval < 604800 {
        let days = Int(timeInterval / 86400)
        return "\(days)d ago"
    } else {
        let weeks = Int(timeInterval / 604800)
        return "\(weeks)w ago"
    }
}

// MARK: - Date Extension
extension Date {
    func ISO8601Format() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: self)
    }
}

// MARK: - Trade Offer Models
struct TradeOffer: Codable, Identifiable, Hashable {
    let id: String
    let fromUserId: String
    let toUserId: String
    let wantsDescription: String?
    let createdAt: String
    let profiles: ProfileStub
    let offeredItems: [TradeOfferItem]
    let requestedItems: [TradeOfferItem]
    let currencyOffered: Double?
    
    enum CodingKeys: String, CodingKey {
        case id
        case fromUserId = "from_user_id"
        case toUserId = "to_user_id"
        case wantsDescription = "wants_description"
        case createdAt = "created_at"
        case profiles
        case offeredItems = "offered_items"
        case requestedItems = "requested_items"
        case currencyOffered = "currency_offered"
    }
}

struct TradeOfferItem: Codable, Identifiable, Hashable {
    let id: Int
    let userDropId: Int?
    let drop: DropDetails?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userDropId = "user_drop_id"
        case drop
    }
}
