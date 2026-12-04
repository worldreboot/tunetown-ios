import Foundation

/// Calls the drop-guess-* edge functions for naming a crate card's song. Every answer comes back
/// in the collector envelope, so a failure throws `CollectorError` with a message fit to show.
enum DropGuessService {
    private struct GuessBody: Encodable {
        let guessId: DropGuessID
    }

    private struct SubmitBody: Encodable {
        let guessId: DropGuessID
        let stage: Int
        let trackId: String?
        let skip: Bool?
    }

    private struct Empty: Encodable {}

    /// The current stage's clip, or the finished state when the song has no preview.
    static func clip(guessId: DropGuessID) async throws -> DropGuessClipResponse {
        let response: DropGuessClipResponse = try await EdgeFunctionClient.call(
            "drop-guess-clip",
            body: GuessBody(guessId: guessId)
        )
        return try response.orThrow()
    }

    /// Answers `stage` (the stage on screen, so a retry can't count twice) with `trackId`.
    static func guess(guessId: DropGuessID, stage: Int, trackId: String) async throws -> DropGuessSubmitResponse {
        let response: DropGuessSubmitResponse = try await EdgeFunctionClient.call(
            "drop-guess-submit",
            body: SubmitBody(guessId: guessId, stage: stage, trackId: trackId, skip: nil)
        )
        return try response.orThrow()
    }

    static func skip(guessId: DropGuessID, stage: Int) async throws -> DropGuessSubmitResponse {
        let response: DropGuessSubmitResponse = try await EdgeFunctionClient.call(
            "drop-guess-submit",
            body: SubmitBody(guessId: guessId, stage: stage, trackId: nil, skip: true)
        )
        return try response.orThrow()
    }

    static func state(guessId: DropGuessID) async throws -> DropGuessState? {
        let response: DropGuessStateResponse = try await EdgeFunctionClient.call(
            "drop-guess-state",
            body: GuessBody(guessId: guessId)
        )
        return try response.orThrow().state
    }

    /// The player's oldest unfinished guess (the app was closed mid-guess), if any.
    static func pending() async throws -> DropGuessState? {
        let response: DropGuessStateResponse = try await EdgeFunctionClient.call(
            "drop-guess-state",
            body: Empty()
        )
        return try response.orThrow().pending
    }

    /// Looks for an unfinished guess to resume, when the drop guess is on. Errors count as none:
    /// a failed check must never block opening crates.
    @MainActor
    static func pendingIfEnabled() async -> DropGuessState? {
        let flags = FeatureFlagService.shared
        if !flags.hasLoaded { await flags.load() }
        guard flags.isOn(.soundcheck) else { return nil }
        do {
            return try await pending()
        } catch {
            print("⚠️ [DropGuessService] Could not check for an unfinished guess: \(error)")
            return nil
        }
    }
}
