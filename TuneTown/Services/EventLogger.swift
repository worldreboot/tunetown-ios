import Foundation
import Supabase
import SuperwallKit
import UIKit

/// The server flags that are not collector-loop features.
enum AppFlag: String {
    /// Our own analytics events are stored (`log_app_events`). Off: nothing is sent.
    case appEvents = "app_events"
    /// Our own paywall screens and purchases, in place of Superwall's.
    case nativePaywalls = "native_paywalls"
    /// The goal picker searches every artist, not only the ones the player collects.
    case goalAnyArtist = "goal_any_artist"
    /// "Who invited you?" on the username screen.
    case inviteUsernameEntry = "invite_username_entry"
}

/// Records what the player does (opened the app, saw a paywall, started a purchase...) in our own
/// `app_events` table, so retention and paywall numbers don't depend on a paywall SDK.
///
/// Events wait in a queue kept on disk and are sent in batches to `log_app_events`, which stores
/// them under the signed-in player. Nothing is sent while signed out or while the `app_events`
/// flag is off. An event carries no personal details: a name, a few plain properties, a time.
@MainActor
final class EventLogger {
    static let shared = EventLogger()

    /// One property value: text, a number, or yes/no.
    enum Value: Codable, Equatable {
        case string(String)
        case number(Double)
        case bool(Bool)

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let bool = try? container.decode(Bool.self) {
                self = .bool(bool)
            } else if let number = try? container.decode(Double.self) {
                self = .number(number)
            } else {
                self = .string(try container.decode(String.self))
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .string(let value): try container.encode(value)
            case .number(let value): try container.encode(value)
            case .bool(let value): try container.encode(value)
            }
        }
    }

    private struct Event: Codable {
        let id: String
        let name: String
        let props: [String: Value]
        let at: String
    }

    private struct Batch: Encodable {
        let p_events: [Event]
    }

    private static let maxQueued = 500
    private static let batchSize = 50
    /// Away this long, and coming back counts as opening the app again.
    private static let sessionGap: TimeInterval = 30 * 60
    private static let lastActiveKey = "TuneTown_EventLogger_LastActiveAt"

    private var queue: [Event] = []
    private var isFlushing = false
    private var flushTimer: Timer?
    /// When the app last came to the front, to say how long it stayed there.
    private var activeSince: Date?
    private let fileURL: URL
    private let timestamps: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
    private let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private let appBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""

    private init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        fileURL = folder.appendingPathComponent("event-queue.json")
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([Event].self, from: data) {
            queue = saved
        }
    }

    // MARK: - Recording

    /// Records an event. Names are lowercase with underscores ("paywall_shown").
    func log(_ name: String, _ props: [String: Value] = [:]) {
        var all = props
        all["app_version"] = .string(appVersion)
        all["app_build"] = .string(appBuild)
        queue.append(Event(id: UUID().uuidString.lowercased(), name: name, props: all, at: timestamps.string(from: Date())))
        if queue.count > Self.maxQueued {
            queue.removeFirst(queue.count - Self.maxQueued)
        }
        save()
        if queue.count >= Self.batchSize {
            Task { await flush() }
        }
    }

    /// Call from anywhere, on any thread.
    nonisolated static func log(_ name: String, _ props: [String: Value] = [:]) {
        Task { @MainActor in shared.log(name, props) }
    }

    // MARK: - App lifecycle

    /// The app came to the front. Counts as an app open when it has been away a while (or was
    /// just launched), which is what retention is measured from.
    func appBecameActive() {
        let now = Date().timeIntervalSince1970
        let last = UserDefaults.standard.double(forKey: Self.lastActiveKey)
        if last == 0 || now - last > Self.sessionGap {
            log("app_open", ["first_open": .bool(last == 0)])
        }
        UserDefaults.standard.set(now, forKey: Self.lastActiveKey)
        if activeSince == nil { activeSince = Date() }

        if flushTimer == nil {
            flushTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
                Task { @MainActor in await EventLogger.shared.flush() }
            }
        }
        Task { await flush() }
    }

    /// The app left the screen: send what is waiting while there is still time.
    func appWentToBackground() {
        if let activeSince {
            log("app_background", ["seconds": .number(Date().timeIntervalSince(activeSince).rounded())])
            self.activeSince = nil
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastActiveKey)
        flushTimer?.invalidate()
        flushTimer = nil

        let application = UIApplication.shared
        var task: UIBackgroundTaskIdentifier = .invalid
        task = application.beginBackgroundTask {
            application.endBackgroundTask(task)
            task = .invalid
        }
        Task {
            await flush()
            if task != .invalid {
                application.endBackgroundTask(task)
                task = .invalid
            }
        }
    }

    // MARK: - Sending

    func flush() async {
        guard !isFlushing, !queue.isEmpty else { return }
        // Events belong to a player: held until someone is signed in.
        guard (try? await SupabaseManager.client.auth.session) != nil else { return }

        isFlushing = true
        defer { isFlushing = false }

        let flags = FeatureFlagService.shared
        if !flags.hasLoaded { await flags.load() }
        guard flags.hasLoaded else { return }
        guard flags.isOn(AppFlag.appEvents) else {
            // Switched off on the server: nothing would be stored, so nothing is kept.
            queue.removeAll()
            save()
            return
        }

        while !queue.isEmpty {
            let batch = Array(queue.prefix(Self.batchSize))
            do {
                try await SupabaseManager.client
                    .rpc("log_app_events", params: Batch(p_events: batch))
                    .execute()
            } catch {
                // Kept for the next try (no connection, signed out meanwhile...).
                print("⚠️ [EventLogger] Could not send events: \(error)")
                return
            }
            let sent = Set(batch.map(\.id))
            queue.removeAll { sent.contains($0.id) }
            save()
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(queue) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

// MARK: - Superwall's paywall, in our events

/// While Superwall still shows the paywalls, its paywall and purchase moments are recorded as our
/// own events, so our numbers can be checked against its dashboard before it is removed.
final class SuperwallEventBridge: SuperwallDelegate {
    static let shared = SuperwallEventBridge()

    private init() {}

    private func props(_ info: PaywallInfo, product: String? = nil) -> [String: EventLogger.Value] {
        var props: [String: EventLogger.Value] = [
            "provider": .string("superwall"),
            "paywall": .string(info.name),
        ]
        if let placement = info.presentedByPlacementWithName {
            props["placement"] = .string(placement)
        }
        if let product {
            props["product"] = .string(product)
        }
        return props
    }

    func handleSuperwallEvent(withInfo eventInfo: SuperwallEventInfo) {
        switch eventInfo.event {
        case .paywallOpen(let info):
            EventLogger.log("paywall_shown", props(info))
        case .paywallClose(let info):
            EventLogger.log("paywall_dismissed", props(info))
        case .transactionStart(let product, let info):
            EventLogger.log("purchase_started", props(info, product: product.productIdentifier))
        case .transactionComplete(_, let product, _, let info):
            EventLogger.log("purchase_completed", props(info, product: product.productIdentifier))
        case .transactionAbandon(let product, let info):
            EventLogger.log("purchase_cancelled", props(info, product: product.productIdentifier))
        case .transactionFail(_, let info):
            EventLogger.log("purchase_failed", props(info))
        case .transactionRestore(_, let info):
            EventLogger.log("purchase_restored", props(info))
        default:
            break
        }
    }
}
