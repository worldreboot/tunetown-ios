import Foundation

/// State for the Capture screen: tickets, the open encounter, and the last fight's verdict.
@MainActor
final class CaptureViewModel: ObservableObject {
    @Published private(set) var status: CaptureStatusResponse?
    @Published private(set) var isLoading = false
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?
    /// The verdict of the fight that just ended, shown until the player dismisses it.
    @Published var result: CaptureFightResult?

    var tickets: Int { status?.tickets ?? 0 }
    var encounter: CaptureEncounter? { status?.encounter }
    var freeAvailable: Bool { status?.freeAvailable ?? false }
    var fullAccuracy: Int { Int(status?.fullAccuracy ?? 85) }
    var partialAccuracy: Int { Int(status?.partialAccuracy ?? 60) }

    func load() async {
        if status == nil { isLoading = true }
        defer { isLoading = false }
        await run { try await CaptureService.status() }
    }

    func claimTicket() async {
        await run { try await CaptureService.claimTicket() }
    }

    func startEncounter() async {
        await run { try await CaptureService.startEncounter() }
    }

    func finishFight(_ result: CaptureFightResult) {
        self.result = result
        // The encounter is settled; refresh so the screen goes back to tickets.
        Task { await load() }
    }

    private func run(_ call: () async throws -> CaptureStatusResponse) async {
        isWorking = true
        defer { isWorking = false }
        do {
            status = try await call()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
