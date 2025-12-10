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
            craftNumber: craftNumber ?? 1, // Default to 1 if no craft number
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
    
    // Track if data has been loaded to prevent re-opening crate
    private var hasLoadedData = false
    private var loadedCrateId: Int?
    
    // Artist navigation info for navigating to discography page
    @Published var artistName: String?
    @Published var artistId: String? // Deezer ID
    @Published var artistSpotifyId: String?
    @Published var collectedTrackId: String? // Track ID of the collected drop
    @Published var shouldNavigateToDiscography: Bool = false
    @Published var shouldHideForNavigation: Bool = false // Hide view when being dismissed for navigation
    @Published var shouldDismiss: Bool = false // Trigger view dismissal
    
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
        
        // Define variables outside do-catch scope for availability in catch block
        var currentUserId: String?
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
            
        do {
            guard let userId = try? await SupabaseManager.client.auth.session.user.id.uuidString else {
                state = .error("User not authenticated")
                return
            }
            currentUserId = userId
            
            print("📦 Loading crate data for purchase: \(purchaseId), crate: \(crateId), user: \(userId)")
            
            // Verify the purchase belongs to this user before attempting to open
            // This prevents errors and provides better UX
            do {
                let purchaseCheck: [String: AnyCodable] = try await SupabaseManager.client
                    .from("crate_purchases")
                    .select("user_id")
                    .eq("id", value: purchaseId)
                    .single()
                    .execute()
                    .value
                
                if let purchaseUserId = purchaseCheck["user_id"]?.value as? String,
                   purchaseUserId.lowercased() != userId.lowercased() {
                    print("⚠️ Purchase \(purchaseId) belongs to user \(purchaseUserId), but current user is \(userId)")
                    state = .error("This crate belongs to a different account. Please log in with the correct account.")
                    return
                }
            } catch {
                print("⚠️ Could not verify purchase ownership: \(error)")
                // Continue anyway - the backend will catch it
            }
            
            // Store artist info for navigation
            self.artistName = crate.artistName
            
            // 1. Resolve Deezer Artist ID and fetch Spotify ID
            let (deezerArtistId, spotifyId) = try await resolveDeezerArtistIdAndSpotifyId(crateId: crateId, artistName: crate.artistName)
            print("✅ Resolved Deezer Artist ID: \(deezerArtistId), Spotify ID: \(spotifyId ?? "nil")")
            
            // Store artist IDs for navigation
            self.artistId = deezerArtistId
            self.artistSpotifyId = spotifyId
            
            // 2. Call open_lootbox_v3
            // Use pack_size = 10 as default (or fetch from crate details if we had them)
            // The backend handles validation.
            let result = try await CrateService.shared.openLootbox(
                userId: userId,
                artistId: deezerArtistId,
                packSize: 10,
                purchaseId: purchaseId,
                crateId: crateId
            )
            
            print("✅ Open Lootbox Result: \(result)")
            
            // Check if discography sync was triggered
            var finalResult = result
            if result.isDiscographySyncTriggered {
                print("🔄 Discography sync triggered. Polling for completion...")
                state = .loading
                
                // Poll the database to check when drop_configuration is ready
                let syncCrateId = result.crateId ?? crateId
                let syncArtistId = result.artistDeezerId ?? deezerArtistId
                
                // Poll every 2 seconds, max 30 seconds (15 attempts)
                var attempts = 0
                let maxAttempts = 15
                var isReady = false
                
                while attempts < maxAttempts && !isReady {
                    do {
                        // Wait 2 seconds before checking
                        if attempts > 0 {
                            try await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
                        }
                        
                        attempts += 1
                        print("🔍 Polling attempt \(attempts)/\(maxAttempts) for crate \(syncCrateId)...")
                        
                        // Use the SQL function to check if crate is ready (more reliable than parsing JSONB)
                        let crateIsReady = try await CrateService.shared.isCrateReady(crateId: syncCrateId)
                        
                        if crateIsReady {
                            print("✅ Drop configuration is ready!")
                            isReady = true
                            
                            // Retry opening the lootbox
                            print("🔄 Retrying openLootbox now that discography is ready...")
                            finalResult = try await CrateService.shared.openLootbox(
                                userId: userId,
                                artistId: syncArtistId,
                                packSize: 10,
                                purchaseId: purchaseId,
                                crateId: syncCrateId
                            )
                            
                            print("✅ Retry successful! Got result with \(finalResult.cards?.count ?? 0) cards")
                        } else {
                            print("⏳ Drop configuration not ready yet (attempt \(attempts)/\(maxAttempts))")
                        }
                    } catch {
                        print("⚠️ Error polling for drop_configuration: \(error)")
                        // Continue polling
                    }
                }
                
                if !isReady {
                    state = .error("Discography sync is taking longer than expected. Please try again in a few moments.")
                    return
                }
            }
            
            // 3. Parse Drops
            if let cards = finalResult.cards {
                print("📦 Received \(cards.count) cards from lootbox")
                // Capture crate for use in closure
                let crateArtistName = crate.artistName
                self.drops = cards.compactMap { anyCard -> CrateDropUI? in
                    guard let dict = anyCard.value as? [String: Any] else { return nil }
                    
                    // robust extraction
                    let trackId: String
                    if let id = dict["track_id"] as? Int { trackId = String(id) }
                    else if let id = dict["track_id"] as? String { trackId = id }
                    else { return nil }
                    
                    let title = dict["title"] as? String ?? "Unknown Track"
                    let artistName = dict["artist_name"] as? String ?? crateArtistName // Get from cards payload, fallback to crate
                    let coverUrl = dict["cover_url"] as? String
                    // Use rarity directly from deezer_artist_tracks table if available
                    // Otherwise fallback to calculating from rank
                    let rarityFromDB = dict["rarity"] as? String
                    let effectiveRank = dict["effective_rank"] as? Double
                    let rawRank = dict["rank"] as? Double
                    let rank = effectiveRank ?? rawRank ?? 0.0
                    let bgColor = dict["background_color"] as? String ?? "#23243A"
                    let borderColor = dict["border_color"] as? String ?? "#7F6CFF"
                    let isWinner = dict["is_drop"] as? Bool ?? false
                    let craftNumber = dict["craft_number"] as? Int
                    
                    // Use rarity directly from backend, fallback to calculated from rank if not available
                    let rarityTier = rarityFromDB?.lowercased() ?? getRarityFromRank(rank)
                    
                    // Log each card
                    print("🎴 Card: \(title)")
                    print("   Artist: \(artistName)")
                    print("   Track ID: \(trackId)")
                    print("   Rank: \(rank)")
                    print("   Rarity from DB: \(rarityFromDB ?? "nil")")
                    print("   Calculated Rarity: \(getRarityFromRank(rank))")
                    print("   Final Rarity: \(rarityTier)")
                    print("   Is Winner: \(isWinner)")
                    print("   Craft Number: \(craftNumber?.description ?? "N/A")")
                    print("   Colors: bg=\(bgColor), border=\(borderColor)")
                    print("   Cover URL: \(coverUrl ?? "N/A")")
                    print("   ---")
                    
                    return CrateDropUI(
                        id: trackId,
                        trackName: title,
                        artistName: artistName,
                        imageUrl: coverUrl,
                        rarityTier: rarityTier,
                        backgroundColor: bgColor,
                        borderColor: borderColor,
                        isWinner: isWinner,
                        craftNumber: craftNumber
                    )
                }
                
                // Find winner BEFORE shuffling
                if let winner = self.drops.first(where: { $0.isWinner }) {
                    self.winnerDrop = winner
                } else if let dropPayload = result.dropPayload,
                          let trackIdValue = dropPayload["track_id"]?.value {
                    let trackId = String(describing: trackIdValue)
                    self.winnerDrop = self.drops.first(where: { $0.id == trackId })
                }
                
                // If still no winner found (fallback), take the last one or random
                if self.winnerDrop == nil, !self.drops.isEmpty {
                    print("⚠️ No winner marked, selecting random drop as winner")
                    self.winnerDrop = self.drops.randomElement()
                }
                
                // Store collected track ID for navigation
                if let winner = self.winnerDrop {
                    self.collectedTrackId = winner.id
                }
                
                // Shuffle the drops array so the winner appears in a random position
                // This adds anticipation to the animation instead of always showing the drop first
                if let winnerId = self.winnerDrop?.id {
                    // Shuffle the array
                    self.drops.shuffle()
                    
                    // Re-find the winner after shuffling to ensure the reference is correct
                    // (The winner object itself is still valid, but we want to make sure)
                    if let shuffledWinner = self.drops.first(where: { $0.id == winnerId }) {
                        self.winnerDrop = shuffledWinner
                        print("🎲 Cards shuffled - winner now at position \(self.drops.firstIndex(where: { $0.id == winnerId }) ?? -1)")
                    }
                } else {
                    // If no winner found, still shuffle for variety
                    self.drops.shuffle()
                    print("🎲 Cards shuffled (no winner identified)")
                }
                
                // Prepare Reel (multiply drops)
                self.prepareReel()
                
                // Reset animation tracking
                self.animationCompletedCards.removeAll()
                
                // FIX: Prepare reel data now (while user is looking at grid animation)
                // This prevents micro-stutter when transitioning to spinning state
                self.prepareReel()
                
                // HYPER OPTIMIZATION: Prefetch images before showing grid
                let urls = self.drops.compactMap { $0.imageUrl }.compactMap { URL(string: $0) }
                await ImagePrefetcher.shared.prefetch(urls)
                
                // Mark as loaded to prevent re-opening crate
                self.hasLoadedData = true
                self.loadedCrateId = crateId
                
                // Show Grid immediately (no loading state needed)
                self.state = .grid
                
            } else {
                state = .error("No drops returned from crate.")
            }
            
        } catch {
            print("❌ Error loading crate: \(error)")
            let errorString = String(describing: error)
            let errorMessage = error.localizedDescription
            let fullErrorDescription = "\(errorString) \(errorMessage)".lowercased()
            
            // Note: open_lootbox_v3 no longer raises 'crate_not_ready' exception
            // Instead, it returns a success response with discography_sync_triggered status
            // The polling logic above handles that case
            
            // Check for daily limit error (check error code P0001, message, and description)
            // PostgrestError from Supabase returns code "P0001" for daily_lootbox_limit_reached
            let isDailyLimitError = fullErrorDescription.contains("daily_lootbox_limit_reached") || 
                                    fullErrorDescription.contains("daily lootbox limit reached") ||
                                    fullErrorDescription.contains("upgrade to pro for unlimited opens") ||
                                    fullErrorDescription.contains("p0001") ||
                                    errorString.contains("P0001")
            
            if isDailyLimitError {
                print("✅ Daily lootbox limit error detected - forcing paywall presentation")
                // Force present paywall (bypasses Superwall rules)
                // This is necessary because the backend already confirmed user doesn't have pro
                // Use "campaign_trigger" placement as configured in Superwall dashboard
                await MainActor.run {
                    SuperwallManager.shared.forcePresentPaywall(placement: "campaign_trigger") {
                        // Paywall dismissed - dismiss the view to go back to home
                        Task { @MainActor in
                            self.shouldDismiss = true
                        }
                    }
                }
                // Return early to prevent showing error state
                return
            } else if errorString.contains("crate_already_opened") {
                state = .error("This crate has already been opened.")
            } else if errorString.contains("purchase_not_found") {
                // This could mean:
                // 1. The purchase doesn't exist or belongs to a different user
                // 2. OR the crate doesn't have drop_configuration yet (new artist)
                // Note: The server-side function will trigger discography sync automatically
                // if it detects crate_not_ready, but purchase_not_found is a different error.
                print("⚠️ Purchase not found. This may indicate a different issue.")
                guard let userId = currentUserId else {
                    state = .error("User not authenticated")
                    return
                }
                
                // For purchase_not_found, we don't trigger discography sync
                // as this is likely a different issue (wrong user, invalid purchase, etc.)
                state = .error("Purchase not found or does not belong to your account.")
            } else {
                state = .error(error.localizedDescription)
            }
        }
    }
    
    func startSpin() {
        guard state == .grid else { return }
        
        // Note: prepareReel() is now called in loadData() to prevent JIT lag
        // The reel data is already prepared and ready in memory
        
        isSpinning = true
        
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
        
        withAnimation {
            state = .result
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
            case .result:
                ResultView(
                    viewModel: viewModel,
                    onDismiss: {
                        dismiss()
                    },
                    parentDismiss: {
                        dismiss()
                    }
                )
            case .error(let message):
                ErrorView(message: message, onDismiss: {
                    dismiss()
                })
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
                onSizeChange: { width in
                    viewModel.updateScreenWidth(width)
                }
            )
            .frame(height: 300)
            
            Spacer()
            
            // Stop Button - Extracted to prevent recalculation
            // Disable button during landing phase
            StopButton(action: { viewModel.stopSpin() })
                .disabled(viewModel.isLanding)
                .opacity(viewModel.isLanding ? 0.5 : 1.0)
        }
    }
}

// Extract the moving part to its own View struct.
// This ensures that when 'offset' changes, only this struct is evaluated,
// not the parent container.
struct ReelStrip: View {
    let drops: [CrateDropUI]
    let offset: CGFloat
    var onSizeChange: ((CGFloat) -> Void)? = nil
    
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
            
            // Yellow indicator overlay - centered horizontally, overlapping cards
            VStack {
                Rectangle()
                    .fill(Color.yellow)
                    .frame(width: 4, height: 240)
                    .shadow(color: .black.opacity(0.5), radius: 2)
            }
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false) // Allow touches to pass through to cards
        }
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
                .font(.system(size: 18, weight: .bold))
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

struct ResultView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    let onDismiss: () -> Void
    let parentDismiss: () -> Void
    @State private var scale: CGFloat = 0.5
    @State private var audioPlayer: AVPlayer? // Audio player for background preview playback
    
    var body: some View {
        VStack {
            Spacer()
            
            if let winner = viewModel.winnerDrop {
                CardView(
                    card: winner.toUserCard(),
                    cardWidth: 240,
                    cardHeight: 360,
                    onPress: {},
                    isInteractive: false
                )
                .scaleEffect(scale)
                .onAppear {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                        scale = 1.0
                    }
                    
                    // Start playing preview audio in background
                    if let trackId = viewModel.collectedTrackId {
                        Task {
                            await loadAndPlayPreview(trackId: trackId)
                        }
                    }
                }
                .onDisappear {
                    // Stop audio playback when leaving the collect page
                    stopAudio()
                }
            }
            
            Spacer()
            
            // Navigation to artist discography page
            if let artistName = viewModel.artistName,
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
                        .font(.system(size: 18, weight: .bold))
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
                        .font(.system(size: 18, weight: .bold))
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

