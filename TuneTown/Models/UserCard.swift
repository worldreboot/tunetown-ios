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
    let generatedCardDesign: GeneratedCardDesign?
    let albumCardTemplate: AlbumCardTemplate?
    let droppedAt: String?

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
        generatedCardDesign: GeneratedCardDesign? = nil,
        albumCardTemplate: AlbumCardTemplate? = nil,
        droppedAt: String?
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
        self.generatedCardDesign = generatedCardDesign
        self.albumCardTemplate = albumCardTemplate
        self.droppedAt = droppedAt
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
        case generatedCardDesign = "generated_card_design"
        case albumCardTemplate = "album_card_template"
        case droppedAt = "dropped_at"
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

// Rarity colors
struct RarityColors {
    static let common = "#A8A8A8"
    static let uncommon = "#1DB954"
    static let rare = "#4A90E2"
    static let epic = "#FFD700"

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
