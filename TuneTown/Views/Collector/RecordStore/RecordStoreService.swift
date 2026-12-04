import Foundation
import Supabase

/// Calls for the record store. Bounties and the shelf are player actions checked against
/// auth.uid() in SQL, so they're plain RPCs (no edge function).
@MainActor
final class RecordStoreService {
    static let shared = RecordStoreService()

    private init() {}

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    // MARK: Bounties

    private struct ListParams: Encodable, Sendable {
        let p_filter: String
        let p_artist: String?
    }

    private struct PostParams: Encodable, Sendable {
        let p_offered_drop_ids: [Int]
        let p_offered_coins: Int
        let p_want_artist: String
        let p_want_track_id: String?
        let p_want_min_rarity: String
        let p_note: String?
    }

    private struct FillParams: Encodable, Sendable {
        let p_bounty_id: Int
        let p_drop_id: Int
    }

    private struct BountyIdParams: Encodable, Sendable {
        let p_bounty_id: Int
    }

    private struct ArtistParams: Encodable, Sendable {
        let p_artist: String
    }

    private struct ArtistIdParams: Encodable, Sendable {
        let p_artist_id: String
    }

    private struct SkinParams: Encodable, Sendable {
        let p_skin_key: String?
    }

    private struct UserParams: Encodable, Sendable {
        let p_user_id: String?
    }

    /// filter: "all", "can_fill" or "mine".
    func listBounties(filter: String) async throws -> [Bounty] {
        try await rpc("list_bounties", ListParams(p_filter: filter, p_artist: nil))
    }

    func postBounty(
        cardIds: [Int],
        coins: Int,
        artistId: String,
        trackId: String?,
        minRarity: String,
        note: String?
    ) async throws -> Bounty {
        try await rpc("post_bounty", PostParams(
            p_offered_drop_ids: cardIds,
            p_offered_coins: coins,
            p_want_artist: artistId,
            p_want_track_id: trackId,
            p_want_min_rarity: minRarity,
            p_note: note
        ))
    }

    func fulfill(bountyId: Int, dropId: Int) async throws -> BountyFillResult {
        try await rpc("fulfill_bounty", FillParams(p_bounty_id: bountyId, p_drop_id: dropId))
    }

    func cancel(bountyId: Int) async throws -> Bounty {
        try await rpc("cancel_bounty", BountyIdParams(p_bounty_id: bountyId))
    }

    func matches(bountyId: Int) async throws -> [StoreCard] {
        try await rpc("get_bounty_matches", BountyIdParams(p_bounty_id: bountyId))
    }

    func artistSongs(artistId: String) async throws -> BountyArtistSongs {
        try await rpc("get_bounty_artist_songs", ArtistParams(p_artist: artistId))
    }

    /// The player's cards that can go into a bounty: opened and not listed, offered or locked.
    func myAvailableCards() async throws -> [StoreCard] {
        let userId = try await SupabaseManager.client.auth.session.user.id
        let response = try await SupabaseManager.client
            .from("user_drops")
            .select("""
                user_drop_id:id,
                craft_number,
                track_id:spotify_track_id,
                title:track_name,
                artist_name,
                artist_spotify_id,
                album_name,
                cover_url:image_url,
                rarity:rarity_tier,
                background_color,
                border_color
            """)
            .eq("user_id", value: userId.uuidString)
            .eq("is_opened", value: true)
            .eq("trade_status", value: "available")
            .order("dropped_at", ascending: false)
            .limit(300)
            .execute()
        return try Self.decoder.decode([StoreCard].self, from: response.data)
    }

    // MARK: Vinyl Shelf

    func shelf() async throws -> VinylShelf {
        try await rpc("get_vinyl_shelf", nil as UserParams?)
    }

    func setSkin(_ skinKey: String?) async throws {
        struct Result: Decodable { let activeSkinKey: String? }
        let _: Result = try await rpc("set_profile_skin", SkinParams(p_skin_key: skinKey))
    }

    /// Someone's plaques and skin; nil userId means the signed-in player.
    func profileShelf(userId: String?) async throws -> ProfileShelf {
        try await rpc("get_profile_shelf", UserParams(p_user_id: userId))
    }

    func artistBoost(artistId: String) async throws -> ArtistBoost {
        try await rpc("get_artist_boost", ArtistIdParams(p_artist_id: artistId))
    }

    // MARK: Plumbing

    private func rpc<Params: Encodable & Sendable, Result: Decodable>(_ name: String, _ params: Params?) async throws -> Result {
        do {
            let response: PostgrestResponse<Void>
            if let params {
                response = try await SupabaseManager.client.rpc(name, params: params).execute()
            } else {
                response = try await SupabaseManager.client.rpc(name).execute()
            }
            return try Self.decoder.decode(Result.self, from: response.data)
        } catch let error as DecodingError {
            print("❌ [RecordStoreService] \(name) decode failed: \(error)")
            throw CollectorError.server(code: "decode_failed", message: "Something went wrong. Please try again.")
        } catch {
            throw Self.mapError(error)
        }
    }

    /// Turns the SQL functions' snake_case error codes into messages fit to show.
    static func mapError(_ error: Error) -> Error {
        if error is CollectorError { return error }
        let text = "\(error) \(error.localizedDescription)"
        let messages: [(String, String)] = [
            ("feature_disabled", "The record store isn't open right now."),
            ("insufficient_funds", "You don't have that many coins."),
            ("too_many_bounties", "You have as many open bounties as you can. Cancel one or wait for it to be filled."),
            ("too_many_cards", "That's too many cards for one bounty."),
            ("too_many_coins", "That's more coins than a bounty can hold."),
            ("empty_offer", "Offer at least one card or some coins."),
            ("card_unavailable", "That card isn't available any more. Refresh and try again."),
            ("card_does_not_match", "That card doesn't match what they're looking for."),
            ("artist_not_found", "We don't have that artist's songs yet. Try another artist."),
            ("track_not_found", "That song isn't available. Pick another one."),
            ("bounty_not_found", "That bounty is gone."),
            ("bounty_closed", "That bounty has already been filled or cancelled."),
            ("bounty_expired", "That bounty has expired."),
            ("bounty_unavailable", "That bounty can't be filled any more."),
            ("own_bounty", "You can't fill your own bounty."),
            ("skin_not_owned", "Complete that album first to unlock its skin."),
            ("note_too_long", "Keep the note under 140 characters."),
            ("invalid_rarity", "Pick a rarity.")
        ]
        for (code, message) in messages where text.contains(code) {
            return CollectorError.server(code: code, message: message)
        }
        print("❌ [RecordStoreService] \(error)")
        return CollectorError.server(code: "unknown_error", message: nil)
    }
}
