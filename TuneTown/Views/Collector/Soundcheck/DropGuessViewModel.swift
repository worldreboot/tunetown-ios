import Foundation
import UIKit

/// Drives "Name that song" for one crate card: plays the server-cut clip for the current stage
/// (again on every new stage), lists and searches the crate artist's songs, and sends guesses and
/// skips. The server decides everything; this shows what it says and reports the finished guess.
@MainActor
final class DropGuessViewModel: ObservableObject {
    @Published private(set) var state: DropGuessState
    @Published private(set) var isLoadingClip = false
    @Published private(set) var isSubmitting = false
    @Published private(set) var isSearching = false
    /// The artist's whole song list, shown before the player types.
    @Published private(set) var allSongs: [SoundcheckSearchResult] = []
    /// Songs from the server for the typed query, when the full list may be cut short.
    @Published private(set) var searchResults: [SoundcheckSearchResult]?
    @Published var query = "" {
        didSet { if query != oldValue { scheduleSearch() } }
    }
    @Published var errorMessage: String?
    /// "Not that one" after a wrong answer, cleared on the next clip.
    @Published private(set) var feedback: String?
    /// Set once the guess has ended, for the short result banner before the card reveal.
    @Published private(set) var outcome: DropGuessState?
    /// When the current stage's time runs out. Nil until the stage's clip has loaded, so loading
    /// isn't counted against the player.
    @Published private(set) var stageDeadline: Date?
    /// How long a stage lasts, for the countdown bar.
    @Published private(set) var stageSeconds: Double = 30

    let player = PreviewPlayer()

    private let onFinished: (DropGuessState) -> Void
    /// Clips already fetched, by stage, so replaying a stage doesn't download again.
    private var clips: [Int: Data] = [:]
    private var searchTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?
    private var hasStarted = false
    private var hasFinished = false

    /// The server lists at most this many songs for an empty query; at that size the list may be
    /// cut short, so typed searches go to the server as well.
    private let fullListLimit = 300

    init(state: DropGuessState, onFinished: @escaping (DropGuessState) -> Void) {
        self.state = state
        self.onFinished = onFinished
    }

    /// The songs to show: nothing until something is typed, then the artist's songs that match it
    /// (or the server's results). The full list is never shown, so the screen opens on the search
    /// bar alone and the player has to recall the song.
    var visibleSongs: [SoundcheckSearchResult] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        if let searchResults { return searchResults }
        return allSongs.filter {
            $0.title.localizedCaseInsensitiveContains(text)
                || ($0.albumTitle?.localizedCaseInsensitiveContains(text) ?? false)
        }
    }

    var clipSeconds: String {
        SoundcheckShare.seconds(state.stages[state.currentStage])
    }

    var skipTitle: String {
        if state.isLastStage { return "Give up — keep it as \(RarityColors.displayName(for: "common"))" }
        let next = state.currentStage + 1
        let rarity = DropGuessRules.rarity(forStage: next, rarities: state.rarities)
        return "Skip — hear \(SoundcheckShare.seconds(state.stages[next])) (\(RarityColors.displayName(for: rarity)))"
    }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        if state.isFinished {
            finish(state)
            return
        }
        Task { await loadSongList() }
        await playCurrentClip()
    }

    /// Plays the current stage's clip (or stops it when it is playing).
    func togglePlay() async {
        if player.isPlaying {
            player.stop()
            return
        }
        await playCurrentClip()
    }

    func guess(_ song: SoundcheckSearchResult) async {
        guard state.isPlaying, !isSubmitting else { return }
        let stage = state.currentStage
        let guessId = state.guessId
        await submit(answer: song.title) {
            try await DropGuessService.guess(guessId: guessId, stage: stage, trackId: song.trackId)
        }
    }

    func skip() async {
        guard state.isPlaying, !isSubmitting else { return }
        let stage = state.currentStage
        let guessId = state.guessId
        await submit(answer: nil) {
            try await DropGuessService.skip(guessId: guessId, stage: stage)
        }
    }

    func stop() {
        player.stop()
        searchTask?.cancel()
        timeoutTask?.cancel()
    }

    // MARK: - Private

    private func playCurrentClip() async {
        guard state.isPlaying else { return }
        let stage = state.currentStage
        if let cached = clips[stage] {
            player.play(clip: cached)
            return
        }
        isLoadingClip = true
        defer { isLoadingClip = false }
        do {
            let response = try await DropGuessService.clip(guessId: state.guessId)
            if response.noPreview == true {
                // Nothing to play: the server has finished the guess at the card's normal rarity.
                if let finished = response.state {
                    finish(finished)
                } else {
                    await refreshState()
                }
                return
            }
            guard let data = response.clipData, !data.isEmpty else {
                errorMessage = "We couldn't load this clip. Tap play to try again."
                return
            }
            clips[response.stage ?? stage] = data
            // Only play it if the player is still on that stage.
            if state.isPlaying && state.currentStage == stage {
                player.play(clip: data)
                startClock(stage: stage, total: response.stageSeconds, left: response.secondsLeft)
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Starts the countdown for a stage whose clip has just arrived. The server's clock (started
    /// when it first sent the clip) says how long is left; a server without the limit gets the
    /// same 30 seconds counted here.
    private func startClock(stage: Int, total: Double?, left: Double?) {
        guard stageDeadline == nil else { return }
        let seconds = total ?? 30
        stageSeconds = seconds
        let remaining = max(0, left ?? seconds)
        stageDeadline = Date().addingTimeInterval(remaining)
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
            if Task.isCancelled { return }
            await self?.timeOut(stage: stage)
        }
    }

    /// The stage's time is up: move on as a skip. If an answer is already on its way, that
    /// answer decides instead (the server allows a few seconds for it to arrive).
    private func timeOut(stage: Int) async {
        guard state.isPlaying, state.currentStage == stage, !hasFinished, !isSubmitting else { return }
        let guessId = state.guessId
        await submit(answer: nil, timedOut: true) {
            try await DropGuessService.skip(guessId: guessId, stage: stage)
        }
    }

    private func clearClock() {
        timeoutTask?.cancel()
        timeoutTask = nil
        stageDeadline = nil
    }

    private func submit(
        answer: String?,
        timedOut: Bool = false,
        _ call: @escaping () async throws -> DropGuessSubmitResponse
    ) async {
        isSubmitting = true
        player.stop()
        let previousStage = state.currentStage
        do {
            let response = try await call()
            isSubmitting = false
            errorMessage = nil
            guard let updated = response.state else {
                await refreshState()
                return
            }
            apply(
                updated,
                previousStage: previousStage,
                wrongAnswer: response.correct == false ? answer : nil,
                timedOut: timedOut || response.timedOut == true
            )
        } catch {
            isSubmitting = false
            // A retried or stale answer (stage_mismatch): show where the server is now.
            if let collectorError = error as? CollectorError, collectorError.code == "stage_mismatch" {
                errorMessage = nil
            } else {
                errorMessage = error.localizedDescription
            }
            await refreshState()
        }
    }

    private func apply(_ updated: DropGuessState, previousStage: Int, wrongAnswer: String?, timedOut: Bool = false) {
        state = updated
        query = ""
        searchResults = nil
        if updated.isFinished {
            finish(updated)
            return
        }
        if updated.currentStage != previousStage {
            // A new stage gets a fresh clock once its clip arrives.
            clearClock()
        }
        if timedOut {
            feedback = "Time\u{2019}s up"
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        } else if let wrongAnswer {
            feedback = "Not \u{201C}\(wrongAnswer)\u{201D}"
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        } else {
            feedback = nil
        }
        if updated.currentStage != previousStage {
            Task { await playCurrentClip() }
        }
    }

    private func refreshState() async {
        do {
            if let refreshed = try await DropGuessService.state(guessId: state.guessId) {
                let previousStage = state.currentStage
                apply(refreshed, previousStage: previousStage, wrongAnswer: nil)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Shows the result banner for a moment, then hands the finished guess to the crate flow.
    private func finish(_ finished: DropGuessState) {
        guard !hasFinished else { return }
        hasFinished = true
        state = finished
        player.stop()
        searchTask?.cancel()
        clearClock()
        outcome = finished
        if finished.isWon {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: finished.isNoPreview ? 2_400_000_000 : 1_500_000_000)
            guard let self else { return }
            self.onFinished(finished)
        }
    }

    private func loadSongList() async {
        isSearching = true
        defer { isSearching = false }
        do {
            allSongs = try await SoundcheckService.search("", guessId: state.guessId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Filters the list as the player types. Only when the list may be cut short does it also ask
    /// the server, a moment after typing stops.
    private func scheduleSearch() {
        searchTask?.cancel()
        searchResults = nil
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard allSongs.count >= fullListLimit || allSongs.isEmpty, text.count >= 2 else {
            isSearching = false
            return
        }
        let guessId = state.guessId
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
            await self?.runSearch(text, guessId: guessId)
        }
    }

    private func runSearch(_ text: String, guessId: DropGuessID) async {
        isSearching = true
        defer { isSearching = false }
        do {
            let found = try await SoundcheckService.search(text, guessId: guessId)
            if !Task.isCancelled { searchResults = found }
        } catch {
            if !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }
}
