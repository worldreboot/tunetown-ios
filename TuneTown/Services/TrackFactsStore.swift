import Foundation

/// A song's length and release date, for cards that print them. Cards don't carry these, so they
/// are looked up once per song from the catalogue and remembered for the rest of the session.
@MainActor
final class TrackFactsStore: ObservableObject {
    static let shared = TrackFactsStore()

    struct Facts {
        /// Milliseconds; nil when the catalogue has no length.
        let durationMs: Int?
        /// As the catalogue stores it: "2021-04-23", "2021-04" or just "2021".
        let releaseDate: String?
    }

    /// Facts by track id, for songs already looked up.
    @Published private(set) var facts: [String: Facts] = [:]
    private var loading: Set<String> = []

    private static let months = [
        "JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
        "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"
    ]

    private init() {}

    /// "3:42", or nil until the length is known.
    func length(for trackId: String?) -> String? {
        guard let trackId, let ms = facts[trackId]?.durationMs, ms > 0 else { return nil }
        let seconds = Int((Double(ms) / 1000).rounded())
        return String(seconds / 60) + ":" + String(format: "%02d", seconds % 60)
    }

    /// The release year ("2021") and, when the catalogue has them, the month and day above it
    /// ("APRIL 23"). Nil until the date is known.
    func release(for trackId: String?) -> (year: String, day: String?)? {
        guard let trackId, let date = facts[trackId]?.releaseDate else { return nil }
        let parts = date.split(separator: "-").map(String.init)
        guard let year = parts.first, year.count == 4, Int(year) != nil else { return nil }
        var day: String?
        if parts.count >= 2, let month = Int(parts[1]), (1...12).contains(month) {
            day = Self.months[month - 1]
            if parts.count >= 3, let number = Int(parts[2].prefix(2)) {
                day = (day ?? "") + " " + String(number)
            }
        }
        return (year, day)
    }

    /// Looks the song up if it hasn't been yet. Safe to call every time a card appears.
    func load(_ trackId: String?) async {
        guard let trackId, !trackId.isEmpty, facts[trackId] == nil, !loading.contains(trackId) else { return }
        loading.insert(trackId)
        defer { loading.remove(trackId) }

        struct Row: Decodable {
            let durationMs: Int?
            let releaseDate: String?
            enum CodingKeys: String, CodingKey {
                case durationMs = "duration_ms"
                case releaseDate = "release_date"
            }
        }
        let rows: [Row]? = try? await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("duration_ms, release_date")
            .eq("track_id", value: trackId)
            .limit(1)
            .execute()
            .value
        // A failed lookup isn't remembered, so the next card that shows the song tries again.
        guard let rows else { return }
        facts[trackId] = Facts(durationMs: rows.first?.durationMs, releaseDate: rows.first?.releaseDate)
    }
}
