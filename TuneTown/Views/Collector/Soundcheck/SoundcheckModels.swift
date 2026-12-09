import Foundation

/// Today's Soundcheck as `soundcheck-start` and `soundcheck-guess` return it. While it is being
/// played there is nothing about the song in it; `reveal` and `card` arrive once it has ended.
/// Decoded through `EdgeFunctionClient` (snake_case keys become camelCase).
struct SoundcheckPuzzle: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    /// "playing", "won" or "lost".
    let state: String?
    let puzzleId: Int?
    let puzzleDate: String?
    let stage: Int?
    let stageCount: Int?
    let stagesMs: [Int]?
    let stageRarities: [String]?
    /// Length of the clip `soundcheck-clip` sends for the current stage.
    let clipMs: Int?
    let solvedStage: Int?
    let guesses: [SoundcheckGuess]?
    let reveal: SoundcheckReveal?
    let card: GrantedCard?
    let nextPuzzleAt: String?

    var isPlaying: Bool { state == "playing" }
    var isWon: Bool { state == "won" }
    var isLost: Bool { state == "lost" }
    var currentStage: Int { stage ?? 0 }
    var stages: [Int] { stagesMs ?? [1000, 3000, 5000, 10000] }
    var isLastStage: Bool { currentStage >= stages.count - 1 }

    func rarity(forStage stage: Int) -> String {
        guard let rarities = stageRarities, rarities.indices.contains(stage) else { return "common" }
        return rarities[stage]
    }

    var nextPuzzleDate: Date? {
        guard let nextPuzzleAt else { return nil }
        return SoundcheckPuzzle.parseDate(nextPuzzleAt)
    }

    /// Postgres writes timestamps like "2026-12-06T00:00:00+00:00", with or without fractions.
    static func parseDate(_ raw: String) -> Date? {
        let withFractions = ISO8601DateFormatter()
        withFractions.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractions.date(from: raw) { return date }
        return ISO8601DateFormatter().date(from: raw)
    }
}

/// One stage's guess or skip.
struct SoundcheckGuess: Decodable, Hashable, Identifiable {
    let stage: Int
    let skipped: Bool
    let correct: Bool
    let title: String?
    let artistName: String?

    var id: Int { stage }
}

/// The mystery song, shown once the puzzle has ended.
struct SoundcheckReveal: Decodable, Hashable {
    let trackId: String
    let title: String
    let artistName: String
    let albumName: String?
    let coverUrl: String?
}

/// A song from `soundcheck-search` that can be guessed.
struct SoundcheckSearchResult: Decodable, Hashable, Identifiable {
    let trackId: String
    let title: String
    let artistName: String
    let albumTitle: String?
    let coverUrl: String?

    var id: String { trackId }
}

struct SoundcheckSearchResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let results: [SoundcheckSearchResult]?
}

/// The current stage's audio, cut by the server.
struct SoundcheckClipResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let clipBase64: String?
    let durationMs: Int?
    let stage: Int?

    var clipData: Data? { clipBase64.flatMap { Data(base64Encoded: $0) } }
}

/// The Wordle-style line players paste to friends, e.g. "Soundcheck 2026-12-05 🟥⬜🟩⬛ (5s)":
/// red for a wrong guess, white for a skip, green for the right one, black for stages not needed.
enum SoundcheckShare {
    static func squares(guesses: [SoundcheckGuess], stageCount: Int) -> String {
        let byStage = Dictionary(guesses.map { ($0.stage, $0) }, uniquingKeysWith: { first, _ in first })
        return (0..<max(stageCount, 0)).map { stage -> String in
            guard let guess = byStage[stage] else { return "⬛" }
            if guess.correct { return "🟩" }
            return guess.skipped ? "⬜" : "🟥"
        }.joined()
    }

    static func text(date: String, guesses: [SoundcheckGuess], stagesMs: [Int], solvedStage: Int?) -> String {
        let result: String
        if let solvedStage, stagesMs.indices.contains(solvedStage) {
            result = seconds(stagesMs[solvedStage])
        } else {
            result = "X"
        }
        return "Soundcheck \(date) \(squares(guesses: guesses, stageCount: stagesMs.count)) (\(result))"
    }

    /// "1s", "3s", "1.5s".
    static func seconds(_ ms: Int) -> String {
        if ms % 1000 == 0 { return "\(ms / 1000)s" }
        return String(format: "%.1fs", Double(ms) / 1000)
    }
}
