import SwiftUI
import Supabase

struct RhythmGameSelectionView: View {
    @State private var drops: [OpenedDrop] = []
    @State private var dropPalettes: [Int: AlbumArtPalettes] = [:] // Store palettes by drop ID
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedDrop: OpenedDrop?
    @State private var showLeaderboard = false
    @State private var showGame = false
    @State private var chartData: RhythmGameService.BeatChartResponse?
    @State private var searchQuery = ""
    /// A song to play for free when the player has no cards yet (free_play flag).
    @State private var freePlaySong: FreePlaySong?
    @State private var isPickingFreePlay = false
    
    // Filtered drops based on search query
    private var filteredDrops: [OpenedDrop] {
        guard !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty else {
            return drops
        }
        
        let query = searchQuery.lowercased()
        return drops.filter { drop in
            drop.trackName.lowercased().contains(query) ||
            drop.artistName.lowercased().contains(query) ||
            (drop.albumName?.lowercased().contains(query) ?? false)
        }
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            } else if let error = errorMessage {
                VStack(spacing: 20) {
                    Text("Error loading drops")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    Button("Retry") {
                        Task {
                            await loadDrops()
                        }
                    }
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(8)
                }
            } else if drops.isEmpty, let song = freePlaySong {
                freePlayOffer(song)
            } else if drops.isEmpty {
                VStack(spacing: 20) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                    Text("No drops available")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text("Open some crates to get songs you can play to earn free crates!")
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
            } else {
                VStack(spacing: 0) {
                    // Search Bar
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                        TextField(
                            "Search songs or artists...",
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
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    
                    // Grid of drops
                    GeometryReader { geometry in
                        let cardWidth = (geometry.size.width - 48) / 2 // 2 columns with padding
                        let cardHeight = cardWidth * 1.6 // Maintain aspect ratio
                        
                        if filteredDrops.isEmpty {
                            VStack(spacing: 20) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 60))
                                    .foregroundColor(.gray)
                                Text("No matches found")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                Text("Try a different search term")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            ScrollView {
                                LazyVGrid(columns: [
                                    GridItem(.flexible(), spacing: 16),
                                    GridItem(.flexible(), spacing: 16)
                                ], spacing: 16) {
                                    ForEach(filteredDrops) { drop in
                                        CardView(
                                            card: convertDropToCard(drop),
                                            cardWidth: cardWidth,
                                            cardHeight: cardHeight,
                                            onPress: {
                                                print("🎮 [RhythmGameSelectionView] Drop tapped: \(drop.trackName) (ID: \(drop.id))")
                                                selectedDrop = drop
                                                EventLogger.log("song_chosen", ["drop_id": .number(Double(drop.id))])
                                                Task {
                                                    await loadChartForDrop(drop)
                                                }
                                            },
                                            isInteractive: true,
                                            // Stop card shimmer/sheen/scroll work while the
                                            // game is presented on top, so the grid doesn't
                                            // re-render every frame underneath the gameplay
                                            animationsPaused: showGame
                                        )
                                    }
                                }
                                .padding(16)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Play Rhythm Game")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task {
                await loadDrops()
            }
        }
        .overlay(
            // Leaderboard slide-in from left
            Group {
                if showLeaderboard, let drop = selectedDrop, let chart = chartData {
                    LeaderboardSlideInView(
                        drop: drop,
                        chartData: chart,
                        onClose: {
                            withAnimation {
                                showLeaderboard = false
                                selectedDrop = nil
                                chartData = nil
                            }
                        },
                        onPlay: {
                            // The native rhythm renderer is portrait-only.
                            AppDelegate.setOrientationLock(.portrait)
                            showLeaderboard = false
                            showGame = true
                        }
                    )
                    .transition(.move(edge: .leading))
                    .zIndex(1000)
                }
            }
        )
        .fullScreenCover(isPresented: $showGame) {
            if let drop = selectedDrop {
                NavigationView {
                    RhythmGameView(drop: drop, preloadedChart: chartData)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Close") {
                                    showGame = false
                                }
                                .foregroundColor(.white)
                            }
                        }
                }
            } else if let song = freePlaySong {
                NavigationView {
                    RhythmGameView(freePlay: song)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Close") {
                                    showGame = false
                                }
                                .foregroundColor(.white)
                            }
                        }
                }
            }
        }
    }

    /// Shown instead of the empty list when the player has no cards: one song to play now.
    private func freePlayOffer(_ song: FreePlaySong) -> some View {
        VStack(spacing: 18) {
            Text("PLAY A SONG")
                .font(.caption.weight(.heavy))
                .tracking(1.5)
                .foregroundColor(.white.opacity(0.6))

            AsyncImage(url: song.coverUrl.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                ZStack {
                    Color.white.opacity(0.08)
                    Image(systemName: "music.note")
                        .font(.system(size: 48))
                        .foregroundColor(.gray)
                }
            }
            .frame(width: 200, height: 200)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.5), radius: 16, y: 8)

            VStack(spacing: 4) {
                Text(song.title)
                    .font(.title3.bold())
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text(song.artistName)
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            .padding(.horizontal, 24)

            Text("You don't have any cards yet, so here's a song to play. Playing it earns coins.")
                .font(.caption)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Button {
                selectedDrop = nil
                chartData = nil
                EventLogger.log("song_chosen", [
                    "mode": .string("free_play"),
                    "track_id": .string(song.trackId),
                    "by_goal_artist": .bool(song.byGoalArtist)
                ])
                // The native rhythm renderer is portrait-only.
                AppDelegate.setOrientationLock(.portrait)
                showGame = true
            } label: {
                Text("PLAY")
                    .font(.headline.weight(.heavy))
                    .tracking(1)
                    .foregroundColor(.white)
                    .frame(maxWidth: 240)
                    .padding(.vertical, 14)
                    .background(
                        Capsule().fill(LinearGradient(
                            colors: [Color(red: 1.0, green: 0.36, blue: 0.62), Color(red: 0.56, green: 0.32, blue: 1.0)],
                            startPoint: .leading,
                            endPoint: .trailing
                        ))
                    )
            }

            Button {
                Task { await pickAnotherFreePlaySong() }
            } label: {
                Text(isPickingFreePlay ? "Picking..." : "Pick another song")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white.opacity(0.7))
            }
            .disabled(isPickingFreePlay)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pickAnotherFreePlaySong() async {
        isPickingFreePlay = true
        let song = await RhythmGameService.shared.pickFreePlaySong()
        if let song { freePlaySong = song }
        isPickingFreePlay = false
    }
    
    private func loadDrops() async {
        isLoading = true
        errorMessage = nil
        
        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else {
                errorMessage = "User not authenticated"
                isLoading = false
                return
            }
            
            // Fetch drops with album_art_palettes join, just like LibraryView
            let response: [DropResponse] = try await SupabaseManager.client
                .from("user_drops")
                .select("""
                    id,
                    spotify_track_id,
                    track_name,
                    artist_name,
                    album_name,
                    image_url,
                    spotify_popularity,
                    rarity_tier,
                    craft_number,
                    source_data,
                    dropped_at,
                    user_id,
                    palette_album_spotify_id,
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
            
            // Convert response to OpenedDrop and store palettes separately
            var fetchedDrops: [OpenedDrop] = []
            var palettesMap: [Int: AlbumArtPalettes] = [:]
            
            for responseItem in response {
                // Prioritize direct columns, fallback to relation
                let palettes: AlbumArtPalettes?
                if let bgColor = responseItem.backgroundColor, let borderCol = responseItem.borderColor {
                    // Use direct columns if available
                    palettes = AlbumArtPalettes(
                        backgroundColor: bgColor,
                        borderColor: borderCol
                    )
                } else if let palettesArray = responseItem.albumArtPalettes, !palettesArray.isEmpty {
                    // Fallback to relation
                    palettes = palettesArray.first
                } else {
                    palettes = nil
                }
                
                // Store palettes in map
                if let palettes = palettes {
                    palettesMap[responseItem.id] = palettes
                }
                
                // Create OpenedDrop
                let drop = OpenedDrop(
                    id: responseItem.id,
                    userId: responseItem.userId,
                    spotifyTrackId: responseItem.spotifyTrackId,
                    trackName: responseItem.trackName,
                    artistName: responseItem.artistName,
                    albumName: responseItem.albumName,
                    imageUrl: responseItem.imageUrl,
                    spotifyPopularity: responseItem.spotifyPopularity,
                    rarityTier: responseItem.rarityTier,
                    craftNumber: responseItem.craftNumber,
                    sourceData: responseItem.sourceData,
                    droppedAt: responseItem.droppedAt,
                    openedAt: nil // Column doesn't exist in database
                )
                fetchedDrops.append(drop)
            }
            
            // No cards yet: offer a song to play anyway (nil when free play is off).
            let song = fetchedDrops.isEmpty ? await RhythmGameService.shared.pickFreePlaySong() : nil
            await MainActor.run {
                drops = fetchedDrops
                dropPalettes = palettesMap
                freePlaySong = song
                isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }
    
    private func loadChartForDrop(_ drop: OpenedDrop) async {
        do {
            let chart = try await RhythmGameService.shared.getBeatChart(dropId: drop.id)
            await MainActor.run {
                chartData = chart
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    showLeaderboard = true
                }
            }
        } catch {
            print("❌ [RhythmGameSelectionView] Error loading chart: \(error)")
            // Still show leaderboard even if chart load fails, using trackId from drop
            await MainActor.run {
                if let trackId = drop.spotifyTrackId {
                    // Create a minimal chart data for leaderboard
                    chartData = RhythmGameService.BeatChartResponse(
                        dropId: drop.id,
                        trackId: trackId,
                        trackTitle: drop.trackName,
                        artistName: drop.artistName,
                        albumTitle: nil,
                        imageUrl: drop.imageUrl,
                        previewUrl: nil,
                        colors: nil,
                        duration: nil,
                        beats: RhythmGameService.BeatChartResponse.Beats(
                            times: [],
                            count: 0,
                            tempo: nil,
                            version: "v1",
                            source: "unknown",
                            refreshedAt: "",
                            wasRefreshed: false,
                            isProcessing: false
                        ),
                        notes: nil,
                        retryAfterMs: nil
                    )
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        showLeaderboard = true
                    }
                }
            }
        }
    }
    
    // MARK: - Helper Functions
    
    private func convertDropToCard(_ drop: OpenedDrop) -> UserCard {
        // Use palettes from the stored map (fetched from database join)
        // Otherwise fall back to extracting from sourceData
        var albumArtPalettes: AlbumArtPalettes? = nil
        
        // First try to use palettes from the map (from database join)
        if let storedPalettes = dropPalettes[drop.id] {
            albumArtPalettes = storedPalettes
        } else if let sourceData = drop.sourceData,
                  let palettesAnyCodable = sourceData["album_art_palettes"],
                  let palettesDict = palettesAnyCodable.value as? [String: Any] {
            // Fallback: extract from sourceData
            albumArtPalettes = AlbumArtPalettes(
                backgroundColor: palettesDict["background_color"] as? String,
                borderColor: palettesDict["border_color"] as? String
            )
        }
        
        return UserCard(
            id: drop.id,
            imageUrl: drop.imageUrl ?? "",
            trackName: drop.trackName,
            artistName: drop.artistName,
            rarityTier: drop.rarityTier,
            craftNumber: drop.craftNumber ?? extractCraftNumber(from: drop.sourceData),
            paletteAlbumSpotifyId: drop.sourceData?["palette_album_spotify_id"]?.value as? String,
            albumArtPalettes: albumArtPalettes,
            droppedAt: drop.droppedAt
        )
    }
    
    private func extractCraftNumber(from sourceData: [String: AnyCodable]?) -> Int? {
        guard let sourceData = sourceData,
              let craftNumber = sourceData["craft_number"]?.value as? Int else {
            return nil
        }
        return craftNumber
    }
}

// MARK: - Response Models
private struct DropResponse: Codable {
    let id: Int
    let userId: String
    let spotifyTrackId: String?
    let trackName: String
    let artistName: String
    let albumName: String?
    let imageUrl: String?
    let spotifyPopularity: Int?
    let rarityTier: String
    let craftNumber: Int?
    let sourceData: [String: AnyCodable]?
    let droppedAt: String
    let paletteAlbumSpotifyId: String?
    let backgroundColor: String?
    let borderColor: String?
    let albumArtPalettes: [AlbumArtPalettes]?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case spotifyTrackId = "spotify_track_id"
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case imageUrl = "image_url"
        case spotifyPopularity = "spotify_popularity"
        case rarityTier = "rarity_tier"
        case craftNumber = "craft_number"
        case sourceData = "source_data"
        case droppedAt = "dropped_at"
        case paletteAlbumSpotifyId = "palette_album_spotify_id"
        case backgroundColor = "background_color"
        case borderColor = "border_color"
        case albumArtPalettes = "album_art_palettes"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = try container.decode(Int.self, forKey: .id)
        userId = try container.decode(String.self, forKey: .userId)
        spotifyTrackId = try container.decodeIfPresent(String.self, forKey: .spotifyTrackId)
        trackName = try container.decode(String.self, forKey: .trackName)
        artistName = try container.decode(String.self, forKey: .artistName)
        albumName = try container.decodeIfPresent(String.self, forKey: .albumName)
        imageUrl = try container.decodeIfPresent(String.self, forKey: .imageUrl)
        spotifyPopularity = try container.decodeIfPresent(Int.self, forKey: .spotifyPopularity)
        rarityTier = try container.decode(String.self, forKey: .rarityTier)
        craftNumber = try container.decodeIfPresent(Int.self, forKey: .craftNumber)
        sourceData = try container.decodeIfPresent([String: AnyCodable].self, forKey: .sourceData)
        droppedAt = try container.decode(String.self, forKey: .droppedAt)
        paletteAlbumSpotifyId = try container.decodeIfPresent(String.self, forKey: .paletteAlbumSpotifyId)
        backgroundColor = try container.decodeIfPresent(String.self, forKey: .backgroundColor)
        borderColor = try container.decodeIfPresent(String.self, forKey: .borderColor)
        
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
