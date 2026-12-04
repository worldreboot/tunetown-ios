import Foundation

/// A player's station as `get_jukebox` returns it.
struct JukeboxStation: Decodable, Equatable {
    let ownerId: String
    let username: String?
    let isMine: Bool
    let slots: Int
    var likeCount: Int
    var likedToday: Bool
    var cards: [JukeboxCard]

    enum CodingKeys: String, CodingKey {
        case ownerId = "owner_id"
        case username
        case isMine = "is_mine"
        case slots
        case likeCount = "like_count"
        case likedToday = "liked_today"
        case cards
    }
}

/// One card on a station. `iOwn` / `iSaved` are about the player looking at it.
struct JukeboxCard: Decodable, Identifiable, Equatable {
    let slot: Int
    let dropId: Int
    let trackId: String
    let title: String?
    let artistName: String?
    let albumName: String?
    let coverUrl: String?
    let rarity: String?
    let craftNumber: Int?
    let backgroundColor: String?
    let borderColor: String?
    let iOwn: Bool
    var iSaved: Bool

    var id: Int { dropId }

    enum CodingKeys: String, CodingKey {
        case slot
        case dropId = "drop_id"
        case trackId = "track_id"
        case title
        case artistName = "artist_name"
        case albumName = "album_name"
        case coverUrl = "cover_url"
        case rarity
        case craftNumber = "craft_number"
        case backgroundColor = "background_color"
        case borderColor = "border_color"
        case iOwn = "i_own"
        case iSaved = "i_saved"
    }

    var track: JukeboxTrack {
        JukeboxTrack(trackId: trackId, title: title ?? "Unknown song", artistName: artistName ?? "", coverUrl: coverUrl)
    }

    func toUserCard() -> UserCard {
        UserCard(
            id: dropId,
            imageUrl: coverUrl ?? "",
            trackName: title ?? "Unknown song",
            artistName: artistName ?? "",
            albumName: albumName,
            rarityTier: rarity ?? "common",
            craftNumber: craftNumber,
            spotifyTrackId: trackId,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: AlbumArtPalettes(backgroundColor: backgroundColor, borderColor: borderColor),
            droppedAt: nil
        )
    }
}

/// What the station player needs to play and show a song.
struct JukeboxTrack: Hashable {
    let trackId: String
    let title: String
    let artistName: String
    let coverUrl: String?
}

extension UserCard {
    /// This card as a station song, when it knows its Spotify track.
    var jukeboxTrack: JukeboxTrack? {
        guard let spotifyTrackId, !spotifyTrackId.isEmpty else { return nil }
        return JukeboxTrack(trackId: spotifyTrackId, title: trackName, artistName: artistName, coverUrl: imageUrl)
    }
}

/// `jukebox-react`'s answer to a like or a save. Decoded through EdgeFunctionClient (snake_case
/// keys converted), so no CodingKeys.
struct JukeboxReactResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let action: String?
    let liked: Bool?
    let alreadyLiked: Bool?
    let saved: Bool?
    let discovered: Bool?
    let paid: Bool?
    /// Coins the visitor earned.
    let royalty: Double?
    /// Coins the station's owner earned.
    let ownerRoyalty: Double?
    let likeCount: Int?
    let balance: Double?
}

/// A row of `saved_songs`: a song the player saved from someone's station.
struct SavedSong: Decodable, Identifiable, Equatable {
    let trackId: String
    let title: String?
    let artistName: String?
    let coverUrl: String?
    let createdAt: String?

    var id: String { trackId }

    var track: JukeboxTrack {
        JukeboxTrack(trackId: trackId, title: title ?? "Unknown song", artistName: artistName ?? "", coverUrl: coverUrl)
    }

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case title
        case artistName = "artist_name"
        case coverUrl = "cover_url"
        case createdAt = "created_at"
    }
}

/// Royalties earned, from the player's own coin ledger.
struct JukeboxRoyalties: Equatable {
    var today: Double = 0
    var total: Double = 0
}
