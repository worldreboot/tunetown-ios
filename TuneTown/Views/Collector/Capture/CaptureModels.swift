import Foundation

/// An open capture encounter (capture_encounter_payload on the server): the song the player met,
/// the rarity it rolled, and the chorus window the fight covers. Decoded through
/// `EdgeFunctionClient`, which converts snake_case keys.
struct CaptureEncounter: Decodable, Identifiable, Equatable {
    let id: Int
    let trackId: String
    let title: String?
    let artistName: String?
    let albumName: String?
    let coverUrl: String?
    let backgroundColor: String?
    let borderColor: String?
    let rolledRarity: String
    let windowStartMs: Int
    let windowEndMs: Int
    let windowNoteCount: Int?
    let status: String
    let attempts: Int
    let maxAttempts: Int

    var windowSeconds: Int { max(1, Int(((Double(windowEndMs - windowStartMs)) / 1000).rounded())) }
    var attemptsLeft: Int { max(0, maxAttempts - attempts) }

    var fightContext: CaptureFightContext {
        CaptureFightContext(
            encounterId: id,
            trackId: trackId,
            windowStartMs: windowStartMs,
            windowEndMs: windowEndMs,
            title: title ?? "Unknown song",
            artistName: artistName ?? "Unknown artist",
            imageUrl: coverUrl
        )
    }
}

/// capture-encounter's answer to every action.
struct CaptureStatusResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let tickets: Int?
    let freePerDay: Int?
    let freeClaimedToday: Int?
    let freeAvailable: Bool?
    let nextFreeAt: String?
    let windowMs: Int?
    let fullAccuracy: Double?
    let partialAccuracy: Double?
    let encounter: CaptureEncounter?
}

/// What RhythmGameView needs to run a capture fight: the song, and the window of it to play.
struct CaptureFightContext: Equatable {
    let encounterId: Int
    let trackId: String
    let windowStartMs: Int
    let windowEndMs: Int
    let title: String
    let artistName: String
    let imageUrl: String?
}

/// The server's verdict on a fight (resolve_capture_encounter), in rhythm-game-submit-run's
/// `capture` object.
struct CaptureFightResult: Decodable, Equatable {
    let encounterId: Int
    /// "captured", "downgraded" or "escaped".
    let outcome: String
    let rolledRarity: String
    let rarity: String?
    /// 0...1
    let accuracy: Double?
    let card: GrantedCard?
    let replayed: Bool?

    var accuracyPercent: Int { Int(((accuracy ?? 0) * 100).rounded()) }
}

/// rhythm-game-submit-run's answer for a capture fight. Only the capture part is used.
struct CaptureSubmitResponse: Decodable {
    let capture: CaptureFightResult
}
