import SwiftUI
import Supabase

/// Backend calls for Live Meta.
enum LiveMetaService {
    /// get_live_status takes at most 500 songs a call.
    static let maxPerCall = 500

    static func liveStatus(trackIds: [String]) async throws -> [LiveTrackStatus] {
        try await SupabaseManager.client
            .rpc("get_live_status", params: ["p_track_ids": trackIds])
            .execute()
            .value
    }

    private struct MoversParams: Encodable {
        let p_mine_only: Bool
        let p_limit: Int
    }

    static func chartMovers(mineOnly: Bool, limit: Int = 50) async throws -> ChartMoversResponse {
        try await SupabaseManager.client
            .rpc("get_chart_movers", params: MoversParams(p_mine_only: mineOnly, p_limit: limit))
            .execute()
            .value
    }
}

/// The live status (Viral / Legacy) of the songs on screen, keyed by Spotify track id.
///
/// Cards don't carry the status, so `CardView`'s aura asks the store for its song when it appears;
/// the store gathers those asks for a moment and loads them in one `get_live_status` call. Screens
/// that show cards (the Library grid, the Mixtapes picker) put the store in the environment with
/// `.liveStatusStore(.shared)`; elsewhere cards simply show no aura. Statuses are kept for
/// `freshFor` and then asked for again. Does nothing while the live_meta flag is off.
@MainActor
final class LiveStatusStore: ObservableObject {
    static let shared = LiveStatusStore()

    @Published private(set) var statuses: [String: LiveTrackStatus] = [:]

    private var loadedAt: [String: Date] = [:]
    private var queued: Set<String> = []
    private var inFlight: Set<String> = []
    private var flushTask: Task<Void, Never>?
    private let freshFor: TimeInterval = 30 * 60

    private init() {}

    func status(for trackId: String?) -> LiveTrackStatus? {
        guard let trackId else { return nil }
        return statuses[trackId]
    }

    /// Asks for these songs' status (batched; songs loaded recently are skipped).
    func request(_ trackIds: [String]) {
        guard FeatureFlagService.shared.isOn(.liveMeta) else { return }
        let now = Date()
        for id in trackIds where !id.isEmpty {
            if inFlight.contains(id) { continue }
            if let at = loadedAt[id], now.timeIntervalSince(at) < freshFor { continue }
            queued.insert(id)
        }
        guard !queued.isEmpty, flushTask == nil else { return }
        flushTask = Task { [weak self] in
            // A short pause so a whole grid's worth of cards goes out in one call.
            try? await Task.sleep(nanoseconds: 150_000_000)
            await self?.flush()
        }
    }

    /// Forgets everything (e.g. after the daily refresh, or on pull to refresh).
    func invalidate() {
        loadedAt = [:]
    }

    private func flush() async {
        flushTask = nil
        let batch = Array(queued.prefix(LiveMetaService.maxPerCall))
        queued.subtract(batch)
        guard !batch.isEmpty else { return }
        inFlight.formUnion(batch)
        defer { inFlight.subtract(batch) }

        do {
            let rows = try await LiveMetaService.liveStatus(trackIds: batch)
            let now = Date()
            var next = statuses
            for id in batch {
                next[id] = nil
                loadedAt[id] = now
            }
            for row in rows { next[row.trackId] = row }
            if next != statuses { statuses = next }
        } catch {
            // No aura is the safe fallback; the songs are asked for again next time they appear.
            print("⚠️ [LiveStatusStore] get_live_status failed: \(error)")
        }

        if !queued.isEmpty {
            await flush()
        }
    }
}

private struct LiveStatusStoreKey: EnvironmentKey {
    static let defaultValue: LiveStatusStore? = nil
}

extension EnvironmentValues {
    /// The store card auras read from; nil (no auras) unless a screen provides one.
    var liveStatusStore: LiveStatusStore? {
        get { self[LiveStatusStoreKey.self] }
        set { self[LiveStatusStoreKey.self] = newValue }
    }
}

extension View {
    /// Turns on Live Meta auras and badges for the cards inside this view.
    func liveStatusStore(_ store: LiveStatusStore) -> some View {
        environment(\.liveStatusStore, store)
    }
}
