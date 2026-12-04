import Foundation
import Supabase

/// One live Release Radar event (`get_release_events`): every card of `trackId` made before
/// `endsAt` gets the next First Pressing number, until `pressingSize` are pressed.
struct ReleaseEvent: Decodable, Identifiable, Hashable {
    let id: Int
    let trackId: String
    let title: String
    let artistSpotifyId: String
    let artistName: String
    let albumTitle: String?
    let coverUrl: String?
    let releaseDate: String?
    let startsAt: String
    let endsAt: String
    let pressingSize: Int
    let minted: Int
    let myPressings: [Int]
    let crate: ReleaseEventCrate?

    enum CodingKeys: String, CodingKey {
        case id
        case trackId = "track_id"
        case title
        case artistSpotifyId = "artist_spotify_id"
        case artistName = "artist_name"
        case albumTitle = "album_title"
        case coverUrl = "cover_url"
        case releaseDate = "release_date"
        case startsAt = "starts_at"
        case endsAt = "ends_at"
        case pressingSize = "pressing_size"
        case minted
        case myPressings = "my_pressings"
        case crate
    }

    var endsDate: Date? { ReleaseRadarDates.parse(endsAt) }
    var isSoldOut: Bool { minted >= pressingSize }
    var remaining: Int { max(pressingSize - minted, 0) }
}

/// The artist's crate, enough to open the same purchase sheet Get Songs opens.
struct ReleaseEventCrate: Decodable, Hashable {
    let id: Int
    let artistName: String
    let artistSpotifyId: String
    let price: Double
    let dropCount: Int?
    let imageUrl: String?

    enum CodingKeys: String, CodingKey {
        case id
        case artistName = "artist_name"
        case artistSpotifyId = "artist_spotify_id"
        case price
        case dropCount = "drop_count"
        case imageUrl = "image_url"
    }

    func toArtistCrate() -> ArtistCrate {
        ArtistCrate(
            id: id,
            artistName: artistName,
            artistSpotifyId: artistSpotifyId,
            price: Int(price.rounded()),
            dropCount: dropCount ?? 10,
            imageUrl: imageUrl
        )
    }
}

struct ReleaseRadarResponse: Decodable {
    let status: String
    let events: [ReleaseEvent]
    let serverTime: String?

    enum CodingKeys: String, CodingKey {
        case status
        case events
        case serverTime = "server_time"
    }
}

enum ReleaseRadarDates {
    private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    /// Postgres timestamps ("2026-12-06T12:00:00.123456+00:00"). Fractions of a second are
    /// dropped: ISO8601DateFormatter can't read six digits, and countdowns don't need them.
    static func parse(_ value: String) -> Date? {
        let trimmed = value.replacingOccurrences(of: "\\.\\d+", with: "", options: .regularExpression)
        return formatter.date(from: trimmed)
    }

    /// "1d 4h", "3h 12m", "12m 05s".
    static func countdown(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        let secs = total % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return String(format: "%dm %02ds", minutes, secs)
    }
}

extension Notification.Name {
    /// Posted by Release Radar with an `ArtistCrate`: Home closes the screen and opens that
    /// crate's purchase sheet, as Get Songs does.
    static let pressingsOpenArtistCrate = Notification.Name("TuneTown.pressingsOpenArtistCrate")
}

@MainActor
enum ReleaseRadarService {
    static func fetchEvents() async throws -> ReleaseRadarResponse {
        do {
            let response: ReleaseRadarResponse = try await SupabaseManager.client
                .rpc("get_release_events")
                .execute()
                .value
            return response
        } catch {
            if String(describing: error).contains("feature_disabled") {
                throw CollectorError.server(code: "feature_disabled", message: nil)
            }
            throw error
        }
    }
}
