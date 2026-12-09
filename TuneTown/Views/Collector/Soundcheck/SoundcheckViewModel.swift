import Foundation

/// Drives the Soundcheck screen: loads today's puzzle, plays the server-cut clip for the current
/// stage, searches songs, and sends guesses and skips. Everything that decides the result happens
/// on the server; this only shows what it says.
@MainActor
final class SoundcheckViewModel: ObservableObject {
    @Published private(set) var puzzle: SoundcheckPuzzle?
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingClip = false
    @Published private(set) var isSubmitting = false
    @Published private(set) var isSearching = false
    @Published private(set) var results: [SoundcheckSearchResult] = []
    @Published var query = "" {
        didSet { if query != oldValue { scheduleSearch() } }
    }
    @Published var errorMessage: String?
    /// The card just won, shown full screen until dismissed.
    @Published var revealedCard: GrantedCard?

    let player = PreviewPlayer()

    /// Clips already fetched, by "<state>-<stage>", so replaying a stage doesn't download again.
    private var clips: [String: Data] = [:]
    private var searchTask: Task<Void, Never>?

    var shareText: String? {
        guard let puzzle, !puzzle.isPlaying, let date = puzzle.puzzleDate else { return nil }
        return SoundcheckShare.text(
            date: date,
            guesses: puzzle.guesses ?? [],
            stagesMs: puzzle.stages,
            solvedStage: puzzle.solvedStage
        )
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            puzzle = try await SoundcheckService.start()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Plays the clip for the current stage (or stops it when it is playing).
    func togglePlay() async {
        if player.isPlaying {
            player.stop()
            return
        }
        guard let puzzle else { return }
        let key = "\(puzzle.state ?? "")-\(puzzle.currentStage)"
        if let cached = clips[key] {
            player.play(clip: cached)
            return
        }
        isLoadingClip = true
        defer { isLoadingClip = false }
        do {
            let data = try await SoundcheckService.clip()
            clips[key] = data
            player.play(clip: data)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func guess(_ result: SoundcheckSearchResult) async {
        guard let puzzle, puzzle.isPlaying else { return }
        await submit { try await SoundcheckService.guess(trackId: result.trackId, stage: puzzle.currentStage) }
    }

    func skip() async {
        guard let puzzle, puzzle.isPlaying else { return }
        await submit { try await SoundcheckService.skip(stage: puzzle.currentStage) }
    }

    func stop() {
        player.stop()
        searchTask?.cancel()
    }

    private func submit(_ call: () async throws -> SoundcheckPuzzle) async {
        isSubmitting = true
        defer { isSubmitting = false }
        player.stop()
        do {
            let updated = try await call()
            puzzle = updated
            errorMessage = nil
            searchTask?.cancel()
            query = ""
            results = []
            if updated.isWon, let card = updated.card {
                revealedCard = card
            }
        } catch {
            errorMessage = error.localizedDescription
            // The server's state may have moved on (a retried guess, a new day): show it.
            if let refreshed = try? await SoundcheckService.start() {
                puzzle = refreshed
            }
        }
    }

    /// Searches a moment after typing stops, so each keystroke doesn't call the server.
    private func scheduleSearch() {
        searchTask?.cancel()
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else {
            results = []
            isSearching = false
            return
        }
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
            await self?.runSearch(text)
        }
    }

    private func runSearch(_ text: String) async {
        isSearching = true
        defer { isSearching = false }
        do {
            let found = try await SoundcheckService.search(text)
            if !Task.isCancelled { results = found }
        } catch {
            if !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }
}
