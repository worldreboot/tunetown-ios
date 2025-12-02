import SwiftUI
import Supabase

enum LibraryTab: String, CaseIterable {
    case all = "All"
    case artists = "Artists"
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
    @State private var isLoadingMore = false
    @State private var hasMore = true
    @State private var currentOffset = 0
    private let pageSize = 50
    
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
                    
                    // Search Bar
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                        TextField(
                            activeTab == .all ? "Search songs or artists..." : "Search artists...",
                            text: $searchQuery
                        )
                        .foregroundColor(.white)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        
                        if !searchQuery.isEmpty {
                            Button(action: {
                                searchQuery = ""
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(12)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    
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
                            .onAppear {
                                // Load more when approaching the end (only if not searching)
                                // Check if this card is one of the last 5 in the unfiltered userCards array
                                if debouncedSearchQuery.isEmpty,
                                   hasMore && !isLoadingMore,
                                   let cardIndex = userCards.firstIndex(where: { $0.id == card.id }),
                                   cardIndex >= userCards.count - 5 {
                                    Task {
                                        await loadMoreCards()
                                    }
                                }
                            }
                        }
                        
                        // Loading indicator at the bottom
                        if isLoadingMore {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                                .frame(maxWidth: .infinity)
                                .padding()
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
    
    // MARK: - Data Fetching
    private func fetchData() async {
        await MainActor.run {
            isLoading = true
            currentOffset = 0
            hasMore = true
            userCards = []
        }
        await fetchCards(offset: 0, append: false)
        if activeTab == .artists {
            await fetchArtists()
        }
        await MainActor.run {
            isLoading = false
        }
    }
    
    private func fetchCards(offset: Int = 0, append: Bool = false) async {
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
                .range(from: offset, to: offset + pageSize - 1)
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
                if append {
                    self.userCards.append(contentsOf: cards)
                } else {
                    self.userCards = cards
                }
                
                // Check if there are more cards to load
                self.hasMore = cards.count == pageSize
                self.currentOffset = offset + cards.count
            }
        } catch {
            print("Error fetching cards: \(error)")
            await MainActor.run {
                self.isLoading = false
                self.isLoadingMore = false
            }
        }
    }
    
    private func loadMoreCards() async {
        guard hasMore && !isLoadingMore && debouncedSearchQuery.isEmpty else { return }
        
        await MainActor.run {
            isLoadingMore = true
        }
        
        await fetchCards(offset: currentOffset, append: true)
        
        await MainActor.run {
            isLoadingMore = false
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
        await MainActor.run {
            currentOffset = 0
            hasMore = true
        }
        await fetchCards(offset: 0, append: false)
        if activeTab == .artists {
            await fetchArtists()
        }
        isRefreshing = false
    }
    
    private func refreshArtists() async {
        await fetchArtists()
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

#Preview {
    LibraryView()
}
