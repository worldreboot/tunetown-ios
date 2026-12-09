import Foundation
import Supabase

extension Notification.Name {
    /// Posted after the signed-in user blocks or unblocks someone, so lists can hide or show them.
    static let blockedUsersDidChange = Notification.Name("TuneTown.blockedUsersDidChange")
}

/// Reporting and blocking other players (App Store guideline 1.2 for user-generated content).
///
/// Reports go to `content_reports` through the `report_content` RPC, which records the reporter
/// from the session. Blocks are rows in `user_blocks`; the server's RLS already hides a blocked
/// player's profile and trade listings from the blocker (and the other way round).
@MainActor
final class ModerationService {
    static let shared = ModerationService()
    private init() {}

    /// What is being reported. Raw values are the server's `reportable_content_type_enum`.
    enum ContentType: String {
        case profile = "profile_bio"
        case tradeListing = "trade_listing_description"
    }

    /// Reasons offered in the report menu.
    static let reasons = [
        "Offensive or abusive",
        "Harassment or hate",
        "Spam or scam",
        "Inappropriate name or picture",
        "Something else"
    ]

    struct BlockedUser: Identifiable, Decodable {
        let id: String
        let username: String?
        let avatarUrl: String?

        enum CodingKeys: String, CodingKey {
            case id
            case username
            case avatarUrl = "avatar_url"
        }
    }

    private var currentUserId: String? {
        get async { try? await SupabaseManager.client.auth.session.user.id.uuidString.lowercased() }
    }

    // MARK: Reporting

    func report(_ type: ContentType, contentId: String, reportedUserId: String, reason: String) async throws {
        try await SupabaseManager.client
            .rpc("report_content", params: [
                "p_content_type": AnyCodable(type.rawValue),
                "p_content_id": AnyCodable(contentId),
                "p_reported_user_id": AnyCodable(reportedUserId),
                "p_reason": AnyCodable(reason)
            ])
            .execute()
    }

    // MARK: Blocking

    /// Blocks a player. `username` is remembered on this device so Settings can name them later,
    /// since profiles RLS hides blocked players' profiles.
    func block(_ userId: String, username: String?) async throws {
        guard let me = await currentUserId else { return }
        do {
            try await SupabaseManager.client
                .from("user_blocks")
                .insert(["blocker_user_id": me, "blocked_user_id": userId.lowercased()])
                .execute()
        } catch {
            // Already blocked (primary key on blocker + blocked) counts as success.
            guard String(describing: error).contains("23505") else { throw error }
        }
        if let username, !username.isEmpty { rememberName(username, for: userId) }
        NotificationCenter.default.post(name: .blockedUsersDidChange, object: nil)
    }

    func unblock(_ userId: String) async throws {
        guard let me = await currentUserId else { return }
        try await SupabaseManager.client
            .from("user_blocks")
            .delete()
            .eq("blocker_user_id", value: me)
            .eq("blocked_user_id", value: userId.lowercased())
            .execute()
        NotificationCenter.default.post(name: .blockedUsersDidChange, object: nil)
    }

    /// The signed-in user's blocked players, newest first, for Settings > Blocked users.
    func blockedUsers() async throws -> [BlockedUser] {
        // get_my_blocked_users returns names the client can't read through profiles RLS.
        if let users: [BlockedUser] = try? await SupabaseManager.client
            .rpc("get_my_blocked_users")
            .execute()
            .value {
            return users
        }
        // Fallback before that function exists: the IDs, named from what this device remembers.
        guard let me = await currentUserId else { return [] }
        struct Row: Decodable {
            let blockedUserId: String
            enum CodingKeys: String, CodingKey { case blockedUserId = "blocked_user_id" }
        }
        let rows: [Row] = try await SupabaseManager.client
            .from("user_blocks")
            .select("blocked_user_id")
            .eq("blocker_user_id", value: me)
            .order("created_at", ascending: false)
            .execute()
            .value
        let names = rememberedNames
        return rows.map {
            BlockedUser(id: $0.blockedUserId, username: names[$0.blockedUserId.lowercased()], avatarUrl: nil)
        }
    }

    // MARK: Names remembered on this device

    private let namesKey = "moderation.blockedUsernames"

    private var rememberedNames: [String: String] {
        UserDefaults.standard.dictionary(forKey: namesKey) as? [String: String] ?? [:]
    }

    private func rememberName(_ name: String, for userId: String) {
        var names = rememberedNames
        names[userId.lowercased()] = name
        UserDefaults.standard.set(names, forKey: namesKey)
    }
}
