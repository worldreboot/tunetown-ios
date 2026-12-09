import StoreKit
import UIKit

/// Asks for an App Store rating with Apple's own prompt (the star rater).
///
/// When it asks:
/// 1. Right after the player's first crate reveals their card.
/// 2. Again when they come back to the app, at most every `minimumDaysBetweenAsks` days, up to
///    `maximumAsks` times in total. StoreKit never says whether someone rated or dismissed the
///    prompt, so later asks happen either way.
///
/// Apple decides whether the prompt actually appears: at most three times a year per person,
/// never in TestFlight, always in debug builds. So this only asks; it can't force the prompt.
@MainActor
enum AppReviewPrompt {
    /// Matches Apple's limit of three prompts a year; asking more would never show.
    static let maximumAsks = 3
    static let minimumDaysBetweenAsks: Double = 3

    private static let askCountKey = "TuneTown_ReviewAskCount"
    private static let lastAskKey = "TuneTown_ReviewLastAskAt"
    /// Set by the first version of this helper, which asked only after the first crate.
    private static let legacyFirstCrateKey = "TuneTown_ReviewRequestedAfterFirstCrate"

    private static var isAskPending = false
    /// When a paywall last asked for the player's attention; the rating ask stays out of its way.
    private static var lastPaywallAt: Date?

    /// Call when a paywall is about to show, so a rating prompt doesn't land on top of it.
    static func notePaywallShown() {
        lastPaywallAt = Date()
    }

    /// True while a rating ask is coming up, or within a minute of one or of a paywall, so other
    /// pop-ups can stay out of the way.
    static var hasRecentPrompt: Bool {
        if isAskPending { return true }
        return [lastPaywallAt, lastAskAt]
            .compactMap { $0 }
            .contains { Date().timeIntervalSince($0) < 60 }
    }

    private static var askCount: Int {
        let count = UserDefaults.standard.integer(forKey: askCountKey)
        if count == 0 && UserDefaults.standard.bool(forKey: legacyFirstCrateKey) {
            return 1
        }
        return count
    }

    private static var lastAskAt: Date? {
        UserDefaults.standard.object(forKey: lastAskKey) as? Date
    }

    /// Right after the player's first crate reveals their card. A short pause lets the card land.
    static func requestAfterFirstCrateIfNeeded(delaySeconds: Double = 2.0) {
        guard askCount == 0 else { return }
        ask(afterSeconds: delaySeconds)
    }

    /// When the player comes back to the app (launch, or returning from the background). Only once
    /// they've had the first-crate ask, and only when the last ask was a while ago. Waits a few
    /// seconds so the app is up first, and skips it if they start a song meanwhile.
    static func requestOnReturnIfDue(delaySeconds: Double = 4.0) {
        let count = askCount
        guard count >= 1, count < maximumAsks else { return }
        if let lastAskAt, Date().timeIntervalSince(lastAskAt) < minimumDaysBetweenAsks * 86_400 {
            return
        }
        ask(afterSeconds: delaySeconds)
    }

    private static func ask(afterSeconds delaySeconds: Double) {
        guard !isAskPending else { return }
        isAskPending = true

        Task { @MainActor in
            defer { isAskPending = false }
            try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))

            // Never interrupt a song, or land on top of a paywall.
            guard !GameState.shared.isPlaying else { return }
            if let lastPaywallAt, Date().timeIntervalSince(lastPaywallAt) < 60 { return }
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) else {
                return // Not on screen any more: the next chance will ask.
            }

            UserDefaults.standard.set(askCount + 1, forKey: askCountKey)
            UserDefaults.standard.set(Date(), forKey: lastAskKey)
            AppStore.requestReview(in: scene)
        }
    }
}
