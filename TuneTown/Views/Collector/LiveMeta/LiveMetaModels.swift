import Foundation

/// A song's live status (get_live_status). Only Viral or Legacy songs come back.
struct LiveTrackStatus: Decodable, Hashable {
    let trackId: String
    let viral: Bool
    let viralUntil: String?
    let viralReason: String?
    let gain: Int
    let legacy: Bool
    let releaseYear: Int?

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case viral
        case viralUntil = "viral_until"
        case viralReason = "viral_reason"
        case gain, legacy
        case releaseYear = "release_year"
    }

    /// Still Viral now (the store can hold a status for a while after it was loaded).
    var isViral: Bool {
        viral && (viralUntil.flatMap(LiveMetaDates.parse).map { $0 > Date() } ?? true)
    }
}

enum LiveMetaReason {
    static func label(_ reason: String?) -> String {
        switch reason {
        case "lastfm_chart": return "On the Last.fm chart"
        case "popularity_surge": return "Popularity surge"
        default: return "Trending"
        }
    }

    static func icon(_ reason: String?) -> String {
        reason == "lastfm_chart" ? "music.note.list" : "chart.line.uptrend.xyaxis"
    }
}

/// get_chart_movers.
struct ChartMoversResponse: Decodable {
    let viralGain: Int
    let viralDays: Int
    let viralEnergyBoost: Int
    let legacyBeforeYear: Int
    let movers: [ChartMover]

    enum CodingKeys: String, CodingKey {
        case viralGain = "viral_gain"
        case viralDays = "viral_days"
        case viralEnergyBoost = "viral_energy_boost"
        case legacyBeforeYear = "legacy_before_year"
        case movers
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Config numbers come from jsonb and may arrive as 15 or 15.0.
        viralGain = Int(try c.decode(Double.self, forKey: .viralGain))
        viralDays = Int(try c.decode(Double.self, forKey: .viralDays))
        viralEnergyBoost = Int(try c.decodeIfPresent(Double.self, forKey: .viralEnergyBoost) ?? 10)
        legacyBeforeYear = Int(try c.decode(Double.self, forKey: .legacyBeforeYear))
        movers = try c.decode([ChartMover].self, forKey: .movers)
    }
}

struct ChartMover: Decodable, Identifiable, Hashable {
    let trackId: String
    let title: String
    let artist: String
    let coverUrl: String?
    let popularity: Int
    let gain: Int
    let reason: String?
    let viralSince: String?
    let viralUntil: String?
    let legacy: Bool
    let owned: Bool
    let history: [PopularityPoint]

    var id: String { trackId }

    var viralUntilDate: Date? { viralUntil.flatMap(LiveMetaDates.parse) }

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case title, artist
        case coverUrl = "cover_url"
        case popularity, gain, reason
        case viralSince = "viral_since"
        case viralUntil = "viral_until"
        case legacy, owned, history
    }
}

struct PopularityPoint: Decodable, Hashable {
    /// YYYY-MM-DD.
    let day: String
    let popularity: Int
}

/// Postgres timestamps ("2026-12-11T06:15:00.123+00:00") with or without fractional seconds.
enum LiveMetaDates {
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

    /// "3 days left" / "5 hours left" until `date`.
    static func remaining(until date: Date, now: Date = Date()) -> String {
        let hours = max(0, Int(date.timeIntervalSince(now) / 3600))
        if hours >= 48 { return "\(hours / 24) days left" }
        if hours >= 1 { return "\(hours) hours left" }
        return "ending soon"
    }
}
