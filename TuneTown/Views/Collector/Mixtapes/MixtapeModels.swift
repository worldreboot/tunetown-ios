import Foundation

// Responses of the mixtape-* edge functions. Decoded through EdgeFunctionClient, which converts
// snake_case keys, so there are no CodingKeys here (except TrackStats, read over Supabase RPC).

/// What a card needs to fit a theme (mixtape_themes.rules). Every key is optional.
struct MixtapeThemeRules: Decodable, Hashable {
    let eras: [String]?
    let moods: [String]?
    let genres: [String]?
    let energyMin: Int?
    let energyMax: Int?
    let bpmMin: Int?
    let bpmMax: Int?
    let popularityMin: Int?
    let popularityMax: Int?
    let yearBefore: Int?
    let yearFrom: Int?

    /// Short chips describing the theme ("1990s", "Energy 50+", "120+ BPM").
    var chips: [String] {
        var out: [String] = []
        if let eras, !eras.isEmpty { out.append(eras.joined(separator: " / ")) }
        if let moods, !moods.isEmpty { out.append(moods.map { $0.capitalized }.joined(separator: " / ")) }
        if let genres, !genres.isEmpty { out.append(genres.map { $0.capitalized }.joined(separator: " / ")) }
        out.append(contentsOf: Self.range("BPM", bpmMin, bpmMax, suffixStyle: true))
        out.append(contentsOf: Self.range("Energy", energyMin, energyMax, suffixStyle: false))
        out.append(contentsOf: Self.range("Pop", popularityMin, popularityMax, suffixStyle: false))
        if let yearBefore { out.append("Before \(yearBefore)") }
        if let yearFrom { out.append("\(yearFrom) or later") }
        return out
    }

    private static func range(_ name: String, _ min: Int?, _ max: Int?, suffixStyle: Bool) -> [String] {
        switch (min, max) {
        case let (lo?, hi?): return [suffixStyle ? "\(lo)-\(hi) \(name)" : "\(name) \(lo)-\(hi)"]
        case let (lo?, nil): return [suffixStyle ? "\(lo)+ \(name)" : "\(name) \(lo)+"]
        case let (nil, hi?): return [suffixStyle ? "Under \(hi + 1) \(name)" : "\(name) under \(hi + 1)"]
        default: return []
        }
    }
}

struct MixtapeTournament: Decodable, Hashable {
    let id: Int
    let day: String
    let themeKey: String
    let title: String
    let description: String
    let rules: MixtapeThemeRules
    let startsAt: String
    let submitUntil: String
    let votingUntil: String
    let status: String
    /// "submitting" (entries and votes), "voting" (votes only) or "finished".
    let phase: String
    let entries: Int

    var submitDeadline: Date? { MixtapeDates.parse(submitUntil) }
    var votingDeadline: Date? { MixtapeDates.parse(votingUntil) }
    var isSubmitting: Bool { phase == "submitting" }
    var isVotingOpen: Bool { phase == "submitting" || phase == "voting" }
}

struct MixtapeConfig: Decodable, Hashable {
    let slots: Int
    let smoothBpm: Double
    let smoothStep: Double
    let maxMultiplier: Double
    let votesPerDay: Int
    let votePoints: Int
    let prizes: [Int]
}

/// A card in a mixtape. Its owner's copy carries the stats; a voter's copy only the song.
struct MixtapeCard: Decodable, Hashable, Identifiable {
    let dropId: Int?
    let trackId: String
    let title: String?
    let artistName: String?
    let coverUrl: String?
    let rarity: String?
    let bpm: Int?
    let energy: Int?
    let mood: String?
    let era: String?
    let releaseYear: Int?
    let popularity: Int?
    let genre: String?
    /// Live Meta: the song was Viral / Legacy when the card was entered.
    let viral: Bool?
    let legacy: Bool?

    var id: String { "\(dropId ?? 0)-\(trackId)" }
}

struct MixtapeCardScore: Decodable, Hashable {
    struct Criterion: Decodable, Hashable {
        let rule: String
        let credit: Double
    }

    let dropId: Int
    let trackId: String
    let fit: Int
    let rarityBonus: Int
    /// Live Meta: +2 for a Viral card.
    let viralBonus: Int?
    let points: Int
    let criteria: [Criterion]?
}

struct MixtapeTransition: Decodable, Hashable {
    let fromDropId: Int
    let toDropId: Int
    let smooth: Bool
    /// "bpm" or "genre" when smooth.
    let reason: String?
    let bpmDiff: Double?
}

/// How a mixtape scored (mixtape-submit/_scoring.ts).
struct MixtapeBreakdown: Decodable, Hashable {
    let cards: [MixtapeCardScore]
    let transitions: [MixtapeTransition]
    let themeFit: Int
    let rarityBonus: Int
    let viralBonus: Int?
    let baseScore: Int
    let smoothCount: Int
    let multiplier: Double
    let transitionBonus: Int
    let total: Int
}

/// The player's own entry.
struct MyMixtape: Decodable, Hashable, Identifiable {
    let id: Int
    let tournamentId: Int?
    let cards: [MixtapeCard]
    let baseScore: Int
    let transitionMultiplier: Double
    let transitionBonus: Int
    let voteWins: Int
    let voteLosses: Int
    let voteScore: Int
    let finalScore: Int
    let breakdown: MixtapeBreakdown?
    let rank: Int?
    let prize: Int?
}

struct MixtapeLeaderboardEntry: Decodable, Hashable, Identifiable {
    let rank: Int
    let mixtapeId: Int
    let username: String
    let finalScore: Int
    let voteWins: Int
    let prize: Int?
    let isMe: Bool
    let covers: [String?]?

    var id: Int { mixtapeId }
}

struct MixtapeLastResults: Decodable, Hashable {
    let tournament: MixtapeTournament
    let top: [MixtapeLeaderboardEntry]
    let mine: MyMixtape?
}

struct MixtapeTodayResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let tournament: MixtapeTournament?
    let config: MixtapeConfig?
    let myMixtape: MyMixtape?
    let leaderboard: [MixtapeLeaderboardEntry]?
    let votesLeft: Int?
    let lastResults: MixtapeLastResults?
}

struct MixtapeSubmitResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let saved: Bool?
    let breakdown: MixtapeBreakdown?
    let mixtape: MyMixtape?
}

/// Another player's mixtape as a voter sees it: just the songs.
struct VoteMixtape: Decodable, Hashable, Identifiable {
    let id: Int
    let cards: [MixtapeCard]
}

struct MixtapeVotePairResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let pair: [VoteMixtape]?
    let votesLeft: Int?
}

struct MixtapeVoteResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let votesLeft: Int?
}

/// A song's stats (get_track_stats).
struct TrackStats: Decodable, Hashable {
    let trackId: String
    let bpm: Int?
    let energy: Int
    let mood: String
    let era: String?
    let releaseYear: Int?
    let popularity: Int
    let genre: String?
    /// Live Meta: energy and popularity above already include the Viral boost / Legacy floor.
    let viral: Bool?
    let legacy: Bool?
    let viralGain: Int?

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case bpm, energy, mood, era
        case releaseYear = "release_year"
        case popularity, genre
        case viral, legacy
        case viralGain = "viral_gain"
    }
}

/// One of the player's opened cards, for the picker.
struct MixtapePickableCard: Decodable, Hashable, Identifiable {
    let id: Int
    let spotifyTrackId: String
    let trackName: String?
    let artistName: String?
    let albumName: String?
    let imageUrl: String?
    let rarityTier: String?
    let craftNumber: Int?
    let backgroundColor: String?
    let borderColor: String?

    enum CodingKeys: String, CodingKey {
        case id
        case spotifyTrackId = "spotify_track_id"
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case imageUrl = "image_url"
        case rarityTier = "rarity_tier"
        case craftNumber = "craft_number"
        case backgroundColor = "background_color"
        case borderColor = "border_color"
    }

    func toUserCard() -> UserCard {
        UserCard(
            id: id,
            imageUrl: imageUrl ?? "",
            trackName: trackName ?? "Unknown",
            artistName: artistName ?? "Unknown Artist",
            albumName: albumName,
            rarityTier: rarityTier ?? "common",
            craftNumber: craftNumber,
            spotifyTrackId: spotifyTrackId,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: AlbumArtPalettes(backgroundColor: backgroundColor, borderColor: borderColor),
            droppedAt: nil
        )
    }
}

enum MixtapeDates {
    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parse(_ string: String) -> Date? {
        plain.date(from: string) ?? fractional.date(from: string)
    }

    /// "5h 12m" / "12m 30s" until `date`.
    static func countdown(to date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(date.timeIntervalSince(now)))
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m \(s)s"
    }
}
