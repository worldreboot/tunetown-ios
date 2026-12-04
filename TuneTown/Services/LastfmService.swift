import AuthenticationServices
import Foundation
import Supabase
import UIKit

extension Notification.Name {
    /// Posted when the Last.fm link or listening meter changed. `object` is the new `ListeningStatus`.
    static let listeningStatusDidChange = Notification.Name("TuneTown.listeningStatusDidChange")
}

/// Listening rewards: the player links Last.fm, and every `playsPerPack` plays earns a free crate
/// from the artist they played most (server: lastfm-connect, lastfm-callback, lastfm-sync and
/// record_lastfm_plays). Only plays after linking count, up to `dailyPlayCap` a day.
struct ListeningStatus: Decodable, Equatable {
    let connected: Bool
    let username: String?
    let playsTowardPack: Int
    let playsPerPack: Int
    let playsToday: Int
    let dailyPlayCap: Int
    let packsEarned: Int
    let topArtist: String?
    let lastSyncedAt: String?

    // Only set on a sync.
    let synced: Bool?
    let playsCounted: Int?
    let packsGranted: [ListeningPackGrant]?
    /// "private_profile" (Last.fm hides their listening) or "lastfm_unavailable".
    let problem: String?

    var fraction: Double {
        playsPerPack > 0 ? min(1, max(0, Double(playsTowardPack) / Double(playsPerPack))) : 0
    }

    var playsToGo: Int { max(0, playsPerPack - playsTowardPack) }

    var reachedDailyCap: Bool { playsToday >= dailyPlayCap }
}

struct ListeningPackGrant: Decodable, Equatable {
    let purchaseId: Int
    let crateId: Int
    let artistName: String
    let artistImageUrl: String?
}

enum LastfmLinkError: LocalizedError {
    case cancelled
    case expired
    case alreadyLinked
    case notConfigured
    case tooManyAttempts
    case failed

    var errorDescription: String? {
        switch self {
        case .cancelled: return nil
        case .expired: return "That took too long. Please try again."
        case .alreadyLinked: return "That Last.fm account is already linked to another TuneTown player."
        case .notConfigured: return "Last.fm linking isn't available right now."
        case .tooManyAttempts: return "Too many tries. Please wait a few minutes."
        case .failed: return "Couldn't link Last.fm. Please try again."
        }
    }
}

/// Listening rewards are off for now: since December 1, 2026 Last.fm only shares listening history
/// with apps whose API key owner pays for Pro, and only for non-commercial use without its written
/// consent. Set to true to bring back the Home card, the Settings row and the syncs.
enum ListeningRewards {
    static let isEnabled = false
}

@MainActor
final class LastfmService {
    static let shared = LastfmService()

    private let webAuth = LastfmWebAuth()

    private init() {}

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    func fetchStatus() async throws -> ListeningStatus {
        let response = try await SupabaseManager.client.rpc("get_lastfm_status").execute()
        return try Self.decoder.decode(ListeningStatus.self, from: response.data)
    }

    /// Counts new plays and grants any crates they earned. Cheap to call often: the server fetches
    /// from Last.fm at most once a minute and otherwise just returns the status.
    func sync() async throws -> ListeningStatus {
        struct Empty: Encodable {}
        let status: ListeningStatus = try await EdgeFunctionClient.call("lastfm-sync", body: Empty())
        NotificationCenter.default.post(name: .listeningStatusDidChange, object: status)
        return status
    }

    /// Opens Last.fm's sign-in page; returns the status once the player approved and the account is
    /// linked. Throws `LastfmLinkError.cancelled` if they closed the page.
    func connect() async throws -> ListeningStatus {
        struct Empty: Encodable {}
        struct ConnectResponse: Decodable { let authUrl: String }

        let start: ConnectResponse
        do {
            start = try await EdgeFunctionClient.call("lastfm-connect", body: Empty())
        } catch EdgeFunctionError.httpError(let status, _) {
            switch status {
            case 429: throw LastfmLinkError.tooManyAttempts
            case 503: throw LastfmLinkError.notConfigured
            default: throw LastfmLinkError.failed
            }
        }
        guard let authURL = URL(string: start.authUrl) else { throw LastfmLinkError.failed }

        let callback = try await webAuth.start(url: authURL, callbackScheme: "tune64")
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in items.first(where: { $0.name == name })?.value }

        guard value("status") == "connected" else {
            switch value("reason") {
            case "cancelled": throw LastfmLinkError.cancelled
            case "expired": throw LastfmLinkError.expired
            case "already_linked": throw LastfmLinkError.alreadyLinked
            case "not_configured": throw LastfmLinkError.notConfigured
            default: throw LastfmLinkError.failed
            }
        }

        let status = try await fetchStatus()
        NotificationCenter.default.post(name: .listeningStatusDidChange, object: status)
        return status
    }

    func disconnect() async throws -> ListeningStatus {
        let response = try await SupabaseManager.client.rpc("disconnect_lastfm").execute()
        let status = try Self.decoder.decode(ListeningStatus.self, from: response.data)
        NotificationCenter.default.post(name: .listeningStatusDidChange, object: status)
        return status
    }
}

/// Shows a web page in the system sign-in sheet until it redirects to `callbackScheme://`.
final class LastfmWebAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    private var anchor: ASPresentationAnchor?

    @MainActor
    func start(url: URL, callbackScheme: String) async throws -> URL {
        anchor = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)

        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { [weak self] callbackURL, error in
                self?.session = nil
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: LastfmLinkError.cancelled)
                } else {
                    continuation.resume(throwing: error ?? LastfmLinkError.failed)
                }
            }
            session.presentationContextProvider = self
            self.session = session
            if !session.start() {
                self.session = nil
                continuation.resume(throwing: LastfmLinkError.failed)
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        anchor ?? ASPresentationAnchor()
    }
}
