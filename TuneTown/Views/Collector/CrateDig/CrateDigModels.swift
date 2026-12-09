import Foundation

// What the dig-* edge functions answer with. Decoded through EdgeFunctionClient, which converts
// snake_case keys, so there are no CodingKeys here.

/// A genre crate in the store (`dig-crates`).
struct DigCrate: Decodable, Identifiable, Hashable {
    let key: String
    let label: String
    let artistCount: Int

    var id: String { key }
}

/// One fact the player uncovered about a sleeve. `attribute` is "year", "genre" or "bpm";
/// `value` is "unknown" when the server doesn't know it (those peeks are free).
struct DigPeek: Decodable, Hashable {
    let index: Int
    let attribute: String
    let value: String

    var isUnknown: Bool { value == "unknown" }

    /// The text on the sticker: "1998", "Alt-Rock", "120 BPM".
    var stickerText: String {
        switch attribute {
        case "year": return isUnknown ? "Year ?" : value
        case "bpm": return isUnknown ? "BPM ?" : "\(value) BPM"
        default: return isUnknown ? "Genre ?" : value.capitalized
        }
    }
}

/// A sleeve turned face up after the pull.
struct DigFaceUpSleeve: Decodable, Identifiable, Hashable {
    let index: Int
    let trackId: String
    let title: String
    let artistName: String
    let albumName: String?
    let coverUrl: String?
    let rarity: String
    let backgroundColor: String?
    let borderColor: String?
    let isPulled: Bool

    var id: Int { index }

    func toUserCard() -> UserCard {
        UserCard(
            id: -(index + 1),
            imageUrl: coverUrl ?? "",
            trackName: title,
            artistName: artistName,
            albumName: albumName,
            rarityTier: rarity,
            craftNumber: nil,
            spotifyTrackId: trackId,
            artistSpotifyId: nil,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: AlbumArtPalettes(backgroundColor: backgroundColor, borderColor: borderColor),
            droppedAt: nil
        )
    }
}

/// A dig as the app may see it. `sleeves`, `card` and `pulledIndex` only arrive once it's pulled.
struct DigSession: Decodable, Equatable {
    let sessionId: Int
    let bucket: String
    let bucketLabel: String
    let sleeveCount: Int
    let status: String
    let peeks: [DigPeek]
    let freePeeks: Int
    let freePeeksLeft: Int
    let peekCost: Double
    let nextPeekCost: Double
    let freeTokensLeft: Int
    let tokenCost: Double
    let nextPullCost: Double
    let balance: Double?
    let pulledIndex: Int?
    let card: GrantedCard?
    let sleeves: [DigFaceUpSleeve]?

    var isOpen: Bool { status == "open" }

    func peeks(at index: Int) -> [DigPeek] {
        peeks.filter { $0.index == index }
    }

    func peek(at index: Int, attribute: String) -> DigPeek? {
        peeks.first { $0.index == index && $0.attribute == attribute }
    }
}

struct DigCratesResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let crates: [DigCrate]?
    let freeTokensLeft: Int?
    let freeTokensPerDay: Int?
    let tokenCost: Double?
    let nextPullCost: Double?
    let balance: Double?
    let openSession: DigSession?
}

struct DigStartResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let resumed: Bool?
    let session: DigSession?
}

struct DigPeekResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let peek: DigPeek?
    let charged: Bool?
    let session: DigSession?
}

struct DigPullResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let alreadyPulled: Bool?
    let card: GrantedCard?
    let pulledIndex: Int?
    let session: DigSession?
}

/// The facts a player can peek at, in the order the chips show them.
enum DigAttribute: String, CaseIterable, Identifiable {
    case year
    case genre
    case bpm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .year: return "Year"
        case .genre: return "Genre"
        case .bpm: return "BPM"
        }
    }

    var systemImage: String {
        switch self {
        case .year: return "calendar"
        case .genre: return "guitars"
        case .bpm: return "metronome"
        }
    }
}
