import Foundation
import Supabase

/// Backend calls for jukeboxes: stations (`get_jukebox` / `set_jukebox`), likes and saves
/// (`jukebox-react`, which pays royalties), saved songs and royalty totals.
enum JukeboxService {
    /// Coin ledger source for every royalty payment.
    static let royaltySource = "jukebox_royalty"

    static func station(ownerId: String) async throws -> JukeboxStation {
        try await SupabaseManager.client
            .rpc("get_jukebox", params: ["p_owner_id": ownerId])
            .execute()
            .value
    }

    private struct SetParams: Encodable, Sendable {
        let p_drop_ids: [Int?]
    }

    /// Replaces the player's station; slot i gets `dropIds[i]`, nil leaves it empty.
    static func setStation(dropIds: [Int?]) async throws -> JukeboxStation {
        try await SupabaseManager.client
            .rpc("set_jukebox", params: SetParams(p_drop_ids: dropIds))
            .execute()
            .value
    }

    private struct ReactRequest: Encodable {
        let action: String
        let ownerId: String
        let trackId: String?
    }

    static func like(ownerId: String) async throws -> JukeboxReactResponse {
        try await react(ReactRequest(action: "like", ownerId: ownerId, trackId: nil))
    }

    static func save(ownerId: String, trackId: String) async throws -> JukeboxReactResponse {
        try await react(ReactRequest(action: "discover", ownerId: ownerId, trackId: trackId))
    }

    private static func react(_ request: ReactRequest) async throws -> JukeboxReactResponse {
        let response: JukeboxReactResponse = try await EdgeFunctionClient.call("jukebox-react", body: request)
        let ok = try response.orThrow()
        if (ok.royalty ?? 0) > 0, let balance = ok.balance {
            // Home's coin counter listens for this.
            NotificationCenter.default.post(name: .coinBalanceDidChange, object: nil, userInfo: ["balance": Int(balance)])
        }
        return ok
    }

    private struct CardRow: Decodable {
        let id: Int
        let imageUrl: String?
        let trackName: String?
        let artistName: String?
        let albumName: String?
        let rarityTier: String?
        let craftNumber: Int?
        let spotifyTrackId: String?
        let backgroundColor: String?
        let borderColor: String?

        enum CodingKeys: String, CodingKey {
            case id
            case imageUrl = "image_url"
            case trackName = "track_name"
            case artistName = "artist_name"
            case albumName = "album_name"
            case rarityTier = "rarity_tier"
            case craftNumber = "craft_number"
            case spotifyTrackId = "spotify_track_id"
            case backgroundColor = "background_color"
            case borderColor = "border_color"
        }
    }

    /// The player's opened cards, newest first, as the Library loads them.
    static func myCards(limit: Int = 500) async throws -> [UserCard] {
        let user = try await SupabaseManager.client.auth.session.user
        let rows: [CardRow] = try await SupabaseManager.client
            .from("user_drops")
            .select("id, image_url, track_name, artist_name, album_name, rarity_tier, craft_number, spotify_track_id, background_color, border_color")
            .eq("user_id", value: user.id)
            .eq("is_opened", value: true)
            .order("dropped_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        return rows.map { row in
            UserCard(
                id: row.id,
                imageUrl: row.imageUrl ?? "",
                trackName: row.trackName ?? "Unknown song",
                artistName: row.artistName ?? "",
                albumName: row.albumName,
                rarityTier: row.rarityTier ?? "common",
                craftNumber: row.craftNumber,
                spotifyTrackId: row.spotifyTrackId,
                paletteAlbumSpotifyId: nil,
                albumArtPalettes: AlbumArtPalettes(backgroundColor: row.backgroundColor, borderColor: row.borderColor),
                droppedAt: nil
            )
        }
    }

    static func savedSongs() async throws -> [SavedSong] {
        let user = try await SupabaseManager.client.auth.session.user
        return try await SupabaseManager.client
            .from("saved_songs")
            .select("track_id, title, artist_name, cover_url, created_at")
            .eq("user_id", value: user.id)
            .order("created_at", ascending: false)
            .execute()
            .value
    }

    static func removeSavedSong(trackId: String) async throws {
        try await SupabaseManager.client
            .rpc("remove_saved_song", params: ["p_track_id": trackId])
            .execute()
    }

    private struct LedgerRow: Decodable {
        let amount: Double
    }

    /// Royalties earned today (UTC, as the daily cap counts them) and ever.
    static func royalties() async throws -> JukeboxRoyalties {
        let user = try await SupabaseManager.client.auth.session.user
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        let dayStart = ISO8601DateFormatter().string(from: utc.startOfDay(for: Date()))

        let all: [LedgerRow] = try await SupabaseManager.client
            .from("coin_ledger")
            .select("amount")
            .eq("user_id", value: user.id)
            .eq("source", value: royaltySource)
            .execute()
            .value
        let today: [LedgerRow] = try await SupabaseManager.client
            .from("coin_ledger")
            .select("amount")
            .eq("user_id", value: user.id)
            .eq("source", value: royaltySource)
            .gte("created_at", value: dayStart)
            .execute()
            .value
        return JukeboxRoyalties(
            today: today.reduce(0) { $0 + max(0, $1.amount) },
            total: all.reduce(0) { $0 + max(0, $1.amount) }
        )
    }
}
