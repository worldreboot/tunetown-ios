import SwiftUI
import Supabase
import Combine
import QuartzCore
import SceneKit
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
    /// A free player has used today's pack opens: the view says so, then shows the Pro paywall.
    @Published var showDailyLimitNotice: Bool = false
    @Published private(set) var dailyDropLimit: Int?
    @Published private(set) var dailyDropsOpenedToday: Int?
    @Published private(set) var latestOpenWasPro: Bool?

    // Card ring (crate-deal / crate-pick): the server deals face-down cards, the player picks one.
    @Published private(set) var ringCardCount: Int = 0
    @Published private(set) var pickedRingIndex: Int?
    @Published private(set) var isPickingCard = false
    private var dealId: Int?

    // Peeking at the face-down cards before picking (`crate_peek` flag, decided by the server).
    @Published private(set) var peekState: CratePeekState?
    /// "index-attribute" of the peek being fetched.
    @Published private(set) var peekingKey: String?
    @Published var peekError: String?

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

        do {
            var response = try await CrateService.shared.dealCrate(purchaseId: purchaseId)
            var attempts = 0
            while response.status == "processing" && attempts < 15 {
                attempts += 1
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
            self.peekState = response.peek
            EventLogger.log("pack_opening_started", ["cards": .number(Double(cardCount))])
            return true
        } catch {
            handleCrateOpenError(error)
            return false
        }
    }

    /// True when the server lets the player peek at this deal's face-down cards.
    var canPeek: Bool { peekState?.enabled == true && pickedRingIndex == nil }

    /// Uncovers one fact about the face-down card at `index`.
    func peekRingCard(at index: Int, attribute: String) async {
        guard let dealId, canPeek, peekingKey == nil, !isPickingCard else { return }
        peekingKey = "\(index)-\(attribute)"
        peekError = nil
        defer { peekingKey = nil }
        do {
            let response = try await CrateService.shared.peekCard(dealId: dealId, index: index, attribute: attribute)
            if response.status == "ok", let state = response.state {
                EventLogger.log("peek_used", [
                    "attribute": .string(attribute),
                    "coins": .number(peekState?.nextPeekCost ?? 0),
                ])
                peekState = state
            } else {
                peekError = response.message ?? "Couldn't peek. Try again."
            }
        } catch {
            peekError = "Couldn't peek. Try again."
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
                EventLogger.log("card_picked", ["guess": .bool(true)])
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
            EventLogger.log("card_picked", ["guess": .bool(false)])
            EventLogger.log("card_kept", [
                "rarity": .string(winnerDrop?.rarityTier ?? ""),
                "guess": .bool(false),
            ])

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
            EventLogger.log("guess_started")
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
        var guessProps: [String: EventLogger.Value] = ["status": .string(guess.status)]
        if let solvedStage = guess.solvedStage {
            guessProps["solved_stage"] = .number(Double(solvedStage))
        }
        EventLogger.log("guess_finished", guessProps)
        EventLogger.log("card_kept", ["rarity": .string(card.rarity.lowercased()), "guess": .bool(true)])
        guessResultLine = guess.resultLine
        guessRevealPending = true

        let urls = drops.compactMap { $0.imageUrl }.compactMap { URL(string: $0) }
        Task { await ImagePrefetcher.shared.prefetch(urls) }

        withAnimation(.easeInOut(duration: 0.3)) {
            activeGuess = nil
            // The card grid is already up when it was dealt out of the pack (state .packReveal).
            if state != .cardRing && state != .packReveal {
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
            reportDailyLimitReached()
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
                    await MainActor.run { reportDailyLimitReached() }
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

    /// Out of free opens for today: tell the player first (the view's alert).
    private func reportDailyLimitReached() {
        EventLogger.log("daily_limit_reached")
        showDailyLimitNotice = true
    }

    /// The player dismissed the notice: show the Pro paywall, then leave the pack unopened.
    func presentDailyLimitPaywall() {
        // After the alert has gone, or the paywall can't come up over it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            SuperwallManager.shared.forcePresentPaywall(placement: "campaign_trigger") {
                Task { @MainActor in
                    self.shouldDismiss = true
                }
            }
        }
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
            print("✅ Daily lootbox limit error detected")
            reportDailyLimitReached()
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
    /// Set by the onboarding tutorial. The screen then shows tutorial captions and, instead of
    /// closing itself, reports whether the pack was opened so the tutorial can move on.
    var onTutorialFinished: ((_ opened: Bool) -> Void)? = nil
    /// Onboarding tutorial: the guess is explained once before its first clip plays.
    @State private var guessIntroSeen = false
    /// The first time a pack is opened on this device, the steps are explained first.
    @State private var showOpeningTutorial = false
    @StateObject private var viewModel = CrateDetailsViewModel()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hideTabBar) private var hideTabBar
    @State private var notificationObserver: NSObjectProtocol?

    /// The pack artist's catalogue id, when the pack carries a plain numeric one.
    private var catalogueArtistId: String? {
        PackOpeningTutorial.catalogueId(from: crate.artistSpotifyId)
    }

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
                CardGridPickerView(viewModel: viewModel, artistName: viewModel.artistName ?? crate.artistName, artistImageUrl: crate.artistImage)
            case .packReveal:
                Pack3DRevealView(
                    viewModel: viewModel,
                    packImageUrl: crate.artistImage,
                    packArtistName: crate.artistName,
                    onClose: { close(opened: false) },
                    isTutorial: onTutorialFinished != nil
                )
            case .result:
                ResultView(
                    viewModel: viewModel,
                    onDismiss: { close(opened: true) },
                    parentDismiss: { close(opened: true) },
                    isTutorial: onTutorialFinished != nil
                )
            case .error(let message):
                ErrorView(message: message, onDismiss: {
                    if let onTutorialFinished {
                        onTutorialFinished(false)
                    } else {
                        dismiss()
                    }
                })
            }

            // Drop guess: name the picked card's song before it is revealed.
            if let guess = viewModel.activeGuess {
                if onTutorialFinished != nil, !guessIntroSeen, guess.isPlaying {
                    // The stage clock starts with the first clip, so nothing is lost by reading.
                    DropGuessTutorialIntro(state: guess) {
                        withAnimation(.easeInOut(duration: 0.25)) { guessIntroSeen = true }
                    }
                    .transition(.opacity)
                    .zIndex(20)
                } else {
                    DropGuessView(state: guess) { finished in
                        viewModel.completeDropGuess(finished)
                    }
                    .id(guess.guessId)
                    .transition(.opacity)
                    .zIndex(20)
                }
            }

            if showOpeningTutorial {
                PackOpeningTutorialView(
                    artistName: crate.artistName,
                    artistImage: crate.artistImage,
                    catalogueArtistId: catalogueArtistId,
                    includesGuess: FeatureFlagService.shared.isOn(.soundcheck)
                ) {
                    PackOpeningTutorial.markSeen()
                    withAnimation(.easeInOut(duration: 0.3)) { showOpeningTutorial = false }
                }
                .transition(.opacity)
                .zIndex(40)
            }
        }
        .task {
            // The onboarding tutorial walks through the opening itself, with captions.
            if onTutorialFinished != nil {
                PackOpeningTutorial.markSeen()
                return
            }
            guard !PackOpeningTutorial.isSeen, !crate.isOpened else { return }
            let onboarding = OnboardingService.shared
            if !onboarding.isEnabled { await onboarding.loadConfig() }
            guard onboarding.isEnabled, viewModel.activeGuess == nil else { return }
            if case .result = viewModel.state { return }
            showOpeningTutorial = true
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
                        // The player collected the card and came back: the pack was opened.
                        EventLogger.log("crate_opened", [
                            "tutorial": .bool(onTutorialFinished != nil),
                            "collected": .bool(true),
                        ])
                        if onTutorialFinished == nil { showFirstCratePaywallIfNeeded() }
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
        .alert("Out of free pack opens", isPresented: $viewModel.showDailyLimitNotice) {
            Button("OK") { viewModel.presentDailyLimitPaywall() }
        } message: {
            Text("You've used all of today's free pack opens. Your pack is saved, and free opens come back tomorrow.")
        }
        .onChange(of: viewModel.shouldDismiss) { shouldDismiss in
            if shouldDismiss {
                if let onTutorialFinished {
                    onTutorialFinished(viewModel.winnerDrop != nil)
                } else {
                    dismiss()
                }
            }
        }
    }

    /// Leaves the screen. In the tutorial the paywall waits and the tutorial takes over.
    private func close(opened: Bool) {
        if opened {
            EventLogger.log("crate_opened", ["tutorial": .bool(onTutorialFinished != nil)])
        } else {
            // Left without opening it. Once dealt, the cards wait for next time.
            EventLogger.log("pack_opening_left", [
                "dealt": .bool(viewModel.ringCardCount > 0),
                "tutorial": .bool(onTutorialFinished != nil),
            ])
        }
        if let onTutorialFinished {
            onTutorialFinished(opened)
            return
        }
        dismiss()
        showFirstCratePaywallIfNeeded()
    }

    /// After a pack is opened, a player without Pro is offered it: once per launch when the
    /// after-drop rule is on, otherwise only after the first pack ever ("first_crate_opened").
    /// It waits a moment so the dismiss animation finishes before the paywall appears.
    private func showFirstCratePaywallIfNeeded() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if MainActor.assumeIsolated({ NativePaywallPresenter.presentAfterDrop() }) { return }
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

struct Pack3DConfiguration: Equatable {
    let imageUrl: String?
    let prizeImageUrl: String?
    let title: String
    let artistName: String
    let showsPackLabels: Bool
    let cardPreviews: [Pack3DCardPreview]
}

struct Pack3DCardPreview: Equatable {
    let id: String
    let card: UserCard
    let title: String
    let artistName: String
    let imageUrl: String?
    let rarityTier: String
    let backgroundColor: String
    let borderColor: String
}

enum Pack3DRevealPhase: Equatable {
    case idle
    case tearPrompt
    case tearing(CGFloat)
    case tornOff
    case opening
}

struct Pack3DRevealView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    let packImageUrl: String?
    let packArtistName: String
    let onClose: () -> Void
    /// Onboarding tutorial: a caption explains each stage.
    var isTutorial = false

    @State private var phase: Pack3DRevealPhase = .idle
    @State private var dragOffset: CGSize = .zero
    @State private var traceProgress: CGFloat = 0
    @State private var hasStartedOpening = false
    @State private var hasCompleted = false
    @State private var isPreparingPack = false
    @State private var previewOrderSignature = ""
    @State private var previewOrder: [UUID] = []
    /// The face-down cards have come out of the torn pack into the grid.
    @State private var showCardGrid = false

    private var tilt: CGPoint {
        CGPoint(
            x: max(-1, min(1, dragOffset.width / 140)),
            y: max(-1, min(1, dragOffset.height / 180))
        )
    }

    private var canClose: Bool {
        phase == .idle || phase == .tearPrompt
    }

    private var packCardPreviews: [Pack3DCardPreview] {
        let dropsByUniqueId = Dictionary(uniqueKeysWithValues: viewModel.drops.map { ($0.uniqueId, $0) })
        var orderedDrops = previewOrder.compactMap { dropsByUniqueId[$0] }

        if orderedDrops.isEmpty, !viewModel.drops.isEmpty {
            orderedDrops = decoyFirstShuffledDrops(from: viewModel.drops)
        }

        if orderedDrops.count != viewModel.drops.count {
            let orderedIds = Set(orderedDrops.map(\.uniqueId))
            orderedDrops.append(contentsOf: viewModel.drops.filter { !orderedIds.contains($0.uniqueId) })
        }

        return orderedDrops.prefix(10).map { drop in
                Pack3DCardPreview(
                    id: drop.id,
                    card: drop.toUserCard(),
                    title: drop.trackName,
                    artistName: drop.artistName,
                    imageUrl: drop.imageUrl,
                    rarityTier: drop.rarityTier,
                    backgroundColor: drop.backgroundColor,
                    borderColor: drop.borderColor
                )
        }
    }

    private var currentPreviewSignature: String {
        viewModel.drops
            .map { "\($0.uniqueId.uuidString):\($0.id):\($0.isWinner)" }
            .joined(separator: "|")
    }

    private func refreshPreviewOrder() {
        let signature = currentPreviewSignature
        guard signature != previewOrderSignature else { return }

        previewOrderSignature = signature
        let shuffledDrops = decoyFirstShuffledDrops(from: viewModel.drops)

        previewOrder = shuffledDrops.map(\.uniqueId)
    }

    private func decoyFirstShuffledDrops(from drops: [CrateDropUI]) -> [CrateDropUI] {
        var shuffledDrops = drops.shuffled()

        if shuffledDrops.count > 1,
           shuffledDrops.first?.isWinner == true,
           let decoyIndex = shuffledDrops.indices.dropFirst().first(where: { !shuffledDrops[$0].isWinner }) {
            shuffledDrops.swapAt(0, decoyIndex)
        }

        return shuffledDrops
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Once the pack is open, a glow in the pulled card's rarity color hints at what's inside.
            // It is drawn as an overlay because it is wider than the screen: placed straight into
            // this stack it widened the stack, and everything else here (the card grid) was then
            // laid out to that width and ran off both sides of the screen.
            Color.clear
                .overlay(
                    RarityRevealGlow(
                        rarityTier: viewModel.winnerDrop?.rarityTier,
                        isActive: phase == .opening && viewModel.winnerDrop != nil
                    )
                )
                .allowsHitTesting(false)

            let configuration = Pack3DConfiguration(
                imageUrl: packImageUrl,
                prizeImageUrl: nil,
                title: "tune64",
                artistName: packArtistName,
                showsPackLabels: true,
                cardPreviews: packCardPreviews
            )

            packRevealContent(configuration: configuration)
                .onAppear {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
                }

            if showCardGrid {
                CardGridPickerView(
                    viewModel: viewModel,
                    artistName: viewModel.artistName ?? packArtistName,
                    artistImageUrl: packImageUrl,
                    emergesFromPack: true
                )
            }

            if canClose {
                VStack {
                    HStack {
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                                .background(Color.black.opacity(0.46))
                                .clipShape(Circle())
                                .overlay(
                                    Circle()
                                        .stroke(Color.white.opacity(0.18), lineWidth: 1)
                                )
                        }
                        .accessibilityLabel("Close")

                        Spacer()
                    }
                    .padding(.leading, 16)
                    .padding(.top, 12)

                    Spacer()
                }
                .transition(.opacity)
            }

            if phase == .idle && !isPreparingPack {
                VStack {
                    Spacer()

                    HStack {
                        Text("Tap the pack to open")
                            .font(.monumentExtended(size: 14))
                            .foregroundColor(.white.opacity(0.86))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Color.black.opacity(0.42))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )
                    .padding(.bottom, 42)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .transition(.opacity)
        .overlay(alignment: .top) {
            if isTutorial, let tutorialText {
                TutorialCaption(step: "Your first pack", text: tutorialText)
                    .padding(.top, 64)
                    .transition(.opacity)
                    .id(tutorialText)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: tutorialText)
        .onAppear {
            refreshPreviewOrder()
        }
        .onChange(of: viewModel.drops) { _ in
            refreshPreviewOrder()
        }
    }

    /// What to do right now, for the onboarding tutorial. Nil once the cards are out: the card
    /// picker has its own instructions and needs the space.
    private var tutorialText: String? {
        if showCardGrid { return nil }
        switch phase {
        case .idle:
            return isPreparingPack
                ? "Shuffling your cards..."
                : "This is your pack. Tap it to start opening it."
        case .tearPrompt, .tearing:
            return "Swipe along the dotted line to tear the top off."
        case .tornOff, .opening:
            return "Here come your cards."
        }
    }

    private func packRevealContent(configuration: Pack3DConfiguration) -> some View {
        let packSize = CGSize(width: min(UIScreen.main.bounds.width, 240), height: 330)

        return GeometryReader { geometry in
            let isZoomedForTear = phase.isTraceActive || phase == .tornOff
            let tearZoomScale: CGFloat = isZoomedForTear ? 1.62 : 1
            let traceLineLocalY = packSize.height * 0.31 + 24
            let traceLineFromCenter = (traceLineLocalY - packSize.height / 2) * tearZoomScale
            let targetTraceY = geometry.size.height - max(86, geometry.safeAreaInsets.bottom + 70)
            let centeredTraceY = geometry.size.height / 2 + traceLineFromCenter
            let tearZoomOffsetY = isZoomedForTear ? targetTraceY - centeredTraceY : 0
            let packCenterY = geometry.size.height / 2 + tearZoomOffsetY
            let packTopY = packCenterY - packSize.height * tearZoomScale / 2
            let tearPromptY = max(geometry.safeAreaInsets.top + 78, packTopY - 34)

            ZStack {
                ZStack {
                    SceneKitPackView(
                        configuration: configuration,
                        phase: phase,
                        tilt: tilt
                    )
                    .frame(width: packSize.width, height: packSize.height)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard phase == .idle else { return }
                                dragOffset = value.translation
                            }
                            .onEnded { _ in
                                guard phase == .idle, !isPreparingPack else { return }
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                                    dragOffset = .zero
                                }
                                beginTearPrompt()
                            }
                    )

                    if phase.isTraceActive {
                        PackTearTraceOverlay(
                            progress: traceProgress,
                            onProgress: updateTraceProgress,
                            onComplete: completeTrace,
                            onCancel: cancelTrace
                        )
                        .frame(width: packSize.width, height: packSize.height)
                        .transition(.opacity)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .scaleEffect(tearZoomScale)
                .offset(y: tearZoomOffsetY)
                .animation(.spring(response: 0.42, dampingFraction: 0.82), value: isZoomedForTear)
                // The stack of cards rises out of the pack, and the empty pack drops away.
                .offset(y: showCardGrid ? geometry.size.height * 0.85 : 0)
                .opacity(showCardGrid ? 0 : 1)
                .animation(.easeIn(duration: 0.5).delay(0.18), value: showCardGrid)
                .allowsHitTesting(!showCardGrid)

                if phase == .tearPrompt {
                    Text("Trace the tear line")
                        .font(.monumentExtended(size: 14))
                        .foregroundColor(.white.opacity(0.86))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(Color.black.opacity(0.42))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.16), lineWidth: 1)
                        )
                        .position(x: geometry.size.width / 2, y: tearPromptY)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private func beginTearPrompt() {
        guard phase == .idle, !isPreparingPack else { return }
        isPreparingPack = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.55)

        Task { @MainActor in
            let prepared = await viewModel.preparePackCardsForReveal()
            isPreparingPack = false
            guard prepared, phase == .idle else { return }

            refreshPreviewOrder()
            traceProgress = 0
            phase = .tearPrompt
        }
    }

    private func updateTraceProgress(_ progress: CGFloat) {
        let clampedProgress = max(0, min(1, progress))
        if traceProgress < 0.82 && clampedProgress >= 0.82 {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.5)
        }
        traceProgress = clampedProgress
        phase = .tearing(clampedProgress)
    }

    private func completeTrace() {
        guard phase.isTraceActive else { return }
        traceProgress = 1
        phase = .tornOff
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.85)
        Task { @MainActor in
            refreshPreviewOrder()
            if viewModel.usesCardRing {
                // Once the torn top has flown off, the face-down cards come out of the pack into
                // the grid, where the player picks one.
                try? await Task.sleep(nanoseconds: 380_000_000)
                guard !hasCompleted else { return }
                hasCompleted = true
                showCardGrid = true
            } else {
                try? await Task.sleep(nanoseconds: 720_000_000)
                beginOpening()
            }
        }
    }

    private func cancelTrace() {
        guard phase.isTraceActive else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            traceProgress = 0
        }
        phase = .tearPrompt
    }

    private func beginOpening() {
        guard !hasStartedOpening else { return }
        hasStartedOpening = true
        phase = .opening

        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.8)

        DispatchQueue.main.asyncAfter(deadline: .now() + 4.15) {
            guard !hasCompleted else { return }
            hasCompleted = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            viewModel.completePackReveal()
        }
    }
}

#if DEBUG
struct Pack3DDebugPreviewView: View {
    let onClose: () -> Void

    @State private var useRemoteCover = true
    @State private var phase: Pack3DRevealPhase = .idle
    @State private var dragOffset: CGSize = .zero
    @State private var traceProgress: CGFloat = 0
    @State private var previewId = UUID()

    private let sampleCoverUrl = "https://i.scdn.co/image/ab6761610000e5eb6725802588d7dc1aba076ca5"

    private var tilt: CGPoint {
        CGPoint(
            x: max(-1, min(1, dragOffset.width / 140)),
            y: max(-1, min(1, dragOffset.height / 180))
        )
    }

    private var configuration: Pack3DConfiguration {
        Pack3DConfiguration(
            imageUrl: useRemoteCover ? sampleCoverUrl : nil,
            prizeImageUrl: nil,
            title: "Artist Profile",
            artistName: "Ariana Grande",
            showsPackLabels: true,
            cardPreviews: []
        )
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }

                    Text("3D Pack Preview")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)

                    Spacer()

                    Button(action: replay) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer(minLength: 8)

                debugPackContent

                Spacer(minLength: 12)

                VStack(spacing: 12) {
                    Toggle(isOn: $useRemoteCover) {
                        Text("Use sample artist image")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .tint(Color(hex: "#7F6CFF") ?? .purple)

                    Button(action: openPack) {
                        Label("Open Pack", systemImage: "sparkles")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(
                                LinearGradient(
                                    colors: [
                                        Color(hex: "#7F6CFF") ?? .purple,
                                        Color(hex: "#E74C3C") ?? .red
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .cornerRadius(26)
                    }
                    .disabled(phase != .idle)
                    .opacity(phase == .idle ? 1 : 0.55)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
    }

    private var debugPackContent: some View {
        let packSize = CGSize(width: min(UIScreen.main.bounds.width, 240), height: 330)

        return ZStack {
            SceneKitPackView(
                configuration: configuration,
                phase: phase,
                tilt: tilt
            )
            .id(previewId)
            .frame(width: packSize.width, height: packSize.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard phase == .idle else { return }
                        dragOffset = value.translation
                    }
                    .onEnded { _ in
                        guard phase == .idle else { return }
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                            dragOffset = .zero
                        }
                        beginTearPrompt()
                    }
            )

            if phase.isTraceActive {
                PackTearTraceOverlay(
                    progress: traceProgress,
                    onProgress: updateTraceProgress,
                    onComplete: completeTrace,
                    onCancel: cancelTrace
                )
                .frame(width: packSize.width, height: packSize.height)
                .transition(.opacity)
            }
        }
    }

    private func openPack() {
        guard phase == .idle else { return }
        beginTearPrompt()
    }

    private func beginTearPrompt() {
        guard phase == .idle else { return }
        traceProgress = 0
        phase = .tearPrompt
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.55)
    }

    private func updateTraceProgress(_ progress: CGFloat) {
        let clampedProgress = max(0, min(1, progress))
        if traceProgress < 0.82 && clampedProgress >= 0.82 {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.5)
        }
        traceProgress = clampedProgress
        phase = .tearing(clampedProgress)
    }

    private func completeTrace() {
        guard phase.isTraceActive else { return }
        traceProgress = 1
        phase = .tornOff
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.85)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
            phase = .opening
        }
    }

    private func cancelTrace() {
        guard phase.isTraceActive else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            traceProgress = 0
        }
        phase = .tearPrompt
    }

    private func replay() {
        phase = .idle
        dragOffset = .zero
        traceProgress = 0
        previewId = UUID()
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
    }
}
#endif

private extension Pack3DRevealPhase {
    var isTraceActive: Bool {
        switch self {
        case .tearPrompt, .tearing:
            return true
        case .idle, .tornOff, .opening:
            return false
        }
    }

    var tearProgress: CGFloat {
        if case let .tearing(progress) = self {
            return progress
        }
        return 0
    }
}

private struct PackTearTraceOverlay: View {
    let progress: CGFloat
    let onProgress: (CGFloat) -> Void
    let onComplete: () -> Void
    let onCancel: () -> Void

    @State private var hasStartedTrace = false
    @State private var tracePoints: [CGPoint] = []
    @State private var demoProgress: CGFloat = 0

    private let completionThreshold: CGFloat = 0.86
    private let startTolerance: CGFloat = 0.18
    private let verticalTolerance: CGFloat = 34

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width * 0.78
            let height: CGFloat = 48
            let originX = (geometry.size.width - width) / 2
            let originY = geometry.size.height * 0.31
            let centerY = originY + height / 2

            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: originX, y: centerY))
                    path.addLine(to: CGPoint(x: originX + width, y: centerY))
                }
                .stroke(
                    Color.white.opacity(0.28),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [8, 10])
                )

                if tracePoints.count > 1 {
                    tracePath
                        .stroke(
                            Color(hex: "#55D6FF") ?? .cyan,
                            style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round)
                        )
                        .blur(radius: 8)
                        .opacity(0.8)

                    tracePath
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white,
                                    Color(hex: "#7F6CFF") ?? .purple,
                                    Color(hex: "#55D6FF") ?? .cyan
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: .white.opacity(0.75), radius: 6)
                } else {
                    Circle()
                        .fill(Color.white.opacity(0.82))
                        .frame(width: 10, height: 10)
                        .position(x: originX, y: centerY)
                        .shadow(color: .white.opacity(0.75), radius: 8)

                    FingerTraceDemo(
                        progress: demoProgress,
                        originX: originX,
                        width: width,
                        centerY: centerY
                    )
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let localX = value.location.x - originX
                        let localY = value.location.y
                        let verticalDrift = abs(localY - centerY)
                        let normalized = max(0, min(1, localX / max(width, 1)))

                        if !hasStartedTrace {
                            guard normalized <= startTolerance && verticalDrift <= verticalTolerance else { return }
                            hasStartedTrace = true
                            tracePoints = [CGPoint(x: originX, y: centerY)]
                            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
                        }

                        guard verticalDrift <= verticalTolerance * 1.35 else { return }
                        let clampedX = max(originX, min(originX + width, value.location.x))
                        let clampedY = max(centerY - verticalTolerance, min(centerY + verticalTolerance, value.location.y))
                        let nextPoint = CGPoint(x: clampedX, y: clampedY)
                        if tracePoints.last.map({ hypot($0.x - nextPoint.x, $0.y - nextPoint.y) > 3 }) ?? true {
                            tracePoints.append(nextPoint)
                        }
                        onProgress(normalized)
                    }
                    .onEnded { _ in
                        defer { hasStartedTrace = false }
                        if progress >= completionThreshold {
                            onComplete()
                        } else {
                            withAnimation(.easeOut(duration: 0.18)) {
                                tracePoints.removeAll()
                            }
                            onCancel()
                        }
                    }
            )
            .onChange(of: progress) { newValue in
                if newValue <= 0.01 && !hasStartedTrace {
                    tracePoints.removeAll()
                    startDemoAnimation()
                }
            }
            .onAppear {
                startDemoAnimation()
            }
        }
        .allowsHitTesting(true)
    }

    private func startDemoAnimation() {
        guard !hasStartedTrace else { return }
        demoProgress = 0
        withAnimation(.easeInOut(duration: 1.55).repeatForever(autoreverses: false)) {
            demoProgress = 1
        }
    }

    private var tracePath: Path {
        Path { path in
            guard let first = tracePoints.first else { return }
            path.move(to: first)
            for point in tracePoints.dropFirst() {
                path.addLine(to: point)
            }
        }
    }
}

private struct FingerTraceDemo: View {
    let progress: CGFloat
    let originX: CGFloat
    let width: CGFloat
    let centerY: CGFloat

    var body: some View {
        let clamped = max(0, min(1, progress))
        let x = originX + width * clamped
        let y = centerY + sin(clamped * .pi * 2) * 2

        ZStack {
            Path { path in
                path.move(to: CGPoint(x: originX, y: centerY))
                path.addLine(to: CGPoint(x: x, y: y))
            }
            .trim(from: max(0, clamped - 0.34), to: clamped)
            .stroke(
                Color.white.opacity(0.44),
                style: StrokeStyle(lineWidth: 4, lineCap: .round)
            )

            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.45), radius: 5, x: 0, y: 2)
                .rotationEffect(.degrees(-18))
                .position(x: x, y: y + 22)
                .opacity(clamped < 0.96 ? 0.92 : 0)
        }
        .allowsHitTesting(false)
    }
}

/// Stops its scene while it isn't on screen, so packs in lists don't keep animating off screen.
final class PackSCNView: SCNView {
    /// Something covers the pack (a full screen game, say): it stops moving and stops drawing,
    /// so it takes no frames from what is in front of it.
    var isCovered = false {
        didSet { if isCovered != oldValue { applyPause() } }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        applyPause()
    }

    private func applyPause() {
        scene?.isPaused = window == nil || isCovered
    }
}

struct SceneKitPackView: UIViewRepresentable {
    let configuration: Pack3DConfiguration
    let phase: Pack3DRevealPhase
    let tilt: CGPoint
    /// A pack shown in a list or popup: it never opens, so it skips the cards inside and renders
    /// more cheaply.
    var isThumbnail = false
    /// Another screen is in front of the pack: it stops animating and drawing until uncovered.
    var isCovered = false

    func makeCoordinator() -> Coordinator {
        Coordinator(isThumbnail: isThumbnail)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = PackSCNView()
        view.backgroundColor = .clear
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = isThumbnail ? .multisampling2X : .multisampling4X
        view.scene = context.coordinator.makeScene()
        context.coordinator.apply(configuration: configuration)
        view.isCovered = isCovered
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.apply(configuration: configuration)
        context.coordinator.apply(phase: phase, tilt: tilt)
        (view as? PackSCNView)?.isCovered = isCovered
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        view.scene?.isPaused = true
    }

    final class Coordinator {
        private let isThumbnail: Bool
        /// Textures that are the same for every pack (gloss, bands, edges), drawn once.
        private static var sharedTextures: [String: UIImage] = [:]
        /// This pack's label textures, by whether the top brand is included.
        private var labelTextures: [String: UIImage] = [:]
        private var currentLabelKey: String?
        private var appliedLabelIncludesTopBrand: Bool?
        private var appliedTornTopLabelKey: String?
        private var surfaceIsTorn: Bool?
        private var lastTilt: CGPoint?

        init(isThumbnail: Bool = false) {
            self.isThumbnail = isThumbnail
        }

        private func sharedTexture(_ key: String, _ make: () -> UIImage) -> UIImage {
            if let texture = Self.sharedTextures[key] { return texture }
            let texture = make()
            Self.sharedTextures[key] = texture
            return texture
        }

        private let scene = SCNScene()
        private let packNode = SCNNode()
        private let prizeCardNode = SCNNode()
        private let prizeCardFoilNode = SCNNode()
        private let prizeCardWhiteRevealNode = SCNNode()
        private var cardStackNodes: [SCNNode] = []
        private var packWipeSliceNodes: [SCNNode] = []
        private let frontImageNode = SCNNode()
        private let labelOverlayNode = SCNNode()
        private let frontFoilNode = SCNNode()
        private let wrapperNode = SCNNode()
        private let topBandNode = SCNNode()
        private let topSealNode = SCNNode()
        private let leftBorderNode = SCNNode()
        private let rightBorderNode = SCNNode()
        private let tornOpeningMaskNode = SCNNode()
        private let tornOpeningEdgeNode = SCNNode()
        private let topTearVoidNode = SCNNode()
        private let topTearEdgeNode = SCNNode()
        private let tornTopNode = SCNNode()
        private var currentConfiguration: Pack3DConfiguration?
        private var currentTextureKey = ""
        private var currentPhase: Pack3DRevealPhase = .idle
        private let packWidth: CGFloat = 1.34
        private let packHeight: CGFloat = 1.92
        private let prizeCardWidth: CGFloat = 0.92
        private let prizeCardHeight: CGFloat = 1.32
        private let sideBorderWidth: CGFloat = 0.038
        private let bottomBorderHeight: CGFloat = 0.085
        private let topBorderHeight: CGFloat = 0.2
        private let wipeColumns = 7
        private let wipeRows = 11

        func makeScene() -> SCNScene {
            scene.background.contents = UIColor.clear

            let cameraNode = SCNNode()
            cameraNode.camera = SCNCamera()
            cameraNode.camera?.fieldOfView = 42
            cameraNode.position = SCNVector3(0, 0.05, 5.0)
            scene.rootNode.addChildNode(cameraNode)

            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = 240
            ambient.light?.color = UIColor(white: 0.72, alpha: 1)
            scene.rootNode.addChildNode(ambient)

            let key = SCNNode()
            key.light = SCNLight()
            key.light?.type = .omni
            key.light?.intensity = 950
            key.light?.color = UIColor.white
            key.position = SCNVector3(-1.8, 2.4, 2.8)
            scene.rootNode.addChildNode(key)

            let rim = SCNNode()
            rim.light = SCNLight()
            rim.light?.type = .omni
            rim.light?.intensity = 650
            rim.position = SCNVector3(2.4, -1.4, 1.9)
            scene.rootNode.addChildNode(rim)

            packNode.position = SCNVector3(0, 0, 0)
            packNode.eulerAngles = SCNVector3(-0.06, 0.22, -0.03)
            scene.rootNode.addChildNode(packNode)

            buildPack()
            applyIdleAnimation()
            return scene
        }

        func apply(configuration: Pack3DConfiguration) {
            // SwiftUI calls this on every update (each finger movement while tilting or tearing).
            guard configuration != currentConfiguration else { return }
            let tint = UIColor(red: 0.12, green: 0.12, blue: 0.15, alpha: 1)
            let textureKey = [
                configuration.imageUrl ?? "__pack_fallback__",
                configuration.prizeImageUrl ?? "__prize_fallback__",
                configuration.title,
                configuration.artistName,
                "\(configuration.showsPackLabels)",
                configuration.cardPreviews.map { "\($0.id):\($0.imageUrl ?? "")" }.joined(separator: ",")
            ].joined(separator: "|")
            currentConfiguration = configuration
            let labelKey = "\(configuration.title)|\(configuration.artistName)|\(configuration.showsPackLabels)"
            if labelKey != currentLabelKey {
                currentLabelKey = labelKey
                labelTextures.removeAll()
                let includesTopBrand = appliedLabelIncludesTopBrand ?? true
                appliedLabelIncludesTopBrand = nil
                setPackLabels(configuration, includesTopBrand: includesTopBrand)
                setTornTopLabel(configuration)
            }
            if currentTextureKey != textureKey {
                currentTextureKey = textureKey
                let fallback = fallbackImage(for: configuration, tint: tint)
                setAlbumImage(fallback, configuration: configuration)
                setPrizeCardImages(previews: configuration.cardPreviews, images: [:], fallbackImage: nil, configuration: configuration)

                let packImageUrl = configuration.imageUrl
                let prizeImageUrl = isThumbnail ? nil : configuration.prizeImageUrl
                let hasPreviewImageUrl = configuration.cardPreviews.contains { $0.imageUrl?.isEmpty == false }
                guard (packImageUrl?.isEmpty == false) || (prizeImageUrl?.isEmpty == false) || hasPreviewImageUrl else { return }

                Task {
                    let packImage: UIImage?
                    if let packImageUrl, !packImageUrl.isEmpty {
                        packImage = await ImageService.shared.loadImage(from: packImageUrl)
                    } else {
                        packImage = nil
                    }

                    let prizeImage: UIImage?
                    if let prizeImageUrl, !prizeImageUrl.isEmpty {
                        prizeImage = await ImageService.shared.loadImage(from: prizeImageUrl)
                    } else {
                        prizeImage = nil
                    }

                    var previewImages: [String: UIImage] = [:]
                    await withTaskGroup(of: (String, UIImage?).self) { group in
                        for preview in configuration.cardPreviews {
                            guard let imageUrl = preview.imageUrl, !imageUrl.isEmpty else { continue }
                            group.addTask {
                                (preview.id, await ImageService.shared.loadImage(from: imageUrl))
                            }
                        }
                        for await (id, image) in group {
                            if let image {
                                previewImages[id] = image
                            }
                        }
                    }

                    let previewTextures = await self.makeInGameCardTextures(previews: configuration.cardPreviews)
                    let loadedPreviewImages = previewImages
                    await MainActor.run {
                        #if DEBUG
                        if let packImageUrl {
                            print("[SceneKitPackView] Remote pack texture \(packImage == nil ? "failed" : "loaded") for \(packImageUrl)")
                        }
                        if let prizeImageUrl {
                            print("[SceneKitPackView] Remote prize texture \(prizeImage == nil ? "failed" : "loaded") for \(prizeImageUrl)")
                        }
                        #endif
                        let resolvedPackImage = packImage ?? self.fallbackImage(for: configuration, tint: tint)
                        self.setAlbumImage(resolvedPackImage, configuration: configuration)
                        self.setPrizeCardImages(
                            previews: configuration.cardPreviews,
                            cardTextures: previewTextures,
                            images: loadedPreviewImages,
                            fallbackImage: prizeImage,
                            configuration: configuration
                        )
                    }
                }
            }
        }

        func apply(phase: Pack3DRevealPhase, tilt: CGPoint) {
            if phase != currentPhase {
                // Once the tear view is set up, tracing only moves the tilt and the gloss.
                let wasTracing = currentPhase.isTraceActive
                currentPhase = phase
                lastTilt = nil
                switch phase {
                case .idle:
                    applyIdleAnimation()
                case .tearPrompt:
                    if wasTracing { updateTearProgress(0) } else { applyTearPromptAnimation(progress: 0) }
                case let .tearing(progress):
                    if wasTracing { updateTearProgress(progress) } else { applyTearPromptAnimation(progress: progress) }
                case .tornOff:
                    applyTornOffAnimation()
                case .opening:
                    applyOpeningAnimation()
                }
            }

            guard phase == .idle, tilt != lastTilt else { return }
            lastTilt = tilt
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.12
            packNode.eulerAngles = SCNVector3(
                Float(-0.06 - tilt.y * 0.18),
                Float(0.22 + tilt.x * 0.34),
                Float(-0.03 - tilt.x * 0.08)
            )
            if let gloss = frontFoilNode.geometry?.firstMaterial {
                let xOffset = 0.5 - tilt.x * 0.32 + tilt.y * 0.08
                let yOffset = 0.5 + tilt.y * 0.22
                let transform = SCNMatrix4Mult(
                    SCNMatrix4MakeScale(1.4, 1.4, 1),
                    SCNMatrix4MakeTranslation(Float(xOffset), Float(yOffset), 0)
                )
                gloss.diffuse.contentsTransform = transform
                gloss.emission.contentsTransform = transform
                frontFoilNode.opacity = 0.28 + abs(tilt.x) * 0.24 + max(0, -tilt.y) * 0.16
            }
            SCNTransaction.commit()
        }

        private func buildPack() {
            if !isThumbnail {
                buildPrizeCard()
            }

            frontImageNode.geometry = makeRectangleGeometry(width: packWidth, height: packHeight)
            frontImageNode.position = SCNVector3(0, 0, 0.001)
            frontImageNode.renderingOrder = 10
            packNode.addChildNode(frontImageNode)

            buildWrapperOverlays()
            buildTornOpeningMask()
            // The diagonal-wipe slices aren't built: no opening uses them any more.

            labelOverlayNode.geometry = makeRectangleGeometry(width: packWidth, height: packHeight)
            labelOverlayNode.position = SCNVector3(0, 0, 0.003)
            labelOverlayNode.renderingOrder = 35
            packNode.addChildNode(labelOverlayNode)

            frontFoilNode.geometry = makeRectangleGeometry(width: packWidth, height: packHeight)
            frontFoilNode.position = SCNVector3(0, 0, 0.004)
            frontFoilNode.renderingOrder = 40
            frontFoilNode.geometry?.firstMaterial = movingGlossMaterial()
            packNode.addChildNode(frontFoilNode)
        }

        private func buildPrizeCard() {
            prizeCardNode.geometry = makeRectangleGeometry(width: prizeCardWidth, height: prizeCardHeight)
            prizeCardNode.position = prizeCardHiddenPosition()
            prizeCardNode.eulerAngles = SCNVector3(0, 0, Float(-0.025))
            prizeCardNode.scale = SCNVector3(0.96, 0.96, 0.96)
            prizeCardNode.renderingOrder = 8
            prizeCardNode.opacity = 0
            prizeCardNode.isHidden = true
            packNode.addChildNode(prizeCardNode)

            cardStackNodes.removeAll()
            for index in 1..<10 {
                let stackNode = SCNNode()
                stackNode.geometry = makeRectangleGeometry(width: prizeCardWidth, height: prizeCardHeight)
                stackNode.position = compactCardStackPosition(index: index)
                stackNode.eulerAngles = SCNVector3(0, 0, Float(-0.012 * CGFloat(index)))
                stackNode.scale = SCNVector3(1, 1, 1)
                stackNode.renderingOrder = 8 - index
                stackNode.opacity = 0.88
                prizeCardNode.addChildNode(stackNode)
                cardStackNodes.append(stackNode)
            }

            prizeCardFoilNode.geometry = makeRectangleGeometry(width: prizeCardWidth, height: prizeCardHeight)
            prizeCardFoilNode.position = SCNVector3(0, 0, 0.002)
            prizeCardFoilNode.renderingOrder = 9
            prizeCardFoilNode.geometry?.firstMaterial = movingGlossMaterial()
            prizeCardFoilNode.opacity = 0.18
            prizeCardNode.addChildNode(prizeCardFoilNode)

            prizeCardWhiteRevealNode.geometry = makeRectangleGeometry(width: prizeCardWidth, height: prizeCardHeight)
            prizeCardWhiteRevealNode.position = SCNVector3(0, 0, 0.004)
            prizeCardWhiteRevealNode.renderingOrder = 10
            prizeCardWhiteRevealNode.geometry?.firstMaterial = whiteRevealMaterial()
            prizeCardWhiteRevealNode.opacity = 0
            prizeCardNode.addChildNode(prizeCardWhiteRevealNode)
        }

        private func buildPackWipeSlices() {
            packWipeSliceNodes.removeAll()

            for row in 0..<wipeRows {
                for column in 0..<wipeColumns {
                    let slice = SCNNode()
                    slice.geometry = makePackSliceGeometry(row: row, column: column)
                    slice.position = SCNVector3Zero
                    slice.renderingOrder = 70
                    slice.opacity = 0
                    slice.isHidden = true
                    packNode.addChildNode(slice)
                    packWipeSliceNodes.append(slice)
                }
            }
        }

        private func buildTornOpeningMask() {
            let maskHeight = topBorderHeight + 0.035
            tornOpeningMaskNode.geometry = makeTornOpeningGeometry(
                width: packWidth + 0.035,
                height: maskHeight
            )
            tornOpeningMaskNode.position = SCNVector3(0, Float(packHeight / 2 - maskHeight / 2), 0.006)
            tornOpeningMaskNode.renderingOrder = 50
            tornOpeningMaskNode.geometry?.firstMaterial = tornOpeningMaskMaterial()
            tornOpeningMaskNode.isHidden = true
            tornOpeningMaskNode.opacity = 0
            packNode.addChildNode(tornOpeningMaskNode)

            tornOpeningEdgeNode.geometry = makeTornEdgeGeometry(width: packWidth + 0.018)
            tornOpeningEdgeNode.position = SCNVector3(0, Float(packHeight / 2 - maskHeight), 0.009)
            tornOpeningEdgeNode.renderingOrder = 52
            tornOpeningEdgeNode.geometry?.firstMaterial = tornEdgeMaterial()
            tornOpeningEdgeNode.isHidden = true
            tornOpeningEdgeNode.opacity = 0
            packNode.addChildNode(tornOpeningEdgeNode)
        }

        private func buildWrapperOverlays() {
            wrapperNode.name = "packWrapper"
            let halfWidth = packWidth / 2
            let halfHeight = packHeight / 2

            let topBandTexture = makeBandTexture(
                size: CGSize(width: 700, height: 150),
                baseColor: UIColor(red: 0.24, green: 0.12, blue: 0.36, alpha: 1),
                topHighlight: true
            )

            topBandNode.geometry = SCNPlane(width: packWidth, height: topBorderHeight)
            topBandNode.position = SCNVector3(0, Float(halfHeight - topBorderHeight / 2), 0)
            topBandNode.renderingOrder = 20
            topBandNode.geometry?.firstMaterial = bandMaterial(
                image: topBandTexture
            )
            wrapperNode.addChildNode(topBandNode)

            tornTopNode.geometry = SCNPlane(width: packWidth, height: topBorderHeight)
            tornTopNode.position = SCNVector3(0, Float(halfHeight - topBorderHeight / 2), 0.018)
            tornTopNode.renderingOrder = 60
            tornTopNode.geometry?.firstMaterial = bandMaterial(
                image: makeBandTexture(
                    size: CGSize(width: 700, height: 150),
                    baseColor: UIColor(red: 0.24, green: 0.12, blue: 0.36, alpha: 1),
                    topHighlight: true
                )
            )
            tornTopNode.isHidden = true
            tornTopNode.opacity = 0
            wrapperNode.addChildNode(tornTopNode)

            let bottom = SCNNode(geometry: SCNPlane(width: packWidth, height: bottomBorderHeight))
            bottom.position = SCNVector3(0, Float(-halfHeight + bottomBorderHeight / 2), 0)
            bottom.renderingOrder = 20
            bottom.geometry?.firstMaterial = bandMaterial(
                image: makeBandTexture(
                    size: CGSize(width: 700, height: 82),
                    baseColor: UIColor(red: 0.24, green: 0.12, blue: 0.36, alpha: 1),
                    topHighlight: false
                )
            )
            wrapperNode.addChildNode(bottom)

            leftBorderNode.geometry = SCNPlane(width: sideBorderWidth, height: packHeight)
            leftBorderNode.position = SCNVector3(Float(-halfWidth + sideBorderWidth / 2), 0, 0)
            leftBorderNode.renderingOrder = 20
            leftBorderNode.geometry?.firstMaterial = edgeMaterial(isLeft: true)
            wrapperNode.addChildNode(leftBorderNode)

            rightBorderNode.geometry = SCNPlane(width: sideBorderWidth, height: packHeight)
            rightBorderNode.position = SCNVector3(Float(halfWidth - sideBorderWidth / 2), 0, 0)
            rightBorderNode.renderingOrder = 20
            rightBorderNode.geometry?.firstMaterial = edgeMaterial(isLeft: false)
            wrapperNode.addChildNode(rightBorderNode)

            let bottomSeal = SCNNode(geometry: SCNPlane(width: packWidth, height: 0.018))
            bottomSeal.position = SCNVector3(0, Float(-halfHeight + bottomBorderHeight), 0.001)
            bottomSeal.renderingOrder = 24
            bottomSeal.geometry?.firstMaterial = sealLineMaterial(alpha: 0.35)
            wrapperNode.addChildNode(bottomSeal)

            topSealNode.geometry = SCNPlane(width: packWidth, height: 0.024)
            topSealNode.position = SCNVector3(0, Float(halfHeight - topBorderHeight), 0.001)
            topSealNode.renderingOrder = 24
            topSealNode.geometry?.firstMaterial = sealLineMaterial(alpha: 0.5)
            wrapperNode.addChildNode(topSealNode)

            let tearVoidHeight = topBorderHeight + 0.045
            topTearVoidNode.geometry = makeTornOpeningGeometry(width: packWidth + 0.04, height: tearVoidHeight)
            topTearVoidNode.position = SCNVector3(0, Float(halfHeight - tearVoidHeight / 2), 0.011)
            topTearVoidNode.renderingOrder = 44
            topTearVoidNode.geometry?.firstMaterial = tornOpeningMaskMaterial()
            topTearVoidNode.isHidden = true
            topTearVoidNode.opacity = 0
            wrapperNode.addChildNode(topTearVoidNode)

            topTearEdgeNode.geometry = makeTornEdgeGeometry(width: packWidth + 0.018)
            topTearEdgeNode.position = SCNVector3(0, Float(halfHeight - topBorderHeight - 0.004), 0.012)
            topTearEdgeNode.renderingOrder = 48
            topTearEdgeNode.geometry?.firstMaterial = topTearEdgeMaterial()
            topTearEdgeNode.isHidden = true
            topTearEdgeNode.opacity = 0
            wrapperNode.addChildNode(topTearEdgeNode)

            packNode.addChildNode(wrapperNode)
        }

        private func makeTornOpeningGeometry(width: CGFloat, height: CGFloat) -> SCNGeometry {
            let halfWidth = Float(width / 2)
            let halfHeight = Float(height / 2)
            let tearOffsets: [Float] = [
                0.004, -0.012, 0.017, -0.006, 0.026, -0.019,
                0.011, -0.027, 0.021, -0.009, 0.015, -0.023,
                0.007, -0.014, 0.018, -0.004
            ]
            let segmentCount = tearOffsets.count - 1
            var vertices: [SCNVector3] = []
            var textureCoordinates: [CGPoint] = []

            for index in 0...segmentCount {
                let progress = Float(index) / Float(segmentCount)
                let x = -halfWidth + Float(width) * progress
                let bottomY = -halfHeight + tearOffsets[index]
                vertices.append(SCNVector3(x, halfHeight, 0))
                vertices.append(SCNVector3(x, bottomY, 0))
                textureCoordinates.append(CGPoint(x: CGFloat(progress), y: 0))
                textureCoordinates.append(CGPoint(x: CGFloat(progress), y: 1))
            }

            var indices: [UInt16] = []
            for index in 0..<segmentCount {
                let topLeft = UInt16(index * 2)
                let bottomLeft = UInt16(index * 2 + 1)
                let topRight = UInt16(index * 2 + 2)
                let bottomRight = UInt16(index * 2 + 3)
                indices.append(contentsOf: [topLeft, bottomLeft, topRight, bottomLeft, bottomRight, topRight])
            }

            return SCNGeometry(
                sources: [
                    SCNGeometrySource(vertices: vertices),
                    SCNGeometrySource(textureCoordinates: textureCoordinates)
                ],
                elements: [
                    SCNGeometryElement(indices: indices, primitiveType: .triangles)
                ]
            )
        }

        private func makeTornEdgeGeometry(width: CGFloat) -> SCNGeometry {
            let halfWidth = Float(width / 2)
            let topOffsets: [Float] = [
                0.002, -0.009, 0.011, -0.004, 0.017, -0.012,
                0.006, -0.019, 0.014, -0.006, 0.010, -0.016,
                0.005, -0.010, 0.012, -0.003
            ]
            let segmentCount = topOffsets.count - 1
            let lipHeight: Float = 0.014
            var vertices: [SCNVector3] = []
            var textureCoordinates: [CGPoint] = []

            for index in 0...segmentCount {
                let progress = Float(index) / Float(segmentCount)
                let x = -halfWidth + Float(width) * progress
                let topY = topOffsets[index]
                vertices.append(SCNVector3(x, topY, 0))
                vertices.append(SCNVector3(x, topY - lipHeight, 0))
                textureCoordinates.append(CGPoint(x: CGFloat(progress), y: 0))
                textureCoordinates.append(CGPoint(x: CGFloat(progress), y: 1))
            }

            var indices: [UInt16] = []
            for index in 0..<segmentCount {
                let topLeft = UInt16(index * 2)
                let bottomLeft = UInt16(index * 2 + 1)
                let topRight = UInt16(index * 2 + 2)
                let bottomRight = UInt16(index * 2 + 3)
                indices.append(contentsOf: [topLeft, bottomLeft, topRight, bottomLeft, bottomRight, topRight])
            }

            return SCNGeometry(
                sources: [
                    SCNGeometrySource(vertices: vertices),
                    SCNGeometrySource(textureCoordinates: textureCoordinates)
                ],
                elements: [
                    SCNGeometryElement(indices: indices, primitiveType: .triangles)
                ]
            )
        }

        private func makeTornRemainingPackGeometry(width: CGFloat, height: CGFloat) -> SCNGeometry {
            let halfWidth = Float(width / 2)
            let halfHeight = Float(height / 2)
            let tearY = Float(height / 2 - topBorderHeight - 0.006)
            let tearOffsets: [Float] = [
                0.004, -0.012, 0.017, -0.006, 0.026, -0.019,
                0.011, -0.027, 0.021, -0.009, 0.015, -0.023,
                0.007, -0.014, 0.018, -0.004
            ]
            let segmentCount = tearOffsets.count - 1
            var vertices: [SCNVector3] = []
            var textureCoordinates: [CGPoint] = []

            for index in 0...segmentCount {
                let progress = Float(index) / Float(segmentCount)
                let x = -halfWidth + Float(width) * progress
                let topY = tearY + tearOffsets[index]
                vertices.append(SCNVector3(x, -halfHeight, 0))
                vertices.append(SCNVector3(x, topY, 0))
                textureCoordinates.append(CGPoint(x: CGFloat(progress), y: 1))
                textureCoordinates.append(CGPoint(x: CGFloat(progress), y: CGFloat((halfHeight - topY) / Float(height))))
            }

            var indices: [UInt16] = []
            for index in 0..<segmentCount {
                let bottomLeft = UInt16(index * 2)
                let topLeft = UInt16(index * 2 + 1)
                let bottomRight = UInt16(index * 2 + 2)
                let topRight = UInt16(index * 2 + 3)
                indices.append(contentsOf: [bottomLeft, topLeft, bottomRight, topLeft, topRight, bottomRight])
            }

            return SCNGeometry(
                sources: [
                    SCNGeometrySource(vertices: vertices),
                    SCNGeometrySource(textureCoordinates: textureCoordinates)
                ],
                elements: [
                    SCNGeometryElement(indices: indices, primitiveType: .triangles)
                ]
            )
        }

        private func makePackSliceGeometry(row: Int, column: Int) -> SCNGeometry {
            let sliceWidth = packWidth / CGFloat(wipeColumns)
            let sliceHeight = packHeight / CGFloat(wipeRows)
            let minX = -packWidth / 2 + CGFloat(column) * sliceWidth
            let maxX = minX + sliceWidth
            let maxY = packHeight / 2 - CGFloat(row) * sliceHeight
            let minY = maxY - sliceHeight

            let vertices = [
                SCNVector3(Float(minX), Float(minY), 0.02),
                SCNVector3(Float(maxX), Float(minY), 0.02),
                SCNVector3(Float(minX), Float(maxY), 0.02),
                SCNVector3(Float(maxX), Float(maxY), 0.02)
            ]

            let u0 = CGFloat(column) / CGFloat(wipeColumns)
            let u1 = CGFloat(column + 1) / CGFloat(wipeColumns)
            let v0 = CGFloat(row) / CGFloat(wipeRows)
            let v1 = CGFloat(row + 1) / CGFloat(wipeRows)
            let textureCoordinates = [
                CGPoint(x: u0, y: v1),
                CGPoint(x: u1, y: v1),
                CGPoint(x: u0, y: v0),
                CGPoint(x: u1, y: v0)
            ]
            let indices: [UInt16] = [0, 1, 2, 1, 3, 2]

            return SCNGeometry(
                sources: [
                    SCNGeometrySource(vertices: vertices),
                    SCNGeometrySource(textureCoordinates: textureCoordinates)
                ],
                elements: [
                    SCNGeometryElement(indices: indices, primitiveType: .triangles)
                ]
            )
        }

        private func makeRectangleGeometry(width: CGFloat, height: CGFloat) -> SCNGeometry {
            let halfWidth = Float(width / 2)
            let halfHeight = Float(height / 2)
            let vertices = [
                SCNVector3(-halfWidth, -halfHeight, 0),
                SCNVector3(halfWidth, -halfHeight, 0),
                SCNVector3(-halfWidth, halfHeight, 0),
                SCNVector3(halfWidth, halfHeight, 0)
            ]
            let textureCoordinates = [
                CGPoint(x: 0, y: 1),
                CGPoint(x: 1, y: 1),
                CGPoint(x: 0, y: 0),
                CGPoint(x: 1, y: 0)
            ]
            let indices: [UInt16] = [0, 1, 2, 1, 3, 2]

            return SCNGeometry(
                sources: [
                    SCNGeometrySource(vertices: vertices),
                    SCNGeometrySource(textureCoordinates: textureCoordinates)
                ],
                elements: [
                    SCNGeometryElement(indices: indices, primitiveType: .triangles)
                ]
            )
        }

        private func setAlbumImage(_ image: UIImage?, configuration: Pack3DConfiguration) {
            let material = SCNMaterial()
            let texture = image.map { makePackTexture(from: $0) }
            material.diffuse.contents = texture?.cgImage ?? texture
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            material.transparency = 1
            frontImageNode.geometry?.firstMaterial = material
            if !packWipeSliceNodes.isEmpty {
                setPackWipeSliceTexture(makePackCompositeTexture(from: texture ?? image, configuration: configuration))
            }

            #if DEBUG
            if let texture {
                print("[SceneKitPackView] Pack texture assigned: \(Int(texture.size.width))x\(Int(texture.size.height)), cgImage=\(texture.cgImage != nil)")
            } else {
                print("[SceneKitPackView] Pack texture assignment received nil image")
            }
            #endif
        }

        private func setPrizeCardImage(_ image: UIImage?, configuration: Pack3DConfiguration) {
            setPrizeCardImages(previews: [], cardTextures: [:], images: [:], fallbackImage: image, configuration: configuration)
        }

        private func setPrizeCardImages(
            previews: [Pack3DCardPreview],
            cardTextures: [String: UIImage] = [:],
            images: [String: UIImage],
            fallbackImage: UIImage?,
            configuration: Pack3DConfiguration
        ) {
            guard !isThumbnail else { return }
            let fallbackTexture = makePrizeCardTexture(from: fallbackImage, configuration: configuration)
            let textures: [UIImage]
            if previews.isEmpty {
                textures = [fallbackTexture]
            } else {
                textures = previews.map { preview in
                    if let cardTexture = cardTextures[preview.id] {
                        return cardTexture
                    }
                    return makePrizeCardTexture(preview: preview, image: images[preview.id])
                }
            }

            let primaryTexture = textures.first ?? fallbackTexture
            prizeCardNode.geometry?.firstMaterial = prizeCardMaterial(texture: primaryTexture)
            for (index, node) in cardStackNodes.enumerated() {
                let texture = textures.indices.contains(index + 1)
                    ? textures[index + 1]
                    : textures[index % max(1, textures.count)]
                node.geometry?.firstMaterial = prizeCardMaterial(texture: texture)
            }
        }

        private func prizeCardMaterial(texture: UIImage) -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = texture
            material.emission.contents = texture
            material.emission.intensity = 0.08
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            material.transparency = 1
            return material
        }

        @MainActor
        private func makeInGameCardTextures(previews: [Pack3DCardPreview]) async -> [String: UIImage] {
            guard !previews.isEmpty else { return [:] }

            let size = CGSize(width: 560, height: 800)
            let hostedCards = previews.map { preview in
                (preview.id, makeHostedCardTextureController(preview: preview, size: size))
            }
            let containerWindow = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow }

            if let containerWindow {
                for (index, hostedCard) in hostedCards.enumerated() {
                    hostedCard.1.view.frame = CGRect(
                        x: -10_000,
                        y: -10_000 - CGFloat(index) * (size.height + 8),
                        width: size.width,
                        height: size.height
                    )
                    containerWindow.addSubview(hostedCard.1.view)
                }
            }

            for hostedCard in hostedCards {
                hostedCard.1.view.setNeedsLayout()
                hostedCard.1.view.layoutIfNeeded()
            }
            await Task.yield()
            try? await Task.sleep(nanoseconds: 120_000_000)

            var textures: [String: UIImage] = [:]
            for (id, hostingController) in hostedCards {
                hostingController.view.setNeedsLayout()
                hostingController.view.layoutIfNeeded()
                textures[id] = renderHostedCardTexture(hostingController.view, size: size)
                hostingController.view.removeFromSuperview()
                // One card per frame, so the pack keeps moving while they're drawn.
                try? await Task.sleep(nanoseconds: 17_000_000)
            }
            return textures
        }

        @MainActor
        private func makeHostedCardTextureController(preview: Pack3DCardPreview, size: CGSize) -> UIHostingController<AnyView> {
            let cardWidth: CGFloat = 504
            let cardHeight: CGFloat = 720
            let cardView = CardView(
                card: preview.card,
                cardWidth: cardWidth,
                cardHeight: cardHeight,
                onPress: {},
                enableScrollAnimation: false,
                enable3DGestures: false,
                borderWidth: 12,
                isInteractive: false,
                animationsPaused: true
            )
            .frame(width: size.width, height: size.height)
            .background(Color.clear)

            let hostingController = UIHostingController(rootView: AnyView(cardView))
            hostingController.view.bounds = CGRect(origin: .zero, size: size)
            hostingController.view.backgroundColor = .clear
            return hostingController
        }

        @MainActor
        private func renderHostedCardTexture(_ view: UIView, size: CGSize) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
            }
        }

        private func setPackWipeSliceTexture(_ image: UIImage?) {
            guard let image else { return }
            for node in packWipeSliceNodes {
                let material = SCNMaterial()
                material.diffuse.contents = image
                material.emission.contents = image
                material.emission.intensity = 0.12
                material.lightingModel = .constant
                material.isDoubleSided = true
                material.readsFromDepthBuffer = false
                material.writesToDepthBuffer = false
                material.transparency = 1
                node.geometry?.firstMaterial = material
            }
        }

        private func setPackLabels(_ configuration: Pack3DConfiguration) {
            setPackLabels(configuration, includesTopBrand: true)
        }

        private func setPackLabels(_ configuration: Pack3DConfiguration, includesTopBrand: Bool) {
            guard appliedLabelIncludesTopBrand != includesTopBrand else { return }
            appliedLabelIncludesTopBrand = includesTopBrand
            let key = "overlay|\(includesTopBrand)"
            let texture = labelTextures[key] ?? makeLabelOverlayTexture(configuration, includesTopBrand: includesTopBrand)
            labelTextures[key] = texture
            labelOverlayNode.geometry?.firstMaterial = transparentTextureMaterial(texture)
        }

        private func setTornTopLabel(_ configuration: Pack3DConfiguration) {
            guard appliedTornTopLabelKey != currentLabelKey else { return }
            appliedTornTopLabelKey = currentLabelKey
            tornTopNode.geometry?.firstMaterial = bandMaterial(
                image: makeTopBandTextureWithBrand(configuration)
            )
        }

        private func makePackTexture(from image: UIImage) -> UIImage {
            let textureSize = CGSize(width: 700, height: 1000)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1

            return UIGraphicsImageRenderer(size: textureSize, format: format).image { _ in
                let targetRect = CGRect(origin: .zero, size: textureSize)
                let imageAspect = image.size.width / max(image.size.height, 1)
                let targetAspect = textureSize.width / textureSize.height

                let drawSize: CGSize
                if imageAspect > targetAspect {
                    drawSize = CGSize(width: textureSize.height * imageAspect, height: textureSize.height)
                } else {
                    drawSize = CGSize(width: textureSize.width, height: textureSize.width / max(imageAspect, 0.01))
                }

                let drawRect = CGRect(
                    x: targetRect.midX - drawSize.width / 2,
                    y: targetRect.midY - drawSize.height / 2,
                    width: drawSize.width,
                    height: drawSize.height
                )

                image.draw(in: drawRect)
            }
        }

        private func makePackCompositeTexture(from packImage: UIImage?, configuration: Pack3DConfiguration) -> UIImage? {
            guard let packImage else { return nil }

            let size = CGSize(width: 700, height: 1000)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                let rect = CGRect(origin: .zero, size: size)
                packImage.draw(in: rect)

                let topHeight = size.height * (topBorderHeight / packHeight)
                let bottomHeight = size.height * (bottomBorderHeight / packHeight)
                let sideWidth = size.width * (sideBorderWidth / packWidth)

                makeBandTexture(
                    size: CGSize(width: size.width, height: topHeight),
                    baseColor: UIColor(red: 0.24, green: 0.12, blue: 0.36, alpha: 1),
                    topHighlight: true
                ).draw(in: CGRect(x: 0, y: 0, width: size.width, height: topHeight))

                makeBandTexture(
                    size: CGSize(width: size.width, height: bottomHeight),
                    baseColor: UIColor(red: 0.24, green: 0.12, blue: 0.36, alpha: 1),
                    topHighlight: false
                ).draw(in: CGRect(x: 0, y: size.height - bottomHeight, width: size.width, height: bottomHeight))

                makeEdgeTexture(isLeft: true).draw(in: CGRect(x: 0, y: 0, width: sideWidth, height: size.height))
                makeEdgeTexture(isLeft: false).draw(in: CGRect(x: size.width - sideWidth, y: 0, width: sideWidth, height: size.height))
                makeLabelOverlayTexture(configuration).draw(in: rect)
            }
        }

        private func makePrizeCardTexture(from image: UIImage?, configuration: Pack3DConfiguration) -> UIImage {
            let size = CGSize(width: 560, height: 800)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            if let image {
                return UIGraphicsImageRenderer(size: size, format: format).image { context in
                    let cgContext = context.cgContext
                    let rect = CGRect(origin: .zero, size: size)
                    let cardPath = UIBezierPath(roundedRect: rect, cornerRadius: 34)

                    cgContext.saveGState()
                    cardPath.addClip()
                    drawAspectFill(image, in: rect)
                    cgContext.restoreGState()
                }
            }

            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cgContext = context.cgContext
                let rect = CGRect(origin: .zero, size: size)
                let cornerRadius: CGFloat = 34
                let cardPath = UIBezierPath(roundedRect: rect.insetBy(dx: 5, dy: 5), cornerRadius: cornerRadius)

                cgContext.saveGState()
                cardPath.addClip()

                UIColor(red: 0.045, green: 0.045, blue: 0.06, alpha: 1).setFill()
                cgContext.fill(rect)

                let artRect = CGRect(x: 24, y: 24, width: size.width - 48, height: size.height - 170)
                if let image {
                    cgContext.saveGState()
                    UIBezierPath(roundedRect: artRect, cornerRadius: 24).addClip()
                    drawAspectFill(image, in: artRect)
                    cgContext.restoreGState()
                } else {
                    let colors = [
                        UIColor(red: 0.18, green: 0.16, blue: 0.28, alpha: 1).cgColor,
                        UIColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 1).cgColor
                    ] as CFArray
                    if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                        cgContext.drawLinearGradient(
                            gradient,
                            start: artRect.origin,
                            end: CGPoint(x: artRect.maxX, y: artRect.maxY),
                            options: []
                        )
                    }
                }

                let shadowColors = [
                    UIColor.clear.cgColor,
                    UIColor.black.withAlphaComponent(0.78).cgColor
                ] as CFArray
                if let shadowGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shadowColors, locations: [0, 1]) {
                    cgContext.drawLinearGradient(
                        shadowGradient,
                        start: CGPoint(x: 0, y: size.height * 0.58),
                        end: CGPoint(x: 0, y: size.height),
                        options: []
                    )
                }

                cgContext.setBlendMode(.screen)
                UIColor.white.withAlphaComponent(0.16).setStroke()
                cgContext.setLineWidth(8)
                for x in stride(from: -size.width, through: size.width, by: 54) {
                    cgContext.move(to: CGPoint(x: x, y: 0))
                    cgContext.addLine(to: CGPoint(x: x + size.width, y: size.height))
                }
                cgContext.strokePath()
                cgContext.setBlendMode(.normal)

                cgContext.restoreGState()

                let borderPath = UIBezierPath(roundedRect: rect.insetBy(dx: 6, dy: 6), cornerRadius: cornerRadius)
                UIColor.white.withAlphaComponent(0.92).setStroke()
                borderPath.lineWidth = 9
                borderPath.stroke()

                UIColor(red: 0.48, green: 0.42, blue: 1.0, alpha: 0.72).setStroke()
                let innerBorder = UIBezierPath(roundedRect: rect.insetBy(dx: 17, dy: 17), cornerRadius: 24)
                innerBorder.lineWidth = 3
                innerBorder.stroke()

                let title = configuration.title.isEmpty ? "TuneTown Drop" : configuration.title
                let artist = configuration.artistName.isEmpty ? "TuneTown" : configuration.artistName
                let titleAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 34, weight: .heavy),
                    .foregroundColor: UIColor.white,
                    .strokeColor: UIColor.black.withAlphaComponent(0.5),
                    .strokeWidth: -2
                ]
                let artistAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 25, weight: .semibold),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.78)
                ]

                title.draw(
                    with: CGRect(x: 34, y: 652, width: size.width - 68, height: 84),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: titleAttributes,
                    context: nil
                )
                artist.draw(
                    with: CGRect(x: 34, y: 734, width: size.width - 68, height: 34),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: artistAttributes,
                    context: nil
                )
            }
        }

        private func makePrizeCardTexture(preview: Pack3DCardPreview, image: UIImage?) -> UIImage {
            let size = CGSize(width: 560, height: 800)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cgContext = context.cgContext
                let rect = CGRect(origin: .zero, size: size)
                let cornerRadius: CGFloat = 34
                let cardPath = UIBezierPath(roundedRect: rect.insetBy(dx: 5, dy: 5), cornerRadius: cornerRadius)
                let background = uiColor(hex: preview.backgroundColor) ?? UIColor(red: 0.045, green: 0.045, blue: 0.06, alpha: 1)
                let border = uiColor(hex: preview.borderColor) ?? rarityColor(preview.rarityTier)

                cgContext.saveGState()
                cardPath.addClip()
                background.setFill()
                cgContext.fill(rect)

                let gradientColors = [
                    background.withAlphaComponent(0.92).cgColor,
                    border.withAlphaComponent(0.38).cgColor,
                    UIColor.black.withAlphaComponent(0.82).cgColor
                ] as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: gradientColors, locations: [0, 0.46, 1]) {
                    cgContext.drawLinearGradient(
                        gradient,
                        start: CGPoint(x: 0, y: 0),
                        end: CGPoint(x: size.width, y: size.height),
                        options: []
                    )
                }

                let artRect = CGRect(x: 34, y: 38, width: size.width - 68, height: 560)
                cgContext.saveGState()
                UIBezierPath(roundedRect: artRect, cornerRadius: 28).addClip()
                if let image {
                    drawAspectFill(image, in: artRect)
                } else {
                    UIColor.black.withAlphaComponent(0.22).setFill()
                    cgContext.fill(artRect)
                }
                cgContext.restoreGState()

                let shadowColors = [
                    UIColor.clear.cgColor,
                    UIColor.black.withAlphaComponent(0.9).cgColor
                ] as CFArray
                if let shadowGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shadowColors, locations: [0, 1]) {
                    cgContext.drawLinearGradient(
                        shadowGradient,
                        start: CGPoint(x: 0, y: size.height * 0.55),
                        end: CGPoint(x: 0, y: size.height),
                        options: []
                    )
                }

                cgContext.restoreGState()

                let outerBorder = UIBezierPath(roundedRect: rect.insetBy(dx: 7, dy: 7), cornerRadius: cornerRadius)
                border.setStroke()
                outerBorder.lineWidth = 12
                outerBorder.stroke()

                UIColor.white.withAlphaComponent(0.72).setStroke()
                let innerBorder = UIBezierPath(roundedRect: rect.insetBy(dx: 21, dy: 21), cornerRadius: 22)
                innerBorder.lineWidth = 3
                innerBorder.stroke()

                let rarityText = RarityColors.displayName(for: preview.rarityTier).uppercased()
                let rarityAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 20, weight: .heavy),
                    .foregroundColor: border,
                    .kern: 1.4
                ]
                rarityText.draw(
                    with: CGRect(x: 38, y: 614, width: size.width - 76, height: 28),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: rarityAttributes,
                    context: nil
                )

                let titleAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 36, weight: .heavy),
                    .foregroundColor: UIColor.white,
                    .strokeColor: UIColor.black.withAlphaComponent(0.65),
                    .strokeWidth: -2
                ]
                preview.title.draw(
                    with: CGRect(x: 38, y: 650, width: size.width - 76, height: 76),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: titleAttributes,
                    context: nil
                )

                let artistAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 25, weight: .semibold),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.78)
                ]
                preview.artistName.draw(
                    with: CGRect(x: 38, y: 731, width: size.width - 76, height: 36),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: artistAttributes,
                    context: nil
                )
            }
        }

        private func uiColor(hex: String) -> UIColor? {
            let trimmed = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            guard let value = UInt64(trimmed, radix: 16) else { return nil }
            switch trimmed.count {
            case 6:
                return UIColor(
                    red: CGFloat((value & 0xFF0000) >> 16) / 255,
                    green: CGFloat((value & 0x00FF00) >> 8) / 255,
                    blue: CGFloat(value & 0x0000FF) / 255,
                    alpha: 1
                )
            case 8:
                return UIColor(
                    red: CGFloat((value & 0xFF000000) >> 24) / 255,
                    green: CGFloat((value & 0x00FF0000) >> 16) / 255,
                    blue: CGFloat((value & 0x0000FF00) >> 8) / 255,
                    alpha: CGFloat(value & 0x000000FF) / 255
                )
            default:
                return nil
            }
        }

        private func rarityColor(_ rarity: String) -> UIColor {
            RarityColors.uiColor(for: rarity)
        }

        private func drawAspectFill(_ image: UIImage, in rect: CGRect) {
            let imageAspect = image.size.width / max(image.size.height, 1)
            let rectAspect = rect.width / max(rect.height, 1)
            let drawSize: CGSize
            if imageAspect > rectAspect {
                drawSize = CGSize(width: rect.height * imageAspect, height: rect.height)
            } else {
                drawSize = CGSize(width: rect.width, height: rect.width / max(imageAspect, 0.01))
            }
            let drawRect = CGRect(
                x: rect.midX - drawSize.width / 2,
                y: rect.midY - drawSize.height / 2,
                width: drawSize.width,
                height: drawSize.height
            )
            image.draw(in: drawRect)
        }

        private func setPackTint(_ color: UIColor) {
            packNode.childNodes
                .compactMap { $0.geometry?.firstMaterial }
                .forEach { material in
                    if material.name == "foil" || material.name == "shimmer" || material.name == "glow" {
                        material.diffuse.contents = color
                        material.emission.contents = color.withAlphaComponent(material.name == "glow" ? 0.8 : 0.2)
                    }
                }
        }

        private func applyIdleAnimation() {
            packNode.removeAction(forKey: "open")
            packNode.removeAction(forKey: "tearPrompt")
            packNode.removeAction(forKey: "idleFloat")
            packNode.removeAction(forKey: "idleRock")
            packNode.removeAction(forKey: "cardFocus")
            packNode.removeAction(forKey: "diagonalWipe")
            packNode.removeAction(forKey: "packSlideDownReveal")
            tornTopNode.removeAllActions()
            resetPackLayerPresentation()
            resetPrizeCard()
            setPackSurfaceGeometry(tornTop: false)

            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.2
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            packNode.opacity = 1
            packNode.position = SCNVector3(0, 0, 0)
            packNode.scale = SCNVector3(1, 1, 1)
            packNode.eulerAngles = SCNVector3(-0.06, 0.22, -0.03)
            frontFoilNode.opacity = 0.36
            topBandNode.isHidden = false
            topSealNode.isHidden = false
            topBandNode.opacity = 1
            topSealNode.opacity = 1
            if let currentConfiguration {
                setPackLabels(currentConfiguration, includesTopBrand: true)
            }
            topTearVoidNode.isHidden = true
            topTearVoidNode.opacity = 0
            topTearEdgeNode.isHidden = true
            topTearEdgeNode.opacity = 0
            tornOpeningMaskNode.isHidden = true
            tornOpeningMaskNode.opacity = 0
            tornOpeningEdgeNode.isHidden = true
            tornOpeningEdgeNode.opacity = 0
            tornTopNode.isHidden = true
            tornTopNode.opacity = 0
            tornTopNode.position = tornTopRestPosition()
            tornTopNode.eulerAngles = SCNVector3Zero
            tornTopNode.scale = SCNVector3(1, 1, 1)
            SCNTransaction.commit()

            let up = SCNAction.moveBy(x: 0, y: 0.025, z: 0, duration: 1.15)
            up.timingMode = .easeInEaseOut
            let down = SCNAction.moveBy(x: 0, y: -0.025, z: 0, duration: 1.15)
            down.timingMode = .easeInEaseOut
            packNode.runAction(.repeatForever(.sequence([up, down])), forKey: "idleFloat")

            let rockRight = SCNAction.rotateBy(x: 0, y: CGFloat(0.12), z: CGFloat(-0.035), duration: 1.15)
            rockRight.timingMode = .easeInEaseOut
            let rockLeft = SCNAction.rotateBy(x: 0, y: CGFloat(-0.24), z: CGFloat(0.07), duration: 2.3)
            rockLeft.timingMode = .easeInEaseOut
            let rockCenter = SCNAction.rotateBy(x: 0, y: CGFloat(0.12), z: CGFloat(-0.035), duration: 1.15)
            rockCenter.timingMode = .easeInEaseOut
            packNode.runAction(.repeatForever(.sequence([rockRight, rockLeft, rockCenter])), forKey: "idleRock")
        }

        private func applyTearPromptAnimation(progress: CGFloat) {
            packNode.removeAction(forKey: "idleFloat")
            packNode.removeAction(forKey: "idleRock")
            packNode.removeAction(forKey: "open")
            packNode.removeAction(forKey: "cardFocus")
            packNode.removeAction(forKey: "diagonalWipe")
            packNode.removeAction(forKey: "packSlideDownReveal")
            tornTopNode.removeAllActions()
            resetPackLayerPresentation()
            resetPrizeCard()
            setPackSurfaceGeometry(tornTop: false)
            tornTopNode.isHidden = true
            tornTopNode.opacity = 0
            tornTopNode.position = tornTopRestPosition()
            tornTopNode.eulerAngles = SCNVector3Zero
            tornTopNode.scale = SCNVector3(1, 1, 1)
            topBandNode.isHidden = false
            topSealNode.isHidden = false
            topBandNode.opacity = 1
            topSealNode.opacity = 1
            if let currentConfiguration {
                setPackLabels(currentConfiguration, includesTopBrand: true)
            }
            topTearVoidNode.isHidden = true
            topTearVoidNode.opacity = 0
            topTearEdgeNode.isHidden = true
            topTearEdgeNode.opacity = 0
            tornOpeningMaskNode.isHidden = true
            tornOpeningMaskNode.opacity = 0
            tornOpeningEdgeNode.isHidden = true
            tornOpeningEdgeNode.opacity = 0

            updateTearProgress(progress)
        }

        /// The only part of the tear view that follows the finger: the pack's lean and the gloss.
        private func updateTearProgress(_ progress: CGFloat) {
            let clampedProgress = max(0, min(1, progress))
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.16
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            packNode.position = SCNVector3(0, -0.82, 0.62)
            packNode.scale = SCNVector3(1.82, 1.82, 1.82)
            packNode.eulerAngles = SCNVector3(
                Float(-0.16 - clampedProgress * 0.03),
                Float(0.04 + clampedProgress * 0.04),
                Float(-0.01)
            )
            if let gloss = frontFoilNode.geometry?.firstMaterial {
                let transform = SCNMatrix4Mult(
                    SCNMatrix4MakeScale(1.0, 1.0, 1),
                    SCNMatrix4MakeTranslation(Float(0.28 + clampedProgress * 0.5), Float(0.04), 0)
                )
                gloss.diffuse.contentsTransform = transform
                gloss.emission.contentsTransform = transform
                frontFoilNode.opacity = 0.42 + clampedProgress * 0.3
            }
            SCNTransaction.commit()
        }

        private func applyTornOffAnimation() {
            packNode.removeAction(forKey: "idleFloat")
            packNode.removeAction(forKey: "idleRock")
            packNode.removeAction(forKey: "open")
            packNode.removeAction(forKey: "cardFocus")
            packNode.removeAction(forKey: "diagonalWipe")
            packNode.removeAction(forKey: "packSlideDownReveal")
            tornTopNode.removeAllActions()
            resetPackLayerPresentation()
            resetPrizeCard()
            setPackSurfaceGeometry(tornTop: true)

            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.08
            topBandNode.opacity = 0
            topSealNode.opacity = 0
            if let currentConfiguration {
                setPackLabels(currentConfiguration, includesTopBrand: false)
                setTornTopLabel(currentConfiguration)
            }
            topBandNode.isHidden = true
            topSealNode.isHidden = true
            topTearVoidNode.isHidden = true
            topTearVoidNode.opacity = 0
            topTearEdgeNode.isHidden = false
            topTearEdgeNode.opacity = 1
            tornOpeningMaskNode.isHidden = true
            tornOpeningMaskNode.opacity = 0
            tornOpeningEdgeNode.isHidden = true
            tornOpeningEdgeNode.opacity = 0
            tornTopNode.isHidden = false
            tornTopNode.opacity = 1
            tornTopNode.position = tornTopRestPosition()
            tornTopNode.eulerAngles = SCNVector3Zero
            tornTopNode.scale = SCNVector3(1, 1, 1)
            SCNTransaction.commit()

            let lift = SCNAction.group([
                .moveBy(x: 0.04, y: 0.2, z: -0.08, duration: 0.08),
                .rotateBy(x: CGFloat(-0.95), y: CGFloat(0.08), z: CGFloat(0.12), duration: 0.08)
            ])
            lift.timingMode = .easeOut

            let fling = SCNAction.group([
                .moveBy(x: 0.14, y: 1.42, z: -0.32, duration: 0.24),
                .rotateBy(x: CGFloat(-3.4), y: CGFloat(0.22), z: CGFloat(0.34), duration: 0.24),
                .fadeOpacity(to: 0, duration: 0.24),
                .scale(to: 0.74, duration: 0.24)
            ])
            fling.timingMode = .easeIn

            tornTopNode.runAction(.sequence([lift, fling, .hide()]), forKey: "tornOff")

            let packJolt = SCNAction.sequence([
                .moveBy(x: -0.03, y: -0.03, z: 0, duration: 0.07),
                .moveBy(x: 0.03, y: 0.03, z: 0, duration: 0.12)
            ])
            packJolt.timingMode = .easeOut
            packNode.runAction(packJolt, forKey: "tearJolt")
        }

        private func applyOpeningAnimation() {
            packNode.removeAction(forKey: "idleFloat")
            packNode.removeAction(forKey: "idleRock")
            packNode.removeAction(forKey: "tearPrompt")
            packNode.removeAction(forKey: "cardFocus")
            packNode.removeAction(forKey: "diagonalWipe")
            packNode.removeAction(forKey: "packSlideDownReveal")
            tornTopNode.removeAllActions()
            tornTopNode.isHidden = true
            tornTopNode.opacity = 0
            setPackSurfaceGeometry(tornTop: true)
            topBandNode.isHidden = true
            topSealNode.isHidden = true
            topBandNode.opacity = 0
            topSealNode.opacity = 0
            if let currentConfiguration {
                setPackLabels(currentConfiguration, includesTopBrand: false)
            }
            topTearVoidNode.isHidden = true
            topTearVoidNode.opacity = 0
            topTearEdgeNode.isHidden = false
            topTearEdgeNode.opacity = 1
            tornOpeningMaskNode.isHidden = true
            tornOpeningMaskNode.opacity = 0
            tornOpeningEdgeNode.isHidden = true
            tornOpeningEdgeNode.opacity = 0
            preparePrizeCardForReveal()
            preparePackForSlideDownReveal()

            let flash = SCNAction.customAction(duration: 0.16) { [weak self] _, elapsed in
                guard let self else { return }
                let progress = min(1, elapsed / 0.16)
                self.frontFoilNode.opacity = 0.86 - progress * 0.32
            }
            flash.timingMode = .easeOut

            let settle = SCNAction.group(
                [
                    .move(to: SCNVector3(0, -0.18, 0.66), duration: 0.24),
                    .scale(to: 1.48, duration: 0.24),
                    .rotateTo(
                        x: CGFloat(-0.18),
                        y: CGFloat(-0.08),
                        z: CGFloat(0.02),
                        duration: 0.24,
                        usesShortestUnitArc: true
                    )
                ]
            )
            settle.timingMode = .easeInEaseOut

            packNode.runAction(.sequence([flash, settle]), forKey: "open")
            fadeOpenedPackShellAway()
            revealPrizeCard()
        }

        private func tornTopRestPosition() -> SCNVector3 {
            SCNVector3(0, Float(packHeight / 2 - topBorderHeight / 2), 0.008)
        }

        private func prizeCardHiddenPosition() -> SCNVector3 {
            SCNVector3(0.015, Float(packHeight / 2 - topBorderHeight - prizeCardHeight / 2 + 0.04), 0.08)
        }

        private func prizeCardRevealedPosition() -> SCNVector3 {
            SCNVector3(0.015, 0.18, 0.08)
        }

        private func resetPrizeCard() {
            prizeCardNode.removeAllActions()
            prizeCardFoilNode.removeAllActions()
            prizeCardWhiteRevealNode.removeAllActions()
            prizeCardNode.isHidden = true
            prizeCardNode.opacity = 0
            prizeCardNode.position = prizeCardHiddenPosition()
            prizeCardNode.eulerAngles = SCNVector3(0, 0, Float(-0.025))
            prizeCardNode.scale = SCNVector3(0.96, 0.96, 0.96)
            prizeCardNode.renderingOrder = 8
            for (index, node) in cardStackNodes.enumerated() {
                node.removeAllActions()
                node.position = compactCardStackPosition(index: index + 1)
                node.eulerAngles = SCNVector3(0, 0, Float(-0.012 * CGFloat(index + 1)))
                node.opacity = 0.88
                node.renderingOrder = 7 - index
            }
            prizeCardFoilNode.renderingOrder = 9
            prizeCardFoilNode.opacity = 0.18
            prizeCardWhiteRevealNode.renderingOrder = 10
            prizeCardWhiteRevealNode.opacity = 0
        }

        private func resetPackLayerPresentation() {
            [
                frontImageNode,
                labelOverlayNode,
                frontFoilNode,
                wrapperNode,
                tornOpeningMaskNode,
                tornOpeningEdgeNode
            ].forEach { node in
                node.removeAction(forKey: "focusFade")
                node.isHidden = false
                node.position = SCNVector3Zero
                node.scale = SCNVector3(1, 1, 1)
                node.opacity = node === frontFoilNode ? 0.36 : 1
            }
            tornOpeningMaskNode.opacity = 0
            tornOpeningEdgeNode.opacity = 0
            packWipeSliceNodes.forEach { node in
                node.removeAllActions()
                node.isHidden = true
                node.opacity = 0
                node.position.z = 0
                node.scale = SCNVector3(1, 1, 1)
            }
        }

        private func setPackSurfaceGeometry(tornTop: Bool) {
            guard surfaceIsTorn != tornTop else { return }
            surfaceIsTorn = tornTop
            let surfaceGeometry = tornTop
                ? makeTornRemainingPackGeometry(width: packWidth, height: packHeight)
                : makeRectangleGeometry(width: packWidth, height: packHeight)

            let imageMaterial = frontImageNode.geometry?.firstMaterial
            let labelMaterial = labelOverlayNode.geometry?.firstMaterial
            let foilMaterial = frontFoilNode.geometry?.firstMaterial

            frontImageNode.geometry = surfaceGeometry.copy() as? SCNGeometry
            frontImageNode.geometry?.firstMaterial = imageMaterial
            labelOverlayNode.geometry = surfaceGeometry.copy() as? SCNGeometry
            labelOverlayNode.geometry?.firstMaterial = labelMaterial
            frontFoilNode.geometry = surfaceGeometry.copy() as? SCNGeometry
            frontFoilNode.geometry?.firstMaterial = foilMaterial

            let halfWidth = packWidth / 2
            if tornTop {
                let borderHeight = packHeight - topBorderHeight + 0.006
                let borderCenterY = -packHeight / 2 + borderHeight / 2
                leftBorderNode.geometry = SCNPlane(width: sideBorderWidth, height: borderHeight)
                leftBorderNode.position = SCNVector3(Float(-halfWidth + sideBorderWidth / 2), Float(borderCenterY), 0)
                leftBorderNode.geometry?.firstMaterial = edgeMaterial(isLeft: true)
                rightBorderNode.geometry = SCNPlane(width: sideBorderWidth, height: borderHeight)
                rightBorderNode.position = SCNVector3(Float(halfWidth - sideBorderWidth / 2), Float(borderCenterY), 0)
                rightBorderNode.geometry?.firstMaterial = edgeMaterial(isLeft: false)
            } else {
                leftBorderNode.geometry = SCNPlane(width: sideBorderWidth, height: packHeight)
                leftBorderNode.position = SCNVector3(Float(-halfWidth + sideBorderWidth / 2), 0, 0)
                leftBorderNode.geometry?.firstMaterial = edgeMaterial(isLeft: true)
                rightBorderNode.geometry = SCNPlane(width: sideBorderWidth, height: packHeight)
                rightBorderNode.position = SCNVector3(Float(halfWidth - sideBorderWidth / 2), 0, 0)
                rightBorderNode.geometry?.firstMaterial = edgeMaterial(isLeft: false)
            }
        }

        private func preparePrizeCardForReveal() {
            prizeCardNode.removeAllActions()
            prizeCardFoilNode.removeAllActions()
            prizeCardWhiteRevealNode.removeAllActions()
            prizeCardNode.isHidden = false
            prizeCardNode.opacity = 1
            prizeCardNode.position = SCNVector3(0.015, -0.08, 0.08)
            prizeCardNode.eulerAngles = SCNVector3Zero
            prizeCardNode.scale = SCNVector3(1.08, 1.08, 1.08)
            prizeCardNode.renderingOrder = 75
            for (index, node) in cardStackNodes.enumerated() {
                node.removeAllActions()
                node.position = compactCardStackPosition(index: index + 1)
                node.eulerAngles = SCNVector3(0, 0, Float(-0.012 * CGFloat(index + 1)))
                node.opacity = 0.88
                node.renderingOrder = 74 - index
            }
            prizeCardFoilNode.renderingOrder = 76
            prizeCardFoilNode.opacity = 0.16
            prizeCardWhiteRevealNode.renderingOrder = 77
            prizeCardWhiteRevealNode.opacity = 0
        }

        private func preparePackForDiagonalWipe() {
            packWipeSliceNodes.forEach { node in
                node.removeAllActions()
                node.isHidden = false
                node.opacity = 1
                node.position.z = 0
                node.scale = SCNVector3(1, 1, 1)
            }

            frontImageNode.opacity = 0
            labelOverlayNode.opacity = 0
            wrapperNode.opacity = 0
            frontFoilNode.opacity = 0
            tornOpeningMaskNode.opacity = 0
            tornOpeningEdgeNode.opacity = 0
        }

        private func preparePackForSlideDownReveal() {
            packWipeSliceNodes.forEach { node in
                node.removeAllActions()
                node.isHidden = true
                node.opacity = 0
            }

            frontImageNode.isHidden = false
            labelOverlayNode.isHidden = false
            wrapperNode.isHidden = false
            frontFoilNode.isHidden = false
            setPackSurfaceGeometry(tornTop: true)
            topTearVoidNode.isHidden = true
            topTearEdgeNode.isHidden = false
            tornOpeningMaskNode.isHidden = true
            tornOpeningEdgeNode.isHidden = true

            frontImageNode.opacity = 1
            labelOverlayNode.opacity = 1
            wrapperNode.opacity = 1
            frontFoilNode.opacity = 0.46
            topTearVoidNode.opacity = 0
            topTearEdgeNode.opacity = 1
            tornOpeningMaskNode.opacity = 0
            tornOpeningEdgeNode.opacity = 0
        }

        private func slideOpenedPackDown() {
            let wait = SCNAction.wait(duration: 0.22)
            let slideDuration: TimeInterval = 0.92
            let slideLayers = SCNAction.customAction(duration: slideDuration) { [weak self] _, elapsed in
                guard let self else { return }
                let progress = min(1, elapsed / CGFloat(slideDuration))
                let eased = 1 - pow(1 - progress, 3)
                let yOffset = Float(-2.25 * eased)
                let xOffset = Float(-0.05 * eased)
                let zOffset = Float(0.045 * eased)
                let opacity = 1 - max(0, (progress - 0.72) / 0.28)

                [
                    self.frontImageNode,
                    self.labelOverlayNode,
                    self.wrapperNode,
                    self.frontFoilNode
                ].forEach { node in
                    node.position = SCNVector3(xOffset, yOffset, zOffset)
                    node.opacity = node === self.frontFoilNode ? max(0, 0.46 * opacity) : opacity
                }
            }
            slideLayers.timingMode = .easeInEaseOut

            let hidePackLayers = SCNAction.run { [weak self] _ in
                guard let self else { return }
                [
                    self.frontImageNode,
                    self.labelOverlayNode,
                    self.wrapperNode,
                    self.frontFoilNode
                ].forEach { node in
                    node.isHidden = true
                    node.opacity = 0
                }
                self.prizeCardNode.renderingOrder = 75
                self.prizeCardFoilNode.renderingOrder = 76
                self.prizeCardWhiteRevealNode.renderingOrder = 77
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
            }

            packNode.runAction(.sequence([wait, slideLayers, hidePackLayers]), forKey: "packSlideDownReveal")
        }

        private func fadeOpenedPackShellAway() {
            let wait = SCNAction.wait(duration: 0.18)
            let fadeDuration: TimeInterval = 0.42
            let fadeShell = SCNAction.customAction(duration: fadeDuration) { [weak self] _, elapsed in
                guard let self else { return }
                let progress = min(1, elapsed / CGFloat(fadeDuration))
                let eased = 1 - pow(1 - progress, 2)
                let opacity = 1 - eased
                let yOffset = Float(-0.32 * eased)
                let zOffset = Float(-0.018 * eased)

                [
                    self.frontImageNode,
                    self.labelOverlayNode,
                    self.wrapperNode,
                    self.frontFoilNode,
                    self.topTearEdgeNode
                ].forEach { node in
                    node.position = SCNVector3(0, yOffset, zOffset)
                    node.opacity = node === self.frontFoilNode ? max(0, 0.46 * opacity) : opacity
                }
            }
            fadeShell.timingMode = .easeOut

            let hideShell = SCNAction.run { [weak self] _ in
                guard let self else { return }
                [
                    self.frontImageNode,
                    self.labelOverlayNode,
                    self.wrapperNode,
                    self.frontFoilNode,
                    self.topTearEdgeNode
                ].forEach { node in
                    node.isHidden = true
                    node.opacity = 0
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
            }

            packNode.runAction(.sequence([wait, fadeShell, hideShell]), forKey: "packSlideDownReveal")
        }

        private func performDiagonalWipe() {
            let totalDuration: TimeInterval = 0.46
            let maxStep = max(1, wipeRows + wipeColumns - 2)

            for row in 0..<wipeRows {
                for column in 0..<wipeColumns {
                    let index = row * wipeColumns + column
                    guard packWipeSliceNodes.indices.contains(index) else { continue }
                    let node = packWipeSliceNodes[index]
                    let jaggedOffset: TimeInterval = ((row % 3 == 0 ? 0.018 : 0) + (column % 2 == 0 ? -0.012 : 0.01))
                    let diagonalProgress = Double(row + column) / Double(maxStep)
                    let waitDuration = max(0, diagonalProgress * totalDuration * 0.68 + jaggedOffset)

                    let tearAway = SCNAction.group([
                        .fadeOpacity(to: 0, duration: 0.12),
                        .moveBy(
                            x: CGFloat(0.018 * Double(column - row)),
                            y: CGFloat(-0.018 * Double(row + 1)),
                            z: 0.018,
                            duration: 0.12
                        ),
                        .scale(to: 1.025, duration: 0.12)
                    ])
                    tearAway.timingMode = .easeIn
                    node.runAction(.sequence([.wait(duration: waitDuration), tearAway, .hide()]))
                }
            }

            let cardPulse = SCNAction.sequence([
                .wait(duration: 0.18),
                .group([
                    .scale(to: 1.14, duration: 0.16),
                    .rotateBy(x: 0, y: CGFloat(-0.035), z: CGFloat(0.018), duration: 0.16)
                ]),
                .group([
                    .scale(to: 1.08, duration: 0.14),
                    .rotateBy(x: 0, y: CGFloat(0.02), z: CGFloat(-0.01), duration: 0.14)
                ])
            ])
            cardPulse.timingMode = .easeOut
            prizeCardNode.runAction(cardPulse, forKey: "cardRevealPulse")
        }

        private func revealPrizeCard() {
            let wait = SCNAction.wait(duration: 0.12)
            let fadeIn = SCNAction.fadeOpacity(to: 1, duration: 0.24)
            fadeIn.timingMode = .easeOut

            let rise = SCNAction.group([
                .move(to: prizeCardRevealedPosition(), duration: 1.45),
                .rotateTo(
                    x: 0,
                    y: 0,
                    z: 0,
                    duration: 1.45,
                    usesShortestUnitArc: true
                ),
                .scale(to: 1.06, duration: 1.45)
            ])
            rise.timingMode = .easeInEaseOut

            let settle = SCNAction.group([
                .moveBy(x: 0, y: -0.025, z: 0.012, duration: 0.34),
                .rotateTo(
                    x: 0,
                    y: 0,
                    z: 0,
                    duration: 0.34,
                    usesShortestUnitArc: true
                )
            ])
            settle.timingMode = .easeOut

            prizeCardNode.runAction(.sequence([wait, .group([fadeIn, rise]), settle]), forKey: "prizeReveal")
            fanOutCardStack()

            let shimmer = SCNAction.sequence([
                .wait(duration: 0.22),
                .fadeOpacity(to: 0.46, duration: 0.32),
                .fadeOpacity(to: 0.18, duration: 0.48)
            ])
            prizeCardFoilNode.runAction(shimmer, forKey: "cardShimmer")
        }

        private func compactCardStackPosition(index: Int) -> SCNVector3 {
            SCNVector3(
                Float(CGFloat(index) * -0.008),
                Float(CGFloat(index) * -0.01),
                Float(CGFloat(index) * -0.004)
            )
        }

        private func fannedCardStackPosition(index: Int) -> SCNVector3 {
            let centeredIndex = CGFloat(index) - 5
            return SCNVector3(
                Float(centeredIndex * 0.022),
                Float(-0.015 * CGFloat(index)),
                Float(-0.006 * CGFloat(index))
            )
        }

        private func fanOutCardStack() {
            for (offset, node) in cardStackNodes.enumerated() {
                let index = offset + 1
                let wait = SCNAction.wait(duration: 0.18 + TimeInterval(index) * 0.035)
                let fan = SCNAction.group([
                    .move(to: fannedCardStackPosition(index: index), duration: 0.62),
                    .rotateTo(
                        x: 0,
                        y: 0,
                        z: CGFloat((CGFloat(index) - 5) * 0.018),
                        duration: 0.62,
                        usesShortestUnitArc: true
                    ),
                    .fadeOpacity(to: 0.96, duration: 0.38)
                ])
                fan.timingMode = .easeOut
                node.runAction(.sequence([wait, fan]), forKey: "cardStackFan")
            }
        }

        private func focusPrizeCardAfterReveal() {
            let wait = SCNAction.wait(duration: 1.18)
            let focusDuration: TimeInterval = 0.92
            let fadePackLayers = SCNAction.customAction(duration: focusDuration) { [weak self] _, elapsed in
                guard let self else { return }
                let progress = min(1, elapsed / CGFloat(focusDuration))
                let remainingOpacity = 1 - progress
                self.frontImageNode.opacity = remainingOpacity
                self.labelOverlayNode.opacity = remainingOpacity
                self.wrapperNode.opacity = remainingOpacity
                self.frontFoilNode.opacity = max(0, 0.54 * remainingOpacity)
            }
            fadePackLayers.timingMode = .easeInEaseOut

            let bringCardForward = SCNAction.run { [weak self] _ in
                guard let self else { return }
                self.prizeCardNode.renderingOrder = 75
                self.prizeCardFoilNode.renderingOrder = 76
                self.prizeCardWhiteRevealNode.renderingOrder = 77
                self.prizeCardNode.position.z = 0.03
            }

            let zoomSceneToCard = SCNAction.group([
                .move(to: SCNVector3(0, -0.02, 1.18), duration: focusDuration),
                .rotateTo(
                    x: 0,
                    y: 0,
                    z: 0,
                    duration: focusDuration,
                    usesShortestUnitArc: true
                ),
                .scale(to: 1.72, duration: focusDuration)
            ])
            zoomSceneToCard.timingMode = .easeInEaseOut

            let centerPrizeCard = SCNAction.group([
                .move(to: SCNVector3(0, 0, 0.04), duration: focusDuration),
                .rotateTo(
                    x: 0,
                    y: 0,
                    z: 0,
                    duration: focusDuration,
                    usesShortestUnitArc: true
                ),
                .scale(to: 1.2, duration: focusDuration)
            ])
            centerPrizeCard.timingMode = .easeInEaseOut

            let startCardFocus = SCNAction.run { [weak self] _ in
                self?.prizeCardNode.runAction(centerPrizeCard, forKey: "cardCenterFocus")
                let fadeWhiteReveal = SCNAction.fadeOpacity(to: 0, duration: focusDuration + 0.22)
                fadeWhiteReveal.timingMode = .easeInEaseOut
                self?.prizeCardWhiteRevealNode.runAction(fadeWhiteReveal, forKey: "whiteRevealFade")
            }

            let holdDuration: CGFloat = 1.12
            let holdCard = SCNAction.customAction(duration: TimeInterval(holdDuration)) { [weak self] _, elapsed in
                guard let self else { return }
                let progress = min(1, elapsed / holdDuration)
                self.prizeCardFoilNode.opacity = 0.2 + sin(progress * .pi) * 0.18
            }

            packNode.runAction(
                .sequence([
                    wait,
                    bringCardForward,
                    startCardFocus,
                    .group([fadePackLayers, zoomSceneToCard]),
                    holdCard
                ]),
                forKey: "cardFocus"
            )
        }

        private func fallbackImage(for configuration: Pack3DConfiguration, tint: UIColor) -> UIImage {
            let size = CGSize(width: 700, height: 1000)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1

            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let rect = CGRect(origin: .zero, size: size)
                let cgContext = context.cgContext
                let colors = [
                    tint.withAlphaComponent(0.95).cgColor,
                    UIColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 1).cgColor
                ] as CFArray
                let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: colors,
                    locations: [0, 1]
                )

                if let gradient {
                    cgContext.drawLinearGradient(
                        gradient,
                        start: CGPoint(x: 0, y: 0),
                        end: CGPoint(x: size.width, y: size.height),
                        options: []
                    )
                } else {
                    tint.setFill()
                    cgContext.fill(rect)
                }

                cgContext.setBlendMode(.overlay)
                UIColor.white.withAlphaComponent(0.08).setStroke()
                for offset in stride(from: -size.width, through: size.width, by: 44) {
                    cgContext.move(to: CGPoint(x: offset, y: 0))
                    cgContext.addLine(to: CGPoint(x: offset + size.width, y: size.height))
                }
                cgContext.setLineWidth(14)
                cgContext.strokePath()
                cgContext.setBlendMode(.normal)

                let insetRect = rect.insetBy(dx: 46, dy: 46)
                cgContext.setStrokeColor(UIColor.white.withAlphaComponent(0.55).cgColor)
                cgContext.setLineWidth(4)
                cgContext.stroke(insetRect)

                let title = configuration.title.isEmpty ? "Album Cover" : configuration.title
                let artist = configuration.artistName.isEmpty ? "TuneTown" : configuration.artistName

                let titleAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 58, weight: .black),
                    .foregroundColor: UIColor.white
                ]
                let artistAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 34, weight: .semibold),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.78)
                ]

                let titleRect = CGRect(x: 56, y: 712, width: size.width - 112, height: 150)
                let artistRect = CGRect(x: 56, y: 864, width: size.width - 112, height: 58)
                title.draw(with: titleRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: titleAttributes, context: nil)
                artist.draw(with: artistRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: artistAttributes, context: nil)

                if let icon = UIImage(named: "crate-icon") ?? Bundle.main.url(forResource: "crate-icon", withExtension: "png").flatMap({ UIImage(contentsOfFile: $0.path) }) {
                    icon.draw(in: CGRect(x: 210, y: 280, width: 280, height: 280), blendMode: .normal, alpha: 0.22)
                }
            }
        }

        private func packBackingMaterial() -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = UIColor(red: 0.08, green: 0.08, blue: 0.1, alpha: 1)
            material.emission.contents = UIColor(red: 0.02, green: 0.02, blue: 0.025, alpha: 1)
            material.lightingModel = .physicallyBased
            material.metalness.contents = 0.18
            material.roughness.contents = 0.32
            return material
        }

        private func bandMaterial(image: UIImage) -> SCNMaterial {
            transparentTextureMaterial(image, emissionAlpha: 0.35)
        }

        private func edgeMaterial(isLeft: Bool) -> SCNMaterial {
            transparentTextureMaterial(makeEdgeTexture(isLeft: isLeft), emissionAlpha: 0.45)
        }

        private func sealLineMaterial(alpha: CGFloat) -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = UIColor.white.withAlphaComponent(alpha)
            material.emission.contents = UIColor.white.withAlphaComponent(alpha * 0.45)
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            material.transparency = 1
            material.blendMode = .screen
            return material
        }

        private func tornOpeningMaskMaterial() -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = UIColor.black
            material.emission.contents = UIColor.black
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            material.transparency = 1
            return material
        }

        private func tornEdgeMaterial() -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = makeTornEdgeTexture()
            material.emission.contents = makeTornEdgeTexture()
            material.emission.intensity = 0.18
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            material.transparency = 1
            material.blendMode = .alpha
            return material
        }

        private func topTearEdgeMaterial() -> SCNMaterial {
            let texture = makeTopTearEdgeTexture()
            let material = SCNMaterial()
            material.diffuse.contents = texture
            material.emission.contents = texture
            material.emission.intensity = 0.05
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            material.transparency = 1
            material.blendMode = .alpha
            return material
        }

        private func whiteRevealMaterial() -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = UIColor.white
            material.emission.contents = UIColor.white
            material.emission.intensity = 0.35
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            material.transparency = 1
            material.blendMode = .alpha
            return material
        }

        private func transparentTextureMaterial(_ image: UIImage, emissionAlpha: CGFloat = 0.2) -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = image
            material.emission.contents = image
            material.emission.intensity = emissionAlpha
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            material.transparency = 1
            material.blendMode = .alpha
            return material
        }

        private func makeTornEdgeTexture() -> UIImage {
            sharedTexture("tornEdge") { drawTornEdgeTexture() }
        }

        private func drawTornEdgeTexture() -> UIImage {
            let size = CGSize(width: 700, height: 36)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cgContext = context.cgContext
                cgContext.clear(CGRect(origin: .zero, size: size))

                let gradientColors = [
                    UIColor.white.withAlphaComponent(0.64).cgColor,
                    UIColor.white.withAlphaComponent(0.22).cgColor,
                    UIColor.black.withAlphaComponent(0.46).cgColor,
                    UIColor.clear.cgColor
                ] as CFArray

                if let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: gradientColors,
                    locations: [0, 0.24, 0.58, 1]
                ) {
                    cgContext.drawLinearGradient(
                        gradient,
                        start: CGPoint(x: 0, y: 0),
                        end: CGPoint(x: 0, y: size.height),
                        options: []
                    )
                }

                cgContext.setBlendMode(.screen)
                UIColor.white.withAlphaComponent(0.28).setStroke()
                cgContext.setLineWidth(2)
                for x in stride(from: CGFloat(-20), through: size.width + 20, by: 42) {
                    cgContext.move(to: CGPoint(x: x, y: 2))
                    cgContext.addLine(to: CGPoint(x: x + 28, y: 16))
                }
                cgContext.strokePath()
            }
        }

        private func makeTopTearEdgeTexture() -> UIImage {
            sharedTexture("topTearEdge") { drawTopTearEdgeTexture() }
        }

        private func drawTopTearEdgeTexture() -> UIImage {
            let size = CGSize(width: 700, height: 36)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cgContext = context.cgContext
                cgContext.clear(CGRect(origin: .zero, size: size))

                let gradientColors = [
                    UIColor.black.withAlphaComponent(0.62).cgColor,
                    UIColor.black.withAlphaComponent(0.28).cgColor,
                    UIColor.white.withAlphaComponent(0.08).cgColor,
                    UIColor.clear.cgColor
                ] as CFArray

                if let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: gradientColors,
                    locations: [0, 0.38, 0.72, 1]
                ) {
                    cgContext.drawLinearGradient(
                        gradient,
                        start: CGPoint(x: 0, y: 0),
                        end: CGPoint(x: 0, y: size.height),
                        options: []
                    )
                }

                cgContext.setBlendMode(.normal)
                UIColor.black.withAlphaComponent(0.32).setStroke()
                cgContext.setLineWidth(2)
                for x in stride(from: CGFloat(-22), through: size.width + 22, by: 46) {
                    cgContext.move(to: CGPoint(x: x, y: 3))
                    cgContext.addLine(to: CGPoint(x: x + 30, y: 15))
                }
                cgContext.strokePath()
            }
        }

        private func makeBandTexture(size: CGSize, baseColor: UIColor, topHighlight: Bool) -> UIImage {
            sharedTexture("band|\(size.width)x\(size.height)|\(topHighlight)|\(baseColor)") {
                drawBandTexture(size: size, baseColor: baseColor, topHighlight: topHighlight)
            }
        }

        private func drawBandTexture(size: CGSize, baseColor: UIColor, topHighlight: Bool) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cgContext = context.cgContext
                let rect = CGRect(origin: .zero, size: size)
                cgContext.clear(rect)

                let colors = [
                    baseColor.withAlphaComponent(0.62).cgColor,
                    baseColor.withAlphaComponent(0.34).cgColor,
                    UIColor.black.withAlphaComponent(0.22).cgColor
                ] as CFArray

                if let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: colors,
                    locations: [0, 0.58, 1]
                ) {
                    cgContext.drawLinearGradient(
                        gradient,
                        start: CGPoint(x: 0, y: topHighlight ? 0 : size.height),
                        end: CGPoint(x: 0, y: topHighlight ? size.height : 0),
                        options: []
                    )
                }

                cgContext.setBlendMode(.screen)
                UIColor.white.withAlphaComponent(0.14).setStroke()
                cgContext.setLineWidth(5)
                let diameter = size.height * 0.8
                for row in 0...1 {
                    let y = CGFloat(row) * diameter * 0.62 - diameter * 0.18
                    for x in stride(from: -diameter, through: size.width + diameter, by: diameter * 0.74) {
                        let rect = CGRect(x: x, y: y, width: diameter, height: diameter)
                        cgContext.strokeEllipse(in: rect)
                        cgContext.move(to: CGPoint(x: rect.midX - diameter * 0.34, y: rect.midY))
                        cgContext.addLine(to: CGPoint(x: rect.midX + diameter * 0.34, y: rect.midY))
                        cgContext.strokePath()
                    }
                }

                cgContext.setBlendMode(.normal)
                let edgeAlpha: CGFloat = topHighlight ? 0.42 : 0.28
                UIColor.white.withAlphaComponent(edgeAlpha).setFill()
                cgContext.fill(CGRect(x: 0, y: topHighlight ? size.height - 4 : 0, width: size.width, height: 4))
            }
        }

        private func makeEdgeTexture(isLeft: Bool) -> UIImage {
            sharedTexture("edge|\(isLeft)") { drawEdgeTexture(isLeft: isLeft) }
        }

        private func drawEdgeTexture(isLeft: Bool) -> UIImage {
            let size = CGSize(width: 64, height: 1000)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cgContext = context.cgContext
                cgContext.clear(CGRect(origin: .zero, size: size))

                let colors = isLeft
                    ? [
                        UIColor.black.withAlphaComponent(0.32).cgColor,
                        UIColor.white.withAlphaComponent(0.18).cgColor,
                        UIColor.clear.cgColor
                    ] as CFArray
                    : [
                        UIColor.clear.cgColor,
                        UIColor.white.withAlphaComponent(0.2).cgColor,
                        UIColor.black.withAlphaComponent(0.3).cgColor
                    ] as CFArray

                if let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: colors,
                    locations: [0, 0.48, 1]
                ) {
                    cgContext.drawLinearGradient(
                        gradient,
                        start: .zero,
                        end: CGPoint(x: size.width, y: 0),
                        options: []
                    )
                }

                cgContext.setBlendMode(.screen)
                UIColor.white.withAlphaComponent(0.1).setStroke()
                cgContext.setLineWidth(3)
                for y in stride(from: -size.height, through: size.height, by: 40) {
                    cgContext.move(to: CGPoint(x: 0, y: y))
                    cgContext.addLine(to: CGPoint(x: size.width, y: y + 120))
                }
                cgContext.strokePath()
            }
        }

        private func makeLabelOverlayTexture(_ configuration: Pack3DConfiguration, includesTopBrand: Bool = true) -> UIImage {
            let size = CGSize(width: 700, height: 1000)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                guard configuration.showsPackLabels else { return }

                let brandAttributes: [NSAttributedString.Key: Any] = [
                    .font: monumentExtendedUIFont(size: 40, weight: .bold),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.9),
                    .strokeColor: UIColor.black.withAlphaComponent(0.45),
                    .strokeWidth: -2
                ]
                let artistAttributes: [NSAttributedString.Key: Any] = [
                    .font: monumentExtendedUIFont(size: 28, weight: .regular),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.82),
                    .strokeColor: UIColor.black.withAlphaComponent(0.5),
                    .strokeWidth: -2
                ]

                let brand = "tune64"
                if includesTopBrand {
                    drawPackBrand(
                        brand,
                        in: CGRect(x: 0, y: 0, width: size.width, height: 150),
                        brandAttributes: brandAttributes,
                        iconSize: 44,
                        iconSpacing: 14,
                        y: 58,
                        alpha: 0.95
                    )
                }

                let artist = configuration.artistName.isEmpty ? configuration.title : configuration.artistName
                let artistRect = CGRect(x: 54, y: 878, width: size.width - 108, height: 72)
                artist.draw(
                    with: artistRect,
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: artistAttributes,
                    context: nil
                )
            }
        }

        private func makeTopBandTextureWithBrand(_ configuration: Pack3DConfiguration) -> UIImage {
            let size = CGSize(width: 700, height: 150)
            let band = makeBandTexture(
                size: size,
                baseColor: UIColor(red: 0.24, green: 0.12, blue: 0.36, alpha: 1),
                topHighlight: true
            )
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                band.draw(in: CGRect(origin: .zero, size: size))
                guard configuration.showsPackLabels else { return }

                let brandAttributes: [NSAttributedString.Key: Any] = [
                    .font: monumentExtendedUIFont(size: 40, weight: .bold),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.9),
                    .strokeColor: UIColor.black.withAlphaComponent(0.45),
                    .strokeWidth: -2
                ]
                drawPackBrand(
                    "tune64",
                    in: CGRect(origin: .zero, size: size),
                    brandAttributes: brandAttributes,
                    iconSize: 44,
                    iconSpacing: 14,
                    y: 58,
                    alpha: 0.95
                )
            }
        }

        private func drawPackBrand(
            _ brand: String,
            in rect: CGRect,
            brandAttributes: [NSAttributedString.Key: Any],
            iconSize: CGFloat,
            iconSpacing: CGFloat,
            y: CGFloat,
            alpha: CGFloat
        ) {
            let brandSize = brand.size(withAttributes: brandAttributes)
            let hasIcon = appLogoImage() != nil
            let groupWidth = brandSize.width + (hasIcon ? iconSize + iconSpacing : 0)
            let groupX = rect.minX + (rect.width - groupWidth) / 2

            if let icon = appLogoImage() {
                let iconRect = CGRect(
                    x: groupX,
                    y: rect.minY + y + (brandSize.height - iconSize) / 2,
                    width: iconSize,
                    height: iconSize
                )
                icon.draw(in: iconRect, blendMode: .normal, alpha: alpha)
            }

            brand.draw(
                at: CGPoint(x: groupX + (hasIcon ? iconSize + iconSpacing : 0), y: rect.minY + y),
                withAttributes: brandAttributes
            )
        }

        private func appLogoImage() -> UIImage? {
            UIImage(named: "app-icon-transparent")
                ?? Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png")
                    .flatMap { UIImage(contentsOfFile: $0.path) }
        }

        private func monumentExtendedUIFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
            let preferredNames: [String]
            if weight == .bold || weight == .heavy || weight == .black {
                preferredNames = [
                    "MonumentExtended-Bold",
                    "MonumentExtended-Regular",
                    "MonumentExtended",
                    "Monument Extended"
                ]
            } else {
                preferredNames = [
                    "MonumentExtended-Regular",
                    "MonumentExtended-Medium",
                    "MonumentExtended",
                    "Monument Extended"
                ]
            }

            for name in preferredNames {
                if let font = UIFont(name: name, size: size) {
                    return font
                }
            }

            for family in UIFont.familyNames where family.lowercased().contains("monument") {
                for name in UIFont.fontNames(forFamilyName: family) {
                    if let font = UIFont(name: name, size: size) {
                        return font
                    }
                }
            }

            return UIFont.systemFont(ofSize: size, weight: weight)
        }

        private func movingGlossMaterial() -> SCNMaterial {
            let material = SCNMaterial()
            let texture = makeGlossTexture()
            material.diffuse.contents = texture
            material.emission.contents = texture
            material.diffuse.wrapS = .repeat
            material.diffuse.wrapT = .repeat
            material.emission.wrapS = .repeat
            material.emission.wrapT = .repeat
            material.diffuse.contentsTransform = SCNMatrix4MakeScale(1.4, 1.4, 1)
            material.emission.contentsTransform = SCNMatrix4MakeScale(1.4, 1.4, 1)
            material.transparency = 0.36
            material.blendMode = .add
            material.isDoubleSided = true
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            return material
        }

        private func makeGlossTexture() -> UIImage {
            sharedTexture("gloss") { drawGlossTexture() }
        }

        private func drawGlossTexture() -> UIImage {
            let size = CGSize(width: 768, height: 768)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false

            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cgContext = context.cgContext
                cgContext.clear(CGRect(origin: .zero, size: size))

                cgContext.translateBy(x: size.width / 2, y: size.height / 2)
                cgContext.rotate(by: -.pi / 5)
                cgContext.translateBy(x: -size.width / 2, y: -size.height / 2)

                let wideRect = CGRect(x: -size.width * 0.35, y: 0, width: size.width * 1.7, height: size.height)
                let whiteColors = [
                    UIColor.clear.cgColor,
                    UIColor.white.withAlphaComponent(0.04).cgColor,
                    UIColor.white.withAlphaComponent(0.34).cgColor,
                    UIColor.white.withAlphaComponent(0.09).cgColor,
                    UIColor.clear.cgColor
                ] as CFArray

                if let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: whiteColors,
                    locations: [0, 0.42, 0.5, 0.58, 1]
                ) {
                    cgContext.clip(to: wideRect)
                    cgContext.drawLinearGradient(
                        gradient,
                        start: CGPoint(x: 0, y: size.height / 2),
                        end: CGPoint(x: size.width, y: size.height / 2),
                        options: []
                    )
                }

                cgContext.setBlendMode(.screen)
                let rainbowColors = [
                    UIColor.systemPink.withAlphaComponent(0.0).cgColor,
                    UIColor.systemPink.withAlphaComponent(0.14).cgColor,
                    UIColor.systemTeal.withAlphaComponent(0.12).cgColor,
                    UIColor.systemYellow.withAlphaComponent(0.1).cgColor,
                    UIColor.clear.cgColor
                ] as CFArray

                if let rainbow = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: rainbowColors,
                    locations: [0, 0.46, 0.5, 0.54, 1]
                ) {
                    cgContext.drawLinearGradient(
                        rainbow,
                        start: CGPoint(x: 0, y: 0),
                        end: CGPoint(x: size.width, y: 0),
                        options: []
                    )
                }
            }
        }

        private func foilMaterial(color: UIColor) -> SCNMaterial {
            let material = SCNMaterial()
            material.name = "foil"
            material.diffuse.contents = color
            material.emission.contents = color.withAlphaComponent(0.18)
            material.lightingModel = .physicallyBased
            material.metalness.contents = 0.82
            material.roughness.contents = 0.18
            return material
        }

        private func brightFoilMaterial(color: UIColor) -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = color.withAlphaComponent(0.9)
            material.emission.contents = color.withAlphaComponent(0.3)
            material.lightingModel = .physicallyBased
            material.metalness.contents = 0.92
            material.roughness.contents = 0.1
            return material
        }

        private func shimmerMaterial(color: UIColor) -> SCNMaterial {
            let material = SCNMaterial()
            material.name = "shimmer"
            material.diffuse.contents = color.withAlphaComponent(0.18)
            material.emission.contents = color.withAlphaComponent(0.28)
            material.transparency = 0.72
            material.blendMode = .add
            material.isDoubleSided = false
            return material
        }

        private func glowMaterial(color: UIColor) -> SCNMaterial {
            let material = SCNMaterial()
            material.name = "glow"
            material.diffuse.contents = color.withAlphaComponent(0.35)
            material.emission.contents = color.withAlphaComponent(0.8)
            material.transparency = 0.55
            material.blendMode = .add
            material.isDoubleSided = true
            return material
        }
    }
}

/// A soft glow in the rarity's color, drawn behind a pack or card. Higher rarities glow brighter,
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
    /// Onboarding tutorial: one button, which leads on to playing the card.
    var isTutorial = false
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

            if isTutorial {
                TutorialCaption(
                    step: "Your first pack",
                    text: viewModel.guessResultLine.map {
                        "\($0). The faster you name the song, the rarer the card. It's yours to keep."
                    } ?? "This card is yours to keep."
                )
                .padding(.bottom, 4)
            }

            // Most new players who left never tried the rhythm game: point them straight at it.
            if !isTutorial {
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
            }

            // Navigation to artist discography page
            if !isTutorial,
               let artistName = viewModel.artistName,
               let trackId = viewModel.collectedTrackId {
                NavigationLink(
                    destination: ArtistDiscographyView(
                        artistName: artistName,
                        artistId: viewModel.artistId,
                        artistSpotifyId: viewModel.artistSpotifyId,
                        trackId: trackId,
                        isFromCollectPage: true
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
                Button(action: {
                    stopAudio()
                    onDismiss()
                }) {
                    Text(isTutorial ? "PLAY IT" : "COLLECT")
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
