import Foundation
import Supabase

extension Notification.Name {
    /// Posted when the artist goal changed (a run filled it, or the player picked another artist).
    /// `object` is the new `ArtistGoal`.
    static let artistGoalDidChange = Notification.Name("TuneTown.artistGoalDidChange")
    /// Asks Home to open the rhythm game song list (from a crate result's "Play it now").
    static let openRhythmGame = Notification.Name("TuneTown.openRhythmGame")
    /// Asks Home to get the goal pack with the wallet's coins and open it (from the offer after a
    /// run, once the wallet covers the pack).
    static let openGoalPack = Notification.Name("TuneTown.openGoalPack")
}

/// The pack the player is working toward. Run coins go to the wallet, and once the wallet covers
/// `redeemCost` the player can get the pack with those coins (`redeem_artist_goal` on the server).
/// `progress` is what an older app version put on the goal's own meter: it counts toward the price.
struct ArtistGoal: Codable, Equatable {
    let crateId: Int
    let artistSpotifyId: String?
    let artistName: String
    let artistImageUrl: String?
    let progress: Double
    let target: Double
    let goalsCompleted: Int

    // Only set on the goal returned with a run.
    let applied: Bool?
    let earned: Double?
    let progressBefore: Double?
    let targetBefore: Double?
    let cratesGranted: Int?
    let purchaseId: Int?

    /// The coins in the player's wallet. Not from the server: set with `withWallet` by the screens
    /// that know the balance, so the bar shows how much of the price the player can pay.
    var walletCoins: Double = 0

    func withWallet(_ coins: Double) -> ArtistGoal {
        var goal = self
        goal.walletCoins = max(0, coins)
        return goal
    }

    /// What the pack takes from the wallet.
    var redeemCost: Double { max(0, target - progress) }

    var canRedeem: Bool { walletCoins >= redeemCost }

    /// How much of the price is covered, by the meter and the wallet together.
    var coinsCounted: Double { min(target, progress + walletCoins) }

    var fraction: Double {
        target > 0 ? min(1, max(0, coinsCounted / target)) : 0
    }

    var fractionBefore: Double {
        // A run whose coins went to the wallet: the bar before those coins arrived.
        if applied == false, let earned, target > 0 {
            let before = min(target, progress + max(0, walletCoins - earned))
            return min(1, max(0, before / target))
        }
        guard let progressBefore, let targetBefore, targetBefore > 0 else { return fraction }
        return min(1, max(0, progressBefore / targetBefore))
    }

    var coinsToGo: Int {
        max(0, Int((target - coinsCounted).rounded(.up)))
    }

    /// Accepts snake_case and camelCase keys: the goal arrives through a plain JSONDecoder (inside
    /// a run response), the edge function client (converts from snake case) and Supabase RPC.
    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)

        func key(_ snake: String) -> Key? {
            if container.contains(Key(snake)) { return Key(snake) }
            let parts = snake.split(separator: "_")
            let camel = parts.enumerated().map { $0.offset == 0 ? String($0.element) : $0.element.capitalized }.joined()
            return container.contains(Key(camel)) ? Key(camel) : nil
        }
        func double(_ snake: String) -> Double? {
            guard let key = key(snake) else { return nil }
            if let value = try? container.decode(Double.self, forKey: key) { return value }
            if let text = try? container.decode(String.self, forKey: key) { return Double(text) }
            return nil
        }
        func int(_ snake: String) -> Int? {
            guard let key = key(snake) else { return nil }
            if let value = try? container.decode(Int.self, forKey: key) { return value }
            return double(snake).map { Int($0) }
        }
        func string(_ snake: String) -> String? {
            guard let key = key(snake) else { return nil }
            return try? container.decodeIfPresent(String.self, forKey: key)
        }

        guard let crateId = int("crate_id") else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Artist goal without crate_id"))
        }
        self.crateId = crateId
        artistSpotifyId = string("artist_spotify_id")
        artistName = string("artist_name") ?? "Your artist"
        artistImageUrl = string("artist_image_url")
        progress = double("progress") ?? 0
        target = double("target") ?? 100
        goalsCompleted = int("goals_completed") ?? 0
        if let key = key("applied") {
            applied = try? container.decode(Bool.self, forKey: key)
        } else {
            applied = nil
        }
        earned = double("earned")
        progressBefore = double("progress_before")
        targetBefore = double("target_before")
        cratesGranted = int("crates_granted")
        purchaseId = int("purchase_id")
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(crateId, forKey: Key("crate_id"))
        try container.encodeIfPresent(artistSpotifyId, forKey: Key("artist_spotify_id"))
        try container.encode(artistName, forKey: Key("artist_name"))
        try container.encodeIfPresent(artistImageUrl, forKey: Key("artist_image_url"))
        try container.encode(progress, forKey: Key("progress"))
        try container.encode(target, forKey: Key("target"))
        try container.encode(goalsCompleted, forKey: Key("goals_completed"))
        try container.encodeIfPresent(applied, forKey: Key("applied"))
        try container.encodeIfPresent(earned, forKey: Key("earned"))
        try container.encodeIfPresent(progressBefore, forKey: Key("progress_before"))
        try container.encodeIfPresent(targetBefore, forKey: Key("target_before"))
        try container.encodeIfPresent(cratesGranted, forKey: Key("crates_granted"))
        try container.encodeIfPresent(purchaseId, forKey: Key("purchase_id"))
    }
}

/// An artist the player can aim their goal at (has cards or crates from them, and a crate exists).
struct ArtistGoalOption: Decodable, Identifiable, Equatable {
    let artistSpotifyId: String
    let artistName: String
    let artistImageUrl: String?
    let cardCount: Int

    var id: String { artistSpotifyId }

    enum CodingKeys: String, CodingKey {
        case artistSpotifyId = "artist_spotify_id"
        case artistName = "artist_name"
        case artistImageUrl = "artist_image_url"
        case cardCount = "card_count"
    }
}

@MainActor
final class ArtistGoalService {
    static let shared = ArtistGoalService()

    private init() {}

    /// The player's goal, or nil if they haven't got one yet (it's set by their first crate).
    func fetchGoal() async throws -> ArtistGoal? {
        let goal: ArtistGoal? = try await SupabaseManager.client
            .rpc("get_artist_goal")
            .execute()
            .value
        if let goal { noteGoalsCompleted(goal.goalsCompleted) }
        return goal
    }

    func fetchOptions() async throws -> [ArtistGoalOption] {
        try await SupabaseManager.client
            .rpc("get_artist_goal_options")
            .execute()
            .value
    }

    /// Works toward this artist's crate instead. Progress carries over.
    func setGoal(artistSpotifyId: String) async throws -> ArtistGoal? {
        let goal: ArtistGoal? = try await SupabaseManager.client
            .rpc("set_artist_goal", params: ["p_artist_spotify_id": AnyCodable(artistSpotifyId)])
            .execute()
            .value
        if let goal {
            EventLogger.log("goal_chosen", ["source": .string("collection")])
            NotificationCenter.default.post(name: .artistGoalDidChange, object: goal)
        }
        return goal
    }

    /// The pack was redeemed: the next goal, and what is left in the wallet.
    struct RedeemResult {
        let goal: ArtistGoal
        let remainingCoins: Double?
        let cost: Double?
    }

    /// The server didn't hand over the pack; `code` says why ("insufficient_funds", "no_goal"...).
    struct RedeemRefused: Error {
        let code: String
    }

    private struct RedeemResponse: Decodable {
        let error: String?
        let remainingCoins: Double?
        let cost: Double?
        let goal: ArtistGoal?

        private struct Key: CodingKey {
            let stringValue: String
            var intValue: Int? { nil }
            init(_ string: String) { stringValue = string }
            init?(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { return nil }
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            // Numbers arrive as numbers or text, under snake_case or camelCase keys.
            func double(_ names: String...) -> Double? {
                for name in names {
                    if let value = try? container.decode(Double.self, forKey: Key(name)) { return value }
                    if let text = try? container.decode(String.self, forKey: Key(name)) { return Double(text) }
                }
                return nil
            }
            error = try? container.decode(String.self, forKey: Key("error"))
            remainingCoins = double("remaining_currency", "remainingCurrency")
            cost = double("cost")
            goal = error == nil ? try? ArtistGoal(from: decoder) : nil
        }
    }

    /// Gets the goal pack with the wallet's coins. Throws `RedeemRefused` when the server says no.
    func redeemGoal() async throws -> RedeemResult {
        let response: RedeemResponse = try await SupabaseManager.client
            .rpc("redeem_artist_goal")
            .execute()
            .value
        guard response.error == nil, let goal = response.goal else {
            throw RedeemRefused(code: response.error ?? "not_redeemed")
        }
        noteGoalsCompleted(goal.goalsCompleted)
        EventLogger.log("goal_pack_redeemed", ["coins": .number(response.cost ?? 0)])
        return RedeemResult(goal: goal, remainingCoins: response.remainingCoins, cost: response.cost)
    }

    /// Records a finished goal: the server's count of them went up since this device last looked.
    private func noteGoalsCompleted(_ completed: Int) {
        let key = "TuneTown_GoalsCompletedSeen"
        let defaults = UserDefaults.standard
        if defaults.object(forKey: key) != nil, completed > defaults.integer(forKey: key) {
            EventLogger.log("goal_completed", ["total": .number(Double(completed))])
        }
        defaults.set(completed, forKey: key)
    }

    private struct SetAnyArtistRequest: Encodable {
        let provider: String
        let providerArtistId: String
        let artistName: String
        let imageUrl: String?
    }

    private struct SetAnyArtistResponse: Decodable {
        let status: String
        let code: String?
        let goal: ArtistGoal?
    }

    /// The server didn't set the goal; `code` says why ("feature_disabled", "artist_mapping_failed"...).
    struct GoalRefused: Error {
        let code: String
    }

    /// Works toward the pack of an artist from the artist search, whether or not the player has
    /// anything of theirs yet (`artist-goal-set` makes sure the artist has a pack first).
    func setGoal(searchResult artist: ArtistCrate) async throws -> ArtistGoal {
        let response: SetAnyArtistResponse = try await EdgeFunctionClient.call(
            "artist-goal-set",
            body: SetAnyArtistRequest(
                provider: artist.provider ?? "deezer",
                providerArtistId: artist.providerArtistId ?? String(artist.id),
                artistName: artist.artistName,
                imageUrl: artist.imageUrl
            )
        )
        guard response.status == "set", let goal = response.goal else {
            throw GoalRefused(code: response.code ?? "goal_not_set")
        }
        EventLogger.log("goal_chosen", ["source": .string("search")])
        NotificationCenter.default.post(name: .artistGoalDidChange, object: goal)
        return goal
    }
}
