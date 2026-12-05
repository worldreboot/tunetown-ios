import Foundation

/// A drop guess's id as the server sends it. Kept as whatever JSON type arrives (a number today)
/// and sent back the same way, so the app doesn't break if the server switches to string ids.
enum DropGuessID: Codable, Hashable, CustomStringConvertible {
    case int(Int)
    case string(String)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let int = try? container.decode(Int.self) {
            self = .int(int)
        } else {
            self = .string(try container.decode(String.self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .int(value): try container.encode(value)
        case let .string(value): try container.encode(value)
        }
    }

    var description: String {
        switch self {
        case let .int(value): return String(value)
        case let .string(value): return value
        }
    }
}

/// A crate card being named in the drop guess ("Name that song"). While it is being played
/// nothing about the song is in it; `answer`, `card` and `cards` arrive once it has ended.
/// Decoded through `EdgeFunctionClient` (snake_case keys become camelCase).
struct DropGuessState: Decodable, Identifiable {
    let guessId: DropGuessID
    /// "playing", "won", "missed" or "no_preview".
    let status: String
    let stage: Int?
    let stagesMs: [Int]?
    let stageRarities: [String]?
    let artistName: String?
    /// Which of the crate's dealt cards this guess is for.
    let cardIndex: Int?
    let guesses: [SoundcheckGuess]?
    let solvedStage: Int?
    let rarity: String?
    let answer: DropGuessAnswer?
    let card: GrantedCard?
    /// The crate's dealt cards face up, in dealt order, as crate-pick sends them.
    let cards: [CrateOpenCard]?

    var id: DropGuessID { guessId }

    var isPlaying: Bool { status == "playing" }
    var isWon: Bool { status == "won" }
    var isMissed: Bool { status == "missed" }
    var isNoPreview: Bool { status == "no_preview" }
    var isFinished: Bool { !isPlaying }

    var stages: [Int] {
        let stages = stagesMs ?? []
        return stages.isEmpty ? DropGuessRules.defaultStagesMs : stages
    }

    var rarities: [String] {
        let rarities = stageRarities ?? []
        return rarities.isEmpty ? DropGuessRules.defaultStageRarities : rarities
    }

    var currentStage: Int { min(max(stage ?? 0, 0), max(stages.count - 1, 0)) }
    var isLastStage: Bool { currentStage >= stages.count - 1 }

    /// The rarity the card ended with (or would get now, while playing).
    var finalRarity: String {
        rarity ?? card?.rarity ?? DropGuessRules.rarity(forStage: solvedStage ?? stages.count, rarities: rarities)
    }

    /// The line shown with the card when it is revealed, e.g. "Named in 1s — Epic".
    var resultLine: String {
        let rarityName = RarityColors.displayName(for: finalRarity)
        if isNoPreview {
            return "This song has no preview, so it kept its normal rarity"
        }
        if isWon, let solvedStage, stages.indices.contains(solvedStage) {
            return "Named in \(SoundcheckShare.seconds(stages[solvedStage])) — \(rarityName)"
        }
        return "Missed — \(rarityName)"
    }
}

/// The song behind a finished guess.
struct DropGuessAnswer: Decodable, Hashable {
    let trackId: String
    let title: String
    let artistName: String?
    let coverUrl: String?
}

/// `drop-guess-clip`: the current stage's audio, or `noPreview` with the finished state when the
/// song has nothing to play (the server then grants the card at its normal rarity).
struct DropGuessClipResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let clipBase64: String?
    let durationMs: Int?
    let stage: Int?
    let noPreview: Bool?
    let state: DropGuessState?
    /// How long the player has to answer this stage, and how much of that is left (the clock
    /// started when the stage's clip was first sent). Nil from a server without the limit.
    let stageSeconds: Double?
    let secondsLeft: Double?

    var clipData: Data? { clipBase64.flatMap { Data(base64Encoded: $0) } }
}

/// `drop-guess-submit`: whether the answer was right, and the guess after it.
struct DropGuessSubmitResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let correct: Bool?
    /// True when the answer reached the server after the stage's time limit and counted as a skip.
    let timedOut: Bool?
    let state: DropGuessState?
}

/// `drop-guess-state`: one guess by id (`state`), or the player's oldest unfinished one (`pending`).
struct DropGuessStateResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let state: DropGuessState?
    let pending: DropGuessState?
}

/// The stage ladder: how long each clip is and the rarity a right answer there earns. The server
/// decides; these come from the `soundcheck` flag config so screens can explain it beforehand.
enum DropGuessRules {
    static let defaultStagesMs = [1000, 3000, 5000, 10000]
    static let defaultStageRarities = ["legendary", "rare", "uncommon", "common"]

    @MainActor
    static var stagesMs: [Int] {
        let values = FeatureFlagService.shared.numbers(.soundcheck, "stages_ms").map { Int($0) }
        return values.isEmpty ? defaultStagesMs : values
    }

    @MainActor
    static var stageRarities: [String] {
        let values = FeatureFlagService.shared.strings(.soundcheck, "stage_rarities")
        return values.isEmpty ? defaultStageRarities : values
    }

    /// Past the last stage (a miss) is always common.
    static func rarity(forStage stage: Int, rarities: [String]) -> String {
        rarities.indices.contains(stage) ? rarities[stage] : "common"
    }
}

/// Makes sure one interrupted guess is resumed by only one screen (Home and the crate screen
/// both look for it).
@MainActor
enum DropGuessResume {
    private static var claimed: Set<DropGuessID> = []

    /// True if the caller may show this guess; false if another screen already is.
    static func claim(_ id: DropGuessID) -> Bool {
        claimed.insert(id).inserted
    }

    static func release(_ id: DropGuessID) {
        claimed.remove(id)
    }
}
