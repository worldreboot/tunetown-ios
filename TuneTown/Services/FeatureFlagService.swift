import Foundation
import Supabase

/// The collector-loop features. Each one ships switched off and is turned on from the
/// `feature_flags` table, without a new build.
enum CollectorFeature: String, CaseIterable, Identifiable {
    case soundcheck
    case crateDig = "crate_dig"
    case radio
    case scan
    case capture
    case mixtapes
    case pressings
    case liveMeta = "live_meta"
    case bountiesSets = "bounties_sets"
    case jukebox

    var id: String { rawValue }
}

/// A feature's switch and its tunable numbers, as `get_feature_flags` returns them.
struct FeatureFlagEntry: Decodable {
    let enabled: Bool
    let config: [String: AnyCodable]?
}

/// Loads `get_feature_flags` and answers "is this feature on?" for the views.
@MainActor
final class FeatureFlagService: ObservableObject {
    static let shared = FeatureFlagService()

    @Published private(set) var flags: [String: FeatureFlagEntry] = [:]
    @Published private(set) var hasLoaded = false

    private var lastLoadedAt: Date?
    private var isRefreshing = false

    private init() {}

    /// The app came back to the front: flags switched on the server since they were last read
    /// take effect without closing the app. Skipped when they were read in the last minute.
    func refreshIfStale() async {
        if let lastLoadedAt, Date().timeIntervalSince(lastLoadedAt) < 60 { return }
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await load()
    }

    func load() async {
        do {
            let result: [String: FeatureFlagEntry] = try await SupabaseManager.client
                .rpc("get_feature_flags")
                .execute()
                .value
            flags = result
            lastLoadedAt = Date()
        } catch {
            // Flags off is the safe default: features stay hidden when the call fails.
            print("⚠️ [FeatureFlagService] Could not load feature flags: \(error)")
        }
        hasLoaded = true
    }

    func isOn(_ flag: AppFlag) -> Bool {
        flags[flag.rawValue]?.enabled ?? false
    }

    func number(_ flag: AppFlag, _ key: String, fallback: Double) -> Double {
        guard let value = flags[flag.rawValue]?.config?[key]?.value else { return fallback }
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        if let string = value as? String, let double = Double(string) { return double }
        return fallback
    }

    func strings(_ flag: AppFlag, _ key: String) -> [String] {
        guard let values = flags[flag.rawValue]?.config?[key]?.value as? [Any] else { return [] }
        return values.compactMap { $0 as? String }
    }

    func string(_ flag: AppFlag, _ key: String) -> String? {
        flags[flag.rawValue]?.config?[key]?.value as? String
    }

    func isOn(_ feature: CollectorFeature) -> Bool {
        flags[feature.rawValue]?.enabled ?? false
    }

    /// A number from the feature's config, or `fallback` when it is missing.
    func number(_ feature: CollectorFeature, _ key: String, fallback: Double) -> Double {
        guard let value = flags[feature.rawValue]?.config?[key]?.value else { return fallback }
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        if let string = value as? String, let double = Double(string) { return double }
        return fallback
    }

    /// A list of numbers from the feature's config (e.g. Soundcheck's `stages_ms`), empty when
    /// missing so callers can fall back to their defaults.
    func numbers(_ feature: CollectorFeature, _ key: String) -> [Double] {
        guard let values = flags[feature.rawValue]?.config?[key]?.value as? [Any] else { return [] }
        return values.compactMap { value in
            if let double = value as? Double { return double }
            if let int = value as? Int { return Double(int) }
            if let string = value as? String { return Double(string) }
            return nil
        }
    }

    /// A list of strings from the feature's config (e.g. Soundcheck's `stage_rarities`).
    func strings(_ feature: CollectorFeature, _ key: String) -> [String] {
        guard let values = flags[feature.rawValue]?.config?[key]?.value as? [Any] else { return [] }
        return values.compactMap { $0 as? String }
    }
}
