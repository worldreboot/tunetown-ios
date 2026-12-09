import UIKit

/// Decides when the "invite friends" pop-up may slide up on Home by itself.
///
/// It replaced a banner that was always on Home. At most once every `minimumDaysBetweenShows` days
/// per account, and never on top of a paywall, a rating prompt, a song or another screen. The
/// banner in Profile > Friends is still there for players who go looking for it.
@MainActor
enum InvitePrompt {
    static let minimumDaysBetweenShows: Double = 3

    private static func lastShownKey(for userId: String) -> String {
        "TuneTown_InvitePromptLastShownAt_\(userId)"
    }

    static func isDue(for userId: String) -> Bool {
        guard let lastShown = UserDefaults.standard.object(forKey: lastShownKey(for: userId)) as? Date else {
            return true
        }
        return Date().timeIntervalSince(lastShown) >= minimumDaysBetweenShows * 86_400
    }

    /// True when nothing else is asking for the player's attention.
    static var isScreenFree: Bool {
        guard UIApplication.shared.applicationState == .active,
              !GameState.shared.isPlaying,
              !AppReviewPrompt.hasRecentPrompt else {
            return false
        }
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        // Any sheet, full-screen cover or paywall is presented over the root screen.
        return keyWindow?.rootViewController?.presentedViewController == nil
    }

    static func noteShown(for userId: String) {
        UserDefaults.standard.set(Date(), forKey: lastShownKey(for: userId))
        // Keeps a rating prompt from landing on top of it.
        AppReviewPrompt.notePaywallShown()
    }
}
