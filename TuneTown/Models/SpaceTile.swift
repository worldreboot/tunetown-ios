import Foundation

struct SpaceTile: Identifiable, Codable {
    let id: String
    let userId: String
    let tileType: String
    let positionOrder: Int?
    let createdAt: String
    
    // Artist tile fields
    let artistName: String?
    let artistSpotifyId: String?
    let artistImageUrl: String?
    let textColor: String?
    
    // Song tile fields
    let songName: String?
    let songSpotifyId: String?
    let songImageUrl: String?
    let rarityTier: String?
    let craftNumber: Int?
    let backgroundColor: String?
    let borderColor: String?
    
    // Album tile fields
    let albumName: String?
    let albumSpotifyId: String?
    let albumImageUrl: String?
    let iconColor: String?
    let backgroundImageUrl: String?
    
    // Picture tile fields
    let pictureUrl: String?
    let pictureName: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case tileType = "tile_type"
        case positionOrder = "position_order"
        case createdAt = "created_at"
        case artistName = "artist_name"
        case artistSpotifyId = "artist_spotify_id"
        case artistImageUrl = "artist_image_url"
        case textColor = "text_color"
        case songName = "song_name"
        case songSpotifyId = "song_spotify_id"
        case songImageUrl = "song_image_url"
        case rarityTier = "rarity_tier"
        case craftNumber = "craft_number"
        case backgroundColor = "background_color"
        case borderColor = "border_color"
        case albumName = "album_name"
        case albumSpotifyId = "album_spotify_id"
        case albumImageUrl = "album_image_url"
        case iconColor = "icon_color"
        case backgroundImageUrl = "background_image_url"
        case pictureUrl = "picture_url"
        case pictureName = "picture_name"
    }
}

struct ProfileData: Codable {
    let id: String
    let username: String?
    let fullName: String?
    let avatarUrl: String?
    let bio: String?
    let profileBackgroundColor: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case username
        case fullName = "full_name"
        case avatarUrl = "avatar_url"
        case bio
        case profileBackgroundColor = "profile_background_color"
    }
}

struct ArtistOption: Identifiable {
    let id = UUID()
    let artistName: String
    let artistSpotifyId: String
    let imageUrl: String?
}

struct SongOption: Identifiable {
    let id = UUID()
    let trackName: String
    let artistName: String
    let imageUrl: String?
    let spotifyTrackId: String
    let rarityTier: String
    let craftNumber: Int?
    let albumArtPalettes: AlbumArtPalettes?
}

struct AlbumArtPalettes: Codable {
    let backgroundColor: String?
    let borderColor: String?
    
    enum CodingKeys: String, CodingKey {
        case backgroundColor = "background_color"
        case borderColor = "border_color"
    }
}

struct AlbumOption: Identifiable {
    let id = UUID()
    let albumName: String
    let artistName: String
    let imageUrl: String?
    let paletteAlbumSpotifyId: String
}

