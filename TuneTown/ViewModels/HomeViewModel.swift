import Foundation
import SwiftUI
import Combine

// MARK: - Home View Model
@MainActor
class HomeViewModel: ObservableObject {
    // User Profile
    @Published var userProfile: UserProfile?
    @Published var isLoadingProfile = false
    @Published var avatarUrl: String?
    @Published var auxRating: Int?
    @Published var inGameCurrency: Double?
    @Published var userSubscriptionTier: String?
    @Published var auxRank: String?
    @Published var auxRankTier: Int?
    @Published var auxStars: Int = 0
    @Published var avatarUploading = false
    @Published var hasActiveBoost: Bool = false
    @Published var isPro: Bool = false
    @Published var coinMultiplier: Double = 1.0 // Default to free user multiplier
    @Published var hasPlayedRhythmGame = false
    @Published var hasLoadedRhythmGameStatus = false
    
    // Drops
    @Published var unopenedDrops: [UnopenedDrop] = []
    @Published var openedDrops: [OpenedDrop] = []
    @Published var unopenedCount: Int = 0
    @Published var uniqueOpenedCardCount: Int = 0
    @Published var isLoadingDrops = false
    @Published var isLoadingMore = false
    
    // Crates
    @Published var purchasedCrates: [PurchasedCrate] = []
    @Published var isLoadingCrates = false
    @Published var unboxedCrates: Set<String> = [] // Track unboxed crates to filter them out
    
    // Trade Wall
    @Published var tradeProfileItems: [PlacedItem] = []
    @Published var isTradeProfileLoading = false
    
    // Artist goal: the crate run coins are filling (nil until the first crate is opened)
    @Published var artistGoal: ArtistGoal?
    @Published var isRedeemingGoal = false
    @Published var goalRedeemError: String?
    /// The purchase the last redeemed goal pack was added as, to find it among the packs on Home.
    private(set) var lastRedeemedPurchaseId: Int?

    // Top Artists
    @Published var topArtists: [TopArtist] = []
    @Published var isLoadingTopArtists = false
    
    // Last.fm
    @Published var isLastfmConnected: Bool? = nil
    @Published var isCheckingLastfm = false

    // Listening rewards: plays on Last.fm fill a meter toward a free crate
    @Published var listeningStatus: ListeningStatus?
    @Published var isListeningWorking = false
    @Published var listeningPackToast: [ListeningPackGrant]?
    @Published var listeningErrorMessage: String?
    
    // Tooltips
    @Published var isTooltipDismissed = false
    @Published var isCratesTooltipDismissed = false {
        didSet {
            // Persist crates tooltip dismissal state
            UserDefaults.standard.set(isCratesTooltipDismissed, forKey: "isCratesTooltipDismissed")
        }
    }
    @Published var isHundredCoinsTooltipDismissed = false
    @Published var isAppIconTooltipDismissed = false {
        didSet {
            guard let currentUserId else { return }
            UserDefaults.standard.set(isAppIconTooltipDismissed, forKey: appIconTooltipDismissedKey(for: currentUserId))
        }
    }

    var shouldShowAppIconTooltip: Bool {
        hasLoadedRhythmGameStatus && !hasPlayedRhythmGame && !isAppIconTooltipDismissed
    }
    
    // Modals
    @Published var selectedDrop: Drop? = nil
    @Published var isModalVisible = false
    @Published var isUnopenedModalVisible = false
    @Published var currentUnopenedIndex = 0
    @Published var openingState: OpeningState = .idle
    @Published var isGetSongsModalVisible = false
    @Published var isConfirmModalVisible = false
    @Published var isCoinShopVisible = false
    @Published var shouldReopenShopAfterConfirm = false
    
    // Navigation
    @Published var selectedCrateForDetails: PurchasedCrate? = nil
    @Published var showCrateDetails = false
    
    // Shop
    @Published var searchQuery = ""
    @Published var artistCrates: [ArtistCrate] = []
    @Published var isLoadingArtists = false
    @Published var selectedCrate: ArtistCrate? = nil
    @Published var purchaseQuantity = 1
    @Published var isPurchasing = false
    
    enum OpeningState {
        case idle
        case opening
        case revealed
        case error
    }
    
    private var currentUserId: String?
    private var searchCancellable: AnyCancellable?
    
    init() {
        setupSearchDebounce()
        // Load persisted crates tooltip dismissal state
        isCratesTooltipDismissed = UserDefaults.standard.bool(forKey: "isCratesTooltipDismissed")
    }
    
    func setUserId(_ userId: String?) {
        currentUserId = userId
        if let userId {
            isAppIconTooltipDismissed = UserDefaults.standard.bool(forKey: appIconTooltipDismissedKey(for: userId))
        } else {
            isAppIconTooltipDismissed = false
        }
    }
    
    func loadProfile() async {
        guard let userId = currentUserId else { return }
        
        isLoadingProfile = true
        defer { isLoadingProfile = false }
        
        do {
            let profile = try await ProfileService.shared.fetchUserProfile(userId: userId)
            userProfile = profile
            avatarUrl = profile.avatarUrl
            auxRating = profile.auxRating
            inGameCurrency = profile.inGameCurrency
            userSubscriptionTier = profile.subscriptionTier
            auxRank = profile.auxRank
            auxRankTier = profile.auxRankTier
            auxStars = profile.auxStars
            
            // Check pro and boost status
            isPro = (try? await EntitlementService.shared.hasProAccess()) ?? false
            hasActiveBoost = (try? await EntitlementService.shared.hasActiveBoost()) ?? false
            
            // Calculate coin multiplier based on pro and boost status
            // Must match rhythmRewardMultiplier in the rhythm-game-submit-run edge function,
            // which is what actually pays out: Free 1x, Boost 1.5x, Pro 2x, Pro + Boost 3x.
            if isPro && hasActiveBoost {
                coinMultiplier = 3.0
            } else if isPro {
                coinMultiplier = 2.0
            } else if hasActiveBoost {
                coinMultiplier = 1.5
            } else {
                coinMultiplier = 1.0
            }
        } catch {
            print("Error loading profile: \(error)")
        }
    }
    
    func loadDrops() async {
        guard let userId = currentUserId else { return }
        
        isLoadingDrops = true
        defer { isLoadingDrops = false }
        
        do {
            let unopened = try await DropService.shared.fetchUnopenedDrops(userId: userId)
            let opened = try await DropService.shared.fetchOpenedDrops(userId: userId)
            
            unopenedDrops = unopened
            openedDrops = opened
            unopenedCount = unopened.count
            uniqueOpenedCardCount = Set(opened.map { $0.id }).count
        } catch {
            print("Error loading drops: \(error)")
        }
    }
    
    func loadCrates() async {
        guard let userId = currentUserId else { return }
        
        isLoadingCrates = true
        defer { isLoadingCrates = false }
        
        do {
            let crates = try await CrateService.shared.fetchPurchasedCrates(userId: userId)
            // Filter out unboxed individual crates
            purchasedCrates = crates.filter { crate in
                !unboxedCrates.contains(crate.id)
            }
        } catch {
            print("Error loading crates: \(error)")
        }
    }
    
    func loadTradeWall(wallWidth: CGFloat, wallHeight: CGFloat) async {
        guard let userId = currentUserId else { return }
        
        isTradeProfileLoading = true
        defer { isTradeProfileLoading = false }
        
        do {
            let items = try await TradeWallService.shared.fetchTradeWallLayout(
                userId: userId,
                wallWidth: wallWidth,
                wallHeight: wallHeight
            )
            tradeProfileItems = items
        } catch {
            print("Error loading trade wall: \(error)")
            tradeProfileItems = []
        }
    }
    
    func loadTopArtists() async {
        guard let userId = currentUserId else { return }
        
        isLoadingTopArtists = true
        defer { isLoadingTopArtists = false }
        
        do {
            let artists = try await TopArtistsService.shared.fetchTopArtists(userId: userId)
            topArtists = artists
        } catch {
            print("Error loading top artists: \(error)")
        }
    }

    /// The goal with the wallet counted in: the wallet's coins are what pay for the pack.
    var goalWithWallet: ArtistGoal? {
        artistGoal?.withWallet(inGameCurrency ?? 0)
    }

    /// Gets the goal pack with wallet coins. True when the pack is now the player's.
    func redeemGoalPack() async -> Bool {
        guard !isRedeemingGoal else { return false }
        isRedeemingGoal = true
        goalRedeemError = nil
        defer { isRedeemingGoal = false }

        do {
            let result = try await ArtistGoalService.shared.redeemGoal()
            artistGoal = result.goal
            lastRedeemedPurchaseId = result.goal.purchaseId
            if let coins = result.remainingCoins {
                inGameCurrency = coins
            } else {
                await loadProfile()
            }
            await loadCrates()
            return true
        } catch let refused as ArtistGoalService.RedeemRefused {
            if refused.code == "insufficient_funds" {
                goalRedeemError = "You don't have enough coins for this pack yet."
                await loadProfile()
            } else {
                goalRedeemError = "Couldn't get the pack. Try again."
            }
        } catch {
            print("Error redeeming goal pack: \(error)")
            goalRedeemError = "Couldn't get the pack. Check your connection and try again."
        }
        return false
    }

    /// Gets the goal pack with wallet coins and returns it, ready to open. Nil when it couldn't be
    /// redeemed (`goalRedeemError` says why) or isn't among the loaded packs.
    func redeemGoalPackToOpen() async -> PurchasedCrate? {
        guard await redeemGoalPack(), let purchaseId = lastRedeemedPurchaseId else { return nil }
        return purchasedCrates.first { $0.originalPurchaseId == purchaseId }
    }

    func loadArtistGoal() async {
        do {
            artistGoal = try await ArtistGoalService.shared.fetchGoal()
        } catch {
            print("Error loading artist goal: \(error)")
        }
    }

    func loadRhythmGameStatus() async {
        guard let userId = currentUserId else { return }

        do {
            hasPlayedRhythmGame = try await RhythmGameService.shared.hasPlayedRhythmGame(userId: userId)
        } catch {
            print("Error loading rhythm game status: \(error)")
        }

        hasLoadedRhythmGameStatus = true
    }
    
    /// Counts new Last.fm plays. If they earned crates, reloads the crates and shows a toast.
    func syncListening() async {
        guard ListeningRewards.isEnabled, currentUserId != nil else { return }
        isListeningWorking = true
        defer { isListeningWorking = false }

        do {
            let status = try await LastfmService.shared.sync()
            applyListeningStatus(status)
        } catch {
            print("Error syncing listening: \(error)")
            if listeningStatus == nil {
                listeningStatus = try? await LastfmService.shared.fetchStatus()
            }
        }
    }

    /// Opens Last.fm sign-in and links the account.
    func connectLastfm() async {
        guard ListeningRewards.isEnabled else { return }
        isListeningWorking = true
        defer { isListeningWorking = false }

        do {
            listeningStatus = try await LastfmService.shared.connect()
        } catch LastfmLinkError.cancelled {
            // The player closed the page.
        } catch {
            listeningErrorMessage = (error as? LocalizedError)?.errorDescription ?? "Couldn't link Last.fm. Please try again."
        }
    }

    func applyListeningStatus(_ status: ListeningStatus) {
        listeningStatus = status
        if let grants = status.packsGranted, !grants.isEmpty {
            listeningPackToast = grants
            Task { await loadCrates() }
        }
    }

    func checkLastfmConnection() async {
        guard let userId = currentUserId else { return }
        
        isCheckingLastfm = true
        defer { isCheckingLastfm = false }
        
        do {
            let connected = try await ProfileService.shared.checkLastfmConnection(userId: userId)
            isLastfmConnected = connected
        } catch {
            print("Error checking Last.fm connection: \(error)")
            isLastfmConnected = false
        }
    }
    
    func openDrop(dropId: Int) async {
        guard let userId = currentUserId else { return }
        
        openingState = .opening
        selectedDrop = nil
        isUnopenedModalVisible = false
        
        do {
            let drop = try await DropService.shared.openDrop(dropId: dropId, userId: userId)
            selectedDrop = drop
            openingState = .revealed
            isModalVisible = true
            
            // Refresh drops
            await loadDrops()
        } catch {
            openingState = .error
            print("Error opening drop: \(error)")
        }
    }
    
    func searchArtists(query: String) async {
        guard query.count >= 2 else {
            artistCrates = []
            return
        }
        
        isLoadingArtists = true
        defer { isLoadingArtists = false }
        
        do {
            let results = try await ArtistSearchService.shared.searchArtists(query: query)
            artistCrates = results
        } catch {
            print("Error searching artists: \(error)")
            artistCrates = []
        }
    }
    
    func purchaseCrate(crate: ArtistCrate, quantity: Int) async throws {
        guard currentUserId != nil else {
            throw NSError(domain: "HomeViewModel", code: -1, userInfo: [NSLocalizedDescriptionKey: "User not logged in"])
        }
        
        isPurchasing = true
        defer { isPurchasing = false }
        
        let purchaseResponse = try await CrateService.shared.purchaseCrate(crate: crate, quantity: quantity)
        guard let crateId = purchaseResponse.crateId else {
            throw NSError(domain: "HomeViewModel", code: -1, userInfo: [NSLocalizedDescriptionKey: "Purchase did not return a crate ID"])
        }
        
        // Crates are bought with coins, not money, so this is a plain event with no revenue.
        // Real-money revenue is logged by CoinStoreService when a coin purchase is credited.
        let totalPrice = crate.price * quantity
        EventLogger.log("pack_bought", [
            "crate_id": .number(Double(crateId)),
            "quantity": .number(Double(quantity)),
            "coins": .number(Double(totalPrice)),
        ])
        AppsFlyerService.shared.logEvent("crate_purchased", withValues: [
            "crate_id": crateId,
            "artist_name": crate.artistName,
            "quantity": quantity,
            "total_price": totalPrice
        ])
        
        // Update currency
        if let remainingCurrency = purchaseResponse.remainingCurrency?.value as? Double {
            inGameCurrency = remainingCurrency
        } else if let remainingCurrency = purchaseResponse.remainingCurrency?.value as? Int {
            inGameCurrency = Double(remainingCurrency)
        } else if let remainingCurrencyString = purchaseResponse.remainingCurrency?.value as? String,
                  let remainingCurrency = Double(remainingCurrencyString) {
            inGameCurrency = remainingCurrency
        } else {
            // Fallback: refresh profile
            await loadProfile()
        }
        
        // Refresh crates
        await loadCrates()
    }
    
    // Unboxing is now handled by navigating to CrateDetailsView
    // The CrateDetailsView automatically calls open_lootbox when loaded
    
    
    private func setupSearchDebounce() {
        searchCancellable = $searchQuery
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] query in
                Task { @MainActor in
                    await self?.searchArtists(query: query)
                }
            }
    }
    
    func resetTooltips() {
        if let currency = inGameCurrency {
            if currency > 0.0 {
                isTooltipDismissed = false
            }
            if currency != 100.0 {
                isHundredCoinsTooltipDismissed = false
            }
        }
    }

    private func appIconTooltipDismissedKey(for userId: String) -> String {
        "isAppIconTooltipDismissed.\(userId)"
    }
}
