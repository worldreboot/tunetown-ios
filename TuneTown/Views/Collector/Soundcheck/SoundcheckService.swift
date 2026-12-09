import Foundation

/// Calls the soundcheck-* edge functions. Every answer comes back in the collector envelope, so a
/// failure throws `CollectorError` with a message fit to show.
enum SoundcheckService {
    private struct Empty: Encodable {}

    private struct GuessBody: Encodable {
        let trackId: String?
        let skip: Bool
        let stage: Int
    }

    private struct SearchBody: Encodable {
        let query: String
        /// Set for a crate drop guess: only that crate artist's songs are searched, and an empty
        /// query lists them all.
        let guessId: DropGuessID?
    }

    /// Today's puzzle, created on the first call of the day.
    static func start() async throws -> SoundcheckPuzzle {
        let response: SoundcheckPuzzle = try await EdgeFunctionClient.call("soundcheck-start", body: Empty())
        return try response.orThrow()
    }

    /// The current stage's clip as MP3 bytes (only as long as the stage allows).
    static func clip() async throws -> Data {
        let response: SoundcheckClipResponse = try await EdgeFunctionClient.call("soundcheck-clip", body: Empty())
        guard let data = try response.orThrow().clipData, !data.isEmpty else {
            throw CollectorError.server(code: "no_preview", message: "We couldn't load today's clip. Try again in a moment.")
        }
        return data
    }

    static func search(_ query: String, guessId: DropGuessID? = nil) async throws -> [SoundcheckSearchResult] {
        let response: SoundcheckSearchResponse = try await EdgeFunctionClient.call(
            "soundcheck-search",
            body: SearchBody(query: query, guessId: guessId)
        )
        return try response.orThrow().results ?? []
    }

    /// Guesses `trackId` at `stage` (the stage on screen, so a retry can't count twice).
    static func guess(trackId: String, stage: Int) async throws -> SoundcheckPuzzle {
        let response: SoundcheckPuzzle = try await EdgeFunctionClient.call(
            "soundcheck-guess",
            body: GuessBody(trackId: trackId, skip: false, stage: stage)
        )
        return try response.orThrow()
    }

    static func skip(stage: Int) async throws -> SoundcheckPuzzle {
        let response: SoundcheckPuzzle = try await EdgeFunctionClient.call(
            "soundcheck-guess",
            body: GuessBody(trackId: nil, skip: true, stage: stage)
        )
        return try response.orThrow()
    }
}
