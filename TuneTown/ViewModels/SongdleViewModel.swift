import Foundation

@MainActor
final class SongdleViewModel: ObservableObject {
    @Published var isLoading = false
    @Published var isSubmitting = false
    @Published var errorMessage: String?
    @Published var puzzleDate: String?
    @Published var maxAttempts = 6
    @Published var status: SongdleGameStatus = .playing
    @Published var attempts: [SongdleAttempt] = []
    @Published var clues = SongdleClues(tempo: nil, coverUrl: nil, initials: nil)
    @Published var reveal: SongdleTrack?
    @Published var searchText = ""
    @Published var searchResults: [SongdleTrack] = []
    @Published var selectedTrack: SongdleTrack?
    
    private let service: SongdleService
    private var searchTask: Task<Void, Never>?
    
    init(service: SongdleService = .shared) {
        self.service = service
    }
    
    var attemptsRemaining: Int {
        max(maxAttempts - attempts.count, 0)
    }
    
    var canSubmit: Bool {
        selectedTrack != nil && status == .playing && !isSubmitting
    }
    
    func load() async {
        isLoading = true
        errorMessage = nil
        do {
            apply(try await service.start())
        } catch {
            errorMessage = readableError(error)
        }
        isLoading = false
    }
    
    func updateSearchText(_ text: String) {
        searchText = text
        selectedTrack = nil
        searchTask?.cancel()
        
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            searchResults = []
            return
        }
        
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled, let self else { return }
            do {
                let results = try await service.search(query: trimmed)
                guard !Task.isCancelled else { return }
                searchResults = results
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = readableError(error)
            }
        }
    }
    
    func select(_ track: SongdleTrack) {
        selectedTrack = track
        searchText = "\(track.title) - \(track.artistName)"
        searchResults = []
    }
    
    func submitGuess() async {
        guard let selectedTrack, status == .playing else { return }
        isSubmitting = true
        errorMessage = nil
        do {
            apply(try await service.guess(trackId: selectedTrack.trackId))
            self.selectedTrack = nil
            searchText = ""
            searchResults = []
        } catch {
            errorMessage = readableError(error)
        }
        isSubmitting = false
    }
    
    private func apply(_ response: SongdleGameResponse) {
        puzzleDate = response.puzzleDate
        maxAttempts = response.maxAttempts
        status = response.status
        attempts = response.attempts
        clues = response.clues
        reveal = response.reveal
    }
    
    private func readableError(_ error: Error) -> String {
        if case EdgeFunctionError.httpError(_, let data) = error,
           let raw = String(data: data, encoding: .utf8),
           raw.contains("duplicate_guess") {
            return "You already guessed that song."
        }
        return error.localizedDescription
    }
}

