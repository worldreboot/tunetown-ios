import SwiftUI
import Supabase

struct TradeView: View {
    @State private var listings: [TradeListingBundle] = []
    @State private var loading = true
    @State private var userId: String?
    @State private var currentProfile: ProfileStub?
    @State private var visibleListingIds: Set<String> = []
    @State private var isCreateModalVisible = false
    @State private var composeText = ""
    @State private var isPublishing = false
    @State private var inventoryItems: [InventorySelectionItem] = []
    @State private var dropCards: [SimpleDropDetails] = []
    @State private var selectedInventory: [SelectedTradeCard] = []
    @State private var isInventoryModalVisible = false
    @State private var inventoryLoading = false
    @State private var inventorySearch = ""
    @State private var inventoryRarityFilter: String = "all"
    @State private var isMakeOfferModalVisible = false
    @State private var selectedListingForOffer: TradeListingBundle?
    @State private var offerSelectedInventory: [SelectedTradeCard] = []
    @State private var offerCurrency = ""
    @State private var offerMessage = ""
    @State private var selectedListingItemIds: [Int] = []
    @State private var isSubmittingOffer = false
    @State private var inventorySelectorMode: String = "create" // "create" or "offer"
    @State private var userCurrencyBalance: Double = 0.0
    @State private var loadingBalance = false
    @State private var searchQuery = ""
    @State private var isSearchFocused = false
    @State private var scrollOffset: CGFloat = 0
    @State private var rightSlotWidth: CGFloat = 0
    @State private var isPro: Bool = false
    @State private var checkingProStatus: Bool = true
    
    // Alert state management
    @State private var alertMessage: String?
    @State private var alertTitle: String = "Error"
    @State private var showAlert = false
    @State private var showSuccessAlert = false
    @State private var successMessage: String?
    
    private let maxTradeItems = 4
    private let fallbackCardImage = "https://images.unsplash.com/photo-1521737604893-d14cc237f11d?auto=format&fit=crop&w=300&q=80"
    private let fallbackCardBg = "#1A1B2E"
    private let fallbackCardBorder = "#7F6CFF"
    
    private var filteredListings: [TradeListingBundle] {
        guard !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty else {
            return listings
        }
        
        let query = searchQuery.lowercased()
        return listings.filter { listing in
            // Search in username
            if let username = listing.profiles?.username?.lowercased(),
               username.contains(query) {
                return true
            }
            
            // Search in wants description
            if let wantsDescription = listing.wantsDescription?.lowercased(),
               wantsDescription.contains(query) {
                return true
            }
            
            // Search in track names and artist names
            return listing.tradeListingItems.contains { item in
                if let drop = item.drop {
                    let trackName = drop.trackName?.lowercased() ?? ""
                    let artistName = drop.artistName?.lowercased() ?? ""
                    return trackName.contains(query) || artistName.contains(query)
                }
                if let inventory = item.inventoryItem {
                    let itemName = inventory.baseItem.name.lowercased()
                    return itemName.contains(query)
                }
                return false
            }
        }
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header with Search
                headerView
                
                // Listings Feed
                if loading {
                    Spacer()
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                    Spacer()
                } else if filteredListings.isEmpty {
                    Spacer()
                    Text("No active trades found")
                        .font(.system(size: 16))
                        .foregroundColor(.gray)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            ForEach(filteredListings) { listing in
                                SocialTradeCard(
                                    listing: listing,
                                    onPress: {
                                        // Navigate to trade details
                                    },
                                    onTradePress: {
                                        handleMakeOfferPress(listing)
                                    },
                                    onUserPress: {
                                        // Navigate to user profile
                                    },
                                    onRemoveFromMarket: {
                                        handleRemoveFromMarket(listing.id)
                                    },
                                    isLiked: false,
                                    likesCount: 0,
                                    commentsCount: 0,
                                    isVisible: visibleListingIds.contains(listing.id),
                                    currentUserId: userId,
                                    isPro: isPro
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        .padding(.bottom, 100)
                    }
                    .refreshable {
                        await fetchListings()
                    }
                }
            }
            
            // Floating Plus Button - Show for all users (pro check happens on click)
            GeometryReader { geometry in
                let safeAreaBottom = geometry.safeAreaInsets.bottom
                let tabBarHeight: CGFloat = 60
                let buttonOffset = tabBarHeight + safeAreaBottom + 16 // 16px spacing above nav bar
                
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: {
                            handleOpenCreateModal()
                        }) {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            gradient: Gradient(colors: [
                                                Color(red: 1.0, green: 0.43, blue: 0.78),
                                                Color(red: 127/255, green: 108/255, blue: 255/255),
                                                Color(red: 79/255, green: 70/255, blue: 229/255)
                                            ]),
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 56, height: 56)
                                    .shadow(color: Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.4), radius: 8, x: 0, y: 4)
                                
                                Text("+")
                                    .font(.monumentExtended(size: 32))
                                    .fontWeight(.bold)
                                    .foregroundColor(.white)
                            }
                        }
                        .padding(.trailing, 24)
                        .padding(.bottom, buttonOffset)
                    }
                }
            }
        }
        .sheet(isPresented: $isCreateModalVisible) {
            CreateTradeModal(
                isPresented: $isCreateModalVisible,
                composeText: $composeText,
                selectedInventory: $selectedInventory,
                currentProfile: currentProfile,
                onPublish: handlePublish,
                isPublishing: $isPublishing,
                onOpenInventorySelector: {
                    inventorySelectorMode = "create"
                    isCreateModalVisible = false
                    // Ensure inventory is fetched when opening selector
                    if !inventoryLoading {
                        Task {
                            await fetchInventory()
                        }
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        isInventoryModalVisible = true
                    }
                },
                maxTradeItems: maxTradeItems
            )
        }
        .sheet(isPresented: $isInventoryModalVisible) {
            InventorySelectorModal(
                isPresented: $isInventoryModalVisible,
                inventoryItems: $inventoryItems,
                dropCards: $dropCards,
                selectedInventory: inventorySelectorMode == "offer" ? $offerSelectedInventory : $selectedInventory,
                inventorySearch: $inventorySearch,
                inventoryRarityFilter: $inventoryRarityFilter,
                inventoryLoading: $inventoryLoading,
                mode: inventorySelectorMode,
                maxTradeItems: maxTradeItems,
                onClose: {
                    isInventoryModalVisible = false
                    if inventorySelectorMode == "create" {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            isCreateModalVisible = true
                        }
                    } else if inventorySelectorMode == "offer" {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            isMakeOfferModalVisible = true
                        }
                    }
                }
            )
            .onAppear {
                // Debug: Log what data the modal received
                print("📦 [TradeView] InventoryModal opened with \(inventoryItems.count) inventory items and \(dropCards.count) drop cards")
            }
        }
        .sheet(isPresented: Binding(
            get: { isMakeOfferModalVisible && selectedListingForOffer != nil },
            set: { isMakeOfferModalVisible = $0 }
        )) {
            if let listing = selectedListingForOffer {
                MakeOfferModal(
                    isPresented: $isMakeOfferModalVisible,
                    listing: listing,
                    offerSelectedInventory: $offerSelectedInventory,
                    offerCurrency: $offerCurrency,
                    offerMessage: $offerMessage,
                    selectedListingItemIds: $selectedListingItemIds,
                    userCurrencyBalance: $userCurrencyBalance,
                    isSubmittingOffer: $isSubmittingOffer,
                    onOpenInventorySelector: {
                        inventorySelectorMode = "offer"
                        isMakeOfferModalVisible = false
                        // Ensure inventory is fetched when opening selector
                        if !inventoryLoading {
                            Task {
                                await fetchInventory(forOffers: true)
                            }
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            isInventoryModalVisible = true
                        }
                    },
                    onSubmitOffer: handleSubmitOffer,
                    onToggleListingItem: handleToggleListingItem,
                    maxTradeItems: maxTradeItems
                )
            }
        }
        .onAppear {
            Task {
                await fetchUser()
                await fetchUserBalance()
                await fetchListings()
            }
        }
        .alert(alertTitle, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            if let message = alertMessage {
                Text(message)
            }
        }
        .alert("Success", isPresented: $showSuccessAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            if let message = successMessage {
                Text(message)
            }
        }
    }
    
    // MARK: - Header View
    private var headerView: some View {
        VStack(spacing: 0) {
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.black,
                    Color.black.opacity(0.7),
                    Color.black.opacity(0.35),
                    Color.black.opacity(0)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 100)
            .overlay(
                HStack(spacing: 8) {
                    Text("trade")
                        .font(.monumentExtended(size: 32))
                        .foregroundColor(.white)
                        .opacity(isSearchFocused ? 0 : 1)
                        .animation(.easeInOut(duration: 0.25), value: isSearchFocused)
                    
                    Spacer()
                    
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                            .font(.system(size: 16))
                        
                        TextField("search trades", text: $searchQuery)
                            .font(.system(size: 14))
                            .foregroundColor(.white)
                            .onFocus { focused in
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    isSearchFocused = focused
                                }
                            }
                    }
                    .padding(.horizontal, isSearchFocused ? 20 : 16)
                    .padding(.vertical, isSearchFocused ? 12 : 10)
                    .background(Color.white.opacity(isSearchFocused ? 0.18 : 0.12))
                    .cornerRadius(isSearchFocused ? 24 : 30)
                    .frame(maxWidth: isSearchFocused ? .infinity : nil)
                    .animation(.easeInOut(duration: 0.25), value: isSearchFocused)
                    .shadow(color: isSearchFocused ? .black.opacity(0.4) : .clear, radius: 12, x: 0, y: 8)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
            )
        }
    }
    
    // MARK: - Data Fetching
    private func fetchUser() async {
        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else { return }
            await MainActor.run {
                self.userId = user.id.uuidString
            }
            
            // Fetch profile
            let profile: UserProfile = try await SupabaseManager.client
                .from("profiles")
                .select()
                .eq("id", value: user.id)
                .single()
                .execute()
                .value
            
            await MainActor.run {
                self.currentProfile = ProfileStub(
                    username: profile.username,
                    avatarUrl: profile.avatarUrl,
                    fullName: profile.fullName
                )
                self.userCurrencyBalance = profile.inGameCurrency
            }
            
            // Check pro status
            await checkProStatus()
        } catch {
            print("Error fetching user: \(error)")
        }
    }
    
    private func checkProStatus() async {
        do {
            let hasPro = try await EntitlementService.shared.hasProAccess()
            await MainActor.run {
                self.isPro = hasPro
                self.checkingProStatus = false
            }
        } catch {
            print("Error checking pro status: \(error)")
            await MainActor.run {
                self.isPro = false
                self.checkingProStatus = false
            }
        }
    }
    
    private func showProRequiredAlert() {
        // Trigger Superwall paywall instead of showing alert
        SuperwallManager.shared.forcePresentPaywall(placement: "trade_trigger") {
            // After paywall is dismissed, refresh pro status in case user upgraded
            Task {
                await checkProStatus()
            }
        }
    }
    
    private func fetchListings() async {
        guard let userId = userId else { return }
        
        await MainActor.run {
            loading = true
        }
        
        do {
            struct TradeListingResponse: Codable {
                let id: String
                let listerUserId: String
                let wantsDescription: String?
                let createdAt: String?
                let isActive: Bool
                let updatedAt: String?
                let profiles: ProfileStub?
                let tradeListingItems: [ListingItem]
                
                enum CodingKeys: String, CodingKey {
                    case id
                    case listerUserId = "lister_user_id"
                    case wantsDescription = "wants_description"
                    case createdAt = "created_at"
                    case isActive = "is_active"
                    case updatedAt = "updated_at"
                    case profiles
                    case tradeListingItems = "trade_listing_items"
                }
            }
            
            let response: [TradeListingResponse] = try await SupabaseManager.client
                .from("trade_listings")
                .select("""
                    id, lister_user_id, wants_description, created_at, is_active, updated_at,
                    profiles!inner (
                        username, avatar_url, full_name
                    ),
                    trade_listing_items!inner (
                        id, user_drop_id, user_inventory_id,
                        drop:user_drops!left (
                            id, track_name, artist_name, image_url, rarity_tier, palette_album_spotify_id, craft_number,
                            background_color, border_color,
                            album_art_palettes:palette_album_spotify_id (
                                background_color, border_color
                            )
                        ),
                        inventory_item:user_inventory!left (
                            id, metadata,
                            base_item:base_items!inner (
                                name, image_url
                            )
                        )
                    )
                """)
                .eq("is_active", value: true)
                .order("created_at", ascending: false)
                .limit(50)
                .execute()
                .value
            
            let validListings = response
                .filter { listing in
                    listing.tradeListingItems.contains { item in
                        item.drop != nil
                    }
                }
                .map { listing in
                    TradeListingBundle(
                        id: listing.id,
                        listerUserId: listing.listerUserId,
                        wantsDescription: listing.wantsDescription,
                        createdAt: listing.createdAt,
                        isActive: listing.isActive,
                        updatedAt: listing.updatedAt,
                        profiles: listing.profiles,
                        tradeListingItems: listing.tradeListingItems
                    )
                }
            
            await MainActor.run {
                self.listings = validListings
                self.loading = false
            }
        } catch {
            print("Error fetching listings: \(error)")
            await MainActor.run {
                self.loading = false
            }
        }
    }
    
    private func fetchInventory(forOffers: Bool = false) async {
        // Ensure userId is set before fetching
        if userId == nil {
            do {
                let user = try await SupabaseManager.client.auth.session.user
                await MainActor.run {
                    self.userId = user.id.uuidString
                }
            } catch {
                print("Error fetching user ID: \(error)")
                await MainActor.run {
                    inventoryLoading = false
                }
                return
            }
        }
        
        guard let userId = userId else {
            await MainActor.run {
                inventoryLoading = false
            }
            return
        }
        
        await MainActor.run {
            inventoryLoading = true
        }
        
        do {
            // Fetch inventory items with trade_status filter
            struct InventoryResponse: Codable {
                let id: Int
                let metadata: [String: AnyCodable]?
                let tradeStatus: String?
                let baseItem: BaseItem
                
                enum CodingKeys: String, CodingKey {
                    case id
                    case metadata
                    case tradeStatus = "trade_status"
                    case baseItem = "base_item"
                }
            }
            
            var inventoryQuery = SupabaseManager.client
                .from("user_inventory")
                .select("""
                    id,
                    metadata,
                    trade_status,
                    base_item:base_items!inner (
                        name,
                        image_url,
                        category
                    )
                """)
                .eq("user_id", value: userId)
            
            // Filter by trade_status
            if forOffers {
                // Allow items that are available, listed, or already in offers (can be reused)
                inventoryQuery = inventoryQuery.in("trade_status", value: ["available", "listed", "in_offer"])
            } else {
                inventoryQuery = inventoryQuery.eq("trade_status", value: "available")
            }
            
            let inventoryResponse: [InventoryResponse] = try await inventoryQuery
                .order("id", ascending: false)
                .limit(100)
                .execute()
                .value
            
            let allInventoryItems = inventoryResponse.map { response in
                InventorySelectionItem(
                    id: response.id,
                    metadata: response.metadata,
                    baseItem: response.baseItem
                )
            }
            
            // Fetch drops with trade_status filter
            struct DropResponse: Codable {
                let id: Int
                let trackName: String?
                let artistName: String?
                let imageUrl: String?
                let rarityTier: String?
                let craftNumber: Int?
                let backgroundColor: String?
                let borderColor: String?
                let albumArtPalettes: [AlbumArtPalettes]?
                
                enum CodingKeys: String, CodingKey {
                    case id
                    case trackName = "track_name"
                    case artistName = "artist_name"
                    case imageUrl = "image_url"
                    case rarityTier = "rarity_tier"
                    case craftNumber = "craft_number"
                    case backgroundColor = "background_color"
                    case borderColor = "border_color"
                    case albumArtPalettes = "album_art_palettes"
                }
            }
            
            var dropsQuery = SupabaseManager.client
                .from("user_drops")
                .select("""
                    id,
                    track_name,
                    artist_name,
                    image_url,
                    rarity_tier,
                    craft_number,
                    background_color,
                    border_color,
                    album_art_palettes:palette_album_spotify_id (
                        background_color,
                        border_color
                    )
                """)
                .eq("user_id", value: userId)
                .eq("is_opened", value: true)
            
            // Filter by trade_status
            if forOffers {
                // Allow items that are available, listed, or already in offers (can be reused)
                dropsQuery = dropsQuery.in("trade_status", value: ["available", "listed", "in_offer"])
            } else {
                dropsQuery = dropsQuery.eq("trade_status", value: "available")
            }
            
            let dropsResponse: [DropResponse] = try await dropsQuery
                .order("dropped_at", ascending: false)
                .limit(200)
                .execute()
                .value
            
            print("📦 [TradeView] Fetched \(dropsResponse.count) drops for user \(userId)")
            
            let allDropCards = dropsResponse.map { response in
                // Prioritize direct columns, fallback to relation
                let palette: AlbumArtPalettes?
                if let bgColor = response.backgroundColor, let borderCol = response.borderColor {
                    // Use direct columns if available
                    palette = AlbumArtPalettes(
                        backgroundColor: bgColor,
                        borderColor: borderCol
                    )
                } else {
                    // Fallback to relation
                    palette = response.albumArtPalettes?.first
                }
                
                return SimpleDropDetails(
                    id: response.id,
                    trackName: response.trackName,
                    artistName: response.artistName,
                    imageUrl: response.imageUrl,
                    rarityTier: response.rarityTier,
                    craftNumber: response.craftNumber,
                    albumArtPalettes: palette
                )
            }
            
            // Only exclude items from active listings if NOT fetching for offers
            var filteredInventoryItems = allInventoryItems
            var filteredDropCards = allDropCards
            
            if !forOffers {
                // Get all IDs
                let allDropIds = allDropCards.map { $0.id }
                let allInventoryIds = allInventoryItems.map { $0.id }
                
                // Check for drops in active trade listings
                var excludedDropIds: [Int] = []
                if !allDropIds.isEmpty {
                    struct ExistingDropItem: Codable {
                        let userDropId: Int?
                    }
                    
                    let existingDropItems: [ExistingDropItem] = try await SupabaseManager.client
                        .from("trade_listing_items")
                        .select("user_drop_id")
                        .in("user_drop_id", value: allDropIds)
                        .execute()
                        .value
                    
                    excludedDropIds = existingDropItems.compactMap { $0.userDropId }
                }
                
                // Check for inventory items in active trade listings
                var excludedInventoryIds: [Int] = []
                if !allInventoryIds.isEmpty {
                    struct ExistingInventoryItem: Codable {
                        let userInventoryId: Int?
                    }
                    
                    let existingInventoryItems: [ExistingInventoryItem] = try await SupabaseManager.client
                        .from("trade_listing_items")
                        .select("user_inventory_id")
                        .in("user_inventory_id", value: allInventoryIds)
                        .execute()
                        .value
                    
                    excludedInventoryIds = existingInventoryItems.compactMap { $0.userInventoryId }
                }
                
                // Filter out excluded items
                filteredInventoryItems = allInventoryItems.filter { !excludedInventoryIds.contains($0.id) }
                filteredDropCards = allDropCards.filter { !excludedDropIds.contains($0.id) }
            }
            
            await MainActor.run {
                self.inventoryItems = filteredInventoryItems
                self.dropCards = filteredDropCards
                self.inventoryLoading = false
            }
            
            print("📦 [TradeView] Final inventory: \(filteredInventoryItems.count) items, \(filteredDropCards.count) drops")
        } catch {
            print("❌ [TradeView] Error fetching inventory: \(error)")
            print("❌ [TradeView] Error details: \(error.localizedDescription)")
            await MainActor.run {
                self.inventoryLoading = false
                self.showErrorAlert(title: "Error", message: "Failed to load inventory. Please try again.")
            }
        }
    }
    
    private func fetchUserBalance() async {
        guard let userId = userId else { return }
        
        await MainActor.run {
            loadingBalance = true
        }
        
        do {
            let profile: UserProfile = try await SupabaseManager.client
                .from("profiles")
                .select("in_game_currency")
                .eq("id", value: userId)
                .single()
                .execute()
                .value
            
            await MainActor.run {
                self.userCurrencyBalance = profile.inGameCurrency
                self.loadingBalance = false
            }
        } catch {
            print("Error fetching balance: \(error)")
            await MainActor.run {
                self.loadingBalance = false
            }
        }
    }
    
    // MARK: - Actions
    private func handleOpenCreateModal() {
        if isPro {
            isCreateModalVisible = true
            // Always fetch inventory when opening create modal to ensure we have latest data
            if !inventoryLoading {
                Task {
                    await fetchInventory()
                }
            }
        } else {
            // Trigger Superwall paywall for free users
            SuperwallManager.shared.forcePresentPaywall(placement: "trade_trigger") {
                // After paywall is dismissed, refresh pro status in case user upgraded
                Task {
                    await checkProStatus()
                    // If user upgraded, open the modal
                    await MainActor.run {
                        if self.isPro {
                            self.isCreateModalVisible = true
                            if !self.inventoryLoading {
                                Task {
                                    await self.fetchInventory()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    private func handleMakeOfferPress(_ listing: TradeListingBundle) {
        guard listing.listerUserId != userId else {
            showErrorAlert(title: "Cannot Make Offer", message: "You cannot make an offer on your own trade listing.")
            return
        }
        
        guard isPro else {
            // Trigger Superwall paywall for free users
            SuperwallManager.shared.forcePresentPaywall(placement: "trade_trigger") {
                // After paywall is dismissed, refresh pro status in case user upgraded
                Task {
                    await checkProStatus()
                    // If user upgraded, open the make offer modal
                    await MainActor.run {
                        if self.isPro {
                            self.selectedListingForOffer = listing
                            self.selectedListingItemIds = listing.tradeListingItems.map { $0.id }
                            self.isMakeOfferModalVisible = true
                        }
                    }
                }
            }
            return
        }
        
        selectedListingForOffer = listing
        selectedListingItemIds = listing.tradeListingItems.map { $0.id }
        isMakeOfferModalVisible = true
        
        if inventoryItems.isEmpty && !inventoryLoading {
            Task {
                await fetchInventory(forOffers: true)
            }
        }
        
        Task {
            await fetchUserBalance()
        }
    }
    
    private func handleRemoveFromMarket(_ listingId: String) {
        Task {
            do {
                guard let userId = userId else { return }
                
                // Use the RPC function to properly unlist the trade listing
                let result: Bool = try await SupabaseManager.client
                    .rpc("unlist_trade_listing", params: ["listing_id_to_remove": AnyCodable(listingId)])
                    .execute()
                    .value
                
                if result {
                    await MainActor.run {
                        showSuccess(message: "Your trade listing has been removed from the market.")
                    }
                    
                    await fetchListings()
                } else {
                    await MainActor.run {
                        showErrorAlert(title: "Error", message: "Failed to remove listing from market. Please try again.")
                    }
                }
            } catch {
                print("Error removing listing: \(error)")
                await MainActor.run {
                    let errorString = String(describing: error)
                    if errorString.contains("PRO_REQUIRED") {
                        // Trigger Superwall paywall for pro-required errors
                        SuperwallManager.shared.forcePresentPaywall(placement: "trade_trigger") {
                            Task {
                                await checkProStatus()
                            }
                        }
                    } else {
                        let errorMessage = parseErrorMessage(from: error)
                        showErrorAlert(title: "Error", message: errorMessage)
                    }
                }
            }
        }
    }
    
    private func handlePublish() async {
        guard !selectedInventory.isEmpty else {
            await MainActor.run {
                showErrorAlert(title: "No items selected", message: "Please add at least one song to your trade listing.")
            }
            return
        }
        
        guard let userId = userId else {
            await MainActor.run {
                showErrorAlert(title: "Error", message: "User not found. Please try signing in again.")
            }
            return
        }
        
        await MainActor.run {
            isPublishing = true
        }
        
        do {
            let dropIds = selectedInventory
                .filter { $0.type == .drop }
                .compactMap { $0.dropItem?.id }
            
            let inventoryIds = selectedInventory
                .filter { $0.type == .inventory }
                .compactMap { $0.inventoryItem?.id }
            
            // Check for existing drop listings
            if !dropIds.isEmpty {
                struct ExistingDropListing: Codable {
                    let tradeListings: TradeListingInfo
                    
                    enum CodingKeys: String, CodingKey {
                        case tradeListings = "trade_listings"
                    }
                }
                
                struct TradeListingInfo: Codable {
                    let id: String
                    let listerUserId: String
                    let isActive: Bool
                    
                    enum CodingKeys: String, CodingKey {
                        case id
                        case listerUserId = "lister_user_id"
                        case isActive = "is_active"
                    }
                }
                
                let existingDropListings: [ExistingDropListing] = try await SupabaseManager.client
                    .from("trade_listing_items")
                    .select("""
                        trade_listings!inner (
                            id,
                            lister_user_id,
                            is_active
                        )
                    """)
                    .in("user_drop_id", value: dropIds)
                    .eq("trade_listings.lister_user_id", value: userId)
                    .eq("trade_listings.is_active", value: true)
                    .execute()
                    .value
                
                if !existingDropListings.isEmpty {
                    await MainActor.run {
                        isPublishing = false
                        showErrorAlert(
                            title: "Items Already Listed",
                            message: "One or more of your selected drops are already in an active trade listing. Please remove them from your current listing or choose different items."
                        )
                    }
                    return
                }
            }
            
            // Check for existing inventory listings
            if !inventoryIds.isEmpty {
                struct ExistingInventoryListing: Codable {
                    let tradeListings: TradeListingInfo
                    
                    enum CodingKeys: String, CodingKey {
                        case tradeListings = "trade_listings"
                    }
                }
                
                struct TradeListingInfo: Codable {
                    let id: String
                    let listerUserId: String
                    let isActive: Bool
                    
                    enum CodingKeys: String, CodingKey {
                        case id
                        case listerUserId = "lister_user_id"
                        case isActive = "is_active"
                    }
                }
                
                let existingInventoryListings: [ExistingInventoryListing] = try await SupabaseManager.client
                    .from("trade_listing_items")
                    .select("""
                        trade_listings!inner (
                            id,
                            lister_user_id,
                            is_active
                        )
                    """)
                    .in("user_inventory_id", value: inventoryIds)
                    .eq("trade_listings.lister_user_id", value: userId)
                    .eq("trade_listings.is_active", value: true)
                    .execute()
                    .value
                
                if !existingInventoryListings.isEmpty {
                    await MainActor.run {
                        isPublishing = false
                        showErrorAlert(
                            title: "Items Already Listed",
                            message: "One or more of your selected inventory items are already in an active trade listing. Please remove them from your current listing or choose different items."
                        )
                    }
                    return
                }
            }
            
            let trimmed = composeText.trimmingCharacters(in: .whitespaces)
            
            var params: [String: AnyCodable] = [
                "drop_ids_to_list": AnyCodable(dropIds),
                "inventory_ids_to_list": AnyCodable(inventoryIds)
            ]
            if !trimmed.isEmpty {
                params["wants_description_in"] = AnyCodable(trimmed)
            }
            
            let listingId: String = try await SupabaseManager.client
                .rpc("create_trade_listing", params: params)
                .execute()
                .value
            
            await MainActor.run {
                isPublishing = false
                isCreateModalVisible = false
                composeText = ""
                selectedInventory = []
                showSuccess(message: "Your trade listing has been posted.")
            }
            
            await fetchListings()
        } catch {
            print("Error publishing trade: \(error)")
            await MainActor.run {
                isPublishing = false
                let errorString = String(describing: error)
                if errorString.contains("PRO_REQUIRED") {
                    // Trigger Superwall paywall for pro-required errors
                    SuperwallManager.shared.forcePresentPaywall(placement: "trade_trigger") {
                        Task {
                            await checkProStatus()
                        }
                    }
                } else {
                    let errorMessage = parseErrorMessage(from: error)
                    showErrorAlert(title: "Error", message: errorMessage)
                }
            }
        }
    }
    
    private func handleSubmitOffer() async {
        guard !offerSelectedInventory.isEmpty else {
            await MainActor.run {
                showErrorAlert(title: "No items selected", message: "Please add at least one item to your offer.")
            }
            return
        }
        
        guard let userId = userId, let listing = selectedListingForOffer else {
            await MainActor.run {
                showErrorAlert(title: "Error", message: "Unable to submit offer. Please try again.")
            }
            return
        }
        
        guard listing.listerUserId != userId else {
            await MainActor.run {
                showErrorAlert(title: "Cannot Make Offer", message: "You cannot make an offer on your own trade listing.")
            }
            return
        }
        
        await MainActor.run {
            isSubmittingOffer = true
        }
        
        do {
            let proposerDropIds = offerSelectedInventory
                .filter { $0.type == .drop }
                .compactMap { $0.dropItem?.id }
            
            let proposerInventoryIds = offerSelectedInventory
                .filter { $0.type == .inventory }
                .compactMap { $0.inventoryItem?.id }
            
            var receiverDropIds: [Int] = []
            var receiverInventoryIds: [Int] = []
            
            for item in listing.tradeListingItems {
                if selectedListingItemIds.contains(item.id) {
                    if let dropId = item.userDropId {
                        receiverDropIds.append(dropId)
                    }
                    if let inventoryId = item.userInventoryId {
                        receiverInventoryIds.append(inventoryId)
                    }
                }
            }
            
            let currencyAmount = Double(offerCurrency) ?? 0
            
            let offerParams: [String: AnyCodable] = [
                "receiver_user_id_in": AnyCodable(listing.listerUserId),
                "proposer_drop_ids_in": AnyCodable(proposerDropIds),
                "proposer_inventory_ids_in": AnyCodable(proposerInventoryIds),
                "receiver_drop_ids_in": AnyCodable(receiverDropIds),
                "receiver_inventory_ids_in": AnyCodable(receiverInventoryIds),
                "proposer_currency_offered_in": AnyCodable(currencyAmount),
                "receiver_currency_requested_in": AnyCodable(0),
                "source_listing_id_in": AnyCodable(listing.id)
            ]
            
            // Create the trade offer
            let offerId: String = try await SupabaseManager.client
                .rpc("create_trade_offer", params: offerParams)
                .execute()
                .value
            
            // If there's a message, insert it as a separate trade_interaction
            let trimmedMessage = offerMessage.trimmingCharacters(in: .whitespaces)
            if !trimmedMessage.isEmpty {
                do {
                    try await SupabaseManager.client
                        .from("trade_interactions")
                        .insert([
                            "trade_offer_id": AnyCodable(offerId),
                            "actor_user_id": AnyCodable(userId),
                            "action_type": AnyCodable("message"),
                            "message_text": AnyCodable(trimmedMessage)
                        ])
                        .execute()
                } catch {
                    // Log error but don't fail the offer creation if message insertion fails
                    print("Warning: Could not add message to trade offer: \(error)")
                }
            }
            
            await MainActor.run {
                isSubmittingOffer = false
                isMakeOfferModalVisible = false
                offerSelectedInventory = []
                offerCurrency = ""
                offerMessage = ""
                selectedListingItemIds = []
                selectedListingForOffer = nil
                showSuccess(message: "Your offer has been sent.")
            }
            
            await fetchListings()
        } catch {
            print("Error submitting offer: \(error)")
            await MainActor.run {
                isSubmittingOffer = false
                let errorString = String(describing: error)
                if errorString.contains("PRO_REQUIRED") {
                    // Trigger Superwall paywall for pro-required errors
                    SuperwallManager.shared.forcePresentPaywall(placement: "trade_trigger") {
                        Task {
                            await checkProStatus()
                        }
                    }
                } else {
                    let errorMessage = parseOfferErrorMessage(from: error)
                    showErrorAlert(title: "Error", message: errorMessage)
                }
            }
        }
    }
    
    private func handleToggleListingItem(_ itemId: Int) {
        if selectedListingItemIds.contains(itemId) {
            if selectedListingItemIds.count > 1 {
                selectedListingItemIds.removeAll { $0 == itemId }
            } else {
                showErrorAlert(title: "Cannot Remove", message: "You must select at least one item from their listing.")
            }
        } else {
            selectedListingItemIds.append(itemId)
        }
    }
    
    // MARK: - Helper Functions
    private func showErrorAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showAlert = true
    }
    
    private func showSuccess(message: String) {
        successMessage = message
        showSuccessAlert = true
    }
    
    private func parseErrorMessage(from error: Error) -> String {
        let errorString = String(describing: error)
        if errorString.contains("PRO_REQUIRED") {
            return "Trading is a Pro feature. Please upgrade to Pro to create trade listings."
        } else if errorString.contains("INSUFFICIENT_FUNDS") {
            return "You do not have enough coins to make this offer."
        } else if errorString.contains("STATE_ERROR") {
            return "Some items are no longer available for trade."
        } else if errorString.contains("LIMIT_REACHED") {
            return "You have reached your monthly trade limit. Upgrade to Pro for unlimited trades."
        } else if errorString.contains("ACTION_BLOCKED") {
            return "You cannot trade with this user."
        } else {
            return error.localizedDescription.isEmpty ? "Unable to publish. Please try again." : error.localizedDescription
        }
    }
    
    private func parseOfferErrorMessage(from error: Error) -> String {
        let errorString = String(describing: error)
        if errorString.contains("PRO_REQUIRED") {
            return "Trading is a Pro feature. Please upgrade to Pro to make trade offers."
        } else if errorString.contains("INSUFFICIENT_FUNDS") {
            return "You do not have enough coins to make this offer."
        } else if errorString.contains("STATE_ERROR") {
            return "Some items are no longer available for trade."
        } else if errorString.contains("LIMIT_REACHED") {
            return "You have reached your monthly trade limit. Upgrade to Pro for unlimited trades."
        } else if errorString.contains("ACTION_BLOCKED") {
            return "You cannot trade with this user."
        } else {
            return error.localizedDescription.isEmpty ? "Unable to submit offer. Please try again." : error.localizedDescription
        }
    }
}

// MARK: - TextField Focus Extension
extension View {
    func onFocus(_ handler: @escaping (Bool) -> Void) -> some View {
        self.onChange(of: UIResponder.currentFirstResponder != nil) { focused in
            handler(focused)
        }
    }
}

extension UIResponder {
    static var currentFirstResponder: UIResponder? {
        _currentFirstResponder = nil
        UIApplication.shared.sendAction(#selector(findFirstResponder(_:)), to: nil, from: nil, for: nil)
        return _currentFirstResponder
    }
    
    private static weak var _currentFirstResponder: UIResponder?
    
    @objc private func findFirstResponder(_ sender: Any) {
        UIResponder._currentFirstResponder = self
    }
}

#Preview {
    TradeView()
}
