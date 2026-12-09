import Foundation

/// A card the server just gave the player (`grant_card`), as the collector edge functions return
/// it. Decoded through `EdgeFunctionClient`, which converts snake_case keys.
struct GrantedCard: Decodable, Identifiable, Hashable {
    let userDropId: Int
    let craftNumber: Int?
    let trackId: String
    let title: String
    let artistName: String
    let artistSpotifyId: String?
    let albumName: String?
    let coverUrl: String?
    let rarity: String
    let backgroundColor: String?
    let borderColor: String?
    let source: String?
    /// What grant_card stored besides the source: the Pressings stamps (variant, First Pressing)
    /// are read from it; other features' keys are ignored.
    // A var with a default keeps the memberwise init usable without it; Codable still decodes it.
    var extra: CardStamps? = nil

    var id: Int { userDropId }

    func toUserCard() -> UserCard {
        UserCard(
            id: userDropId,
            imageUrl: coverUrl ?? "",
            trackName: title,
            artistName: artistName,
            albumName: albumName,
            rarityTier: rarity,
            craftNumber: craftNumber,
            spotifyTrackId: trackId,
            artistSpotifyId: artistSpotifyId,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: AlbumArtPalettes(backgroundColor: backgroundColor, borderColor: borderColor),
            droppedAt: nil,
            stamps: extra
        )
    }
}

/// The envelope every collector edge function answers with: `status` is "ok" or "failed", and a
/// failure carries a `code` and a message fit to show.
protocol CollectorResponse: Decodable {
    var status: String { get }
    var code: String? { get }
    var message: String? { get }
}

extension CollectorResponse {
    var isOK: Bool { status == "ok" }

    /// Throws the server's message when the call failed.
    func orThrow() throws -> Self {
        if isOK { return self }
        throw CollectorError.server(code: code ?? "unknown_error", message: message)
    }
}

enum CollectorError: LocalizedError {
    case server(code: String, message: String?)

    var errorDescription: String? {
        switch self {
        case let .server(code, message):
            if let message, !message.isEmpty { return message }
            switch code {
            case "feature_disabled": return "This isn't available right now."
            case "insufficient_funds": return "Not enough coins."
            case "daily_limit_reached": return "You've hit today's limit. Come back tomorrow."
            default: return "Something went wrong. Please try again."
            }
        }
    }

    var code: String {
        switch self {
        case let .server(code, _): return code
        }
    }
}

/// Song audio from `track-clip`: a fresh preview URL, or the first few seconds cut by the server.
struct TrackClipResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let previewUrl: String?
    let clipBase64: String?
    let durationMs: Int?

    var clipData: Data? { clipBase64.flatMap { Data(base64Encoded: $0) } }
}

enum ClipService {
    private struct Request: Encodable {
        let trackId: String
        let ms: Int?
    }

    /// A fresh preview URL for a song the player may know (their own cards, a jukebox).
    static func previewURL(trackId: String) async throws -> URL? {
        let response: TrackClipResponse = try await EdgeFunctionClient.call(
            "track-clip",
            body: Request(trackId: trackId, ms: nil)
        )
        return try response.orThrow().previewUrl.flatMap(URL.init(string:))
    }

    /// The first `ms` milliseconds of a song, as MP3 bytes.
    static func clip(trackId: String, ms: Int) async throws -> Data? {
        let response: TrackClipResponse = try await EdgeFunctionClient.call(
            "track-clip",
            body: Request(trackId: trackId, ms: ms)
        )
        return try response.orThrow().clipData
    }
}
