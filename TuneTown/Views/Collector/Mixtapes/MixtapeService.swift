import Foundation
import Supabase

/// Backend calls for Mixtapes: the mixtape-* edge functions, the player's cards and card stats.
enum MixtapeService {
    private struct Empty: Encodable {}

    private struct SubmitRequest: Encodable {
        let tournamentId: Int
        let dropIds: [Int]
        let dryRun: Bool
    }

    private struct PairRequest: Encodable {
        let tournamentId: Int
    }

    private struct VoteRequest: Encodable {
        let winnerId: Int
        let loserId: Int
    }

    static func today() async throws -> MixtapeTodayResponse {
        let response: MixtapeTodayResponse = try await EdgeFunctionClient.call("mixtape-today", body: Empty())
        return try response.orThrow()
    }

    /// Scores the cards without entering them (the builder's live preview). Takes 1-5 cards.
    static func preview(tournamentId: Int, dropIds: [Int]) async throws -> MixtapeBreakdown? {
        let response: MixtapeSubmitResponse = try await EdgeFunctionClient.call(
            "mixtape-submit",
            body: SubmitRequest(tournamentId: tournamentId, dropIds: dropIds, dryRun: true)
        )
        return try response.orThrow().breakdown
    }

    static func submit(tournamentId: Int, dropIds: [Int]) async throws -> MixtapeSubmitResponse {
        let response: MixtapeSubmitResponse = try await EdgeFunctionClient.call(
            "mixtape-submit",
            body: SubmitRequest(tournamentId: tournamentId, dropIds: dropIds, dryRun: false)
        )
        return try response.orThrow()
    }

    static func votePair(tournamentId: Int) async throws -> MixtapeVotePairResponse {
        let response: MixtapeVotePairResponse = try await EdgeFunctionClient.call(
            "mixtape-vote-pair",
            body: PairRequest(tournamentId: tournamentId)
        )
        return try response.orThrow()
    }

    static func vote(winnerId: Int, loserId: Int) async throws -> MixtapeVoteResponse {
        let response: MixtapeVoteResponse = try await EdgeFunctionClient.call(
            "mixtape-vote",
            body: VoteRequest(winnerId: winnerId, loserId: loserId)
        )
        return try response.orThrow()
    }

    /// The player's opened cards, newest first (the same query LibraryView makes).
    static func myCards(limit: Int = 400) async throws -> [MixtapePickableCard] {
        let user = try await SupabaseManager.client.auth.session.user
        return try await SupabaseManager.client
            .from("user_drops")
            .select("id, spotify_track_id, track_name, artist_name, album_name, image_url, rarity_tier, craft_number, background_color, border_color")
            .eq("user_id", value: user.id)
            .eq("is_opened", value: true)
            .order("dropped_at", ascending: false)
            .limit(limit)
            .execute()
            .value
    }

    /// Stats for these songs, keyed by track id. Songs without stats yet get them computed.
    static func stats(trackIds: [String]) async throws -> [String: TrackStats] {
        var result: [String: TrackStats] = [:]
        let unique = Array(Set(trackIds))
        // get_track_stats takes at most 200 songs a call.
        for start in stride(from: 0, to: unique.count, by: 200) {
            let chunk = Array(unique[start..<min(start + 200, unique.count)])
            let rows: [TrackStats] = try await SupabaseManager.client
                .rpc("get_track_stats", params: ["p_track_ids": chunk])
                .execute()
                .value
            for row in rows { result[row.trackId] = row }
        }
        return result
    }
}
