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
        /// The artist's genre tags, as the catalogue lists them. Songs have no genre of their own.
        let genres: [String]
        /// The artist's profile picture, when the catalogue has one.
        let artistImageUrl: String?
        /// How many tracks the song's album (or EP) has in the catalogue, and their total length.
        let albumTracks: Int?
        let albumMs: Int?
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

    /// The artist's genre tags for a song; empty until known.
    func genres(for trackId: String?) -> [String] {
        guard let trackId else { return [] }
        return facts[trackId]?.genres ?? []
    }

    /// The artist's profile picture for a song; nil until known or when there is none.
    func artistImage(for trackId: String?) -> URL? {
        guard let trackId, let text = facts[trackId]?.artistImageUrl, !text.isEmpty else { return nil }
        return URL(string: text)
    }

    /// The album the song came on, as short facts for a card: "12 tracks", "43 min", and up to
    /// two of the artist's genres ("Garage Rock \u{00B7} Indie Rock"). Empty until known.
    func albumFacts(for trackId: String?) -> [String] {
        guard let trackId, let fact = facts[trackId] else { return [] }
        var out: [String] = []
        if let count = fact.albumTracks, count > 0 {
            out.append(count == 1 ? "Single" : String(count) + " tracks")
        }
        if let ms = fact.albumMs, ms > 0 {
            let minutes = max(1, Int((Double(ms) / 60000).rounded()))
            out.append(minutes >= 60 ? String(minutes / 60) + " hr " + String(minutes % 60) + " min" : String(minutes) + " min")
        }
        let tags = fact.genres.prefix(2).map { $0.capitalized }
        if !tags.isEmpty { out.append(tags.joined(separator: " \u{00B7} ")) }
        return out
    }

    /// Looks the song up if it hasn't been yet. Safe to call every time a card appears.
    func load(_ trackId: String?) async {
        guard let trackId, !trackId.isEmpty, facts[trackId] == nil, !loading.contains(trackId) else { return }
        loading.insert(trackId)
        defer { loading.remove(trackId) }

        struct Row: Decodable {
            let durationMs: Int?
            let releaseDate: String?
            let artistId: String?
            let albumId: String?
            enum CodingKeys: String, CodingKey {
                case albumId = "album_spotify_id"
                case durationMs = "duration_ms"
                case releaseDate = "release_date"
                case artistId = "artist_spotify_id"
            }
        }
        struct ArtistRow: Decodable {
            let genres: [String]?
            let pictureUrl: String?
            enum CodingKeys: String, CodingKey {
                case genres
                case pictureUrl = "picture_url"
            }
        }
        let rows: [Row]? = try? await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("duration_ms, release_date, artist_spotify_id, album_spotify_id")
            .eq("track_id", value: trackId)
            .limit(1)
            .execute()
            .value
        // A failed lookup isn't remembered, so the next card that shows the song tries again.
        guard let rows else { return }
        var genres: [String] = []
        var artistImageUrl: String?
        if let artistId = rows.first?.artistId {
            let artists: [ArtistRow]? = try? await SupabaseManager.client
                .from("spotify_artists")
                .select("genres, picture_url")
                .eq("spotify_id", value: artistId)
                .limit(1)
                .execute()
                .value
            genres = artists?.first?.genres ?? []
            artistImageUrl = artists?.first?.pictureUrl
        }
        // The album's size and length are added up from its tracks in the catalogue.
        struct AlbumRow: Decodable {
            let durationMs: Int?
            enum CodingKeys: String, CodingKey { case durationMs = "duration_ms" }
        }
        var albumTracks: Int?
        var albumMs: Int?
        if let albumId = rows.first?.albumId, !albumId.isEmpty {
            let albumRows: [AlbumRow]? = try? await SupabaseManager.client
                .from("spotify_artist_tracks")
                .select("duration_ms")
                .eq("album_spotify_id", value: albumId)
                .limit(200)
                .execute()
                .value
            if let albumRows, !albumRows.isEmpty {
                albumTracks = albumRows.count
                albumMs = albumRows.reduce(0) { $0 + ($1.durationMs ?? 0) }
            }
        }
        facts[trackId] = Facts(durationMs: rows.first?.durationMs, releaseDate: rows.first?.releaseDate, genres: genres, artistImageUrl: artistImageUrl, albumTracks: albumTracks, albumMs: albumMs)
    }
}
