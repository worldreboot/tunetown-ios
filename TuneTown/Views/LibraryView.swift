import SwiftUI
import Supabase

enum LibraryTab: String, CaseIterable {
    case all = "All"
    case artists = "Artists"
    case rarities = "Rarities"
}

struct LibraryView: View {
    @State private var activeTab: LibraryTab = .all
    @State private var userCards: [UserCard] = []
    @State private var artists: [ArtistCollectionSummary] = []
    @State private var artistLevels: [String: Int] = [:]
    @State private var isLoading = true
    @State private var isRefreshing = false
    @State private var searchQuery = ""
    @State private var debouncedSearchQuery = ""
    @State private var isSearchActive = false
    @State private var sortByRarity = false
    @State private var firstTradeUserCards: [UserCard] = []
    @State private var isLoadingTradeUserCards = false
    
    // Grid layout constants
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
    
    // Filtered cards based on search
    private var filteredCards: [UserCard] {
        var cards = userCards
        
        // Sort by rarity if enabled
        if sortByRarity {
            let rarityOrder = ["epic", "rare", "uncommon", "common"]
            cards.sort { card1, card2 in
                let rarity1 = normalizeRarity(card1.rarityTier)
                let rarity2 = normalizeRarity(card2.rarityTier)
                let rank1 = rarityOrder.firstIndex(of: rarity1) ?? rarityOrder.count
                let rank2 = rarityOrder.firstIndex(of: rarity2) ?? rarityOrder.count
                return rank1 < rank2
            }
        }
        
        // Filter by search query
        if !debouncedSearchQuery.isEmpty {
            let query = debouncedSearchQuery.lowercased()
            cards = cards.filter { card in
                card.trackName.lowercased().contains(query) ||
                card.artistName.lowercased().contains(query)
            }
        }
        
        return cards
    }
    
    // Filtered artists
    private var filteredArtists: [ArtistCollectionSummary] {
        var filtered = artists
        
        if !debouncedSearchQuery.isEmpty {
            let query = debouncedSearchQuery.lowercased()
            filtered = filtered.filter { artist in
                artist.artistName?.lowercased().contains(query) ?? false
            }
        }
        
        return filtered
    }
    
    // Cards grouped by rarity
    private var cardsByRarity: [String: [UserCard]] {
        var grouped: [String: [UserCard]] = [:]
        let rarityOrder = ["epic", "rare", "uncommon", "common"]
        
        userCards.forEach { card in
            let rarity = normalizeRarity(card.rarityTier)
            if grouped[rarity] == nil {
                grouped[rarity] = []
            }
            grouped[rarity]?.append(card)
        }
        
        // Sort groups by rarity order
        var sorted: [String: [UserCard]] = [:]
        rarityOrder.forEach { rarity in
            if let cards = grouped[rarity] {
                sorted[rarity] = cards
            }
        }
        
        return sorted
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Title
                    HStack {
                        Text("library")
                            .font(.monumentExtended(size: 32))
                            .foregroundColor(.white)
                            .padding(.horizontal, 20)
                            .padding(.top, 10)
                            .padding(.bottom, 20)
                        Spacer()
                    }
                    
                    // Tab Switcher
                    HStack(spacing: 0) {
                        ForEach(LibraryTab.allCases, id: \.self) { tab in
                            Button(action: {
                                withAnimation {
                                    activeTab = tab
                                }
                            }) {
                                Text(tab.rawValue)
                                    .font(.system(size: 16, weight: activeTab == tab ? .semibold : .medium))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        activeTab == tab ?
                                        Color.black
                                            .cornerRadius(21)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 21)
                                                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                            ) : nil
                                    )
                            }
                        }
                    }
                    .padding(4)
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(25)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                    
                    // Content
                    if isLoading {
                        Spacer()
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                        Spacer()
                    } else {
                        Group {
                            switch activeTab {
                            case .all:
                                allCardsView
                            case .artists:
                                artistsView
                            case .rarities:
                                raritiesView
                            }
                        }
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .onAppear {
            Task {
                await fetchData()
            }
        }
        .onChange(of: activeTab) { newTab in
            Task {
                if newTab == .artists && artists.isEmpty {
                    await fetchArtists()
                }
            }
        }
        .onChange(of: searchQuery) { newValue in
            // Debounce search
            Task {
                try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                await MainActor.run {
                    debouncedSearchQuery = newValue
                }
            }
        }
    }
    
    // MARK: - All Cards View
    private var allCardsView: some View {
        Group {
            if filteredCards.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "music.note")
                        .font(.system(size: 48))
                        .foregroundColor(.gray)
                    Text(debouncedSearchQuery.isEmpty ? "You don't have any drops yet." : "No songs found for \"\(debouncedSearchQuery)\"")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.gray)
                    if debouncedSearchQuery.isEmpty {
                        Text("Open some drops to start your collection!")
                            .font(.system(size: 14))
                            .foregroundColor(.gray.opacity(0.7))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: wrapperMargin * 2),
                        GridItem(.flexible(), spacing: wrapperMargin * 2)
                    ], spacing: wrapperMargin) {
                        ForEach(filteredCards) { card in
                            let isEpic = normalizeRarity(card.rarityTier) == "epic"
                            ZStack {
                                NavigationLink(destination: CardDetailsView(cardId: card.id)) {
                                    CardView(
                                        card: card,
                                        cardWidth: cardWidth,
                                        cardHeight: cardHeight,
                                        onPress: {},
                                        isInteractive: false
                                    )
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            .padding(wrapperMargin)
                            .padding(isEpic ? 5 : 0) // Minimal padding for epic cards to allow aura expansion
                            .zIndex(isEpic ? 100 : 1) // Forces Epic cards to float above others
                        }
                    }
                    .padding(.horizontal, gridPadding)
                    .padding(.bottom, 100)
                }
                .refreshable {
                    await refreshData()
                }
            }
        }
    }
    
    // MARK: - Artists View
    private var artistsView: some View {
        Group {
            if filteredArtists.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "music.note")
                        .font(.system(size: 48))
                        .foregroundColor(.gray)
                    Text(debouncedSearchQuery.isEmpty ? "No artists collected yet." : "No artists found for \"\(debouncedSearchQuery)\"")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: wrapperMargin * 2),
                        GridItem(.flexible(), spacing: wrapperMargin * 2)
                    ], spacing: wrapperMargin) {
                        ForEach(filteredArtists) { artist in
                            NavigationLink(
                                destination: ArtistDiscographyView(
                                    artistName: artist.artistName ?? "Unknown Artist",
                                    artistId: artist.artistId,
                                    artistSpotifyId: artist.artistId,
                                    trackId: nil,
                                    isFromCollectPage: false
                                )
                            ) {
                                ArtistCardView(
                                    artist: artist,
                                    level: artistLevels[artist.artistId],
                                    cardWidth: cardWidth,
                                    onPress: {}
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            .padding(wrapperMargin)
                        }
                    }
                    .padding(.horizontal, gridPadding)
                    .padding(.bottom, 100)
                }
                .refreshable {
                    await refreshArtists()
                }
            }
        }
    }
    
    // MARK: - Rarities View
    private var raritiesView: some View {
        Group {
            if isLoadingTradeUserCards {
                Spacer()
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                Spacer()
            } else if firstTradeUserCards.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "music.note")
                        .font(.system(size: 48))
                        .foregroundColor(.gray)
                    Text("No cards found from trade listings")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: wrapperMargin * 2),
                        GridItem(.flexible(), spacing: wrapperMargin * 2)
                    ], spacing: wrapperMargin) {
                        ForEach(firstTradeUserCards) { card in
                            let isEpic = normalizeRarity(card.rarityTier) == "epic"
                            ZStack {
                                NavigationLink(destination: CardDetailsView(cardId: card.id)) {
                                    CardView(
                                        card: card,
                                        cardWidth: cardWidth,
                                        cardHeight: cardHeight,
                                        onPress: {}
                                    )
                                }
                            }
                            .padding(wrapperMargin)
                            .padding(isEpic ? 5 : 0) // Minimal padding for epic cards to allow aura expansion
                            .zIndex(isEpic ? 100 : 1) // Forces Epic cards to float above others
                        }
                    }
                    .padding(.horizontal, gridPadding)
                    .padding(.bottom, 100)
                }
                .refreshable {
                    await refreshData()
                }
            }
        }
        .onAppear {
            if firstTradeUserCards.isEmpty {
                Task {
                    await fetchFirstTradeUserCards()
                }
            }
        }
    }
    
    // MARK: - Data Fetching
    private func fetchData() async {
        await MainActor.run {
            isLoading = true
        }
        await fetchCards()
        if activeTab == .artists {
            await fetchArtists()
        }
        await MainActor.run {
            isLoading = false
        }
    }
    
    private func fetchCards() async {
        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else {
                await MainActor.run {
                    isLoading = false
                }
                return
            }
            
            let response: [UserCardResponse] = try await SupabaseManager.client
                .from("user_drops")
                .select("""
                    id,
                    image_url,
                    track_name,
                    artist_name,
                    rarity_tier,
                    craft_number,
                    palette_album_spotify_id,
                    dropped_at,
                    background_color,
                    border_color,
                    album_art_palettes (
                        background_color,
                        border_color
                    )
                """)
                .eq("user_id", value: user.id)
                .eq("is_opened", value: true)
                .order("dropped_at", ascending: false)
                .limit(100)
                .execute()
                .value
            
            let cards = response.map { response in
                // Prioritize direct columns, fallback to relation
                let palettes: AlbumArtPalettes?
                if let bgColor = response.backgroundColor, let borderCol = response.borderColor {
                    // Use direct columns if available
                    palettes = AlbumArtPalettes(
                        backgroundColor: bgColor,
                        borderColor: borderCol
                    )
                } else if let palettesArray = response.albumArtPalettes, !palettesArray.isEmpty {
                    // Fallback to relation
                    palettes = palettesArray.first
                } else {
                    palettes = nil
                }
                
                return UserCard(
                    id: response.id,
                    imageUrl: response.imageUrl,
                    trackName: response.trackName,
                    artistName: response.artistName,
                    rarityTier: normalizeRarity(response.rarityTier),
                    craftNumber: response.craftNumber,
                    paletteAlbumSpotifyId: response.paletteAlbumSpotifyId,
                    albumArtPalettes: palettes,
                    droppedAt: response.droppedAt
                )
            }
            
            await MainActor.run {
                self.userCards = cards
            }
        } catch {
            print("Error fetching cards: \(error)")
            await MainActor.run {
                self.isLoading = false
            }
        }
    }
    
    private func fetchArtists() async {
        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else { return }
            
            let response: [ArtistCollectionSummary] = try await SupabaseManager.client
                .rpc("get_user_artist_collection_summary")
                .execute()
                .value
            
            let sortedArtists = response.sorted { $0.collectedTrackCount > $1.collectedTrackCount }
            
            // Fetch artist levels
            let artistIds = sortedArtists.compactMap { $0.artistId }.filter { !$0.isEmpty }
            var levels: [String: Int] = [:]
            
            if !artistIds.isEmpty {
                struct XPResponse: Codable {
                    let artistSpotifyId: String
                    let artistXp: Int64
                    
                    enum CodingKeys: String, CodingKey {
                        case artistSpotifyId = "artist_spotify_id"
                        case artistXp = "artist_xp"
                    }
                }
                
                let xpData: [XPResponse] = try await SupabaseManager.client
                    .from("user_artist_progress")
                    .select("artist_spotify_id, artist_xp")
                    .eq("user_id", value: user.id)
                    .in("artist_spotify_id", values: artistIds)
                    .execute()
                    .value
                
                xpData.forEach { xp in
                    levels[xp.artistSpotifyId] = getLevelFromXP(Int(xp.artistXp))
                }
            }
            
            await MainActor.run {
                self.artists = sortedArtists
                self.artistLevels = levels
            }
        } catch {
            print("Error fetching artists: \(error)")
        }
    }
    
    private func refreshData() async {
        isRefreshing = true
        await fetchCards()
        if activeTab == .artists {
            await fetchArtists()
        }
        isRefreshing = false
    }
    
    private func refreshArtists() async {
        await fetchArtists()
    }
    
    private func fetchFirstTradeUserCards() async {
        await MainActor.run {
            isLoadingTradeUserCards = true
        }
        
        do {
            // Use the same structure as TradeView - reuse existing models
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
            
            // Fetch the first active trade listing (most recent) - matching TradeView structure exactly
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
                            album_art_palettes:palette_album_spotify_id (
                                background_color, border_color
                            )
                        )
                    )
                """)
                .eq("is_active", value: true)
                .order("created_at", ascending: false)
                .limit(1)
                .execute()
                .value
            
            // Filter to only listings that have drops (like TradeView does)
            let validListings = response.filter { listing in
                listing.tradeListingItems.contains { item in
                    item.drop != nil
                }
            }
            
            guard let firstListing = validListings.first else {
                print("No valid listings with drops found")
                await MainActor.run {
                    isLoadingTradeUserCards = false
                }
                return
            }
            
            print("Found listing with \(firstListing.tradeListingItems.count) items")
            
            // Extract cards (drops) from the first listing - these are what the user is offering in their trade
            var cards: [UserCard] = []
            for item in firstListing.tradeListingItems {
                if let drop = item.drop {
                    cards.append(UserCard(
                        id: drop.id,
                        imageUrl: drop.imageUrl ?? "",
                        trackName: drop.trackName ?? "Unknown Track",
                        artistName: drop.artistName ?? "Unknown Artist",
                        rarityTier: normalizeRarity(drop.rarityTier ?? "common"),
                        craftNumber: drop.craftNumber,
                        paletteAlbumSpotifyId: nil, // DropDetails doesn't have this field
                        albumArtPalettes: drop.albumArtPalettes,
                        droppedAt: nil
                    ))
                }
            }
            
            print("Extracted \(cards.count) cards from listing")
            
            await MainActor.run {
                self.firstTradeUserCards = cards
                self.isLoadingTradeUserCards = false
            }
        } catch {
            print("Error fetching cards from trade listings: \(error)")
            if let error = error as? DecodingError {
                print("Decoding error details: \(error)")
            }
            await MainActor.run {
                isLoadingTradeUserCards = false
            }
        }
    }
    
    // Helper function to calculate level from XP
    private func getLevelFromXP(_ xp: Int) -> Int {
        var level = 1
        var total = 0
        while true {
            let next = Int(floor(Double(level) + 300 * pow(2, Double(level) / 7)))
            total += next
            if Int(floor(Double(total) / 4)) > xp {
                break
            }
            level += 1
        }
        return level
    }
}

// MARK: - Response Models
private struct UserCardResponse: Codable {
    let id: Int
    let imageUrl: String
    let trackName: String
    let artistName: String
    let rarityTier: String
    let craftNumber: Int?
    let paletteAlbumSpotifyId: String?
    let backgroundColor: String?
    let borderColor: String?
    let albumArtPalettes: [AlbumArtPalettes]?
    let droppedAt: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case imageUrl = "image_url"
        case trackName = "track_name"
        case artistName = "artist_name"
        case rarityTier = "rarity_tier"
        case craftNumber = "craft_number"
        case paletteAlbumSpotifyId = "palette_album_spotify_id"
        case backgroundColor = "background_color"
        case borderColor = "border_color"
        case albumArtPalettes = "album_art_palettes"
        case droppedAt = "dropped_at"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = try container.decode(Int.self, forKey: .id)
        imageUrl = try container.decode(String.self, forKey: .imageUrl)
        trackName = try container.decode(String.self, forKey: .trackName)
        artistName = try container.decode(String.self, forKey: .artistName)
        rarityTier = try container.decode(String.self, forKey: .rarityTier)
        craftNumber = try container.decodeIfPresent(Int.self, forKey: .craftNumber)
        paletteAlbumSpotifyId = try container.decodeIfPresent(String.self, forKey: .paletteAlbumSpotifyId)
        backgroundColor = try container.decodeIfPresent(String.self, forKey: .backgroundColor)
        borderColor = try container.decodeIfPresent(String.self, forKey: .borderColor)
        droppedAt = try container.decodeIfPresent(String.self, forKey: .droppedAt)
        
        // Handle album_art_palettes which can be an array, a single object, or null
        if container.contains(.albumArtPalettes) {
            if let palettesArray = try? container.decode([AlbumArtPalettes].self, forKey: .albumArtPalettes) {
                // It's an array
                albumArtPalettes = palettesArray
            } else if let singlePalette = try? container.decode(AlbumArtPalettes.self, forKey: .albumArtPalettes) {
                // It's a single object - wrap it in an array
                albumArtPalettes = [singlePalette]
            } else {
                // It's null or couldn't decode
                albumArtPalettes = nil
            }
        } else {
            albumArtPalettes = nil
        }
    }
}

// MARK: - Artist Card View
struct ArtistCardView: View {
    let artist: ArtistCollectionSummary
    let level: Int?
    let cardWidth: CGFloat
    let onPress: () -> Void
    
    // Get border color based on level (matching badge rarity tiers)
    private var borderColor: Color {
        guard let level = level else {
            return Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2)
        }
        
        let badgeStyle: PremiumBadgeVisual
        if level >= 10 {
            badgeStyle = PremiumBadgeStyles.epic // Epic style for high levels
        } else if level >= 7 {
            badgeStyle = PremiumBadgeStyles.craft1 // Gold
        } else if level >= 4 {
            badgeStyle = PremiumBadgeStyles.craft2 // Silver
        } else {
            badgeStyle = PremiumBadgeStyles.craft3 // Bronze
        }
        
        return Color(hex: badgeStyle.borderColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2)
    }
    
    var body: some View {
        VStack(spacing: 8) {
                ZStack {
                    // Artist Image
                    if let imageUrl = artist.artistImageUrl, let url = URL(string: imageUrl) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .empty:
                                ProgressView()
                            case .success(let image):
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            case .failure:
                                Image(systemName: "music.note")
                                    .font(.system(size: 40))
                                    .foregroundColor(.white.opacity(0.5))
                            @unknown default:
                                EmptyView()
                            }
                        }
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 40))
                            .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                    }
                }
                .frame(width: cardWidth, height: cardWidth)
                .background(Color.white.opacity(0.05))
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(borderColor, lineWidth: 4)
                )
                .overlay(
                    // Level Badge - Bottom Center, protruding downward
                    Group {
                        if let level = level {
                            VStack {
                                Spacer()
                                HStack {
                                    Spacer()
                                    ArtistLevelBadge(level: level, fontSize: 14)
                                    Spacer()
                                }
                            }
                            .offset(y: 12) // Protrude downward, similar to craft badge protruding upward
                        }
                    }
                    .frame(width: cardWidth, height: cardWidth)
                )
                
                Text(artist.artistName ?? "Unknown Artist")
                    .font(.monumentExtended(size: 13))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(width: cardWidth)
                    .padding(.top, 8)
        }
    }
}

// MARK: - Rarity Section View
struct RaritySectionView: View {
    let rarity: String
    let cards: [UserCard]
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    
    private var rarityColor: Color {
        let hex = RarityColors.color(for: rarity)
        return Color(hex: hex) ?? .gray
    }
    
    private var rarityDisplayName: String {
        rarity.capitalized
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Section Header
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(rarityColor)
                    .frame(width: 4, height: 20)
                
                Text(rarityDisplayName)
                    .font(.monumentExtended(size: 20))
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                
                Spacer()
            }
            .padding(.horizontal, 4)
            
            // Cards Grid
            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 4),
                GridItem(.flexible(), spacing: 4)
            ], spacing: 4) {
                ForEach(cards.prefix(2)) { card in
                    NavigationLink(destination: CardDetailsView(cardId: card.id)) {
                        CardView(
                            card: card,
                            cardWidth: cardWidth,
                            cardHeight: cardHeight,
                            onPress: {}
                        )
                    }
                }
            }
        }
    }
}

#Preview {
    LibraryView()
}
