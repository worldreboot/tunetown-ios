import Foundation

// Models for the record store (bounties and album sets). The RPCs return snake_case JSON that
// RecordStoreService decodes with `.convertFromSnakeCase`, so no CodingKeys here.

/// A card as the bounty RPCs return it (the same shape as `grant_card`), or a row of the player's
/// own collection read with matching column aliases.
struct StoreCard: Decodable, Identifiable, Hashable {
    let userDropId: Int
    let craftNumber: Int?
    let trackId: String?
    let title: String?
    let artistName: String?
    let artistSpotifyId: String?
    let albumName: String?
    let coverUrl: String?
    let rarity: String?
    let backgroundColor: String?
    let borderColor: String?

    var id: Int { userDropId }

    func toUserCard() -> UserCard {
        UserCard(
            id: userDropId,
            imageUrl: coverUrl ?? "",
            trackName: title ?? "Unknown song",
            artistName: artistName ?? "Unknown Artist",
            albumName: albumName,
            rarityTier: rarity ?? "common",
            craftNumber: craftNumber,
            spotifyTrackId: trackId,
            artistSpotifyId: artistSpotifyId,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: AlbumArtPalettes(backgroundColor: backgroundColor, borderColor: borderColor),
            droppedAt: nil
        )
    }

    func toGrantedCard() -> GrantedCard {
        GrantedCard(
            userDropId: userDropId,
            craftNumber: craftNumber,
            trackId: trackId ?? "",
            title: title ?? "Unknown song",
            artistName: artistName ?? "Unknown Artist",
            artistSpotifyId: artistSpotifyId,
            albumName: albumName,
            coverUrl: coverUrl,
            rarity: rarity ?? "common",
            backgroundColor: backgroundColor,
            borderColor: borderColor,
            source: "bounty"
        )
    }
}

/// A "looking for" post on the bounty board.
struct Bounty: Decodable, Identifiable, Hashable {
    let id: Int
    let userId: String
    let username: String?
    let isMine: Bool
    let status: String
    let offeredCoins: Int
    let offeredCards: [StoreCard]
    let wantArtistSpotifyId: String
    let wantArtistName: String?
    let wantArtistImageUrl: String?
    let wantTrackId: String?
    let wantTrackTitle: String?
    let wantTrackCoverUrl: String?
    let wantMinRarity: String
    let note: String?
    let createdAt: String?
    let expiresAt: String?
    let filledAt: String?
    let myMatchCount: Int

    var isOpen: Bool { status == "open" }

    /// "Any uncommon+ Kendrick Lamar card" / "HUMBLE. (rare+)".
    var wantSummary: String {
        let artist = wantArtistName ?? "this artist"
        let rarity = RecordStoreRarity.label(for: wantMinRarity)
        if let song = wantTrackTitle {
            return wantMinRarity == "common" ? "\(song) by \(artist)" : "\(song) by \(artist), \(rarity)+"
        }
        return wantMinRarity == "common" ? "Any \(artist) card" : "Any \(rarity)+ \(artist) card"
    }

    var offerSummary: String {
        var parts: [String] = []
        if !offeredCards.isEmpty {
            parts.append(offeredCards.count == 1 ? "1 card" : "\(offeredCards.count) cards")
        }
        if offeredCoins > 0 {
            parts.append("\(offeredCoins) coins")
        }
        return parts.joined(separator: " + ")
    }
}

struct BountyFillResult: Decodable {
    let bounty: Bounty?
    let receivedCards: [StoreCard]
    let receivedCoins: Int
}

struct BountyArtistSong: Decodable, Identifiable, Hashable {
    let trackId: String
    let title: String
    let albumTitle: String?
    let coverUrl: String?

    var id: String { trackId }
}

struct BountyArtistSongs: Decodable {
    let artistSpotifyId: String?
    let songs: [BountyArtistSong]
}

/// An album on the player's Vinyl Shelf.
struct ShelfAlbum: Decodable, Identifiable, Hashable {
    let albumSpotifyId: String
    let albumTitle: String?
    let artistSpotifyId: String?
    let artistName: String?
    let coverUrl: String?
    let trackCount: Int
    let ownedCount: Int
    let completedAt: String?

    var id: String { albumSpotifyId }
    var isComplete: Bool { completedAt != nil }
    var progress: Double { trackCount > 0 ? min(1, Double(ownedCount) / Double(trackCount)) : 0 }
}

/// A profile skin unlocked by completing an album.
struct ProfileSkin: Decodable, Identifiable, Hashable {
    let skinKey: String
    let albumSpotifyId: String?
    let albumTitle: String?
    let artistName: String?
    let coverUrl: String?
    let backgroundColor: String?
    let borderColor: String?

    var id: String { skinKey }
}

struct GenreBoost: Decodable, Identifiable, Hashable {
    let genre: String
    let boostPercent: Double
    let albums: Int

    var id: String { genre }
}

struct VinylShelf: Decodable {
    let albums: [ShelfAlbum]
    let skins: [ProfileSkin]
    let activeSkinKey: String?
    let boosts: [GenreBoost]
    let completedCount: Int
    let setBoostPercent: Double?
    let maxBoostPercent: Double?
}

/// What a profile shows of someone's shelf: their plaques and the skin they wear.
struct ProfileShelf: Decodable {
    struct Plaque: Decodable, Identifiable, Hashable {
        let albumSpotifyId: String
        let albumTitle: String?
        let artistName: String?
        let coverUrl: String?
        let completedAt: String?

        var id: String { albumSpotifyId }
    }

    let activeSkin: ProfileSkin?
    let plaques: [Plaque]
    let plaqueCount: Int
}

struct ArtistBoost: Decodable {
    let artistSpotifyId: String?
    let boostPercent: Double
    let genres: [String]
}

/// Rarity names and order for bounties. The app shows legendary as Epic, so the picker offers
/// common to epic and "epic" on the server also accepts legendary cards.
enum RecordStoreRarity {
    static let pickerOptions = ["common", "uncommon", "rare", "epic"]

    static func label(for rarity: String) -> String {
        RarityColors.displayName(for: rarity)
    }
}

/// The odds boost from album sets, applied to odds the way the server applies it when dealing:
/// rare and epic weights scaled by (1 + boost), then everything renormalised.
enum RecordStoreBoost {
    static func apply(_ boostPercent: Double, to odds: [CrateRarityOdds]) -> [CrateRarityOdds] {
        guard boostPercent > 0 else { return odds }
        let factor = 1 + boostPercent / 100
        let scaled = odds.map { row -> (String, Double) in
            let boosted = ["rare", "epic"].contains(normalizeRarity(row.rarity))
            return (row.rarity, boosted ? row.chance * factor : row.chance)
        }
        let total = scaled.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return odds }
        return scaled.map { CrateRarityOdds(rarity: $0.0, chance: $0.1 / total) }
    }
}
