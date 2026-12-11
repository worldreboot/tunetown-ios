import Foundation
import Supabase

/// The tutorial for new players, in order. All of it runs after sign-in and the username screen.
enum OnboardingStep: String, Codable {
    case welcome
    case pickArtist
    /// A practice round of the rhythm game, with example coins toward the chosen artist's pack.
    case practice
    case claim
    case openPack
    /// No longer shown (the practice round already teaches playing for coins). Kept so progress
    /// saved on this step by an older build still loads; it shows the closing screen.
    case playCard
    case done

    /// Steps that work on the player's real pack and cards (the earlier ones only use samples).
    var needsAccount: Bool {
        switch self {
        case .welcome, .pickArtist, .practice, .claim: return false
        case .openPack, .playCard, .done: return true
        }
    }
}

/// Holds the new-player tutorial's switch, the artist the player picked and how far they got.
///
/// Sign-in comes first. A brand-new account (one with no username yet) is then started on the
/// tutorial. Its switch comes from `get_onboarding_config`, which can be read before sign-in, and
/// its progress is saved on the device.
@MainActor
final class OnboardingService: ObservableObject {
    static let shared = OnboardingService(persists: true)

    /// What the claim came back with.
    enum ClaimOutcome {
        /// The pack is on the account (now, or from an earlier try).
        case granted(purchaseId: Int?)
        /// The account already has cards or crates, or the tutorial is switched off: no pack.
        case notEligible
        case failed(String)
    }

    @Published private(set) var hasLoadedConfig = false
    @Published private(set) var isEnabled = false
    @Published private(set) var suggestedArtists: [ArtistCrate] = []
    @Published private(set) var step: OnboardingStep
    @Published private(set) var chosenArtist: ArtistCrate?
    @Published private(set) var isFinished: Bool
    /// A new account signed in on this device and was put on the tutorial.
    @Published private(set) var isStarted: Bool

    /// The Settings test screen: nothing is saved, nobody signs in and no pack is granted.
    let isPreview: Bool

    private let persists: Bool
    private let defaults = UserDefaults.standard
    private static let stepKey = "TuneTown_Onboarding_Step"
    private static let artistKey = "TuneTown_Onboarding_Artist"
    private static let finishedKey = "TuneTown_Onboarding_Finished"
    private static let startedKey = "TuneTown_Onboarding_Started"

    init(persists: Bool) {
        self.persists = persists
        isPreview = !persists
        if persists {
            step = defaults.string(forKey: Self.stepKey).flatMap(OnboardingStep.init(rawValue:)) ?? .welcome
            isFinished = defaults.bool(forKey: Self.finishedKey)
            isStarted = defaults.bool(forKey: Self.startedKey)
            if let data = defaults.data(forKey: Self.artistKey) {
                chosenArtist = try? JSONDecoder().decode(ArtistCrate.self, from: data)
            }
        } else {
            step = .welcome
            isFinished = false
            isStarted = true
        }
    }

    // MARK: - Where the player is

    /// Nothing of the tutorial shows before sign-in any more: sign-in is the first screen.
    var showsSignedOutSteps: Bool { false }

    /// A signed-in new player is somewhere in the tutorial.
    var showsSignedInSteps: Bool {
        !isFinished && isStarted
    }

    /// The step to show a signed-out player. Someone who signed out part-way goes back to claiming.
    var signedOutStep: OnboardingStep {
        guard step.needsAccount else { return step }
        return chosenArtist == nil ? .pickArtist : .claim
    }

    /// True while the tutorial is running. Paywalls and pop-ups wait until it is over.
    static var isRunning: Bool { shared.showsSignedInSteps }

    /// The player finished the tutorial since the app was opened: Home holds its invite pop-up so
    /// their first look at it is uninterrupted.
    private(set) var finishedThisLaunch = false

    // MARK: - Moving through it

    /// The practice round comes once: picking a different artist later goes straight to the pack.
    private var hasReachedClaim = false

    /// A brand-new account has signed in: put it on the tutorial from the first page. Does nothing
    /// if the tutorial is switched off, or already under way on this device.
    func beginForNewAccount() {
        guard isEnabled, !(isStarted && !isFinished) else { return }
        isStarted = true
        isFinished = false
        chosenArtist = nil
        hasReachedClaim = false
        if persists {
            defaults.set(true, forKey: Self.startedKey)
            defaults.set(false, forKey: Self.finishedKey)
            defaults.removeObject(forKey: Self.artistKey)
        }
        go(to: .welcome)
    }

    func go(to newStep: OnboardingStep) {
        if newStep == .claim { hasReachedClaim = true }
        step = newStep
        if persists {
            defaults.set(newStep.rawValue, forKey: Self.stepKey)
            EventLogger.log("onboarding_step", ["step": .string(newStep.rawValue)])
        }
    }

    func choose(_ artist: ArtistCrate) {
        chosenArtist = artist
        if persists, let data = try? JSONEncoder().encode(artist) {
            defaults.set(data, forKey: Self.artistKey)
        }
        go(to: hasReachedClaim ? .claim : .practice)
    }

    func finish() {
        if isStarted {
            finishedThisLaunch = true
            if persists { EventLogger.log("onboarding_finished") }
        }
        isFinished = true
        isStarted = false
        if persists {
            defaults.set(true, forKey: Self.finishedKey)
            defaults.removeObject(forKey: Self.startedKey)
            defaults.removeObject(forKey: Self.stepKey)
            defaults.removeObject(forKey: Self.artistKey)
        }
    }

    /// Someone who already plays signed in on this device: they never need the tutorial.
    func markExistingPlayer() {
        guard !isFinished, !isStarted else { return }
        finish()
    }

    // MARK: - Server

    private struct ConfigResponse: Decodable {
        let enabled: Bool
        let config: Config?

        struct Config: Decodable {
            let suggestedArtists: [Suggested]?
            enum CodingKeys: String, CodingKey { case suggestedArtists = "suggested_artists" }
        }

        struct Suggested: Decodable {
            let name: String
            let deezerId: Int
            let imageUrl: String?
            enum CodingKeys: String, CodingKey {
                case name
                case deezerId = "deezer_id"
                case imageUrl = "image_url"
            }
        }
    }

    /// Reads the tutorial's switch and suggested artists. Works signed out. When the call fails or
    /// takes too long the tutorial stays off and the plain sign-in screen shows.
    func loadConfig() async {
        guard !hasLoadedConfig else { return }
        let response = await withTaskGroup(of: ConfigResponse?.self) { group -> ConfigResponse? in
            group.addTask {
                try? await SupabaseManager.client
                    .rpc("get_onboarding_config")
                    .execute()
                    .value
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }

        if let response {
            isEnabled = response.enabled
            suggestedArtists = (response.config?.suggestedArtists ?? []).map {
                Self.crate(name: $0.name, deezerId: $0.deezerId, imageUrl: $0.imageUrl)
            }
        }
        if isPreview {
            isEnabled = true
            if suggestedArtists.isEmpty { suggestedArtists = Self.previewArtists }
        }
        hasLoadedConfig = true
    }

    /// The same shape the Artist Shop's search returns, so a suggested artist claims like a searched one.
    private static func crate(name: String, deezerId: Int, imageUrl: String?) -> ArtistCrate {
        ArtistCrate(
            id: deezerId,
            artistName: name,
            artistSpotifyId: String(deezerId),
            provider: "deezer",
            providerArtistId: String(deezerId),
            price: 100,
            dropCount: 10,
            imageUrl: imageUrl ?? "https://api.deezer.com/artist/\(deezerId)/image?size=big"
        )
    }

    /// Shown on the test screen when the server has no list yet.
    private static let previewArtists: [ArtistCrate] = [
        crate(name: "Taylor Swift", deezerId: 12246, imageUrl: nil),
        crate(name: "Drake", deezerId: 246791, imageUrl: nil),
        crate(name: "The Weeknd", deezerId: 4050205, imageUrl: nil),
        crate(name: "Ariana Grande", deezerId: 1562681, imageUrl: nil),
        crate(name: "Kendrick Lamar", deezerId: 525046, imageUrl: nil),
        crate(name: "Sabrina Carpenter", deezerId: 1176900, imageUrl: nil)
    ]

    private struct ClaimRequest: Encodable {
        let provider: String
        let providerArtistId: String
        let artistName: String
        let imageUrl: String?
    }

    private struct ClaimResponse: Decodable {
        let status: String
        let code: String?
        let message: String?
        let purchaseId: Int?
    }

    /// Asks the server for the chosen artist's pack. Safe to call again: the server gives one pack
    /// per account and returns the same one on a retry.
    func claimCrate() async -> ClaimOutcome {
        guard let artist = chosenArtist else { return .notEligible }
        do {
            let response: ClaimResponse = try await EdgeFunctionClient.call(
                "onboarding-claim-crate",
                body: ClaimRequest(
                    provider: artist.provider ?? "deezer",
                    providerArtistId: artist.providerArtistId ?? artist.artistSpotifyId,
                    artistName: artist.artistName,
                    imageUrl: artist.imageUrl
                )
            )
            switch response.status {
            case "granted":
                return .granted(purchaseId: response.purchaseId)
            case "not_granted":
                return .notEligible
            default:
                return .failed(response.message ?? "We couldn't get your pack ready.")
            }
        } catch {
            print("⚠️ [Onboarding] Claim failed: \(error)")
            return .failed("We couldn't get your pack ready. Check your connection and try again.")
        }
    }
}
