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
                            .font(.custom("MonumentExtended-Regular", size: 32))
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
                    ], spacing: wrapperMargin * 2) {
                        ForEach(filteredCards) { card in
                            NavigationLink(destination: CardDetailsView(cardId: card.id)) {
                                CardView(
                                    card: card,
                                    cardWidth: cardWidth,
                                    cardHeight: cardHeight,
                                    onPress: {}
                                )
                            }
                            .padding(wrapperMargin)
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
                    ], spacing: wrapperMargin * 2) {
                        ForEach(filteredArtists) { artist in
                            NavigationLink(
                                destination: ArtistDiscographyView(
                                    artistName: artist.artistName ?? "Unknown Artist",
                                    artistId: artist.artistId,
                                    artistSpotifyId: artist.artistId
                                )
                            ) {
                                ArtistCardView(
                                    artist: artist,
                                    level: artistLevels[artist.artistId],
                                    cardWidth: cardWidth,
                                    onPress: {}
                                )
                            }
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
        ScrollView {
            VStack(spacing: 32) {
                let rarityOrder = ["epic", "rare", "uncommon", "common"]
                ForEach(rarityOrder, id: \.self) { rarity in
                    if let cards = cardsByRarity[rarity], !cards.isEmpty {
                        RaritySectionView(
                            rarity: rarity,
                            cards: cards,
                            cardWidth: cardWidth,
                            cardHeight: cardHeight
                        )
                    }
                }
            }
            .padding(.horizontal, gridPadding)
            .padding(.bottom, 100)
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
                // Handle album_art_palettes - can be array or single object
                let palettes: AlbumArtPalettes?
                if let palettesArray = response.albumArtPalettes, !palettesArray.isEmpty {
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
                    let artistXp: Int
                    
                    enum CodingKeys: String, CodingKey {
                        case artistSpotifyId = "artist_spotify_id"
                        case artistXp = "artist_xp"
                    }
                }
                
                let xpData: [XPResponse] = try await SupabaseManager.client
                    .from("user_artist_progress")
                    .select("artist_spotify_id, artist_xp")
                    .eq("user_id", value: user.id)
                    .in("artist_spotify_id", value: artistIds)
                    .execute()
                    .value
                
                xpData.forEach { xp in
                    levels[xp.artistSpotifyId] = getLevelFromXP(xp.artistXp)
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
        case albumArtPalettes = "album_art_palettes"
        case droppedAt = "dropped_at"
    }
}

// MARK: - Artist Card View
struct ArtistCardView: View {
    let artist: ArtistCollectionSummary
    let level: Int?
    let cardWidth: CGFloat
    let onPress: () -> Void
    
    var body: some View {
        Button(action: onPress) {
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
                    
                    // Level Badge
                    if let level = level {
                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                Text("\(level)")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(6)
                                    .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(Color.black, lineWidth: 2))
                                    .padding(8)
                            }
                        }
                    }
                }
                .frame(width: cardWidth, height: cardWidth)
                .background(Color.white.opacity(0.05))
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2), lineWidth: 1)
                )
                
                Text(artist.artistName ?? "Unknown Artist")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(width: cardWidth)
            }
        }
        .buttonStyle(PlainButtonStyle())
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
                    .font(.custom("MonumentExtended-Regular", size: 20))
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
