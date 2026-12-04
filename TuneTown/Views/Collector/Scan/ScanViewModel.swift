import SwiftUI

/// Drives the "In the Wild" screen: listening, submitting what Shazam heard, the player's
/// fragment progress, crafting Bootlegs and upgrading them.
@MainActor
final class ScanViewModel: ObservableObject {
    /// What the last scan found.
    struct ScanResult: Equatable {
        let song: RecognizedSong
        /// We have a card for it.
        let known: Bool
        let fragmentGranted: Bool
        let alreadyFoundToday: Bool
        let progress: ScanSongProgress?
    }

    enum Phase: Equatable {
        case idle
        case listening
        case submitting
        case result(ScanResult)
        case noMatch
    }

    /// A card to show full screen.
    struct Reveal: Identifiable {
        let id = UUID()
        let card: GrantedCard
        let headline: String
        let detail: String
        let isBootleg: Bool
    }

    @Published var phase: Phase = .idle
    @Published private(set) var finds: [ScanSongProgress] = []
    @Published private(set) var bootlegs: [ScanBootleg] = []
    @Published private(set) var scansLeft: Int?
    @Published private(set) var scansPerDay: Int
    @Published private(set) var fragmentsToCraft: Int
    @Published private(set) var upgradeCost: Int
    @Published private(set) var permission: SongRecognizer.Permission = SongRecognizer.permission
    @Published private(set) var hasLoaded = false
    @Published private(set) var craftingTrackId: String?
    @Published private(set) var upgradingDropId: Int?
    @Published var reveal: Reveal?
    @Published var errorMessage: String?

    let recognizer = SongRecognizer()

    init() {
        let flags = FeatureFlagService.shared
        scansPerDay = Int(flags.number(.scan, "scans_per_day", fallback: 10))
        fragmentsToCraft = Int(flags.number(.scan, "fragments_to_craft", fallback: 3))
        upgradeCost = Int(flags.number(.scan, "upgrade_cost", fallback: 100))
    }

    var isBusy: Bool { phase == .listening || phase == .submitting }
    var outOfScans: Bool { (scansLeft ?? 1) <= 0 }

    func load() async {
        permission = SongRecognizer.permission
        do {
            let response = try await ScanService.collection()
            apply(response)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        hasLoaded = true
    }

    /// The Listen button: asks for the microphone if needed, listens, then submits the match.
    func listen() async {
        guard !isBusy, !outOfScans else { return }
        errorMessage = nil

        if SongRecognizer.permission != .granted {
            let granted = await SongRecognizer.requestPermission()
            permission = granted ? .granted : .denied
            guard granted else { return }
        }
        phase = .listening
        let outcome: SongRecognizer.Outcome
        do {
            outcome = try await recognizer.listen(timeout: 12)
        } catch {
            phase = .idle
            errorMessage = error.localizedDescription
            return
        }

        guard case let .match(song) = outcome, song.isrc != nil || song.shazamId != nil else {
            // No match costs nothing: only recognised songs are sent, and counted.
            phase = .noMatch
            return
        }

        phase = .submitting
        do {
            let response = try await ScanService.submit(song)
            scansLeft = response.scansLeft ?? scansLeft
            if let perDay = response.scansPerDay { scansPerDay = perDay }
            if let progress = response.song { upsert(progress) }
            phase = .result(ScanResult(
                song: song,
                known: response.known ?? false,
                fragmentGranted: response.fragmentGranted ?? false,
                alreadyFoundToday: response.alreadyFoundToday ?? false,
                progress: response.song
            ))
        } catch {
            phase = .idle
            errorMessage = error.localizedDescription
            if case let CollectorError.server(code, _) = error, code == "daily_scan_limit_reached" {
                scansLeft = 0
            }
        }
    }

    func stopListening() {
        recognizer.cancel()
    }

    func craft(_ song: ScanSongProgress) async {
        guard craftingTrackId == nil else { return }
        craftingTrackId = song.trackId
        defer { craftingTrackId = nil }
        do {
            let response = try await ScanService.craft(trackId: song.trackId)
            if let progress = response.song { upsert(progress) }
            if case let .result(result) = phase, result.progress?.trackId == song.trackId {
                phase = .idle
            }
            if let card = response.card {
                reveal = Reveal(
                    card: card,
                    headline: "Bootleg crafted",
                    detail: "BOOTLEG · Upgrade it for \(upgradeCost) coins to turn it into the real \(RarityColors.displayName(for: song.rarity)) card.",
                    isBootleg: true
                )
            }
            await refreshCollection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func upgrade(_ bootleg: ScanBootleg) async {
        guard upgradingDropId == nil else { return }
        upgradingDropId = bootleg.userDropId
        defer { upgradingDropId = nil }
        do {
            let response = try await ScanService.upgrade(userDropId: bootleg.userDropId)
            bootlegs.removeAll { $0.userDropId == bootleg.userDropId }
            if let balance = response.balance {
                NotificationCenter.default.post(
                    name: .coinBalanceDidChange,
                    object: nil,
                    userInfo: ["balance": Int(balance)]
                )
            }
            let rarity = response.rarity ?? bootleg.upgradeRarity
            reveal = Reveal(
                card: GrantedCard(
                    userDropId: bootleg.userDropId,
                    craftNumber: bootleg.craftNumber,
                    trackId: bootleg.trackId,
                    title: bootleg.title ?? "Unknown song",
                    artistName: bootleg.artistName ?? "Unknown Artist",
                    artistSpotifyId: nil,
                    albumName: nil,
                    coverUrl: bootleg.coverUrl,
                    rarity: rarity,
                    backgroundColor: nil,
                    borderColor: nil,
                    source: "scan"
                ),
                headline: "Upgraded",
                detail: "Your Bootleg is now the real \(RarityColors.displayName(for: rarity)) card.",
                isBootleg: false
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Helpers

    private func refreshCollection() async {
        if let response = try? await ScanService.collection() {
            apply(response)
        }
    }

    private func apply(_ response: ScanCollectionResponse) {
        finds = response.finds ?? []
        bootlegs = response.bootlegs ?? []
        scansLeft = response.scansLeft
        if let perDay = response.scansPerDay { scansPerDay = perDay }
        if let need = response.fragmentsToCraft { fragmentsToCraft = need }
        if let cost = response.upgradeCost { upgradeCost = cost }
    }

    /// Puts a song's new progress at the top of "Your finds" (or drops it when it has none).
    private func upsert(_ progress: ScanSongProgress) {
        finds.removeAll { $0.trackId == progress.trackId }
        if progress.fragments > 0 {
            finds.insert(progress, at: 0)
        }
    }
}
