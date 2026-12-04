import Foundation
import UIKit

/// How two neighbouring slots flow into each other, worked out on the phone from the cards' stats
/// so the meter reacts instantly. The server decides the real score (mixtape-submit).
enum SlotTransition: Equatable {
    case empty
    case smooth(String)
    case rough(String)
    case unknown
}

@MainActor
final class MixtapesViewModel: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable {
        case build = "Build"
        case vote = "Vote"
        case ranks = "Ranks"
        var id: String { rawValue }
    }

    @Published var tab: Tab = .build
    @Published private(set) var today: MixtapeTodayResponse?
    @Published private(set) var isLoading = false
    @Published private(set) var loadError: String?

    // Builder
    @Published private(set) var slots: [MixtapePickableCard?] = Array(repeating: nil, count: 5)
    @Published private(set) var myCards: [MixtapePickableCard] = []
    @Published private(set) var stats: [String: TrackStats] = [:]
    @Published private(set) var cardsLoading = false
    @Published private(set) var cardsError: String?
    @Published private(set) var preview: MixtapeBreakdown?
    @Published private(set) var previewLoading = false
    @Published private(set) var isSubmitting = false
    @Published private(set) var submitError: String?

    // Voting
    @Published private(set) var pair: [VoteMixtape]?
    @Published private(set) var pairLoading = false
    @Published private(set) var pairLoaded = false
    @Published private(set) var votesLeft: Int?
    @Published private(set) var voteError: String?
    @Published private(set) var isVoting = false

    private var previewTask: Task<Void, Never>?

    var tournament: MixtapeTournament? { today?.tournament }
    var config: MixtapeConfig? { today?.config }
    var myMixtape: MyMixtape? { today?.myMixtape }
    var slotCount: Int { config?.slots ?? 5 }
    var filledDropIds: [Int] { slots.compactMap { $0?.id } }
    var isComplete: Bool { filledDropIds.count == slotCount }

    // MARK: - Loading

    func load() async {
        isLoading = true
        loadError = nil
        do {
            let response = try await MixtapeService.today()
            today = response
            votesLeft = response.votesLeft
            if let slots = response.config?.slots, slots != self.slots.count {
                self.slots = Array(repeating: nil, count: slots)
            }
            if response.myMixtape != nil, tab == .build, response.tournament?.isSubmitting == false {
                tab = .vote
            }
        } catch {
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    func loadCardsIfNeeded() async {
        guard myCards.isEmpty, !cardsLoading else { return }
        cardsLoading = true
        cardsError = nil
        do {
            let cards = try await MixtapeService.myCards()
            myCards = cards
            let found = try await MixtapeService.stats(trackIds: cards.map(\.spotifyTrackId))
            stats.merge(found) { _, new in new }
        } catch {
            cardsError = error.localizedDescription
        }
        cardsLoading = false
    }

    // MARK: - Builder

    func stats(for card: MixtapePickableCard?) -> TrackStats? {
        guard let card else { return nil }
        return stats[card.spotifyTrackId]
    }

    /// Whether a card can go in a slot: not already used, and not the same song as another slot.
    func canPick(_ card: MixtapePickableCard, for slot: Int) -> Bool {
        for (index, other) in slots.enumerated() where index != slot {
            guard let other else { continue }
            if other.id == card.id || other.spotifyTrackId == card.spotifyTrackId { return false }
        }
        return true
    }

    func set(_ card: MixtapePickableCard?, at slot: Int) {
        guard slots.indices.contains(slot) else { return }
        slots[slot] = card
        submitError = nil
        schedulePreview()
    }

    func move(from slot: Int, by offset: Int) {
        let target = slot + offset
        guard slots.indices.contains(slot), slots.indices.contains(target) else { return }
        slots.swapAt(slot, target)
        schedulePreview()
    }

    func transition(after slot: Int) -> SlotTransition {
        guard slots.indices.contains(slot + 1),
              let a = slots[slot], let b = slots[slot + 1] else { return .empty }
        guard let sa = stats(for: a), let sb = stats(for: b) else { return .unknown }
        let smoothBpm = config?.smoothBpm ?? 3
        if let ba = sa.bpm, let bb = sb.bpm {
            let diff = abs(ba - bb)
            if Double(diff) <= smoothBpm { return .smooth(diff == 0 ? "Same BPM" : "\(diff) BPM apart") }
            if let ga = sa.genre, let gb = sb.genre, ga.lowercased() == gb.lowercased() {
                return .smooth("Both \(ga)")
            }
            return .rough("\(diff) BPM apart")
        }
        if let ga = sa.genre, let gb = sb.genre, ga.lowercased() == gb.lowercased() {
            return .smooth("Both \(ga)")
        }
        return .unknown
    }

    /// Asks the server to score what's in the slots so far, a moment after the last change.
    private func schedulePreview() {
        previewTask?.cancel()
        let ids = filledDropIds
        guard let tournamentId = tournament?.id, !ids.isEmpty else {
            preview = nil
            previewLoading = false
            return
        }
        previewLoading = true
        previewTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            if Task.isCancelled { return }
            do {
                let breakdown = try await MixtapeService.preview(tournamentId: tournamentId, dropIds: ids)
                if Task.isCancelled { return }
                self?.preview = breakdown
            } catch {
                if Task.isCancelled { return }
                self?.preview = nil
                self?.submitError = error.localizedDescription
            }
            self?.previewLoading = false
        }
    }

    func submit() async {
        guard let tournamentId = tournament?.id, isComplete, !isSubmitting else { return }
        isSubmitting = true
        submitError = nil
        do {
            _ = try await MixtapeService.submit(tournamentId: tournamentId, dropIds: filledDropIds)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            await load()
        } catch {
            submitError = error.localizedDescription
        }
        isSubmitting = false
    }

    // MARK: - Voting

    func loadPair() async {
        guard let tournamentId = tournament?.id, !pairLoading else { return }
        pairLoading = true
        voteError = nil
        do {
            let response = try await MixtapeService.votePair(tournamentId: tournamentId)
            pair = response.pair
            votesLeft = response.votesLeft ?? votesLeft
        } catch {
            pair = nil
            voteError = error.localizedDescription
        }
        pairLoaded = true
        pairLoading = false
    }

    func vote(for winner: VoteMixtape) async {
        guard let pair, pair.count == 2, !isVoting,
              let loser = pair.first(where: { $0.id != winner.id }) else { return }
        isVoting = true
        voteError = nil
        do {
            let response = try await MixtapeService.vote(winnerId: winner.id, loserId: loser.id)
            votesLeft = response.votesLeft
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            self.pair = nil
            isVoting = false
            await loadPair()
            return
        } catch let error as CollectorError where error.code == "pair_not_offered" || error.code == "already_voted" {
            // The matchup went stale; move on to a fresh one.
            isVoting = false
            await loadPair()
            return
        } catch {
            voteError = error.localizedDescription
        }
        isVoting = false
    }
}
