import SwiftUI
import Supabase
import Combine
import QuartzCore
import SuperwallKit
import AVFoundation

// MARK: - Image Prefetcher

actor ImagePrefetcher {
    static let shared = ImagePrefetcher()

    func prefetch(_ urls: [URL]) async {
        await withTaskGroup(of: Void.self) { group in
            for url in urls {
                group.addTask {
                    let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)
                    // Simply fetching triggers URLCache
                    _ = try? await URLSession.shared.data(for: request)
                }
            }
        }
    }
}

// MARK: - View Models

struct CrateDropUI: Identifiable, Equatable {
    let id: String
    let uniqueId: UUID // For unique identification in lists
    let trackName: String
    let artistName: String
    let imageUrl: String?
    let rarityTier: String
    let backgroundColor: String
    let borderColor: String
    let isWinner: Bool
    let craftNumber: Int?

    // Initialize with optional uniqueId (generates new UUID if not provided)
    init(
        id: String,
        uniqueId: UUID = UUID(),
        trackName: String,
        artistName: String,
        imageUrl: String?,
        rarityTier: String,
        backgroundColor: String,
        borderColor: String,
        isWinner: Bool,
        craftNumber: Int?
    ) {
        self.id = id
        self.uniqueId = uniqueId
        self.trackName = trackName
        self.artistName = artistName
        self.imageUrl = imageUrl
        self.rarityTier = rarityTier
        self.backgroundColor = backgroundColor
        self.borderColor = borderColor
        self.isWinner = isWinner
        self.craftNumber = craftNumber
    }

    // Implement Equatable manually to ignore uniqueId if needed, or default
    static func == (lhs: CrateDropUI, rhs: CrateDropUI) -> Bool {
        return lhs.id == rhs.id && lhs.uniqueId == rhs.uniqueId
    }

    // Convert to UserCard for CardView
    func toUserCard() -> UserCard {
        return UserCard(
            id: Int(id) ?? 0,
            imageUrl: imageUrl ?? "",
            trackName: trackName,
            artistName: artistName,
            rarityTier: rarityTier,
            craftNumber: craftNumber,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: AlbumArtPalettes(
                backgroundColor: backgroundColor,
                borderColor: borderColor
            ),
            droppedAt: nil
        )
    }
}

enum CrateDetailsState: Equatable {
    case loading
    case grid
    case spinning
    case packReveal
    /// Face-down cards in a ring: the player spins it and picks the one they keep.
    case cardRing
    case result
    case error(String)
}

@MainActor
class CrateDetailsViewModel: ObservableObject {
    @Published var state: CrateDetailsState = .loading
    @Published var drops: [CrateDropUI] = []
    @Published var winnerDrop: CrateDropUI?
    @Published var reelDrops: [CrateDropUI] = [] // Multiplied drops for reel
    @Published var reelOffset: CGFloat = 0
    @Published var isSpinning: Bool = false
    @Published var isLanding: Bool = false // Replaces isDecelerating - deterministic time-based interpolation
    @Published var hasLanded: Bool = false // True once the reel has stopped on the winning card

    // Track if data has been loaded to prevent re-opening crate
    private var hasLoadedData = false
    private var loadedCrateId: Int?
    private var loadedPurchaseId: Int?
    private var loadedCrate: PurchasedCrate?
    private var hasFinalizedOpening = false
    private var isDebugPackOpening = false

    // Artist navigation info for navigating to discography page
    @Published var artistName: String?
    @Published var artistId: String? // Deezer ID
    @Published var artistSpotifyId: String?
    @Published var collectedTrackId: String? // Track ID of the collected drop
    @Published var shouldNavigateToDiscography: Bool = false
    @Published var shouldHideForNavigation: Bool = false // Hide view when being dismissed for navigation
    @Published var shouldDismiss: Bool = false // Trigger view dismissal
    @Published private(set) var dailyDropLimit: Int?
    @Published private(set) var dailyDropsOpenedToday: Int?
    @Published private(set) var latestOpenWasPro: Bool?

    // Card ring (crate-deal / crate-pick): the server deals face-down cards, the player picks one.
    @Published private(set) var ringCardCount: Int = 0
    @Published private(set) var pickedRingIndex: Int?
    @Published private(set) var isPickingCard = false
    /// True while crate-deal waits for the server to prepare the artist's songs, so the crate
    /// opening can say why it is taking a moment.
    @Published private(set) var isPreparingArtist = false
    private var dealId: Int?

    // Drop guess (`soundcheck` flag): after the pick the player names the card's song, and how
    // fast they do sets its rarity. While `activeGuess` is set the guess screen covers the flow.
    @Published private(set) var activeGuess: DropGuessState?
    /// "Named in 1s — Epic", shown with the card when the ring reveals it.
    @Published private(set) var guessResultLine: String?
    /// Set when a finished guess is waiting for the ring to reveal its card.
    @Published private(set) var guessRevealPending = false

    /// Real crates open with the card ring; the debug pack keeps the old grid and reel.
    var usesCardRing: Bool { !isDebugPackOpening }

    /// False for the debug pack opener, which isn't a real crate.
    var isRealCrate: Bool { !isDebugPackOpening }

    var freeDailyDropsRemainingText: String? {
        guard latestOpenWasPro == false,
              let dailyDropLimit,
              let dailyDropsOpenedToday else {
            return nil
        }

        let remaining = max(0, dailyDropLimit - dailyDropsOpenedToday)
        let noun = remaining == 1 ? "drop" : "drops"
        return "\(remaining) daily \(noun) left today"
    }

    // --- Deterministic Animation Properties ---
    private var spinStartTime: TimeInterval = 0
    private var landingStartOffset: CGFloat = 0
    private var landingTargetOffset: CGFloat = 0
    private var landingDuration: TimeInterval = 3.5 // Time to decelerate
    private var screenWidth: CGFloat = UIScreen.main.bounds.width // Default, updated by View

    // For animation
    private var cancellables = Set<AnyCancellable>()
    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var currentSpeed: CGFloat = 2500 // pixels per second (for spinning phase only)
    private var animationCompletedCards: Set<Int> = []

    // MARK: - Haptic Properties
    private let hapticGenerator = UIImpactFeedbackGenerator(style: .light)
    private var lastHapticIndex: Int = 0
    // Card width (140) + Spacing (12) = 152
    private let itemStride: CGFloat = 152.0

    // MARK: - Weak Proxy Helper to Prevent Retain Cycles

    private class WeakTarget: NSObject {
        private weak var target: CrateDetailsViewModel?

        init(_ target: CrateDetailsViewModel) {
            self.target = target
        }

        @objc func onTick(_ link: CADisplayLink) {
            // CADisplayLink callbacks run on main runloop, so we can safely call MainActor methods
            // Use assumeIsolated since we know we're on the main thread
            MainActor.assumeIsolated {
                self.target?.step(displayLink: link)
            }
        }
    }

    // Ensure displayLink is cleaned up on deallocation
    deinit {
        displayLink?.invalidate()
    }

    // MARK: - View Layout Helper
    func updateScreenWidth(_ width: CGFloat) {
        self.screenWidth = width
    }

    private func showDefaultOpeningFlow(crateId: Int) async {
        if let imageUrl = winnerDrop?.imageUrl, let url = URL(string: imageUrl) {
            await ImagePrefetcher.shared.prefetch([url])
        }

        hasLoadedData = true
        loadedCrateId = crateId

        withAnimation {
            state = .packReveal
        }
    }

    private func showLegacyReelOpeningFlow(crateId: Int) async {
        prepareReel()
        animationCompletedCards.removeAll()

        let urls = drops.compactMap { $0.imageUrl }.compactMap { URL(string: $0) }
        await ImagePrefetcher.shared.prefetch(urls)

        hasLoadedData = true
        loadedCrateId = crateId

        state = .grid
    }

    private func randomizeDropDisplayOrder() {
        guard drops.count > 1 else { return }

        drops.shuffle()

        if drops.first?.isWinner == true,
           let decoyIndex = drops.indices.dropFirst().first(where: { !drops[$0].isWinner }) {
            drops.swapAt(0, decoyIndex)
        }
    }

    // FIXED: Centralized animation completion tracking to prevent race conditions
    func markAnimationComplete(cardIndex: Int) {
        // Only process if still in grid state
        guard case .grid = state else { return }

        animationCompletedCards.insert(cardIndex)

        let totalCards = drops.count
        // Transition after the last 3 cards finish
        if animationCompletedCards.count >= totalCards - 2 {
            // Use a small delay to ensure all animations are registered
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                // Double-check state hasn't changed
                if case .grid = self.state {
                    self.startSpin()
                }
            }
        }
    }

    func loadData(crate: PurchasedCrate) async {
        // Prevent re-opening crate if already loaded for this crate
        let crateId = crate.crateId
        if hasLoadedData && loadedCrateId == crateId {
            print("📦 Crate data already loaded for \(crateId), skipping reload")
            return
        }

        // Extract purchase ID - prefer originalPurchaseId, fallback to parsing crate.id
        let purchaseId: Int
        if let originalId = crate.originalPurchaseId {
            purchaseId = originalId
        } else if let parsedId = Int(crate.id) {
            purchaseId = parsedId
        } else {
            // If crate.id is something like "59625_0", try to extract the numeric part
            let numericPart = crate.id.components(separatedBy: "_").first ?? crate.id
            purchaseId = Int(numericPart) ?? 0
        }

        // Validate purchase ID before proceeding
        guard purchaseId > 0 else {
            print("❌ Invalid purchase ID: \(crate.id), originalPurchaseId: \(crate.originalPurchaseId ?? -1)")
            state = .error("Invalid crate purchase. Please try again.")
            return
        }

        print("📦 Using purchase ID: \(purchaseId) (from crate.id: \(crate.id), originalPurchaseId: \(crate.originalPurchaseId ?? -1))")

        guard let userId = try? await SupabaseManager.client.auth.session.user.id.uuidString else {
            state = .error("User not authenticated")
            return
        }

        print("📦 Loading crate data for purchase: \(purchaseId), crate: \(crateId), user: \(userId)")

        self.artistName = crate.artistName
        self.applyArtistContext(rawArtistId: crate.artistSpotifyId, resolvedSpotifyId: nil)
        self.loadedPurchaseId = purchaseId
        self.loadedCrateId = crateId
        self.loadedCrate = crate

        // A guess left unfinished (the app was closed mid-guess) comes first: its crate is already
        // spent, so the player finishes it and gets that card before opening anything else.
        if await resumePendingGuessIfAny() {
            hasLoadedData = true
            return
        }
        await self.showDefaultOpeningFlow(crateId: crateId)
    }

    func loadDebugPack(artistName: String, artistSpotifyId: String?, drops: [CrateDropUI]) {
        stopDisplayLink()
        self.drops = drops
        randomizeDropDisplayOrder()
        self.winnerDrop = self.drops.first(where: { $0.isWinner }) ?? self.drops.first
        self.reelDrops = []
        self.reelOffset = 0
        self.isSpinning = false
        self.isLanding = false
        self.animationCompletedCards.removeAll()
        self.hasLoadedData = true
        self.loadedCrateId = nil
        self.loadedPurchaseId = nil
        self.loadedCrate = nil
        self.hasFinalizedOpening = false
        self.isDebugPackOpening = true
        self.artistName = nil
        self.artistId = nil
        self.artistSpotifyId = artistSpotifyId
        self.collectedTrackId = nil
        self.shouldNavigateToDiscography = false
        self.shouldHideForNavigation = false
        self.shouldDismiss = false

        withAnimation {
            self.state = .packReveal
        }
    }

    private func applyArtistContext(rawArtistId: String?, resolvedSpotifyId: String?) {
        if let rawArtistId, !rawArtistId.isEmpty {
            artistId = rawArtistId
        }

        guard let resolvedSpotifyId, !resolvedSpotifyId.isEmpty else {
            return
        }

        if resolvedSpotifyId.hasPrefix("deezer_") || Int(resolvedSpotifyId) != nil {
            if artistId == nil {
                artistId = resolvedSpotifyId
            }
        } else {
            artistSpotifyId = resolvedSpotifyId
        }
    }

    func startSpin() {
        guard state == .grid else { return }

        // Note: prepareReel() is now called in loadData() to prevent JIT lag
        // The reel data is already prepared and ready in memory

        isSpinning = true
        hasLanded = false

        // Prepare hardware for lower latency
        hapticGenerator.prepare()

        withAnimation {
            state = .spinning
        }

        // Start optimized display link animation
        startDisplayLink()
    }

    // MARK: - Optimized Animation Loop with CADisplayLink

    private func startDisplayLink() {
        stopDisplayLink() // Safety clear

        lastTimestamp = 0
        reelOffset = 0
        isLanding = false
        currentSpeed = 2500 // Reset speed

        // FIX: Use WeakTarget to prevent retain cycle
        // CADisplayLink(target: self) creates a strong reference, causing memory leaks
        let target = WeakTarget(self)
        let link = CADisplayLink(target: target, selector: #selector(WeakTarget.onTick(_:)))
        link.add(to: .main, forMode: .common) // .common ensures it runs while scrolling/interacting
        self.displayLink = link
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    // Helper to interact with Obj-C selector on MainActor
    // Made internal (not private) so WeakTarget can call it
    func step(displayLink: CADisplayLink) {
        if lastTimestamp == 0 {
            lastTimestamp = displayLink.timestamp
            return
        }

        let deltaTime = CGFloat(displayLink.timestamp - lastTimestamp)
        lastTimestamp = displayLink.timestamp

        updatePhysics(deltaTime: deltaTime)
    }

    // MARK: - THE FIX: Update Loop
    private func updatePhysics(deltaTime: CGFloat) {
        if !isLanding && !isSpinning {
            stopDisplayLink()
            return
        }

        // MODE 1: Constant Spin (Physics)
        if isSpinning {
            let move = currentSpeed * min(deltaTime, 0.1)
            reelOffset -= move

            // Infinite Scroll Reset
            let cycleDistance = CGFloat(drops.count) * itemStride
            if cycleDistance > 0 && abs(reelOffset) > cycleDistance {
                reelOffset += cycleDistance
                // Reset haptic index to prevent discontinuity
                lastHapticIndex = Int(abs(reelOffset) / itemStride)
            }
        }

        // MODE 2: Landing (Deterministic Interpolation)
        if isLanding {
            let now = CACurrentMediaTime()
            let elapsed = now - spinStartTime
            let progress = elapsed / landingDuration

            if progress >= 1.0 {
                // WE HAVE ARRIVED
                reelOffset = landingTargetOffset // Snap to exact pixel
                finishSpin()
                return // Exit early
            } else {
                // Interpolate
                // EaseOutCubic function: 1 - (1 - t)^3
                // Starts fast, slows down gently to 0
                let t = 1.0 - pow(1.0 - progress, 3)

                let totalDistance = landingTargetOffset - landingStartOffset
                reelOffset = landingStartOffset + (totalDistance * CGFloat(t))
            }
        }

        // --- NEW HAPTIC LOGIC ---
        // Calculate which card is currently passing the "center"
        // Since reelOffset is negative (moving left), we take absolute.
        // We add screenWidth/2 to calculate based on the center line,
        // but detecting the *change* in index relative to offset is sufficient and faster.

        let currentIndex = Int(abs(reelOffset) / itemStride)

        if currentIndex != lastHapticIndex {
            lastHapticIndex = currentIndex

            // Trigger Haptic
            // use .light for spinning (fast) and .medium for landing (slow/clunky)
            if isLanding {
                // Increase intensity slightly as it slows down for a tactile "tick" feel
                hapticGenerator.impactOccurred(intensity: 0.7)
            } else {
                // Lighter touch when spinning fast to avoid buzzing
                hapticGenerator.impactOccurred(intensity: 0.4)
            }
        }
    }

    private func finishSpin() {
        isLanding = false
        stopDisplayLink()

        // Haptic Feedback for success
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)

        // Rare pulls add one heavy thump, epic pulls add three.
        let revealLevel = RarityColors.revealLevel(for: winnerDrop?.rarityTier)
        if revealLevel >= 2 {
            let heavy = UIImpactFeedbackGenerator(style: .heavy)
            heavy.prepare()
            let beats = revealLevel >= 3 ? 3 : 1
            for beat in 0..<beats {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14 + Double(beat) * 0.16) {
                    heavy.impactOccurred(intensity: 1.0)
                }
            }
        }

        // Hold on the winning card for a moment (the marker and glow light up in its rarity
        // color) before moving on to the result screen.
        hasLanded = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard let self, self.state == .spinning else { return }
            withAnimation {
                self.state = .result
            }
        }
    }

    func startPackReveal() {
        withAnimation {
            state = .packReveal
        }
    }

    func completePackReveal() {
        Task { @MainActor in
            if usesCardRing {
                var isDealt = ringCardCount > 0
                if !isDealt {
                    isDealt = await dealCardsForRing()
                }
                if isDealt {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        state = .cardRing
                    }
                }
                return
            }
            if winnerDrop != nil {
                await showLegacyReelOpeningFlow(crateId: loadedCrateId ?? loadedCrate?.crateId ?? 0)
            } else {
                _ = await openCrateAfterReveal(advanceToReel: true)
            }
        }
    }

    func preparePackCardsForReveal() async -> Bool {
        if isDebugPackOpening {
            return winnerDrop != nil && !drops.isEmpty
        }

        return await dealCardsForRing()
    }

    // MARK: - Card Ring

    /// Asks the server to deal this crate's face-down cards. Waits while the artist's discography
    /// is still being prepared, like the old open flow.
    private func dealCardsForRing() async -> Bool {
        guard let purchaseId = loadedPurchaseId else {
            state = .error("Invalid crate purchase. Please try again.")
            return false
        }
        if dealId != nil { return true }
        defer { isPreparingArtist = false }

        do {
            var response = try await CrateService.shared.dealCrate(purchaseId: purchaseId)
            var attempts = 0
            while response.status == "processing" && attempts < 15 {
                attempts += 1
                isPreparingArtist = true
                let delayMs = max(1000, min(response.retryAfterMs ?? 2000, 10_000))
                try await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)

                let statusResponse = try await CrateService.shared.crateOpenStatus(purchaseId: purchaseId)
                if statusResponse.status == "ready" {
                    response = try await CrateService.shared.dealCrate(purchaseId: purchaseId)
                } else {
                    response = statusResponse
                }
            }

            applyArtistContext(rawArtistId: response.artistId, resolvedSpotifyId: response.artistSpotifyId)
            updateDailyDropStatus(dailyLimit: response.dailyLimit, opensToday: response.opensToday, isPro: response.isPro)

            if response.status == "failed" {
                return handleFailedCrateResponse(response)
            }
            if response.status == "processing" {
                state = .error("Discography sync is taking longer than expected. Please try again in a few moments.")
                return false
            }
            guard let dealId = response.dealId, let cardCount = response.cardCount, cardCount > 0 else {
                state = .error("Couldn't deal this crate. Please try again.")
                return false
            }

            self.dealId = dealId
            self.ringCardCount = cardCount
            return true
        } catch {
            handleCrateOpenError(error)
            return false
        }
    }

    /// Keeps the face-down card at `index`. On success every card is face up in `drops`, in the
    /// order dealt, and `winnerDrop` is the kept one.
    func pickRingCard(at index: Int) async -> Bool {
        guard let dealId, pickedRingIndex == nil, !isPickingCard, activeGuess == nil else { return false }
        isPickingCard = true
        defer { isPickingCard = false }

        do {
            let pickResponse = try await CrateService.shared.pickCard(
                dealId: dealId,
                index: index,
                guess: FeatureFlagService.shared.isOn(.soundcheck)
            )
            let response = pickResponse.open
            updateDailyDropStatus(dailyLimit: response.dailyLimit, opensToday: response.opensToday, isPro: response.isPro)

            if response.status == "failed" {
                return handleFailedCrateResponse(response)
            }
            if pickResponse.isGuessing {
                // The crate is spent but the card isn't revealed: the guess decides its rarity.
                // The ring waits (returns false) and reveals once the guess has finished.
                await startDropGuess(pickResponse)
                return false
            }
            guard let cards = response.cards, !cards.isEmpty else {
                state = .error("No drops returned from crate.")
                return false
            }

            let picked = response.pickedIndex ?? index
            let crateArtistName = loadedCrate?.artistName ?? artistName ?? ""
            drops = cards.enumerated().map { offset, card in
                let rank = card.rarityScore ?? card.rank ?? 0.0
                let isWinner = offset == picked
                return CrateDropUI(
                    id: card.trackId,
                    trackName: card.title,
                    artistName: card.artistName ?? crateArtistName,
                    imageUrl: card.coverUrl,
                    rarityTier: card.rarity?.lowercased() ?? getRarityFromRank(rank),
                    backgroundColor: card.backgroundColor ?? "#23243A",
                    borderColor: card.borderColor ?? "#7F6CFF",
                    isWinner: isWinner,
                    craftNumber: isWinner ? (card.craftNumber ?? response.craftNumber) : nil
                )
            }
            winnerDrop = drops.indices.contains(picked) ? drops[picked] : drops.first(where: { $0.isWinner })
            collectedTrackId = winnerDrop?.id
            hasFinalizedOpening = true
            pickedRingIndex = picked

            let urls = drops.compactMap { $0.imageUrl }.compactMap { URL(string: $0) }
            Task { await ImagePrefetcher.shared.prefetch(urls) }
            return true
        } catch {
            handleCrateOpenError(error)
            return false
        }
    }

    func finishCardRing() {
        withAnimation {
            state = .result
        }
    }

    // MARK: - Drop Guess

    private func startDropGuess(_ response: CratePickResponse) async {
        var guess = response.state
        if guess == nil, let guessId = response.guessId {
            guess = try? await DropGuessService.state(guessId: guessId)
        }
        guard let guess else {
            state = .error("Couldn't start naming this song. Open the crate again to carry on.")
            return
        }
        _ = DropGuessResume.claim(guess.guessId)
        if guess.isFinished {
            completeDropGuess(guess)
        } else {
            withAnimation(.easeInOut(duration: 0.3)) {
                activeGuess = guess
            }
        }
    }

    /// Opens the guess screen for an unfinished guess, if the player has one. True when it did.
    private func resumePendingGuessIfAny() async -> Bool {
        guard let pending = await DropGuessService.pendingIfEnabled(),
              DropGuessResume.claim(pending.guessId) else {
            return false
        }
        // The guess may be for another artist's crate: show that artist on the cards and result.
        if let name = pending.artistName {
            artistName = name
        }
        if pending.isFinished {
            completeDropGuess(pending)
        } else {
            activeGuess = pending
        }
        return true
    }

    /// The guess has ended and the server has granted the card: lay out the crate's cards face up
    /// as a normal pick would, so the ring reveals the kept one and the flow carries on to the
    /// result as before.
    func completeDropGuess(_ guess: DropGuessState) {
        DropGuessResume.release(guess.guessId)
        guard let card = guess.card else {
            activeGuess = nil
            state = .error("Your card is saved, but we couldn't show it. You'll find it in your collection.")
            return
        }

        let crateArtistName = guess.artistName ?? card.artistName
        let cards = guess.cards ?? []
        let picked = cards.isEmpty ? 0 : min(max(guess.cardIndex ?? 0, 0), cards.count - 1)
        let winner = CrateDropUI(
            id: card.trackId,
            trackName: card.title,
            artistName: card.artistName,
            imageUrl: card.coverUrl,
            rarityTier: card.rarity.lowercased(),
            backgroundColor: card.backgroundColor ?? "#23243A",
            borderColor: card.borderColor ?? "#7F6CFF",
            isWinner: true,
            craftNumber: card.craftNumber
        )

        if cards.isEmpty {
            drops = [winner]
        } else {
            drops = cards.enumerated().map { offset, item in
                // The kept card comes from the grant itself: its rarity is the one the guess earned.
                if offset == picked { return winner }
                let rank = item.rarityScore ?? item.rank ?? 0.0
                return CrateDropUI(
                    id: item.trackId,
                    trackName: item.title,
                    artistName: item.artistName ?? crateArtistName,
                    imageUrl: item.coverUrl,
                    rarityTier: item.rarity?.lowercased() ?? getRarityFromRank(rank),
                    backgroundColor: item.backgroundColor ?? "#23243A",
                    borderColor: item.borderColor ?? "#7F6CFF",
                    isWinner: false,
                    craftNumber: nil
                )
            }
        }

        if ringCardCount != drops.count {
            ringCardCount = drops.count
        }
        winnerDrop = drops[picked]
        collectedTrackId = card.trackId
        if let spotifyId = card.artistSpotifyId, !spotifyId.isEmpty, loadedCrate?.artistName != crateArtistName {
            // A resumed guess from another artist's crate: point Collect at that artist.
            artistId = nil
            artistSpotifyId = nil
            applyArtistContext(rawArtistId: spotifyId, resolvedSpotifyId: spotifyId)
        }
        hasFinalizedOpening = true
        pickedRingIndex = picked
        guessResultLine = guess.resultLine
        guessRevealPending = true

        let urls = drops.compactMap { $0.imageUrl }.compactMap { URL(string: $0) }
        Task { await ImagePrefetcher.shared.prefetch(urls) }

        withAnimation(.easeInOut(duration: 0.3)) {
            activeGuess = nil
            if state != .cardRing {
                state = .cardRing
            }
        }
    }

    /// The ring has started revealing the guessed card.
    func consumeGuessReveal() {
        guessRevealPending = false
    }

    private func handleFailedCrateResponse(_ response: CrateOpenResponse) -> Bool {
        if response.code == "daily_lootbox_limit_reached" {
            SuperwallManager.shared.forcePresentPaywall(placement: "campaign_trigger") {
                Task { @MainActor in
                    self.shouldDismiss = true
                }
            }
            return false
        }
        state = .error(response.message ?? "Unable to open this crate.")
        return false
    }

    private func openCrateAfterReveal(advanceToReel: Bool) async -> Bool {
        guard let purchaseId = loadedPurchaseId, let crate = loadedCrate else {
            state = .error("Invalid crate purchase. Please try again.")
            return false
        }

        guard !hasFinalizedOpening else { return winnerDrop != nil }
        hasFinalizedOpening = true

        do {
            var openResponse = try await CrateService.shared.openCrate(purchaseId: purchaseId)
            if openResponse.status == "processing" {
                var attempts = 0
                let maxAttempts = 15

                while attempts < maxAttempts && openResponse.status == "processing" {
                    attempts += 1
                    let delayMs = max(1000, min(openResponse.retryAfterMs ?? 2000, 10_000))
                    print("🔍 Crate open processing attempt \(attempts)/\(maxAttempts), retrying in \(delayMs)ms")
                    try await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)

                    let statusResponse = try await CrateService.shared.crateOpenStatus(purchaseId: purchaseId)
                    if statusResponse.status == "ready" {
                        openResponse = try await CrateService.shared.openCrate(purchaseId: purchaseId)
                    } else {
                        openResponse = statusResponse
                    }
                }
            }

            applyArtistContext(rawArtistId: openResponse.artistId, resolvedSpotifyId: openResponse.artistSpotifyId)

            if openResponse.status == "failed" {
                hasFinalizedOpening = false
                if openResponse.code == "daily_lootbox_limit_reached" {
                    await MainActor.run {
                        SuperwallManager.shared.forcePresentPaywall(placement: "campaign_trigger") {
                            Task { @MainActor in
                                self.shouldDismiss = true
                            }
                        }
                    }
                    return false
                }
                state = .error(openResponse.message ?? "Unable to open this crate.")
                return false
            }

            if openResponse.status == "processing" {
                hasFinalizedOpening = false
                state = .error("Discography sync is taking longer than expected. Please try again in a few moments.")
                return false
            }

            guard let cards = openResponse.cards else {
                hasFinalizedOpening = false
                state = .error("No drops returned from crate.")
                return false
            }
            updateDailyDropStatus(
                dailyLimit: openResponse.dailyLimit,
                opensToday: openResponse.opensToday,
                isPro: openResponse.isPro
            )

            print("📦 Received \(cards.count) cards from lootbox")
            let crateArtistName = crate.artistName
            let winnerTrackId = openResponse.winner?.trackId ?? openResponse.dropTrackId
            let openedCraftNumber = openResponse.craftNumber ?? openResponse.winner?.craftNumber

            self.drops = cards.map { card in
                let rank = card.rarityScore ?? card.rank ?? 0.0
                let rarityTier = card.rarity?.lowercased() ?? getRarityFromRank(rank)
                let isWinner = card.isDrop ?? (card.trackId == winnerTrackId)
                let craftNumber = card.craftNumber ?? (isWinner ? openedCraftNumber : nil)

                return CrateDropUI(
                    id: card.trackId,
                    trackName: card.title,
                    artistName: card.artistName ?? crateArtistName,
                    imageUrl: card.coverUrl,
                    rarityTier: rarityTier,
                    backgroundColor: card.backgroundColor ?? "#23243A",
                    borderColor: card.borderColor ?? "#7F6CFF",
                    isWinner: isWinner,
                    craftNumber: craftNumber
                )
            }
            randomizeDropDisplayOrder()

            if let winner = self.drops.first(where: { $0.isWinner }) {
                self.winnerDrop = winner
            } else if let winnerTrackId = openResponse.winner?.trackId {
                self.winnerDrop = self.drops.first(where: { $0.id == winnerTrackId })
            }

            if self.winnerDrop == nil, !self.drops.isEmpty {
                print("⚠️ No winner marked, selecting random drop as winner")
                self.winnerDrop = self.drops.randomElement()
            }

            if let winner = self.winnerDrop {
                self.collectedTrackId = winner.id
            }

            guard self.winnerDrop != nil else {
                hasFinalizedOpening = false
                state = .error("No drops returned from crate.")
                return false
            }

            if advanceToReel {
                await showLegacyReelOpeningFlow(crateId: loadedCrateId ?? crate.crateId)
            }
            return true
        } catch {
            hasFinalizedOpening = false
            handleCrateOpenError(error)
            return false
        }
    }

    private func updateDailyDropStatus(dailyLimit: Int?, opensToday: Int?, isPro: Bool?) {
        guard dailyLimit != nil || opensToday != nil || isPro != nil else { return }
        self.dailyDropLimit = dailyLimit
        self.dailyDropsOpenedToday = opensToday
        self.latestOpenWasPro = isPro
    }

    private func handleCrateOpenError(_ error: Error) {
        print("❌ Error opening crate: \(error)")
        let errorString = String(describing: error)
        let errorMessage = error.localizedDescription
        let fullErrorDescription = "\(errorString) \(errorMessage)".lowercased()

        let isDailyLimitError = fullErrorDescription.contains("daily_lootbox_limit_reached") ||
                                fullErrorDescription.contains("daily lootbox limit reached") ||
                                fullErrorDescription.contains("upgrade to pro for unlimited opens") ||
                                fullErrorDescription.contains("p0001") ||
                                errorString.contains("P0001")

        if isDailyLimitError {
            print("✅ Daily lootbox limit error detected - forcing paywall presentation")
            SuperwallManager.shared.forcePresentPaywall(placement: "campaign_trigger") {
                Task { @MainActor in
                    self.shouldDismiss = true
                }
            }
        } else if errorString.contains("crate_already_opened") {
            state = .error("This crate has already been opened.")
        } else if errorString.contains("purchase_not_found") {
            state = .error("Purchase not found or does not belong to your account.")
        } else {
            state = .error(error.localizedDescription)
        }
    }

    // MARK: - THE FIX: Deterministic Stop Logic
    func stopSpin() {
        guard isSpinning, let winner = winnerDrop else { return }

        // 1. Switch modes
        isSpinning = false
        isLanding = true
        spinStartTime = CACurrentMediaTime() // Track exact start time of landing

        // 2. Trigger Haptics - Strong impact when the stop button is pressed
        let stopGenerator = UIImpactFeedbackGenerator(style: .heavy)
        stopGenerator.impactOccurred()

        // 3. Define Measurements
        let cardWidth: CGFloat = 140
        let spacing: CGFloat = 12
        let itemWidth = cardWidth + spacing
        let centerOffset = (screenWidth / 2) - (cardWidth / 2)
        let cycleDistance = CGFloat(drops.count) * itemWidth

        guard cycleDistance > 0 else { finishSpin(); return }

        // 4. TELEPORTATION (Reset Coordinate Space)
        // Normalize the current offset to be within Cycle 1.
        // Visually invisible because Cycle 1 and Cycle 2 are identical.
        let currentVisualOffset = self.reelOffset.truncatingRemainder(dividingBy: cycleDistance)
        self.reelOffset = currentVisualOffset
        self.landingStartOffset = currentVisualOffset

        // CRITICAL: Reset the haptic index based on the new teleported offset
        // This prevents a "missed" tick or a double tick when the coordinates jump
        self.lastHapticIndex = Int(abs(self.reelOffset) / itemStride)

        // 5. Calculate Absolute Target
        // We want to land on the winner in "Cycle 2" or "Cycle 3" to allow for spin time.
        guard let winnerIndex = reelDrops.firstIndex(where: { $0.id == winner.id }) else {
            finishSpin()
            return
        }

        // Calculate where the winner is in Cycle 1 relative to center
        let baseTargetInCycle1 = centerOffset - (CGFloat(winnerIndex) * itemWidth)

        // Move the target into the future (Cycle 3) to give us runway.
        // We subtract cycleDistance * 2 to ensure we spin past at least 2 full sets of cards.
        // This ensures the animation feels "heavy" and realistic.
        var finalTarget = baseTargetInCycle1 - (cycleDistance * 2)

        // Adjustment: If the distance is too short (we are already close), add another cycle
        if abs(finalTarget - landingStartOffset) < (screenWidth * 2) {
            finalTarget -= cycleDistance
        }

        self.landingTargetOffset = finalTarget
        print("🎯 LOCKED TARGET: \(self.landingTargetOffset)")
    }

    private func prepareReel() {
        // Create a large array of drops for the reel effect
        // Reduced from 6 to 4 cycles to ensure total width stays under Metal texture limits (~8192px)
        // 4 cycles * 10 cards * ~150px = ~6000px (Safe for all devices)
        // Many iPhones (especially non-Pro models) have max texture size of ~4096-8192px
        // This dramatically reduces rendering load since HStack renders all cards (not lazy)
        var combined: [CrateDropUI] = []
        for _ in 0..<4 {
            // Generate NEW UUIDs for every clone to satisfy SwiftUI Identifiable requirements
            // CRITICAL FIX: Reusing uniqueId causes SwiftUI to render wrong cards at wrong positions
            combined.append(contentsOf: drops.map { drop in
                CrateDropUI(
                    id: drop.id, // Keep Track ID same for matching
                    uniqueId: UUID(), // CRITICAL FIX: New Unique ID for each clone
                    trackName: drop.trackName,
                    artistName: drop.artistName,
                    imageUrl: drop.imageUrl,
                    rarityTier: drop.rarityTier,
                    backgroundColor: drop.backgroundColor,
                    borderColor: drop.borderColor,
                    isWinner: drop.isWinner,
                    craftNumber: drop.craftNumber
                )
            })
        }

        // Assign to reelDrops
        self.reelDrops = combined

        // Debug: Log rarities for first few reel drops
        print("🎰 Reel drops prepared - first 5 rarities:")
        for (index, drop) in self.reelDrops.prefix(5).enumerated() {
            print("   Reel drop \(index): \(drop.trackName) - rarity: \(drop.rarityTier)")
        }
    }

    /// Maps rank to rarity tier matching the SQL logic in open_lootbox_v3 RPC function
    /// Updated: rank 0 is treated as "common" instead of "legendary"
    /// SQL logic: CASE
    ///   WHEN rank = 0 OR rank IS NULL THEN 'common'
    ///   WHEN rank <= 10 THEN 'legendary'
    ///   WHEN rank <= 25 THEN 'epic'
    ///   WHEN rank <= 50 THEN 'rare'
    ///   ELSE 'common'
    /// END
    /// Note: "legendary" gets normalized to "epic" in CardView, so legendary cards will show epic styling
    private func getRarityFromRank(_ rank: Double) -> String {
        // Treat rank 0 or invalid ranks as common
        guard rank > 0 && rank.isFinite else { return "common" }

        // Match SQL CASE statement
        if rank <= 10 { return "legendary" }
        if rank <= 25 { return "epic" }
        if rank <= 50 { return "rare" }
        return "common"
    }

    private func resolveDeezerArtistIdAndSpotifyId(crateId: Int, artistName: String) async throws -> (deezerId: String, spotifyId: String?) {
        // Fallback: try to find in artists table by name
        struct ArtistRowByName: Codable {
            let deezerId: AnyCodable?
            enum CodingKeys: String, CodingKey { case deezerId = "deezer_id" }
        }

        // Try Spotify ID from Crate first
        struct CrateInfo: Codable {
            let artistSpotifyId: String?
            enum CodingKeys: String, CodingKey { case artistSpotifyId = "artist_spotify_id" }
        }

        // 1. Get Crate Info to get Spotify ID
        let crateInfo: CrateInfo = try await SupabaseManager.client
            .from("artist_crates")
            .select("artist_spotify_id")
            .eq("id", value: crateId)
            .single()
            .execute()
            .value

        let spotifyId = crateInfo.artistSpotifyId

        if let spotifyId = spotifyId {
            // Check if Spotify ID is in "deezer_XXXXX" format and extract Deezer ID
            if spotifyId.hasPrefix("deezer_") {
                let deezerIdString = String(spotifyId.dropFirst(7)) // Remove "deezer_" prefix
                // Return the extracted Deezer ID, keeping the original spotifyId
                return (deezerId: deezerIdString, spotifyId: spotifyId)
            }

            // 2. Try to find Deezer ID by Spotify ID
            struct ArtistRowBySpotify: Codable {
                let deezerId: AnyCodable?
                enum CodingKeys: String, CodingKey { case deezerId = "deezer_id" }
            }

            do {
                // FIX: Handle potential duplicates by using limit(1) instead of single()
                // This prevents PGRST116 error when multiple artists have the same spotify_artist_id
                // Order by deezer_id DESC to prefer entries with deezer_id (non-null values come first)
                let rows: [ArtistRowBySpotify] = try await SupabaseManager.client
                    .from("artists")
                    .select("deezer_id")
                    .eq("spotify_artist_id", value: spotifyId)
                    .order("deezer_id", ascending: false) // Non-null values come first in DESC order
                    .order("created_at", ascending: false) // Then prefer most recent
                    .limit(1)
                    .execute()
                    .value

                if let row = rows.first, let val = row.deezerId?.value {
                    // Properly handle Int/Double conversion to avoid "12345.0" strings
                    let deezerIdString: String
                    if let intVal = val as? Int {
                        deezerIdString = String(intVal)
                    } else if let doubleVal = val as? Double {
                        // Convert Double to Int if it's a whole number
                        if doubleVal.truncatingRemainder(dividingBy: 1) == 0 {
                            deezerIdString = String(Int(doubleVal))
                        } else {
                            deezerIdString = String(describing: val)
                        }
                    } else if let stringVal = val as? String {
                        deezerIdString = stringVal
                    } else {
                        deezerIdString = String(describing: val)
                    }
                    return (deezerId: deezerIdString, spotifyId: spotifyId)
                } else {
                    // Artist found but deezer_id is NULL - check mapping table
                    struct MappingRowBySpotify: Codable {
                        let deezerArtistId: Int?

                        enum CodingKeys: String, CodingKey {
                            case deezerArtistId = "deezer_artist_id"
                        }
                    }

                    do {
                        let mappingRows: [MappingRowBySpotify] = try await SupabaseManager.client
                            .from("deezer_spotify_artist_mapping")
                            .select("deezer_artist_id")
                            .eq("spotify_artist_id", value: spotifyId)
                            .limit(1)
                            .execute()
                            .value

                        if let deezerId = mappingRows.first?.deezerArtistId {
                            // Found Deezer ID in mapping table!
                            return (deezerId: String(deezerId), spotifyId: spotifyId)
                        }
                    } catch {
                        print("⚠️ Failed to check Deezer mapping by Spotify ID: \(error)")
                    }
                }
            } catch {
                print("⚠️ Failed to find artist by Spotify ID: \(error)")
            }

            // If Numeric Spotify ID, it might actually be a Deezer ID
            // Check the mapping table to get the real Spotify ID
            if spotifyId.allSatisfy({ $0.isNumber }) {
                struct MappingRow: Codable {
                    let spotifyArtistId: String?

                    enum CodingKeys: String, CodingKey {
                        case spotifyArtistId = "spotify_artist_id"
                    }
                }

                if let deezerIdInt = Int(spotifyId) {
                    do {
                        let mappingRows: [MappingRow] = try await SupabaseManager.client
                            .from("deezer_spotify_artist_mapping")
                            .select("spotify_artist_id")
                            .eq("deezer_artist_id", value: deezerIdInt)
                            .limit(1)
                            .execute()
                            .value

                        if let mappedSpotifyId = mappingRows.first?.spotifyArtistId {
                            // Found mapping! Use the real Spotify ID
                            return (deezerId: spotifyId, spotifyId: mappedSpotifyId)
                        }
                    } catch {
                        print("⚠️ Failed to check Deezer mapping: \(error)")
                    }
                }

                // If no mapping found, treat as Deezer ID only (no Spotify ID yet)
                return (deezerId: spotifyId, spotifyId: nil)
            }
        }

        // 3. Try by Name
        // FIX: Handle duplicate artist names by using limit(1) instead of single()
        // This prevents PGRST116 error when multiple artists have the same name
        // Order by deezer_id DESC to prefer entries with deezer_id (non-null values come first)
        do {
            let rows: [ArtistRowByName] = try await SupabaseManager.client
                .from("artists")
                .select("deezer_id")
                .eq("name", value: artistName)
                .order("deezer_id", ascending: false) // Non-null values come first in DESC order
                .order("created_at", ascending: false) // Then prefer most recent
                .limit(1)
                .execute()
                .value

            if let row = rows.first, let val = row.deezerId?.value {
                // Properly handle Int/Double conversion to avoid "12345.0" strings
                let deezerIdString: String
                if let intVal = val as? Int {
                    deezerIdString = String(intVal)
                } else if let doubleVal = val as? Double {
                    // Convert Double to Int if it's a whole number
                    if doubleVal.truncatingRemainder(dividingBy: 1) == 0 {
                        deezerIdString = String(Int(doubleVal))
                    } else {
                        deezerIdString = String(describing: val)
                    }
                } else if let stringVal = val as? String {
                    deezerIdString = stringVal
                } else {
                    deezerIdString = String(describing: val)
                }
                return (deezerId: deezerIdString, spotifyId: spotifyId)
            }
        } catch {
            print("⚠️ Failed to find artist by Name: \(error)")
        }

        throw NSError(domain: "CrateDetails", code: -1, userInfo: [NSLocalizedDescriptionKey: "Could not resolve Deezer ID"])
    }
}

// MARK: - Main View

struct CrateDetailsView: View {
    let crate: PurchasedCrate
    @StateObject private var viewModel = CrateDetailsViewModel()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hideTabBar) private var hideTabBar
    @State private var notificationObserver: NSObjectProtocol?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch viewModel.state {
            case .loading:
                // Show nothing while loading - data loads in background
                Color.black.ignoresSafeArea()
            case .grid:
                GridView(viewModel: viewModel)
            case .spinning:
                ReelView(viewModel: viewModel)
            case .cardRing:
                CardRingPickerView(viewModel: viewModel, artistName: viewModel.artistName ?? crate.artistName)
            case .packReveal:
                CrateRevealView(
                    viewModel: viewModel,
                    crateImageUrl: crate.artistImage,
                    crateArtistName: crate.artistName,
                    onClose: {
                        dismiss()
                        showFirstCratePaywallIfNeeded()
                    }
                )
            case .result:
                ResultView(
                    viewModel: viewModel,
                    onDismiss: {
                        dismiss()
                        showFirstCratePaywallIfNeeded()
                    },
                    parentDismiss: {
                        dismiss()
                        showFirstCratePaywallIfNeeded()
                    }
                )
            case .error(let message):
                ErrorView(message: message, onDismiss: {
                    dismiss()
                })
            }

            // Drop guess: name the picked card's song before it is revealed.
            if let guess = viewModel.activeGuess {
                DropGuessView(state: guess) { finished in
                    viewModel.completeDropGuess(finished)
                }
                .id(guess.guessId)
                .transition(.opacity)
                .zIndex(20)
            }
        }
        .navigationBarHidden(true)
        .opacity(viewModel.shouldHideForNavigation ? 0 : 1) // Hide when being dismissed for navigation
        .onAppear {
            // Hide tab bar when this view appears
            hideTabBar?(true)

            // Listen for notification to hide view and dismiss
            notificationObserver = NotificationCenter.default.addObserver(
                forName: NSNotification.Name("HideCrateDetailsView"),
                object: nil,
                queue: .main
            ) { _ in
                Task { @MainActor in
                    viewModel.shouldHideForNavigation = true
                    // Also dismiss this view when hiding notification is received
                    // This ensures we go back to HomeView
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        dismiss()
                    }
                }
            }
        }
        .onDisappear {
            // Show tab bar when this view disappears
            hideTabBar?(false)
            // Reset the hide flag when view disappears
            viewModel.shouldHideForNavigation = false
            // Remove observer
            if let observer = notificationObserver {
                NotificationCenter.default.removeObserver(observer)
                notificationObserver = nil
            }
        }
        .task {
            await viewModel.loadData(crate: crate)
        }
        .onChange(of: viewModel.shouldDismiss) { shouldDismiss in
            if shouldDismiss {
                dismiss()
            }
        }
    }

    /// After the first crate the player has opened, show the "first_crate_opened" paywall once.
    /// It waits a moment so the dismiss animation finishes before the paywall appears.
    private func showFirstCratePaywallIfNeeded() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            SuperwallManager.shared.registerFirstTime(placement: "first_crate_opened")
        }
    }
}

// MARK: - Subviews

struct GridView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel

    // Grid layout constants - matching LibraryView
    private let numColumns = 2
    private let gridPadding: CGFloat = 8
    private let wrapperMargin: CGFloat = 4

    private var cardWidth: CGFloat {
        let screenWidth = UIScreen.main.bounds.width
        let availableWidth = screenWidth - (gridPadding * 2)
        let columnWidth = availableWidth / CGFloat(numColumns)
        return columnWidth - (wrapperMargin * 2)
    }

    private var cardHeight: CGFloat {
        cardWidth * 1.6
    }

    private var columns: [GridItem] {
        [
            GridItem(.flexible(), spacing: wrapperMargin * 2),
            GridItem(.flexible(), spacing: wrapperMargin * 2)
        ]
    }

    // Animation constants - matching React Native version
    private let cardStaggerDelay: Double = 0.4 // 400ms between cards
    private let cardDropDuration: Double = 1.0 // 1000ms drop animation
    private let cardBounceDuration: Double = 0.5 // 500ms bounce animation

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: columns, spacing: wrapperMargin) {
                        ForEach(Array(viewModel.drops.enumerated()), id: \.element.uniqueId) { index, drop in
                            AnimatedGridItem(
                                drop: drop,
                                index: index,
                                cardWidth: cardWidth,
                                cardHeight: cardHeight,
                                staggerDelay: cardStaggerDelay,
                                dropDuration: cardDropDuration,
                                bounceDuration: cardBounceDuration,
                                onAnimationStart: { cardIndex in
                                    // Auto-scroll to show the row containing this card as it animates in
                                    // Matching React Native behavior: scroll to row index
                                    let rowIndex = cardIndex / numColumns
                                    let totalRows = Int(ceil(Double(viewModel.drops.count) / Double(numColumns)))

                                    // Only auto-scroll if there are more than 2 rows
                                    if totalRows > 2 {
                                        // Scroll to the first card in the row
                                        let firstCardInRow = rowIndex * numColumns
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                                            withAnimation(.easeInOut(duration: 0.5)) {
                                                proxy.scrollTo("card-\(firstCardInRow)", anchor: .center)
                                            }
                                        }
                                    }
                                },
                                onAnimationComplete: { cardIndex in
                                    // FIXED: Use ViewModel to track completion to prevent race conditions
                                    viewModel.markAnimationComplete(cardIndex: cardIndex)
                                }
                            )
                            .padding(wrapperMargin)
                            .id("card-\(index)")
                        }
                    }
                    .padding(.horizontal, gridPadding)
                    .padding(.bottom, 20)
                }
            }
        }
    }
}

struct AnimatedGridItem: View {
    let drop: CrateDropUI
    let index: Int
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let staggerDelay: Double
    let dropDuration: Double
    let bounceDuration: Double
    let onAnimationStart: ((Int) -> Void)?
    let onAnimationComplete: ((Int) -> Void)?

    @State private var translateY: CGFloat = -160 // Start above, matching RN version
    @State private var scale: CGFloat = 0.4 // Start smaller, matching RN version
    @State private var opacity: Double = 0
    @State private var rotation: Double = -12 // Start rotated, matching RN version
    @State private var hasAnimated = false

    var body: some View {
        CardView(
            card: drop.toUserCard(),
            cardWidth: cardWidth,
            cardHeight: cardHeight,
            onPress: {},
            isInteractive: false
        )
        .offset(y: translateY)
        .opacity(opacity)
        .scaleEffect(scale)
        .rotationEffect(.degrees(rotation))
        .onAppear {
            if !hasAnimated {
                hasAnimated = true

                // Trigger callback when animation starts
                let delay = Double(index) * staggerDelay
                DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.12) {
                    onAnimationStart?(index)
                }

                // Combined animation sequence matching React Native
                // Opacity, drop, and rotation happen together
                withAnimation(.easeOut(duration: 0.52).delay(delay)) {
                    opacity = 1.0
                }

                withAnimation(.easeOut(duration: dropDuration).delay(delay)) {
                    translateY = 0
                }

                withAnimation(.spring(response: 0.183, dampingFraction: 0.67).delay(delay)) {
                    rotation = 0
                }

                // Scale up animation
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    withAnimation(.spring(response: 0.235, dampingFraction: 0.47)) {
                        scale = 1.04
                    }
                }

                // Bounce effect after drop completes
                DispatchQueue.main.asyncAfter(deadline: .now() + delay + dropDuration) {
                    // First bounce up
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.64)) {
                        translateY = -4
                    }

                    // Scale back down at same time as bounce up
                    withAnimation(.spring(response: 0.235, dampingFraction: 0.47)) {
                        scale = 1.0
                    }

                    // Then bounce back down
                    DispatchQueue.main.asyncAfter(deadline: .now() + bounceDuration) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.67)) {
                            translateY = 0
                        }

                        // Notify animation complete after bounce finishes
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            onAnimationComplete?(index)
                        }
                    }
                }
            }
        }
    }
}

struct ReelView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel

    var body: some View {
        VStack {
            Spacer()

            // ISOLATED LAYER - Extract the moving part to its own View struct
            // This ensures that when 'offset' changes, only this struct is evaluated,
            // not the parent container
            ReelStrip(
                drops: viewModel.reelDrops,
                offset: viewModel.reelOffset,
                landedRarity: viewModel.hasLanded ? viewModel.winnerDrop?.rarityTier : nil,
                onSizeChange: { width in
                    viewModel.updateScreenWidth(width)
                }
            )
            .frame(height: 300)

            Spacer()

            // Stop Button - Extracted to prevent recalculation
            // Disable button during landing phase
            StopButton(action: { viewModel.stopSpin() })
                .disabled(viewModel.isLanding || viewModel.hasLanded)
                .opacity(viewModel.isLanding || viewModel.hasLanded ? 0.5 : 1.0)
        }
    }
}

// Extract the moving part to its own View struct.
// This ensures that when 'offset' changes, only this struct is evaluated,
// not the parent container.
struct ReelStrip: View {
    let drops: [CrateDropUI]
    let offset: CGFloat
    /// The winning card's rarity once the reel has stopped on it; nil while it is still moving.
    var landedRarity: String? = nil
    var onSizeChange: ((CGFloat) -> Void)? = nil

    private var markerColor: Color {
        guard let landedRarity else { return .white }
        return RarityColors.swiftUIColor(for: landedRarity)
    }

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                HStack(spacing: 12) {
                    ForEach(drops) { drop in
                        // Simplified Card for Reel (Remove complex interactions/animations inside the card)
                        ReelCardWrapper(drop: drop)
                    }
                }
                .offset(x: offset)
                // FIX: Use minWidth instead of fixed width to prevent layout clipping issues
                // This allows the HStack to be its intrinsic size while ensuring it's at least screen width
                .frame(minWidth: geometry.size.width, alignment: .leading)
                // THE SECRET SAUCE:
                // Offloads this entire view hierarchy to Metal (GPU).
                // Without this, SwiftUI calculates layout for 60 complex cards every frame.
                // With this, it calculates it once, creates a texture, and slides the texture.
                .drawingGroup()
                .onAppear {
                    // Tell ViewModel our exact width
                    onSizeChange?(geometry.size.width)
                }
            }
            .clipped()

            // Cards fade into the screen edges instead of being cut off
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .black, location: 0),
                    .init(color: .clear, location: 0.14),
                    .init(color: .clear, location: 0.86),
                    .init(color: .black, location: 1)
                ]),
                startPoint: .leading,
                endPoint: .trailing
            )
            .allowsHitTesting(false)

            // Center marker: white while spinning, the winner's rarity color once it lands
            VStack(spacing: 0) {
                Image(systemName: "arrowtriangle.down.fill")
                    .font(.system(size: 14))
                Capsule()
                    .frame(width: 3, height: 232)
                Image(systemName: "arrowtriangle.up.fill")
                    .font(.system(size: 14))
            }
            .foregroundColor(markerColor)
            .shadow(color: markerColor.opacity(0.8), radius: landedRarity == nil ? 4 : 12)
            .animation(.easeOut(duration: 0.3), value: landedRarity)
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false) // Allow touches to pass through to cards
        }
        .background(
            RarityRevealGlow(rarityTier: landedRarity, isActive: landedRarity != nil, diameter: 380)
        )
        .padding(.vertical, 25) // Increased padding to account for epic aura blur (25px) and scale expansion
    }
}

// Wrapper to ensure CardView is static
struct ReelCardWrapper: View {
    let drop: CrateDropUI

    var body: some View {
        CardView(
            card: drop.toUserCard(),
            cardWidth: 140,
            cardHeight: 220,
            onPress: {},
            enableScrollAnimation: false, // Vital: No text scrolling inside spinning cards
            isInteractive: false
        )
        // Ensure the card renders as a bitmap before being composited
        // This helps if CardView has shadows or complicated shapes
        .compositingGroup()
    }
}

struct StopButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("STOP")
                .font(.monumentExtended(size: 18))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 60)
                .background(
                    LinearGradient(
                        colors: [Color(hex: "#7F6CFF")!, Color(hex: "#9B59B6")!, Color(hex: "#E74C3C")!],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .cornerRadius(30)
                .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 5)
        }
        .padding(20)
    }
}

/// A soft glow in the rarity's color, drawn behind a crate or card. Higher rarities glow brighter,
/// and rare and epic also pulse.
struct RarityRevealGlow: View {
    let rarityTier: String?
    let isActive: Bool
    var diameter: CGFloat = 520

    @State private var pulsing = false

    private var level: Int { RarityColors.revealLevel(for: rarityTier) }

    private var peakOpacity: Double {
        switch level {
        case 3: return 0.62
        case 2: return 0.5
        case 1: return 0.34
        default: return 0.22
        }
    }

    var body: some View {
        let color = RarityColors.swiftUIColor(for: rarityTier)

        RadialGradient(
            gradient: Gradient(stops: [
                .init(color: color.opacity(peakOpacity), location: 0),
                .init(color: color.opacity(peakOpacity * 0.35), location: 0.45),
                .init(color: .clear, location: 1)
            ]),
            center: .center,
            startRadius: 0,
            endRadius: diameter / 2
        )
        .frame(width: diameter, height: diameter)
        .scaleEffect(pulsing ? 1.08 : 0.94)
        .opacity(isActive ? 1 : 0)
        .animation(.easeOut(duration: 0.5), value: isActive)
        .allowsHitTesting(false)
        .onAppear {
            guard level >= 2 else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulsing = true
            }
        }
    }
}

/// A one-time burst of sparks in the rarity's color, shown for rare and epic pulls only.
struct RarityBurst: View {
    let rarityTier: String?

    @State private var fired = false

    private var level: Int { RarityColors.revealLevel(for: rarityTier) }
    private var sparkCount: Int { level >= 3 ? 28 : 16 }

    var body: some View {
        let color = RarityColors.swiftUIColor(for: rarityTier)

        ZStack {
            if level >= 2 {
                ForEach(0..<sparkCount, id: \.self) { index in
                    RaritySpark(
                        color: color,
                        angle: Double(index) / Double(sparkCount) * 2 * Double.pi,
                        distance: (index % 2 == 0 ? 210 : 150) + (level >= 3 ? 40 : 0),
                        size: index % 3 == 0 ? 7 : 4,
                        fired: fired
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            guard level >= 2 else { return }
            withAnimation(.easeOut(duration: level >= 3 ? 1.1 : 0.85).delay(0.18)) {
                fired = true
            }
        }
    }
}

private struct RaritySpark: View {
    let color: Color
    let angle: Double
    let distance: CGFloat
    let size: CGFloat
    let fired: Bool

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .offset(
                x: fired ? CGFloat(cos(angle)) * distance : 0,
                y: fired ? CGFloat(sin(angle)) * distance : 0
            )
            .opacity(fired ? 0 : 1)
    }
}

private struct ResultCardView: View {
    let winner: CrateDropUI
    let spotifyTrackId: String?

    var body: some View {
        CardView(
            card: winner.toUserCard(),
            cardWidth: 240,
            cardHeight: 360,
            onPress: {},
            isInteractive: false
        )
    }
}

struct ResultView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    let onDismiss: () -> Void
    let parentDismiss: () -> Void
    @State private var scale: CGFloat = 0.5
    @State private var rarityLabelVisible = false
    @State private var audioPlayer: AVPlayer? // Audio player for background preview playback

    var body: some View {
        VStack {
            Spacer()

            if let winner = viewModel.winnerDrop {
                Text(RarityColors.displayName(for: winner.rarityTier).uppercased())
                    .font(.monumentExtended(size: 16))
                    .tracking(3)
                    .foregroundColor(RarityColors.swiftUIColor(for: winner.rarityTier))
                    .opacity(rarityLabelVisible ? 1 : 0)
                    .padding(.bottom, 12)

                ResultCardView(winner: winner, spotifyTrackId: viewModel.collectedTrackId)
                .scaleEffect(scale)
                .background(
                    ZStack {
                        RarityRevealGlow(rarityTier: winner.rarityTier, isActive: true)
                        RarityBurst(rarityTier: winner.rarityTier)
                    }
                )
                .onAppear {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                        scale = 1.0
                    }
                    withAnimation(.easeOut(duration: 0.4).delay(0.25)) {
                        rarityLabelVisible = true
                    }

                    // Start playing preview audio in background
                    if let trackId = viewModel.collectedTrackId {
                        Task {
                            await loadAndPlayPreview(trackId: trackId)
                        }
                    }

                    // The first card a player gets is a high point: ask for a rating (once).
                    if viewModel.isRealCrate {
                        AppReviewPrompt.requestAfterFirstCrateIfNeeded()
                    }
                }
                .onDisappear {
                    // Stop audio playback when leaving the collect page
                    stopAudio()
                }
            }

            Spacer()

            // Most new players who left never tried the rhythm game: point them straight at it.
            Button {
                stopAudio()
                parentDismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    NotificationCenter.default.post(name: .openRhythmGame, object: nil)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text("Play it to earn your next crate")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Color.white.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(Color.white.opacity(0.22), lineWidth: 1)
                )
                .cornerRadius(24)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, -8)

            // Navigation to artist discography page
            if let artistName = viewModel.artistName,
               let trackId = viewModel.collectedTrackId {
                NavigationLink(
                    destination: ArtistDiscographyView(
                        artistName: artistName,
                        artistId: viewModel.artistId,
                        artistSpotifyId: viewModel.artistSpotifyId,
                        trackId: trackId,
                        isFromCollectPage: true,
                        freeDailyDropsRemainingText: viewModel.freeDailyDropsRemainingText
                    )
                ) {
                    Text("COLLECT")
                        .font(.monumentExtended(size: 18))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "#7F6CFF")!, Color(hex: "#9B59B6")!, Color(hex: "#E74C3C")!],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(30)
                }
                .padding(20)
            } else {
                // Fallback to dismiss if navigation info is not available
                Button(action: onDismiss) {
                    Text("COLLECT")
                        .font(.monumentExtended(size: 18))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "#7F6CFF")!, Color(hex: "#9B59B6")!, Color(hex: "#E74C3C")!],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(30)
                }
                .padding(20)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            // Pause audio when app goes to background
            stopAudio()
        }
    }

    // MARK: - Audio Playback
    private func loadAndPlayPreview(trackId: String) async {
        print("🎵 [ResultView] Loading preview for trackId: \(trackId)")
        do {
            let previewUrl = try await RhythmGameService.shared.fetchDeezerPreviewUrl(trackId: trackId)
            await MainActor.run {
                if let url = URL(string: previewUrl) {
                    print("✅ [ResultView] Preview URL loaded, setting up audio: \(previewUrl)")
                    setupAudio(url: url)
                    startAudio()
                } else {
                    print("❌ [ResultView] Invalid preview URL format: \(previewUrl)")
                }
            }
        } catch {
            print("❌ [ResultView] Failed to load preview URL: \(error)")
            // Don't show error to user - background audio is optional
        }
    }

    private func setupAudio(url: URL) {
        print("🎵 [ResultView] Setting up audio playback from URL: \(url)")

        // Clean up previous player if any
        audioPlayer?.pause()
        audioPlayer = nil

        // Create new player
        let player = AVPlayer(url: url)
        player.volume = 1.0

        // Configure audio session for playback
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("❌ [ResultView] Failed to configure audio session: \(error)")
        }

        audioPlayer = player
        print("✅ [ResultView] Audio player created")
    }

    private func startAudio() {
        guard let player = audioPlayer else {
            print("⚠️ [ResultView] Cannot start audio - player is nil")
            return
        }
        print("🎵 [ResultView] Starting audio playback")
        player.seek(to: .zero) // Reset to beginning
        player.play()
    }

    private func stopAudio() {
        audioPlayer?.pause()
        audioPlayer = nil
        print("🛑 [ResultView] Audio playback stopped")
    }
}


struct ErrorView: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 50))
                .foregroundColor(.yellow)

            Text("Error")
                .font(.title)
                .foregroundColor(.white)

            Text(message)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding()

            Button("Go Back", action: onDismiss)
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
        }
    }
}

struct DailyLimitReachedView: View {
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            // Icon
            Image(systemName: "lock.fill")
                .font(.system(size: 60))
                .foregroundColor(Color(hex: "#7F6CFF"))

            // Title
            Text("Daily Limit Reached")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.white)

            // Message
            VStack(spacing: 12) {
                Text("You've opened 5 lootboxes today!")
                    .font(.system(size: 16))
                    .foregroundColor(.gray)

                Text("Upgrade to Pro for unlimited daily opens")
                    .font(.system(size: 16))
                    .foregroundColor(.gray)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)

            Spacer()

            // Upgrade Button
            Button(action: {
                // Present Superwall paywall
                SuperwallManager.shared.presentPaywall(placement: "dailyLimitUpgrade") {
                    // After paywall is dismissed, check if user now has pro access
                    // If they do, we could automatically retry opening the crate
                    // For now, just dismiss the view
                    onDismiss()
                }
            }) {
                Text("Upgrade to Pro")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "#7F6CFF")!, Color(hex: "#9B59B6")!],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(28)
            }
            .padding(.horizontal, 24)

            // Go Back Button
            Button(action: onDismiss) {
                Text("Go Back")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.gray)
            }
            .padding(.bottom, 32)
        }
        .padding()
        .background(Color.black.ignoresSafeArea())
    }
}
