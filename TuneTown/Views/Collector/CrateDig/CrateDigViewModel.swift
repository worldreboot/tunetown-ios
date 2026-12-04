import SwiftUI

/// Drives crate digging: the genre crate picker, flipping through a dig's sleeves, peeks, the
/// pull, the reveal, and the crate turned face up.
@MainActor
final class CrateDigViewModel: ObservableObject {
    enum Phase: Equatable {
        case loading
        case picker
        case digging
        case revealing(GrantedCard)
        case faceUp
    }

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var crates: [DigCrate] = []
    @Published private(set) var freeTokensLeft = 0
    @Published private(set) var tokenCost: Double = 150
    @Published private(set) var nextPullCost: Double = 0
    @Published private(set) var balance: Double?
    /// The dig in progress, or the one just pulled (with its sleeves face up).
    @Published private(set) var session: DigSession?
    /// The sleeve at the front of the crate.
    @Published var centredIndex = 0
    @Published private(set) var busyAction: String?
    @Published var errorMessage: String?

    var openSession: DigSession? { session?.isOpen == true ? session : nil }

    func load() async {
        errorMessage = nil
        do {
            let response = try await CrateDigService.crates()
            crates = response.crates ?? []
            freeTokensLeft = response.freeTokensLeft ?? 0
            tokenCost = response.tokenCost ?? tokenCost
            nextPullCost = response.nextPullCost ?? tokenCost
            balance = response.balance
            session = response.openSession
            phase = .picker
        } catch {
            errorMessage = error.localizedDescription
            phase = .picker
        }
    }

    /// Opens a crate. With a dig already open in another crate, `abandonOpen` leaves it.
    func start(_ crate: DigCrate, abandonOpen: Bool = false) async {
        if let open = openSession, open.bucket == crate.key, !abandonOpen {
            resume()
            return
        }
        busyAction = "start"
        errorMessage = nil
        defer { busyAction = nil }
        do {
            let response = try await CrateDigService.start(bucket: crate.key, abandonOpen: abandonOpen)
            guard let started = response.session else { return }
            apply(started)
            centredIndex = 0
            phase = .digging
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func resume() {
        guard openSession != nil else { return }
        errorMessage = nil
        phase = .digging
    }

    func backToCrates() {
        errorMessage = nil
        phase = .picker
        Task { await load() }
    }

    func peek(_ attribute: DigAttribute) async {
        guard let current = openSession, busyAction == nil else { return }
        if current.peek(at: centredIndex, attribute: attribute.rawValue) != nil { return }
        busyAction = "peek-\(attribute.rawValue)"
        errorMessage = nil
        defer { busyAction = nil }
        do {
            let response = try await CrateDigService.peek(sessionId: current.sessionId, index: centredIndex, attribute: attribute)
            if let updated = response.session { apply(updated) }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } catch {
            handle(error)
        }
    }

    func pull() async {
        guard let current = openSession, busyAction == nil else { return }
        busyAction = "pull"
        errorMessage = nil
        defer { busyAction = nil }
        do {
            let response = try await CrateDigService.pull(sessionId: current.sessionId, index: centredIndex, maxCost: current.nextPullCost)
            guard let pulled = response.session, let card = response.card ?? pulled.card else { return }
            apply(pulled)
            phase = .revealing(card)
        } catch {
            handle(error)
        }
    }

    func finishReveal() {
        phase = .faceUp
    }

    func isBusy(_ action: String) -> Bool { busyAction == action }

    private func apply(_ updated: DigSession) {
        session = updated
        balance = updated.balance ?? balance
        freeTokensLeft = updated.freeTokensLeft
        tokenCost = updated.tokenCost
        nextPullCost = updated.nextPullCost
    }

    private func handle(_ error: Error) {
        errorMessage = error.localizedDescription
        // The dig ended elsewhere (another device, or the token price moved): refresh what we show.
        if let collectorError = error as? CollectorError,
           ["session_not_found", "session_closed", "cost_changed"].contains(collectorError.code) {
            Task {
                let message = errorMessage
                await refreshOpenSession()
                errorMessage = message
            }
        }
    }

    private func refreshOpenSession() async {
        guard let response = try? await CrateDigService.crates() else { return }
        crates = response.crates ?? crates
        freeTokensLeft = response.freeTokensLeft ?? freeTokensLeft
        nextPullCost = response.nextPullCost ?? nextPullCost
        balance = response.balance ?? balance
        if let open = response.openSession {
            session = open
        } else {
            session = nil
            phase = .picker
        }
    }
}
