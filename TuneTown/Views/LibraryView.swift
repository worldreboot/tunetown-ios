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
    @State private var artistLevels: [String: Int] = [:] // Still used for level badge display
    @State private var artistProgressRanks: [String: String] = [:] // progress_rank_key for border color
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
                    // Live Meta: Viral auras and Legacy badges on the grid's cards.
                    .liveStatusStore(.shared)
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
                                    isFromCollectPage: false,
                                    freeDailyDropsRemainingText: nil
                                )
                            ) {
                                ArtistCardView(
                                    artist: artist,
                                    level: artistLevels[artist.artistId],
                                    progressRankKey: artistProgressRanks[artist.artistId],
                                    cardWidth: cardWidth,
                                    onPress: {}
                                )
                                .onAppear {
                                    // Debug logging
                                    if artist.artistName?.lowercased().contains("yeule") == true {
                                        print("[LibraryView] Yeule card appeared - artistId: \(artist.artistId), progressRankKey: \(artistProgressRanks[artist.artistId] ?? "nil")")
                                    }
                                }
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
                    first_pressing:source_data->first_pressing,
                    first_pressing_size:source_data->first_pressing_size,
                    variant:source_data->>variant,
                    variant_label:source_data->>variant_label,
                    variant_track_id:source_data->>variant_track_id,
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
                    droppedAt: response.droppedAt,
                    stamps: response.stamps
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
            
            // Fetch artist progress data (both XP for level badge and progress_rank_key for border)
            let artistIds = sortedArtists.compactMap { $0.artistId }.filter { !$0.isEmpty }
            var levels: [String: Int] = [:]
            var progressRanks: [String: String] = [:]
            
            if !artistIds.isEmpty {
                struct ProgressResponse: Codable {
                    let artistSpotifyId: String
                    let artistXp: Int64
                    let progressRankKey: String?
                    
                    enum CodingKeys: String, CodingKey {
                        case artistSpotifyId = "artist_spotify_id"
                        case artistXp = "artist_xp"
                        case progressRankKey = "progress_rank_key"
                    }
                }
                
                // Build a set of all possible IDs to query (original IDs + resolved Spotify IDs)
                var idsToQuery: Set<String> = Set(artistIds)
                
                // Resolve Deezer IDs to Spotify IDs
                let deezerIds = artistIds.filter { $0.hasPrefix("deezer_") || ($0.allSatisfy { $0.isNumber }) }
                if !deezerIds.isEmpty {
                    struct MappingResponse: Codable {
                        let deezerArtistId: Int64
                        let spotifyArtistId: String
                        
                        enum CodingKeys: String, CodingKey {
                            case deezerArtistId = "deezer_artist_id"
                            case spotifyArtistId = "spotify_artist_id"
                        }
                    }
                    
                    // Extract numeric Deezer IDs
                    let numericDeezerIds = deezerIds.compactMap { id -> Int64? in
                        if id.hasPrefix("deezer_") {
                            return Int64(String(id.dropFirst(7)))
                        } else if id.allSatisfy({ $0.isNumber }), let numId = Int64(id) {
                            return numId
                        }
                        return nil
                    }
                    
                    if !numericDeezerIds.isEmpty {
                        // Convert Int64 to Int for PostgrestFilterValue compatibility
                        let numericDeezerIdsAsInt = numericDeezerIds.compactMap { Int(exactly: $0) }
                        if !numericDeezerIdsAsInt.isEmpty {
                            let mappings: [MappingResponse] = try await SupabaseManager.client
                                .from("deezer_spotify_artist_mapping")
                                .select("deezer_artist_id, spotify_artist_id")
                                .in("deezer_artist_id", values: numericDeezerIdsAsInt)
                                .execute()
                                .value
                            
                            // Add resolved Spotify IDs to the query set
                            mappings.forEach { mapping in
                                idsToQuery.insert(mapping.spotifyArtistId)
                            }
                            
                            // Create bidirectional maps: original ID <-> resolved ID
                            var idMapping: [String: String] = [:] // original -> resolved
                            var reverseIdMapping: [String: String] = [:] // resolved -> original
                            deezerIds.forEach { deezerId in
                                let numericId: Int64? = {
                                    if deezerId.hasPrefix("deezer_") {
                                        return Int64(String(deezerId.dropFirst(7)))
                                    } else if let numId = Int64(deezerId) {
                                        return numId
                                    }
                                    return nil
                                }()
                                
                                if let numId = numericId, let mapping = mappings.first(where: { $0.deezerArtistId == numId }) {
                                    idMapping[deezerId] = mapping.spotifyArtistId
                                    reverseIdMapping[mapping.spotifyArtistId] = deezerId
                                }
                            }
                            
                            // Query progress with all IDs (original + resolved)
                            let progressData: [ProgressResponse] = try await SupabaseManager.client
                                .from("user_artist_progress")
                                .select("artist_spotify_id, artist_xp, progress_rank_key")
                                .eq("user_id", value: user.id)
                                .in("artist_spotify_id", values: Array(idsToQuery))
                                .execute()
                                .value
                            
                            // Map results back to original artist IDs
                            progressData.forEach { data in
                                // Find which original artist ID(s) this progress entry corresponds to
                                var matchingArtistIds: Set<String> = []
                                
                                // Direct match: progress stored with original ID (most common case)
                                if artistIds.contains(data.artistSpotifyId) {
                                    matchingArtistIds.insert(data.artistSpotifyId)
                                }
                                
                                // Reverse lookup: progress stored with resolved Spotify ID, find original
                                if let originalId = reverseIdMapping[data.artistSpotifyId], artistIds.contains(originalId) {
                                    matchingArtistIds.insert(originalId)
                                }
                                
                                // Forward lookup: progress stored with Deezer ID, we have resolved Spotify ID
                                // (this handles edge cases where progress ID format differs)
                                for originalId in artistIds {
                                    if let resolvedId = idMapping[originalId], resolvedId == data.artistSpotifyId {
                                        matchingArtistIds.insert(originalId)
                                    }
                                }
                                
                                // Store progress for all matching original IDs
                                matchingArtistIds.forEach { originalId in
                                    levels[originalId] = getLevelFromXP(Int(data.artistXp))
                                    if let rankKey = data.progressRankKey {
                                        progressRanks[originalId] = rankKey
                                        print("[LibraryView] Mapped progress rank '\(rankKey)' to artist ID '\(originalId)'")
                                    }
                                }
                            }
                            
                            // Debug: Print what we found vs what we expected
                            print("[LibraryView] Found \(progressData.count) progress entries for \(idsToQuery.count) queried IDs")
                            print("[LibraryView] Progress ranks mapped: \(progressRanks)")
                            print("[LibraryView] Artist IDs from collection: \(artistIds.prefix(5))")
                        } else {
                            // Could not convert Int64 to Int, query with original IDs only
                            let progressData: [ProgressResponse] = try await SupabaseManager.client
                                .from("user_artist_progress")
                                .select("artist_spotify_id, artist_xp, progress_rank_key")
                                .eq("user_id", value: user.id)
                                .in("artist_spotify_id", values: artistIds)
                                .execute()
                                .value
                            
                            progressData.forEach { data in
                                // Match by direct ID
                                if artistIds.contains(data.artistSpotifyId) {
                                    levels[data.artistSpotifyId] = getLevelFromXP(Int(data.artistXp))
                                    if let rankKey = data.progressRankKey {
                                        progressRanks[data.artistSpotifyId] = rankKey
                                    }
                                }
                            }
                        }
                    } else {
                        // No Deezer IDs to resolve, query directly
                        let progressData: [ProgressResponse] = try await SupabaseManager.client
                            .from("user_artist_progress")
                            .select("artist_spotify_id, artist_xp, progress_rank_key")
                            .eq("user_id", value: user.id)
                            .in("artist_spotify_id", values: artistIds)
                            .execute()
                            .value
                        
                        progressData.forEach { data in
                            if artistIds.contains(data.artistSpotifyId) {
                                levels[data.artistSpotifyId] = getLevelFromXP(Int(data.artistXp))
                                if let rankKey = data.progressRankKey {
                                    progressRanks[data.artistSpotifyId] = rankKey
                                }
                            }
                        }
                    }
                } else {
                    // No Deezer IDs, query directly
                    let progressData: [ProgressResponse] = try await SupabaseManager.client
                        .from("user_artist_progress")
                        .select("artist_spotify_id, artist_xp, progress_rank_key")
                        .eq("user_id", value: user.id)
                        .in("artist_spotify_id", values: artistIds)
                        .execute()
                        .value
                    
                    progressData.forEach { data in
                        levels[data.artistSpotifyId] = getLevelFromXP(Int(data.artistXp))
                        if let rankKey = data.progressRankKey {
                            progressRanks[data.artistSpotifyId] = rankKey
                        }
                    }
                }
            }
            
            await MainActor.run {
                print("[LibraryView] Updating state with \(progressRanks.count) progress ranks")
                print("[LibraryView] Progress ranks dictionary: \(progressRanks)")
                self.artists = sortedArtists
                self.artistLevels = levels
                self.artistProgressRanks = progressRanks
                print("[LibraryView] State updated. artistProgressRanks now has \(self.artistProgressRanks.count) entries")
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
    // Pressings stamps, selected out of source_data as flat columns (first_pressing, variant...).
    let stamps: CardStamps?
    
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
        stamps = (try? CardStamps(from: decoder))?.nonEmpty
        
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
    let progressRankKey: String? // Use progress rank for border color (matching leaderboard)
    let cardWidth: CGFloat
    let onPress: () -> Void
    
    // Get border color based on progress rank (matching ArtistLeaderboardsView)
    private var borderColor: Color {
        guard let rankKey = progressRankKey else {
            print("[ArtistCardView] No progressRankKey for artist '\(artist.artistName ?? "unknown")' (ID: \(artist.artistId))")
            return Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2)
        }
        
        print("[ArtistCardView] Processing rank '\(rankKey)' for artist '\(artist.artistName ?? "unknown")' (ID: \(artist.artistId))")
        
        // Map rarity tier to border style (matching ArtistLeaderboardsView.getRarityBorderColor)
        // common → bronze (craft3), uncommon → silver (craft2), rare → gold (craft1), epic → epic
        let normalizedKey = rankKey.lowercased()
        let badgeStyle: PremiumBadgeVisual
        
        switch normalizedKey {
        case "epic", "legendary":
            badgeStyle = PremiumBadgeStyles.epic
        case "rare":
            badgeStyle = PremiumBadgeStyles.craft1 // Gold
            print("[ArtistCardView] Mapped 'rare' to craft1 (gold) - border color: \(badgeStyle.borderColor)")
        case "uncommon":
            badgeStyle = PremiumBadgeStyles.craft2 // Silver
        case "common":
            badgeStyle = PremiumBadgeStyles.craft3 // Bronze
        default:
            badgeStyle = PremiumBadgeStyles.craft3 // Default to bronze
            print("[ArtistCardView] Unknown rank '\(rankKey)' defaulting to bronze")
        }
        
        let borderColor = Color(hex: badgeStyle.borderColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2)
        print("[ArtistCardView] Final border color for '\(artist.artistName ?? "unknown")': \(badgeStyle.borderColor)")
        return borderColor
    }
    
    var body: some View {
        VStack(spacing: 8) {
                ZStack {
                    // Artist Image
                    if let imageUrl = artist.artistImageUrl, let url = URL(string: imageUrl) {
                        CachedAsyncImage(url: url) { phase in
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
                                    ArtistLevelBadge(level: level ?? 1, fontSize: 14, progressRankKey: progressRankKey)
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
