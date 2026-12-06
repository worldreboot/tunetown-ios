import Foundation

/// Song lengths for cards that show them. Cards don't carry a length, so it is looked up once per
/// song from the catalogue and remembered for the rest of the session.
@MainActor
final class TrackLengthStore: ObservableObject {
    static let shared = TrackLengthStore()

    /// Milliseconds by track id, for songs already looked up (0 when the catalogue has no length).
    @Published private(set) var lengths: [String: Int] = [:]
    private var loading: Set<String> = []

    private init() {}

    /// "3:42", or nil until the length is known.
    func text(for trackId: String?) -> String? {
        guard let trackId, let ms = lengths[trackId], ms > 0 else { return nil }
        let seconds = Int((Double(ms) / 1000).rounded())
        return String(seconds / 60) + ":" + String(format: "%02d", seconds % 60)
    }

    /// Looks the song up if it hasn't been yet. Safe to call every time a card appears.
    func load(_ trackId: String?) async {
        guard let trackId, !trackId.isEmpty, lengths[trackId] == nil, !loading.contains(trackId) else { return }
        loading.insert(trackId)
        defer { loading.remove(trackId) }

        struct Row: Decodable {
            let durationMs: Int?
            enum CodingKeys: String, CodingKey {
                case durationMs = "duration_ms"
            }
        }
        let rows: [Row]? = try? await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("duration_ms")
            .eq("track_id", value: trackId)
            .limit(1)
            .execute()
            .value
        // A failed lookup isn't remembered, so the next card that shows the song tries again.
        guard let rows else { return }
        lengths[trackId] = rows.first?.durationMs ?? 0
    }
}
