import Foundation

// MARK: - Trade Wall Models
struct TradeProfileCard: Codable {
    let id: String
    let imageUrl: String
    let trackName: String
    let artistName: String
    let rarityTier: String
    let craftNumber: Int?
    
    enum CodingKeys: String, CodingKey {
        case id
        case imageUrl = "image_url"
        case trackName = "track_name"
        case artistName = "artist_name"
        case rarityTier = "rarity_tier"
        case craftNumber = "craft_number"
    }
}

enum PlacedItemType: String, Codable {
    case card
    case image
    case text
    case rectangle
}

struct PlacedItem: Identifiable {
    let instanceId: String
    let type: PlacedItemType
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat
    let rotation: CGFloat
    let zIndex: Int
    
    // Type-specific properties
    let card: TradeProfileCard?
    let imageUrl: String?
    let textValue: String?
    let fontSize: CGFloat?
    let color: String?
    let fontFamily: String?
    let backgroundColor: String?
    
    var id: String { instanceId }
}

struct SavedLayoutItem: Codable {
    let instanceId: String
    let type: PlacedItemType
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
    let rotation: CGFloat
    let zIndex: Int
    
    // Type-specific properties
    let cardId: String?
    let imageUrl: String?
    let textValue: String?
    let fontSize: CGFloat?
    let color: String?
    let fontFamily: String?
    let backgroundColor: String?
    
    enum CodingKeys: String, CodingKey {
        case instanceId
        case type
        case x
        case y
        case width
        case height
        case rotation
        case zIndex
        case cardId
        case imageUrl
        case textValue
        case fontSize
        case color
        case fontFamily
        case backgroundColor
    }
}

struct TradeWallLayout: Codable {
    let layoutData: TradeWallLayoutData
    
    enum CodingKeys: String, CodingKey {
        case layoutData = "layout_data"
    }
}

// Layout data can be either an array or an object with items
enum TradeWallLayoutData: Codable {
    case array([SavedLayoutItem])
    case object(TradeWallLayoutObject)
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if let array = try? container.decode([SavedLayoutItem].self) {
            self = .array(array)
        } else if let object = try? container.decode(TradeWallLayoutObject.self) {
            self = .object(object)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot decode TradeWallLayoutData")
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        switch self {
        case .array(let items):
            try container.encode(items)
        case .object(let object):
            try container.encode(object)
        }
    }
    
    var items: [SavedLayoutItem] {
        switch self {
        case .array(let items):
            return items
        case .object(let object):
            return object.items
        }
    }
    
    var editorCanvasWidth: CGFloat? {
        switch self {
        case .array:
            return nil
        case .object(let object):
            return object.editorCanvasWidth
        }
    }
    
    var editorCanvasHeight: CGFloat? {
        switch self {
        case .array:
            return nil
        case .object(let object):
            return object.editorCanvasHeight
        }
    }
}

struct TradeWallLayoutObject: Codable {
    let items: [SavedLayoutItem]
    let editorCanvasWidth: CGFloat?
    let editorCanvasHeight: CGFloat?
    
    enum CodingKeys: String, CodingKey {
        case items
        case editorCanvasWidth
        case editorCanvasHeight
    }
}

