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
    @Published var inGameCurrency: Int?
    @Published var userSubscriptionTier: String?
    @Published var auxRank: String?
    @Published var auxRankTier: Int?
    @Published var auxStars: Int = 0
    @Published var avatarUploading = false
    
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
    @Published var isUnboxing: String? = nil
    @Published var unboxedCrates: Set<String> = []
    
    // Trade Wall
    @Published var tradeProfileItems: [PlacedItem] = []
    @Published var isTradeProfileLoading = false
    
    // Top Artists
    @Published var topArtists: [TopArtist] = []
    @Published var isLoadingTopArtists = false
    
    // Last.fm
    @Published var isLastfmConnected: Bool? = nil
    @Published var isCheckingLastfm = false
    
    // Tooltips
    @Published var isTooltipDismissed = false
    @Published var isCratesTooltipDismissed = false
    @Published var isHundredCoinsTooltipDismissed = false
    
    // Modals
    @Published var selectedDrop: Drop? = nil
    @Published var isModalVisible = false
    @Published var isUnopenedModalVisible = false
    @Published var currentUnopenedIndex = 0
    @Published var openingState: OpeningState = .idle
    @Published var isGetSongsModalVisible = false
    @Published var isConfirmModalVisible = false
    @Published var shouldReopenShopAfterConfirm = false
    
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
    }
    
    func setUserId(_ userId: String?) {
        currentUserId = userId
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
        guard let userId = currentUserId else {
            throw NSError(domain: "HomeViewModel", code: -1, userInfo: [NSLocalizedDescriptionKey: "User not logged in"])
        }
        
        isPurchasing = true
        defer { isPurchasing = false }
        
        // Get or create crate
        let crateResponse = try await CrateService.shared.getOrCreateArtistCrate(
            artistSpotifyId: crate.artistSpotifyId,
            artistName: crate.artistName,
            price: crate.price,
            dropCount: crate.dropCount,
            artistImageUrl: crate.imageUrl
        )
        
        guard crateResponse.success, let crateId = crateResponse.crateId else {
            throw NSError(domain: "HomeViewModel", code: -1, userInfo: [NSLocalizedDescriptionKey: crateResponse.error ?? "Failed to create crate"])
        }
        
        // Purchase crate
        let purchaseResponse = try await CrateService.shared.purchaseArtistCrate(
            crateId: crateId,
            quantity: quantity,
            artistImageUrl: crate.imageUrl
        )
        
        guard purchaseResponse.success else {
            throw NSError(domain: "HomeViewModel", code: -1, userInfo: [NSLocalizedDescriptionKey: purchaseResponse.error ?? "Purchase failed"])
        }
        
        // Update currency
        if let remainingCurrency = purchaseResponse.remainingCurrency?.value as? Int {
            inGameCurrency = remainingCurrency
        } else if let remainingCurrencyString = purchaseResponse.remainingCurrency?.value as? String,
                  let remainingCurrency = Int(remainingCurrencyString) {
            inGameCurrency = remainingCurrency
        } else {
            // Fallback: refresh profile
            await loadProfile()
        }
        
        // Refresh crates
        await loadCrates()
    }
    
    func unboxCrate(purchaseId: Int, crateId: Int, individualCrateId: String?) async throws {
        isUnboxing = individualCrateId ?? "\(purchaseId)"
        defer { isUnboxing = nil }
        
        // Prepare crate drop
        let prepResponse = try await CrateService.shared.prepareCrateDrop(
            purchaseId: purchaseId,
            crateId: crateId
        )
        
        guard prepResponse.success else {
            throw NSError(domain: "HomeViewModel", code: -1, userInfo: [NSLocalizedDescriptionKey: prepResponse.error ?? "Failed to prepare crate"])
        }
        
        // Finalize unbox
        let finalizeResponse = try await CrateService.shared.finalizeCrateUnbox(
            purchaseId: purchaseId,
            crateId: crateId
        )
        
        guard finalizeResponse.success else {
            throw NSError(domain: "HomeViewModel", code: -1, userInfo: [NSLocalizedDescriptionKey: finalizeResponse.error ?? "Failed to finalize unbox"])
        }
        
        // Track unboxed crate
        if let individualCrateId = individualCrateId {
            unboxedCrates.insert(individualCrateId)
        }
        
        // Refresh crates
        await loadCrates()
    }
    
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
            if currency > 0 {
                isTooltipDismissed = false
            }
            if currency != 100 {
                isHundredCoinsTooltipDismissed = false
            }
        }
    }
}

