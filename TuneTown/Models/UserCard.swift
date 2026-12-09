import Foundation

struct UserCard: Codable, Identifiable, Hashable {
    let id: Int
    let imageUrl: String
    let trackName: String
    let artistName: String
    let albumName: String?
    let rarityTier: String
    let craftNumber: Int?
    let spotifyPopularity: Int?
    let spotifyTrackId: String?
    let artistSpotifyId: String?
    let paletteAlbumSpotifyId: String?
    let albumArtPalettes: AlbumArtPalettes?
    let droppedAt: String?
    /// First Pressing number and variant recording from source_data (Pressings). Nil on most cards.
    let stamps: CardStamps?

    var firstPressing: Int? { stamps?.firstPressing }
    var firstPressingSize: Int? { stamps?.firstPressingSize }
    var variant: String? { stamps?.variant }
    var variantLabel: String? { stamps?.variantLabel }
    var variantTrackId: String? { stamps?.variantTrackId }

    init(
        id: Int,
        imageUrl: String,
        trackName: String,
        artistName: String,
        albumName: String? = nil,
        rarityTier: String,
        craftNumber: Int?,
        spotifyPopularity: Int? = nil,
        spotifyTrackId: String? = nil,
        artistSpotifyId: String? = nil,
        paletteAlbumSpotifyId: String?,
        albumArtPalettes: AlbumArtPalettes?,
        droppedAt: String?,
        stamps: CardStamps? = nil
    ) {
        self.id = id
        self.imageUrl = imageUrl
        self.trackName = trackName
        self.artistName = artistName
        self.albumName = albumName
        self.rarityTier = rarityTier
        self.craftNumber = craftNumber
        self.spotifyPopularity = spotifyPopularity
        self.spotifyTrackId = spotifyTrackId
        self.artistSpotifyId = artistSpotifyId
        self.paletteAlbumSpotifyId = paletteAlbumSpotifyId
        self.albumArtPalettes = albumArtPalettes
        self.droppedAt = droppedAt
        self.stamps = stamps?.nonEmpty
    }

    enum CodingKeys: String, CodingKey {
        case id
        case imageUrl = "image_url"
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case rarityTier = "rarity_tier"
        case craftNumber = "craft_number"
        case spotifyPopularity = "spotify_popularity"
        case spotifyTrackId = "spotify_track_id"
        case artistSpotifyId = "artist_spotify_id"
        case paletteAlbumSpotifyId = "palette_album_spotify_id"
        case albumArtPalettes = "album_art_palettes"
        case droppedAt = "dropped_at"
        case stamps
    }
}

struct AlbumArtPalettes: Codable, Hashable {
    let backgroundColor: String?
    let borderColor: String?

    enum CodingKeys: String, CodingKey {
        case backgroundColor = "background_color"
        case borderColor = "border_color"
    }
}

struct ArtistCollectionSummary: Codable, Identifiable, Hashable {
    let id: String // artist_id (used for Identifiable protocol)
    let artistName: String?
    let artistImageUrl: String?
    let collectedTrackCount: Int
    let totalCoreTracks: Int

    // Computed property for convenience (returns id)
    var artistId: String {
        return id
    }

    enum CodingKeys: String, CodingKey {
        case id = "artist_id"
        case artistName = "artist_name"
        case artistImageUrl = "artist_image_url"
        case collectedTrackCount = "collected_track_count"
        case totalCoreTracks = "total_core_tracks"
    }
}

// Helper function to normalize rarity
func normalizeRarity(_ rarity: String?) -> String {
    guard let rarity = rarity else { return "common" }
    let lowerRarity = rarity.lowercased().trimmingCharacters(in: .whitespaces)

    switch lowerRarity {
    case "epic", "shiny_epic", "holo", "secret", "legendary":
        return "epic"
    case "rare", "gold":
        return "rare"
    case "uncommon", "silver":
        return "uncommon"
    case "common", "bronze":
        return "common"
    default:
        return "common"
    }
}

// Rarity colors: the one palette every screen uses, matching the card itself
// (bronze, silver, gold, white). SwiftUI/UIKit helpers live in PremiumBadgeStyles.swift.
struct RarityColors {
    static let common = "#CD7F32"
    static let uncommon = "#C0C0C0"
    static let rare = "#FFD700"
    static let epic = "#FFFFFF"

    static func color(for rarity: String) -> String {
        let normalized = normalizeRarity(rarity)
        switch normalized {
        case "epic": return epic
        case "rare": return rare
        case "uncommon": return uncommon
        default: return common
        }
    }
}
