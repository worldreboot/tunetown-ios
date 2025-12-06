import SwiftUI
import Supabase
import Foundation
import UIKit

struct ArtistDiscographyView: View {
    let artistName: String
    let artistId: String?
    let artistSpotifyId: String?
    let trackId: String? // For highlighting and scrolling to a specific track
    let isFromCollectPage: Bool // Whether accessed from crate collect page
    
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hideTabBar) private var hideTabBar
    @State private var discographyData: DiscographyData?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var groupedRows: [GridRowItem] = []
    @State private var highlightedTrackId: String?
    @State private var scrollToTrackId: String?
    @State private var activeDropTrackId: String? // Track ID currently animating drop
    @State private var pendingDropTrackId: String? // Track ID waiting to start drop animation
    @State private var tabBarHideTimer: Timer? // Timer to continuously ensure tab bar stays hidden
    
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
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
            } else if let errorMessage = errorMessage {
                errorView(message: errorMessage)
            } else if let data = discographyData {
                discographyContentView(data: data)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(isFromCollectPage) // Hide nav bar when from collect page
        .navigationBarBackButtonHidden(!isFromCollectPage) // Hide default back button when showing custom one
        .toolbar {
            if !isFromCollectPage {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "arrow.left")
                            .foregroundColor(.white)
                            .font(.system(size: 20))
                    }
                }
            }
        }
        .onAppear {
            // Hide tab bar immediately when from collect page
            if isFromCollectPage {
                // Ensure tab bar stays hidden - call immediately and periodically to override any other changes
                hideTabBar?(true)
                
                // Set up a timer to continuously ensure tab bar stays hidden
                // This overrides any attempts to show it from other views
                tabBarHideTimer?.invalidate()
                tabBarHideTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                    hideTabBar?(true)
                }
                
            }
        }
        .onDisappear {
                // Stop the timer and restore tab bar when leaving
            if isFromCollectPage {
                tabBarHideTimer?.invalidate()
                tabBarHideTimer = nil
                hideTabBar?(false)
            }
        }
        .overlay(
            // Bottom button - only for collect page
            Group {
                if isFromCollectPage {
                    VStack {
                        Spacer()
                        // Home button for collect page
                        Button(action: {
                            // Restore tab bar first
                            hideTabBar?(false)
                            // Navigate back to home by dismissing both views
                            // First dismiss: ArtistDiscographyView -> CrateDetailsView
                            dismiss()
                            
                            // Then notify CrateDetailsView to hide and dismiss itself
                            // This will take us back to HomeView
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                NotificationCenter.default.post(name: NSNotification.Name("HideCrateDetailsView"), object: nil)
                            }
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "house.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                Text("Home")
                                    .font(.system(size: 18, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: "#7F6CFF")!, Color(hex: "#9B59B6")!, Color(hex: "#E74C3C")!],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .cornerRadius(30)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 40)
                    }
                }
            }
        )
        .task {
            // Hide tab bar immediately when from collect page (before data loads)
            if isFromCollectPage {
                // Hide immediately on main thread
                await MainActor.run {
                    hideTabBar?(true)
                }
                // Also ensure it stays hidden after a brief delay
                try? await Task.sleep(nanoseconds: 50_000_000) // 50ms
                await MainActor.run {
                    hideTabBar?(true)
                }
            }
            
            // Load discography data
            await fetchDiscography()
            // Wait a bit longer for LazyVStack to create initial views
            // Then set scrollToTrackId to trigger scroll and animation
            if let trackId = trackId {
                // Give LazyVStack time to render initial views
                try? await Task.sleep(nanoseconds: 300_000_000) // 300ms
                highlightedTrackId = trackId
                scrollToTrackId = trackId
            }
        }
        .onAppear {
            // Ensure tab bar is hidden when from collect page (double-check on appear)
            if isFromCollectPage {
                hideTabBar?(true)
            }
        }
    }
    
    // MARK: - Helper Views
    
    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Text(message)
                .font(.system(size: 16))
                .foregroundColor(.red)
            Button("Go Back") {
                dismiss()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Color.gray.opacity(0.3))
            .foregroundColor(.white)
            .cornerRadius(8)
        }
    }
    
    private func discographyContentView(data: DiscographyData) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                // Use standard VStack since LazyVGrid inside tracksGridView handles lazy loading
                VStack(spacing: 24) {
                    // Artist Header
                    artistHeaderView(data: data)
                    
                    // Tracks Grid with Album Headers
                    tracksGridView(data: data, scrollProxy: proxy)
                        .padding(.bottom, 100)
                }
            }
            .onChange(of: scrollToTrackId) { newTrackId in
                guard let trackId = newTrackId else { return }
                
                print("🎯 Scroll to track requested: \(trackId)")
                
                // Set pending state immediately
                pendingDropTrackId = trackId
                
                // For LazyVStack, we need to wait for views to be created before scrolling
                // Use a longer delay and retry mechanism
                func attemptScroll(attempt: Int = 1) {
                    let delay = Double(attempt) * 0.3
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        print("🎯 Attempting scroll (attempt \(attempt)): track-\(trackId)")
                        
                        // Try to scroll to the track with animation
                        withAnimation(.easeInOut(duration: 0.6)) {
                            proxy.scrollTo("track-\(trackId)", anchor: .center)
                        }
                        
                        // After scrolling animation completes (~600ms) + delay, trigger drop animation
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + 0.36) {
                            // Start the drop animation
                            print("🎯 Starting drop animation for track: \(trackId)")
                            activeDropTrackId = trackId
                            highlightedTrackId = trackId
                            
                            // Clear pending after animation starts
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                pendingDropTrackId = nil
                            }
                        }
                    }
                }
                
                // First attempt after a short delay
                attemptScroll(attempt: 1)
                
                // Retry with longer delay if first attempt might have failed
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    if scrollToTrackId == trackId {
                        print("🎯 Retrying scroll for track: \(trackId)")
                        attemptScroll(attempt: 2)
                    }
                }
                
                // Clear scroll tracking after animation sequence completes
                DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
                    if scrollToTrackId == trackId {
                        scrollToTrackId = nil
                    }
                }
            }
            .onChange(of: scrollToTrackId) { _ in
                // When scrollToTrackId changes, check if data is ready and trigger scroll
                if let data = discographyData, let trackId = scrollToTrackId {
                    // Check if track exists in the data
                    let trackExists = data.trackList.contains { $0.id == trackId }
                    if trackExists {
                        print("🎯 Discography data ready, ensuring scroll for track: \(trackId)")
                        // Trigger scroll again after data is ready
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            if scrollToTrackId == trackId {
                                pendingDropTrackId = trackId
                            }
                        }
                    }
                }
            }
        }
    }
    
    private func artistHeaderView(data: DiscographyData) -> some View {
        VStack(spacing: 20) { // Increased from 16 to 20 to accommodate badge protrusion
            ZStack {
                // Artist Image
                if let imageUrl = data.artistImageUrl, let url = URL(string: imageUrl) {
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
                                .font(.system(size: 60))
                                .foregroundColor(.white.opacity(0.5))
                        @unknown default:
                            EmptyView()
                        }
                    }
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 60))
                        .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                }
            }
            .frame(width: 120, height: 120)
            .background(Color.white.opacity(0.05))
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(artistBorderColor(level: data.artistLevel), lineWidth: 4)
            )
            .overlay(
                // Level Badge - Bottom Center, protruding downward
                Group {
                    if let level = data.artistLevel {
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
                .frame(width: 120, height: 120)
            )
            
            Text(data.artistDisplayName)
                .font(.monumentExtended(size: 28))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
            
            // Stats and Progress Display
            VStack(spacing: 12) {
                // Track count and progress bar
                if data.totalTrackCount > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "music.note")
                            .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                            .font(.system(size: 16))
                        Text("\(data.ownedCount)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                        Text("/")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.gray.opacity(0.7))
                        Text("\(data.totalTrackCount)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.gray.opacity(0.7))
                    }
                    
                    // Progress bar
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.1))
                                .frame(height: 5)
                            
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color(red: 127/255, green: 108/255, blue: 255/255))
                                .frame(width: geometry.size.width * min(1.0, max(0.0, data.completionPercent / 100.0)), height: 5)
                        }
                    }
                    .frame(height: 5)
                    .frame(width: 70)
                }
                
                // Rank Summary
                if let rankDisplay = data.progressRankDisplay ?? data.progressRankKey?.capitalized {
                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "diamond.fill")
                                .foregroundColor(rankColor(data.progressRankKey))
                                .font(.system(size: 14))
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rankDisplay)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(rankColor(data.progressRankKey))
                                
                                Text("\(formatPercent(data.completionPercent)) collected")
                                    .font(.system(size: 12))
                                    .foregroundColor(.gray.opacity(0.8))
                            }
                        }
                        
                        // Next rank info
                        if let nextRank = data.nextRankDisplay {
                            if let percentRemaining = data.percentUntilNextRank, percentRemaining > 0 {
                                Text("Next: \(nextRank) • \(formatPercent(percentRemaining)) more")
                                    .font(.system(size: 11))
                                    .foregroundColor(.gray.opacity(0.6))
                            } else {
                                Text("Next: \(nextRank) • ready to unlock")
                                    .font(.system(size: 11))
                                    .foregroundColor(.gray.opacity(0.6))
                            }
                        } else if let nextRankMin = data.nextRankMinPercent, data.completionPercent >= nextRankMin {
                            Text("Top rank achieved")
                                .font(.system(size: 11))
                                .foregroundColor(.gray.opacity(0.6))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(18)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(rankColor(data.progressRankKey).opacity(0.3), lineWidth: 1)
                    )
                }
            }
        }
        .padding(.top, 20)
        .padding(.horizontal, 20)
    }
    
    // Get border color based on artist level (matching badge rarity tiers)
    private func artistBorderColor(level: Int?) -> Color {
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
    
    // Group tracks by album for display with headers
    // Uses Dictionary-based grouping to handle edge cases where albums may appear non-consecutively
    private func groupTracksByAlbum(tracks: [TrackData]) -> [GridRowItem] {
        // Group tracks by album name first to handle non-consecutive album appearances
        var albumGroups: [String: (header: AlbumHeader, tracks: [TrackData])] = [:]
        
        for track in tracks {
            let albumName = track.albumName ?? "Unknown Album"
            
            if albumGroups[albumName] == nil {
                albumGroups[albumName] = (
                    header: AlbumHeader(
                        albumName: albumName,
                        albumImageUrl: track.albumImageUrl,
                        releaseDate: track.releaseDate
                    ),
                    tracks: []
                )
            }
            
            albumGroups[albumName]?.tracks.append(track)
        }
        
        // Convert to array of rows, preserving the original track order while grouping by album
        // We iterate through tracks in order and build rows, grouping consecutive albums
        var rows: [GridRowItem] = []
        var currentAlbum: String? = nil
        var processedAlbums: Set<String> = []
        
        for track in tracks {
            let albumName = track.albumName ?? "Unknown Album"
            
            // If this is a new album (or first time seeing it), add header
            if currentAlbum != albumName {
                currentAlbum = albumName
                
                // Only add header if we haven't already processed this album
                if !processedAlbums.contains(albumName) {
                    if let group = albumGroups[albumName] {
                        rows.append(.header(group.header))
                        processedAlbums.insert(albumName)
                    }
                }
            }
            
            // Add the track
            rows.append(.track(track))
        }
        
        return rows
    }
    
    // Process grouped rows into renderable grid sections
    private struct GridSection: Identifiable {
        let id = UUID()
        let header: AlbumHeader?
        let tracks: [TrackData]
    }
    
    private func processRowsIntoSections() -> [GridSection] {
        var sections: [GridSection] = []
        var currentHeader: AlbumHeader? = nil
        var currentTracks: [TrackData] = []
        
        for row in groupedRows {
            switch row {
            case .header(let header):
                // Save previous section
                if !currentTracks.isEmpty || currentHeader != nil {
                    sections.append(GridSection(header: currentHeader, tracks: currentTracks))
                    currentTracks = []
                }
                currentHeader = header
            case .track(let track):
                currentTracks.append(track)
            }
        }
        
        // Add final section
        if !currentTracks.isEmpty || currentHeader != nil {
            sections.append(GridSection(header: currentHeader, tracks: currentTracks))
        }
        
        return sections
    }
    
    @ViewBuilder
    private func tracksGridView(data: DiscographyData, scrollProxy: ScrollViewProxy) -> some View {
        let sections = processRowsIntoSections()
        
        // Define grid columns for 2-column layout
        let columns = [
            GridItem(.flexible(), spacing: wrapperMargin * 2),
            GridItem(.flexible(), spacing: wrapperMargin * 2)
        ]
        
        if sections.isEmpty {
            VStack(spacing: 16) {
                Text("No tracks found")
                    .font(.system(size: 16))
                    .foregroundColor(.gray)
                    .padding(.top, 40)
            }
            .frame(maxWidth: .infinity)
        } else {
            // Use LazyVGrid for true cell-level lazy loading
            LazyVGrid(columns: columns, spacing: wrapperMargin * 2, pinnedViews: []) {
                ForEach(sections) { section in
                    // Use Section for proper lazy loading behavior with headers
                    // Section headers automatically span the full width of the grid
                    Section(header: Group {
                        if let header = section.header {
                            AlbumHeaderView(header: header)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 8)
                                // Add background to header to prevent content bleeding through
                                .background(Color.black)
                        }
                    }) {
                        // Render tracks directly - LazyVGrid handles 2-column layout automatically
                        // Each cell is lazy-loaded individually
                        ForEach(section.tracks) { track in
                            trackCardView(
                                for: track,
                                data: data,
                                isHighlighted: highlightedTrackId == track.id,
                                isDropTarget: activeDropTrackId == track.id || pendingDropTrackId == track.id
                            )
                            // Crucial: Apply the ID to the CELL, not the row
                            .id("track-\(track.id)")
                        }
                    }
                }
            }
            .padding(.horizontal, gridPadding)
        }
    }
    
    // Helper to create track card view
    @ViewBuilder
    private func trackCardView(for track: TrackData, data: DiscographyData, isHighlighted: Bool, isDropTarget: Bool = false) -> some View {
        let isOwned = data.ownedTrackIds.contains(track.id)
        let cardImageUrl = data.ownedDropImageUrls[track.id] ?? track.imageUrl
        let cardId = track.cardId ?? 0
        
        // If this is the drop target, show animated drop wrapper
        // Note: Allow animation even if not marked as owned yet (just collected)
        if isDropTarget && cardId > 0 {
                AnimatedDropTrackCard(
                track: track,
                artistName: data.artistDisplayName,
                cardImageUrl: cardImageUrl,
                craftNumber: data.ownedCraftNumbers[track.id],
                cardWidth: cardWidth,
                cardHeight: cardHeight,
                isActive: activeDropTrackId == track.id,
                isPending: pendingDropTrackId == track.id,
                onDropComplete: {
                    // Clear the drop animation state after completion
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        if activeDropTrackId == track.id {
                            activeDropTrackId = nil
                        }
                    }
                }
            )
            .id("track-\(track.id)")
        } else {
            Group {
                if isOwned && cardId > 0 {
                    // Use lazy loading wrapper to prevent premature CardDetailsView initialization
                    ZStack {
                        TrackCardView(
                            track: track,
                            artistName: data.artistDisplayName,
                            cardImageUrl: cardImageUrl,
                            craftNumber: data.ownedCraftNumbers[track.id],
                            cardWidth: cardWidth,
                            cardHeight: cardHeight,
                            isOwned: true,
                            isHighlighted: isHighlighted
                        )
                        
                        NavigationLink(destination: LazyCardDetailsView(cardId: cardId)) {
                            Color.clear
                        }
                        .opacity(0)
                    }
                    .id("track-\(track.id)")
                } else {
                    // Placeholder for unowned track - also needs ID for scrollTo to work
                    TrackCardView(
                        track: track,
                        artistName: data.artistDisplayName,
                        cardImageUrl: cardImageUrl,
                        craftNumber: nil,
                        cardWidth: cardWidth,
                        cardHeight: cardHeight,
                        isOwned: false,
                        isHighlighted: isHighlighted
                    )
                    .id("track-\(track.id)")
                }
            }
        }
    }
    
    private func fetchDiscography() async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }
        
        guard let user = try? await SupabaseManager.client.auth.session.user else {
                await MainActor.run {
                    errorMessage = "User not authenticated"
                    isLoading = false
                }
                return
            }
            
            var deezerArtistId: String? = nil
            var artistSpotifyIdentifier = artistSpotifyId ?? artistId
            var artistSpotifyIdForUserDrops: String? = nil  // ID from artists table (for querying user_drops)
            var artistSpotifyIdForTracks: String? = nil  // ID from spotify_artists table (for querying tracks)
            var artistDisplayName = artistName
            var artistImageUrl: String? = nil
            var fetchedTracks: [TrackData] = []
            
            // Resolve artist ID - try artistId first, then artistSpotifyId
            let artistIdentifierToUse = artistId ?? artistSpotifyId
            
            if let normalizedArtistId = artistIdentifierToUse {
                let isNumericDeezerId = normalizedArtistId.allSatisfy { $0.isNumber }
                
                if isNumericDeezerId {
                    deezerArtistId = normalizedArtistId
                    
                    // Try to get Spotify ID from mapping table
                    struct MappingRow: Codable {
                        let spotifyArtistId: String?
                        
                        enum CodingKeys: String, CodingKey {
                            case spotifyArtistId = "spotify_artist_id"
                        }
                    }
                    
                    if let deezerIdInt = Int(normalizedArtistId) {
                        let mappingRows: [MappingRow] = (try? await SupabaseManager.client
                            .from("deezer_spotify_artist_mapping")
                            .select("spotify_artist_id")
                            .eq("deezer_artist_id", value: deezerIdInt)
                            .limit(1)
                            .execute()
                            .value) ?? []
                        
                        if let mappedSpotifyId = mappingRows.first?.spotifyArtistId {
                            // Found mapping! Use the real Spotify ID
                            artistSpotifyIdForTracks = mappedSpotifyId
                            artistSpotifyIdForUserDrops = mappedSpotifyId
                            artistSpotifyIdentifier = mappedSpotifyId
                            
                            // Also try to get artist info from spotify_artists
                            struct SpotifyArtistRow: Codable {
                                let spotifyId: String
                                let name: String?
                                let pictureUrl: String?
                                
                                enum CodingKeys: String, CodingKey {
                                    case spotifyId = "spotify_id"
                                    case name
                                    case pictureUrl = "picture_url"
                                }
                            }
                            
                            let spotifyArtistsRows: [SpotifyArtistRow] = (try? await SupabaseManager.client
                                .from("spotify_artists")
                                .select("spotify_id, name, picture_url")
                                .eq("spotify_id", value: mappedSpotifyId)
                                .limit(1)
                                .execute()
                                .value) ?? []
                            
                            if let spotifyArtist = spotifyArtistsRows.first {
                                if let name = spotifyArtist.name {
                                    artistDisplayName = name
                                }
                                artistImageUrl = spotifyArtist.pictureUrl ?? artistImageUrl
                            }
                        }
                    }
                } else {
                    // NEW SYSTEM: Prioritize spotify_artists table (new backend structure)
                    struct SpotifyArtistRow: Codable {
                        let spotifyId: String
                        let name: String?
                        let pictureUrl: String?
                        
                        enum CodingKeys: String, CodingKey {
                            case spotifyId = "spotify_id"
                            case name
                            case pictureUrl = "picture_url"
                        }
                    }
                    
                    do {
                        // First, try to find in spotify_artists (new system)
                        var spotifyArtistsRows: [SpotifyArtistRow] = (try? await SupabaseManager.client
                            .from("spotify_artists")
                            .select("spotify_id, name, picture_url")
                            .eq("spotify_id", value: normalizedArtistId)
                            .limit(1)
                            .execute()
                            .value) ?? []
                        
                        // If not found and we might have a deezer ID, try mapping
                        if spotifyArtistsRows.isEmpty {
                            // Check artists table to get deezer_id for mapping lookup
                            struct ArtistRow: Codable {
                                let spotifyArtistId: String?
                                let deezerId: Int64?
                                
                                enum CodingKeys: String, CodingKey {
                                    case spotifyArtistId = "spotify_artist_id"
                                    case deezerId = "deezer_id"
                                }
                            }
                            
                            let artistRows: [ArtistRow] = (try? await SupabaseManager.client
                                .from("artists")
                                .select("spotify_artist_id, deezer_id")
                                .eq("spotify_artist_id", value: normalizedArtistId)
                                .limit(1)
                                .execute()
                                .value) ?? []
                            
                            if let artistRow = artistRows.first, let deezerId = artistRow.deezerId {
                                deezerArtistId = String(deezerId)
                                
                                // Try to find via deezer mapping
                                struct MappingRow: Codable {
                                    let spotifyArtistId: String?
                                    
                                    enum CodingKeys: String, CodingKey {
                                        case spotifyArtistId = "spotify_artist_id"
                                    }
                                }
                                
                                // Convert Int64 to Int for the query
                                let deezerIdInt = Int(deezerId)
                                let mappingRows: [MappingRow] = (try? await SupabaseManager.client
                                    .from("deezer_spotify_artist_mapping")
                                    .select("spotify_artist_id")
                                    .eq("deezer_artist_id", value: deezerIdInt)
                                    .limit(1)
                                    .execute()
                                    .value) ?? []
                                
                                if let mappedSpotifyId = mappingRows.first?.spotifyArtistId {
                                    spotifyArtistsRows = (try? await SupabaseManager.client
                                        .from("spotify_artists")
                                        .select("spotify_id, name, picture_url")
                                        .eq("spotify_id", value: mappedSpotifyId)
                                        .limit(1)
                                        .execute()
                                        .value) ?? []
                                }
                            }
                        }
                        
                        // Use spotify_artists data if found (new system)
                        if let spotifyArtist = spotifyArtistsRows.first {
                            artistSpotifyIdForTracks = spotifyArtist.spotifyId
                            artistSpotifyIdForUserDrops = spotifyArtist.spotifyId  // Both should be the same now
                            artistSpotifyIdentifier = spotifyArtist.spotifyId
                            if let name = spotifyArtist.name {
                                artistDisplayName = name
                            }
                            artistImageUrl = spotifyArtist.pictureUrl ?? artistImageUrl
                        } else {
                            // Fallback: check artists table (for backward compatibility)
                            struct ArtistRow: Codable {
                                let spotifyArtistId: String?
                                let deezerId: Int64?
                                let name: String?
                                let imageUrl: String?
                                let pictureUrl: String?
                                
                                enum CodingKeys: String, CodingKey {
                                    case spotifyArtistId = "spotify_artist_id"
                                    case deezerId = "deezer_id"
                                    case name
                                    case imageUrl = "image_url"
                                    case pictureUrl = "picture_url"
                                }
                            }
                            
                            let artistRows: [ArtistRow] = (try? await SupabaseManager.client
                                .from("artists")
                                .select("spotify_artist_id, deezer_id, name, image_url, picture_url")
                                .eq("spotify_artist_id", value: normalizedArtistId)
                                .limit(1)
                                .execute()
                                .value) ?? []
                            
                            if let row = artistRows.first {
                                artistSpotifyIdForUserDrops = row.spotifyArtistId
                                artistSpotifyIdForTracks = row.spotifyArtistId  // Fallback to same ID
                                artistSpotifyIdentifier = row.spotifyArtistId ?? artistSpotifyIdentifier
                                if let deezerId = row.deezerId {
                                    deezerArtistId = String(deezerId)
                                }
                                if let name = row.name {
                                    artistDisplayName = name
                                }
                                artistImageUrl = row.pictureUrl ?? row.imageUrl
                            }
                        }
                    } catch {
                        print("Error looking up artist: \(error)")
                    }
                }
                
                // Fetch Spotify tracks (new backend structure)
                // Try to use spotify_artist_tracks if we have a Spotify ID
                // Use artistSpotifyIdForTracks (from spotify_artists) for querying tracks
                if let spotifyId = artistSpotifyIdForTracks ?? artistSpotifyIdentifier {
                    struct SpotifyArtist: Codable {
                        let spotifyId: String
                        let name: String?
                        let pictureUrl: String?
                        
                        enum CodingKeys: String, CodingKey {
                            case spotifyId = "spotify_id"
                            case name
                            case pictureUrl = "picture_url"
                        }
                    }
                    
                    struct SpotifyTrack: Codable {
                        let trackId: String
                        let title: String?
                        let albumTitle: String?
                        let coverUrl: String?
                        let releaseDate: String?
                        let rarity: String?
                        let rarityScore: Double?
                        let backgroundColor: String?
                        let borderColor: String?
                        
                        enum CodingKeys: String, CodingKey {
                            case trackId = "track_id"
                            case title
                            case albumTitle = "album_title"
                            case coverUrl = "cover_url"
                            case releaseDate = "release_date"
                            case rarity
                            case rarityScore = "rarity_score"
                            case backgroundColor = "background_color"
                            case borderColor = "border_color"
                        }
                    }
                    
                    do {
                        // First try to get artist info from spotify_artists
                        let spotifyArtists: [SpotifyArtist] = try await SupabaseManager.client
                            .from("spotify_artists")
                            .select("spotify_id, name, picture_url")
                            .eq("spotify_id", value: spotifyId)
                            .limit(1)
                            .execute()
                            .value
                        
                        if let artist = spotifyArtists.first {
                            if let name = artist.name {
                                artistDisplayName = name
                            }
                            artistImageUrl = artist.pictureUrl ?? artistImageUrl
                        }
                        
                        // Check if discography sync is in progress
                        struct SpotifyArtistSyncStatus: Codable {
                            let syncStatus: String?
                            enum CodingKeys: String, CodingKey {
                                case syncStatus = "sync_status"
                            }
                        }
                        
                        let syncStatus: SpotifyArtistSyncStatus? = try? await SupabaseManager.client
                            .from("spotify_artists")
                            .select("sync_status")
                            .eq("spotify_id", value: spotifyId)
                            .single()
                            .execute()
                            .value
                        
                        // If sync is in progress, wait a bit and retry once
                        if syncStatus?.syncStatus == "syncing" {
                            print("⚠️ Discography sync in progress for artist \(spotifyId), waiting 2 seconds...")
                            try? await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
                        }
                        
                        // Fetch tracks from spotify_artist_tracks
                        var spotifyTracks: [SpotifyTrack] = try await SupabaseManager.client
                            .from("spotify_artist_tracks")
                            .select("track_id, title, album_title, cover_url, release_date, rarity, rarity_score, background_color, border_color")
                            .eq("artist_spotify_id", value: spotifyId)
                            .order("release_date", ascending: true)
                            .order("rarity_score", ascending: false) // Changed to descending - higher scores first
                            .execute()
                            .value
                        
                        // If tracks are empty, check if sync is still in progress
                        if spotifyTracks.isEmpty {
                            let currentSyncStatus: SpotifyArtistSyncStatus? = try? await SupabaseManager.client
                                .from("spotify_artists")
                                .select("sync_status")
                                .eq("spotify_id", value: spotifyId)
                                .single()
                                .execute()
                                .value
                            
                            if currentSyncStatus?.syncStatus == "syncing" {
                                print("⚠️ Spotify tracks empty but sync still in progress, waiting 3 more seconds...")
                                try? await Task.sleep(nanoseconds: 3_000_000_000) // 3 more seconds
                                
                                // Retry once
                                let retryTracks: [SpotifyTrack] = (try? await SupabaseManager.client
                                    .from("spotify_artist_tracks")
                                    .select("track_id, title, album_title, cover_url, release_date, rarity, rarity_score, background_color, border_color")
                                    .eq("artist_spotify_id", value: spotifyId)
                                    .order("release_date", ascending: true)
                                    .order("rarity_score", ascending: false)
                                    .execute()
                                    .value) ?? []
                                
                                if !retryTracks.isEmpty {
                                    spotifyTracks = retryTracks
                                }
                            }
                        }
                        
                        fetchedTracks = spotifyTracks.enumerated().map { index, row in
                            // Use rarity from DB, or derive from rarity_score if available
                            let rarity: String
                            if let dbRarity = row.rarity, !dbRarity.isEmpty {
                                rarity = dbRarity
                            } else if let score = row.rarityScore {
                                // Derive rarity from score (similar to rank-based logic)
                                if score <= 10 {
                                    rarity = "legendary"
                                } else if score <= 25 {
                                    rarity = "epic"
                                } else if score <= 50 {
                                    rarity = "rare"
                                } else {
                                    rarity = "common"
                                }
                            } else {
                                rarity = "common"
                            }
                            
                            let palettes: AlbumArtPalettes? = (row.backgroundColor != nil || row.borderColor != nil) ?
                                AlbumArtPalettes(backgroundColor: row.backgroundColor, borderColor: row.borderColor) : nil
                            
                            return TrackData(
                                id: row.trackId.isEmpty ? "track-\(index)" : row.trackId,
                                name: row.title ?? "Track \(index + 1)",
                                imageUrl: row.coverUrl ?? "",
                                rarityTier: rarity,
                                releaseDate: row.releaseDate,
                                albumArtPalettes: palettes,
                                albumName: row.albumTitle,
                                albumImageUrl: row.coverUrl
                            )
                        }
                    } catch {
                        print("Error fetching Spotify data: \(error)")
                        
                        // Fallback to Deezer if Spotify fails and we have a Deezer ID
                        if let deezerId = deezerArtistId {
                            struct DeezerArtist: Codable {
                                let deezerId: String
                                let name: String?
                                let pictureUrl: String?
                                
                                enum CodingKeys: String, CodingKey {
                                    case deezerId = "deezer_id"
                                    case name
                                    case pictureUrl = "picture_url"
                                }
                            }
                            
                            struct DeezerTrack: Codable {
                                let trackId: String
                                let title: String?
                                let rank: Int?
                                let albumTitle: String?
                                let coverUrl: String?
                                let releaseDate: String?
                                let rarity: String?
                                let backgroundColor: String?
                                let borderColor: String?
                                
                                enum CodingKeys: String, CodingKey {
                                    case trackId = "track_id"
                                    case title
                                    case rank
                                    case albumTitle = "album_title"
                                    case coverUrl = "cover_url"
                                    case releaseDate = "release_date"
                                    case rarity
                                    case backgroundColor = "background_color"
                                    case borderColor = "border_color"
                                }
                            }
                            
                            do {
                                let artists: [DeezerArtist] = try await SupabaseManager.client
                                    .from("deezer_artists")
                                    .select("deezer_id, name, picture_url")
                                    .eq("deezer_id", value: deezerId)
                                    .limit(1)
                                    .execute()
                                    .value
                                
                                if let artist = artists.first {
                                    if let name = artist.name {
                                        artistDisplayName = name
                                    }
                                    artistImageUrl = artist.pictureUrl ?? artistImageUrl
                                    
                                    let deezerTracks: [DeezerTrack] = try await SupabaseManager.client
                                        .from("deezer_artist_tracks")
                                        .select("track_id, title, rank, album_title, cover_url, release_date, rarity, background_color, border_color")
                                        .eq("artist_deezer_id", value: deezerId)
                                        .order("release_date", ascending: true)
                                        .order("rank", ascending: true)
                                        .execute()
                                        .value
                                    
                                    fetchedTracks = deezerTracks.enumerated().map { index, row in
                                        let rarity = row.rarity ?? deriveRarityFromRank(row.rank)
                                        let palettes: AlbumArtPalettes? = (row.backgroundColor != nil || row.borderColor != nil) ?
                                            AlbumArtPalettes(backgroundColor: row.backgroundColor, borderColor: row.borderColor) : nil
                                        
                                        return TrackData(
                                            id: row.trackId.isEmpty ? "track-\(index)" : row.trackId,
                                            name: row.title ?? "Track \(index + 1)",
                                            imageUrl: row.coverUrl ?? "",
                                            rarityTier: rarity,
                                            releaseDate: row.releaseDate,
                                            albumArtPalettes: palettes,
                                            albumName: row.albumTitle,
                                            albumImageUrl: row.coverUrl
                                        )
                                    }
                                }
                            } catch {
                                print("Error fetching Deezer fallback data: \(error)")
                            }
                        }
                    }
                } else if let deezerId = deezerArtistId {
                    // Legacy Deezer fallback (for old crates that only have Deezer IDs)
                    struct DeezerArtist: Codable {
                        let deezerId: String
                        let name: String?
                        let pictureUrl: String?
                        
                        enum CodingKeys: String, CodingKey {
                            case deezerId = "deezer_id"
                            case name
                            case pictureUrl = "picture_url"
                        }
                    }
                    
                    struct DeezerTrack: Codable {
                        let trackId: String
                        let title: String?
                        let rank: Int?
                        let albumTitle: String?
                        let coverUrl: String?
                        let releaseDate: String?
                        let rarity: String?
                        let backgroundColor: String?
                        let borderColor: String?
                        
                        enum CodingKeys: String, CodingKey {
                            case trackId = "track_id"
                            case title
                            case rank
                            case albumTitle = "album_title"
                            case coverUrl = "cover_url"
                            case releaseDate = "release_date"
                            case rarity
                            case backgroundColor = "background_color"
                            case borderColor = "border_color"
                        }
                    }
                    
                    do {
                        let artists: [DeezerArtist] = try await SupabaseManager.client
                            .from("deezer_artists")
                            .select("deezer_id, name, picture_url")
                            .eq("deezer_id", value: deezerId)
                            .limit(1)
                            .execute()
                            .value
                        
                        if let artist = artists.first {
                            if let name = artist.name {
                                artistDisplayName = name
                            }
                            artistImageUrl = artist.pictureUrl ?? artistImageUrl
                            
                            let deezerTracks: [DeezerTrack] = try await SupabaseManager.client
                                .from("deezer_artist_tracks")
                                .select("track_id, title, rank, album_title, cover_url, release_date, rarity, background_color, border_color")
                                .eq("artist_deezer_id", value: deezerId)
                                .order("release_date", ascending: true)
                                .order("rank", ascending: true)
                                .execute()
                                .value
                            
                            fetchedTracks = deezerTracks.enumerated().map { index, row in
                                let rarity = row.rarity ?? deriveRarityFromRank(row.rank)
                                let palettes: AlbumArtPalettes? = (row.backgroundColor != nil || row.borderColor != nil) ?
                                    AlbumArtPalettes(backgroundColor: row.backgroundColor, borderColor: row.borderColor) : nil
                                
                                return TrackData(
                                    id: row.trackId.isEmpty ? "track-\(index)" : row.trackId,
                                    name: row.title ?? "Track \(index + 1)",
                                    imageUrl: row.coverUrl ?? "",
                                    rarityTier: rarity,
                                    releaseDate: row.releaseDate,
                                    albumArtPalettes: palettes,
                                    albumName: row.albumTitle,
                                    albumImageUrl: row.coverUrl
                                )
                            }
                        }
                    } catch {
                        print("Error fetching Deezer data: \(error)")
                    }
                }
            }
            
            // Fallback to cache if no tracks
            if fetchedTracks.isEmpty {
                struct CacheRow: Codable {
                    let artistId: String?
                    let discographyData: [[String: AnyCodable]]?
                    let trackCount: Int?
                    
                    enum CodingKeys: String, CodingKey {
                        case artistId = "artist_id"
                        case discographyData = "discography_data"
                        case trackCount = "track_count"
                    }
                }
                
                let cacheRows: [CacheRow] = (try? await SupabaseManager.client
                    .from("artist_discography_cache")
                    .select("artist_id, discography_data, track_count")
                    .eq("artist_name", value: artistName)
                    .limit(1)
                    .execute()
                    .value) ?? []
                
                let cacheRow = cacheRows.first
                
                if let cache = cacheRow, let tracks = cache.discographyData {
                    artistSpotifyIdentifier = cache.artistId ?? artistSpotifyIdentifier
                    // Parse cached tracks (simplified)
                    // TODO: Full parsing of cached discography data
                }
            }
            
            // Fetch user progress
            var artistLevel: Int? = nil
            var uniqueTrackCount: Int? = nil
            var progressRankKey: String? = nil
            var progressRankDisplay: String? = nil
            var nextRankDisplay: String? = nil
            var nextRankMinPercent: Double? = nil
            var percentUntilNextRank: Double? = nil
            var coreCompletionPercent: Double? = nil
            
            // Use the ID from artists table for user progress (same as user_drops)
            let spotifyIdForProgress = artistSpotifyIdForUserDrops ?? artistSpotifyIdentifier
            
            struct ProgressRow: Codable {
                let artistSpotifyId: String
                let artistXp: Int?
                let collectedCoreTracks: Int?
                let progressRankKey: String?
                let progressRankDisplay: String?
                let nextRankDisplay: String?
                let nextRankMinCompletionPercent: Double?
                let completionPercentUntilNextRank: Double?
                let coreCompletionPercent: Double?
                
                enum CodingKeys: String, CodingKey {
                    case artistSpotifyId = "artist_spotify_id"
                    case artistXp = "artist_xp"
                    case collectedCoreTracks = "collected_core_tracks"
                    case progressRankKey = "progress_rank_key"
                    case progressRankDisplay = "progress_rank_display"
                    case nextRankDisplay = "next_rank_display"
                    case nextRankMinCompletionPercent = "next_rank_min_completion_percent"
                    case completionPercentUntilNextRank = "completion_percent_until_next_rank"
                    case coreCompletionPercent = "core_completion_percent"
                }
            }
            
            var progressRows: [ProgressRow] = []
            
            if let spotifyId = spotifyIdForProgress {
                print("DEBUG: Querying user_artist_progress with artist_spotify_id: \(spotifyId)")
                progressRows = (try? await SupabaseManager.client
                    .from("user_artist_progress")
                    .select("artist_spotify_id, artist_xp, collected_core_tracks, progress_rank_key, progress_rank_display, next_rank_display, next_rank_min_completion_percent, completion_percent_until_next_rank, core_completion_percent")
                    .eq("user_id", value: user.id)
                    .eq("artist_spotify_id", value: spotifyId)
                    .limit(1)
                    .execute()
                    .value) ?? []
                
                let progress = progressRows.first
                
                if let prog = progress {
                    artistLevel = prog.artistXp != nil ? getLevelFromXP(prog.artistXp!) : 1
                    uniqueTrackCount = prog.collectedCoreTracks
                    progressRankKey = prog.progressRankKey
                    progressRankDisplay = prog.progressRankDisplay
                    nextRankDisplay = prog.nextRankDisplay
                    nextRankMinPercent = prog.nextRankMinCompletionPercent
                    percentUntilNextRank = prog.completionPercentUntilNextRank
                    coreCompletionPercent = prog.coreCompletionPercent
                } else {
                    artistLevel = 1
                }
            } else {
                artistLevel = 1
            }
            
            // Fetch owned drops
            // STRATEGY: Use artist_spotify_id from user_artist_progress if available (most efficient and consistent)
            // Fall back to querying by track IDs if no progress row exists
            var ownedTrackIds: Set<String> = []
            var ownedDropImageUrls: [String: String] = [:]
            var ownedCraftNumbers: [String: Int] = [:]
            var ownedCardIds: [String: Int] = [:]
            
            struct OwnedDrop: Codable {
                let id: Int
                let spotifyTrackId: String?
                let imageUrl: String?
                let craftNumber: Int?
                
                enum CodingKeys: String, CodingKey {
                    case id
                    case spotifyTrackId = "spotify_track_id"
                    case imageUrl = "image_url"
                    case craftNumber = "craft_number"
                }
            }
            
            // Get all track IDs we fetched
            let trackIds = Set(fetchedTracks.map { $0.id })
            
            if !trackIds.isEmpty {
                var allOwned: [OwnedDrop] = []
                
                // PRIORITY 1: Use artist_spotify_id from user_artist_progress if we have a progress row
                // This is the ID that was used to calculate progress, so it's guaranteed to match
                if let progressRow = progressRows.first {
                    let actualProgressId = progressRow.artistSpotifyId
                    print("DEBUG: Querying user_drops with artist_spotify_id from progress: \(actualProgressId)")
                    let progressOwned: [OwnedDrop] = (try? await SupabaseManager.client
                        .from("user_drops")
                        .select("id, spotify_track_id, image_url, craft_number")
                        .eq("user_id", value: user.id)
                        .eq("artist_spotify_id", value: actualProgressId)
                        .execute()
                        .value) ?? []
                    allOwned.append(contentsOf: progressOwned)
                    print("DEBUG: Found \(progressOwned.count) owned drops using progress artist_spotify_id")
                    
                    // If progress ID is Deezer-style, also check for mapped Spotify ID
                    if actualProgressId.hasPrefix("deezer_") {
                        let deezerIdString = String(actualProgressId.dropFirst(7)) // Remove "deezer_" prefix
                        if let deezerIdInt = Int(deezerIdString) {
                            struct MappingRow: Codable {
                                let spotifyArtistId: String?
                                
                                enum CodingKeys: String, CodingKey {
                                    case spotifyArtistId = "spotify_artist_id"
                                }
                            }
                            
                            let mappingRows: [MappingRow] = (try? await SupabaseManager.client
                                .from("deezer_spotify_artist_mapping")
                                .select("spotify_artist_id")
                                .eq("deezer_artist_id", value: deezerIdInt)
                                .limit(1)
                                .execute()
                                .value) ?? []
                            
                            if let mappedSpotifyId = mappingRows.first?.spotifyArtistId {
                                print("DEBUG: Also querying user_drops with mapped Spotify ID: \(mappedSpotifyId)")
                                let mappedOwned: [OwnedDrop] = (try? await SupabaseManager.client
                                    .from("user_drops")
                                    .select("id, spotify_track_id, image_url, craft_number")
                                    .eq("user_id", value: user.id)
                                    .eq("artist_spotify_id", value: mappedSpotifyId)
                                    .execute()
                                    .value) ?? []
                                
                                // Only add drops we don't already have
                                let existingTrackIds = Set(allOwned.compactMap { $0.spotifyTrackId })
                                for drop in mappedOwned {
                                    if let trackId = drop.spotifyTrackId, !existingTrackIds.contains(trackId) {
                                        allOwned.append(drop)
                                    }
                                }
                                print("DEBUG: Found \(mappedOwned.count) additional drops with mapped Spotify ID")
                            }
                        }
                    }
                }
                
                // PRIORITY 2: Query by track IDs directly (catches any drops that might have different artist_spotify_id)
                // Split into chunks of 100 (Supabase limit)
                let trackIdArray = Array(trackIds)
                let existingTrackIds = Set(allOwned.compactMap { $0.spotifyTrackId })
                
                for i in stride(from: 0, to: trackIdArray.count, by: 100) {
                    let chunk = Array(trackIdArray[i..<min(i + 100, trackIdArray.count)])
                    let chunkOwned: [OwnedDrop] = (try? await SupabaseManager.client
                        .from("user_drops")
                        .select("id, spotify_track_id, image_url, craft_number")
                        .eq("user_id", value: user.id)
                        .in("spotify_track_id", value: chunk)
                        .execute()
                        .value) ?? []
                    
                    // Only add drops we don't already have
                    for drop in chunkOwned {
                        if let trackId = drop.spotifyTrackId, !existingTrackIds.contains(trackId) {
                            allOwned.append(drop)
                        }
                    }
                }
                
                // Note: Priority 2 already queries by track IDs, which should catch all drops
                // regardless of artist_spotify_id (including NULL values)
                
                print("DEBUG: Total found \(allOwned.count) unique owned drops")
                
                // Map owned drops to tracks
                for drop in allOwned {
                    if let trackId = drop.spotifyTrackId, trackIds.contains(trackId) {
                        ownedTrackIds.insert(trackId)
                        ownedCardIds[trackId] = drop.id
                        if let imgUrl = drop.imageUrl {
                            ownedDropImageUrls[trackId] = imgUrl
                        }
                        if let craftNum = drop.craftNumber {
                            ownedCraftNumbers[trackId] = craftNum
                        }
                    }
                }
                
                print("DEBUG: Mapped \(ownedTrackIds.count) owned tracks out of \(trackIds.count) total tracks")
                print("DEBUG: Track IDs in fetched tracks: \(Array(trackIds.prefix(5)))")
                print("DEBUG: Track IDs in owned drops: \(Array(ownedTrackIds.prefix(5)))")
            }
            
            let ownedCount = uniqueTrackCount ?? ownedTrackIds.count
            let totalTracks = fetchedTracks.count
            let completion = coreCompletionPercent ?? (totalTracks > 0 ? Double(ownedCount) / Double(totalTracks) * 100.0 : 0.0)
            
            // Map cardIds to tracks
            var tracksWithCardIds: [TrackData] = []
            for track in fetchedTracks {
                var trackWithCardId = track
                if let cardId = ownedCardIds[track.id] {
                    trackWithCardId.cardId = cardId
                }
                tracksWithCardIds.append(trackWithCardId)
            }
            
            print("DEBUG: Fetched \(fetchedTracks.count) tracks for artist \(artistDisplayName)")
            print("DEBUG: Deezer Artist ID: \(deezerArtistId ?? "none")")
            print("DEBUG: Spotify ID (for tracks): \(artistSpotifyIdForTracks ?? artistSpotifyIdentifier ?? "none")")
            print("DEBUG: Spotify ID (for user_drops): \(artistSpotifyIdForUserDrops ?? artistSpotifyIdentifier ?? "none")")
            
            await MainActor.run {
                self.discographyData = DiscographyData(
                    artistDisplayName: artistDisplayName,
                    artistImageUrl: artistImageUrl,
                    trackList: tracksWithCardIds,
                    totalTrackCount: fetchedTracks.count,
                    artistLevel: artistLevel,
                    ownedTrackIds: ownedTrackIds,
                    ownedDropImageUrls: ownedDropImageUrls,
                    ownedCraftNumbers: ownedCraftNumbers,
                    ownedCount: ownedCount,
                    progressRankKey: progressRankKey,
                    progressRankDisplay: progressRankDisplay,
                    nextRankDisplay: nextRankDisplay,
                    nextRankMinPercent: nextRankMinPercent,
                    percentUntilNextRank: percentUntilNextRank,
                    completionPercent: completion
                )
                // Update grouped rows when data changes
                self.groupedRows = self.groupTracksByAlbum(tracks: tracksWithCardIds)
                print("DEBUG: Grouped into \(self.groupedRows.count) rows")
                self.isLoading = false
            }
    }
    
    private func rankColor(_ rankKey: String?) -> Color {
        guard let key = rankKey?.lowercased() else { return Color(red: 127/255, green: 108/255, blue: 255/255) }
        let colorHex = RarityColors.color(for: key)
        return Color(hex: colorHex) ?? Color(red: 127/255, green: 108/255, blue: 255/255)
    }
    
    private func formatPercent(_ value: Double) -> String {
        let clamped = max(0, min(100, value))
        if clamped >= 10 {
            return "\(Int(clamped))%"
        }
        let rounded = round(clamped * 10) / 10
        return rounded.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(rounded))%" : String(format: "%.1f%%", rounded)
    }
    
    private func deriveRarityFromRank(_ rank: Int?) -> String {
        guard let rank = rank else { return "common" }
        if rank <= 10 { return "legendary" }
        if rank <= 25 { return "epic" }
        if rank <= 50 { return "rare" }
        return "common"
    }
}

private struct DiscographyData: Equatable {
    let artistDisplayName: String
    let artistImageUrl: String?
    let trackList: [TrackData]
    let totalTrackCount: Int
    let artistLevel: Int?
    let ownedTrackIds: Set<String>
    let ownedDropImageUrls: [String: String]
    let ownedCraftNumbers: [String: Int]
    let ownedCount: Int
    let progressRankKey: String?
    let progressRankDisplay: String?
    let nextRankDisplay: String?
    let nextRankMinPercent: Double?
    let percentUntilNextRank: Double?
    let completionPercent: Double
    
    static func == (lhs: DiscographyData, rhs: DiscographyData) -> Bool {
        // Simple equality check - compare IDs and counts for efficiency
        return lhs.artistDisplayName == rhs.artistDisplayName &&
               lhs.totalTrackCount == rhs.totalTrackCount &&
               lhs.ownedCount == rhs.ownedCount &&
               lhs.trackList.map { $0.id } == rhs.trackList.map { $0.id }
    }
}

private struct TrackData: Identifiable, Equatable {
    let id: String
    let name: String
    let imageUrl: String
    let rarityTier: String
    let releaseDate: String?
    let albumArtPalettes: AlbumArtPalettes?
    let albumName: String?
    let albumImageUrl: String?
    var cardId: Int? = nil // Will be resolved from owned drops if needed
    
    static func == (lhs: TrackData, rhs: TrackData) -> Bool {
        return lhs.id == rhs.id && lhs.cardId == rhs.cardId
    }
}

// Row item for grid display (either album header or track)
private enum GridRowItem: Identifiable {
    case header(AlbumHeader)
    case track(TrackData)
    
    var id: String {
        switch self {
        case .header(let header):
            return "header-\(header.albumName)"
        case .track(let track):
            return "track-\(track.id)"
        }
    }
}

private struct AlbumHeader: Identifiable {
    let albumName: String
    let albumImageUrl: String?
    let releaseDate: String?
    
    var id: String {
        albumName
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

// MARK: - Helper Views

private struct AlbumHeaderView: View {
    let header: AlbumHeader
    
    var body: some View {
        HStack(spacing: 12) {
            if let imageUrl = header.albumImageUrl, let url = URL(string: imageUrl) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        albumPlaceholder
                    @unknown default:
                        albumPlaceholder
                    }
                }
                .frame(width: 50, height: 50)
                .cornerRadius(12)
            } else {
                albumPlaceholder
            }
            
            Text(header.albumName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))
            
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
    }
    
    private var albumPlaceholder: some View {
        RoundedRectangle(cornerRadius: 12)
            .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [5, 5]))
            .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
            .frame(width: 50, height: 50)
            .overlay(
                Text(header.albumName.prefix(2).uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
            )
    }
}

// MARK: - Animated Drop Track Card
private struct AnimatedDropTrackCard: View {
    let track: TrackData
    let artistName: String
    let cardImageUrl: String
    let craftNumber: Int?
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let isActive: Bool
    let isPending: Bool
    let onDropComplete: () -> Void
    
    @State private var dropTranslateY: CGFloat = 0
    @State private var dropOpacity: Double = 0
    @State private var animationStarted: Bool = false
    @State private var imageLoaded: Bool = false
    @State private var imageLoadTask: Task<Void, Never>?
    
    var body: some View {
        ZStack {
            // Placeholder during drop animation (shown when pending or active, matching React Native)
            if isPending || isActive {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(style: StrokeStyle(lineWidth: 3, dash: [8, 8]))
                    .foregroundColor(.gray.opacity(0.5))
                    .frame(width: cardWidth, height: cardHeight)
                    .overlay(
                        VStack(spacing: 8) {
                            Image(systemName: "music.note")
                                .font(.system(size: 40))
                                .foregroundColor(.gray.opacity(0.5))
                            
                            Text(track.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.gray.opacity(0.7))
                                .multilineTextAlignment(.center)
                                .lineLimit(3)
                                .padding(.horizontal, 8)
                        }
                    )
            }
            
            // Drop animation overlay (only during active animation)
            // Always render CardView when active, even if image isn't loaded yet
            // CardView will show placeholder while AsyncImage loads
            if isActive {
                CardView(
                    card: UserCard(
                        id: track.cardId ?? 0,
                        imageUrl: cardImageUrl,
                        trackName: track.name,
                        artistName: artistName,
                        rarityTier: track.rarityTier,
                        craftNumber: craftNumber,
                        paletteAlbumSpotifyId: nil,
                        albumArtPalettes: track.albumArtPalettes,
                        droppedAt: nil
                    ),
                    cardWidth: cardWidth,
                    cardHeight: cardHeight,
                    onPress: {},
                    enableScrollAnimation: false,
                    isInteractive: false
                )
                .offset(y: dropTranslateY)
                .opacity(dropOpacity)
                .allowsHitTesting(false)
                // Force the view to render immediately, even if image is loading
                .drawingGroup()
            }
            
            // Base card (shown when animation is complete)
            if !isActive && !isPending {
                if track.cardId ?? 0 > 0 {
                    NavigationLink(destination: LazyCardDetailsView(cardId: track.cardId ?? 0)) {
                        TrackCardView(
                            track: track,
                            artistName: artistName,
                            cardImageUrl: cardImageUrl,
                            craftNumber: craftNumber,
                            cardWidth: cardWidth,
                            cardHeight: cardHeight,
                            isOwned: true,
                            isHighlighted: false
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                } else {
                    // Show as owned card even if cardId not set yet
                    TrackCardView(
                        track: track,
                        artistName: artistName,
                        cardImageUrl: cardImageUrl,
                        craftNumber: craftNumber,
                        cardWidth: cardWidth,
                        cardHeight: cardHeight,
                        isOwned: true,
                        isHighlighted: false
                    )
                }
            }
        }
        .frame(width: cardWidth, height: cardHeight)
        .onChange(of: isActive) { active in
            if active && !animationStarted {
                // Preload image before starting animation
                preloadImage()
            } else if !active {
                // Reset when animation is deactivated
                animationStarted = false
                dropTranslateY = 0
                dropOpacity = 0
                imageLoaded = false
                imageLoadTask?.cancel()
            }
        }
        .onAppear {
            // Preload image when view appears if active
            if isActive && !animationStarted {
                preloadImage()
            }
        }
        .onDisappear {
            // Cancel image loading if view disappears
            imageLoadTask?.cancel()
        }
    }
    
    private func preloadImage() {
        guard let url = URL(string: cardImageUrl) else {
            // If URL is invalid, start animation anyway after brief delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                if !animationStarted {
                    animationStarted = true
                    startDropAnimation()
                }
            }
            return
        }
        
        // Cancel any existing load task
        imageLoadTask?.cancel()
        
        // Start animation immediately, but also preload image in background
        // This ensures animation plays even if image takes time to load
        // The CardView will show placeholder while image loads
        animationStarted = true
        startDropAnimation()
        
        // Preload the image in background (for better performance)
        imageLoadTask = Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                // Verify it's actually image data and cache it
                if let image = UIImage(data: data) {
                    // Cache the image in memory for faster subsequent loads
                    await MainActor.run {
                        imageLoaded = true
                    }
                }
            } catch {
                // Image loading failed, but animation already started
                // CardView will handle the error state
            }
        }
    }
    
    private func startDropAnimation() {
        // Initial state: card above and fully visible
        dropTranslateY = -cardHeight - 80
        dropOpacity = 1.0
        
        // Spring animation down (matching React Native: speed: 14, bounciness: 14)
        // These values approximate the React Native spring animation
        withAnimation(.spring(response: 0.55, dampingFraction: 0.65)) {
            dropTranslateY = 0
        }
        
        // After spring animation completes (~0.8-1.0s), fade out overlay
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            withAnimation(.easeOut(duration: 0.2)) {
                dropOpacity = 0
            }
            
            // After fade out completes, call completion to transition to base card
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                onDropComplete()
            }
        }
    }
}

private struct TrackCardView: View {
    let track: TrackData
    let artistName: String
    let cardImageUrl: String
    let craftNumber: Int?
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let isOwned: Bool
    let isHighlighted: Bool
    
    var body: some View {
        Group {
            if isOwned {
                CardView(
                    card: UserCard(
                        id: track.cardId ?? 0,
                        imageUrl: cardImageUrl,
                        trackName: track.name,
                        artistName: artistName,
                        rarityTier: track.rarityTier,
                        craftNumber: craftNumber,
                        paletteAlbumSpotifyId: nil,
                        albumArtPalettes: track.albumArtPalettes,
                        droppedAt: nil
                    ),
                    cardWidth: cardWidth,
                    cardHeight: cardHeight,
                    onPress: {}
                )
            } else {
                // Placeholder for unowned track
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(style: StrokeStyle(lineWidth: 3, dash: [8, 8]))
                    .foregroundColor(.gray.opacity(0.5))
                    .frame(width: cardWidth, height: cardHeight)
                    .overlay(
                        VStack(spacing: 8) {
                            Image(systemName: "music.note")
                                .font(.system(size: 40))
                                .foregroundColor(.gray.opacity(0.5))
                            
                            Text(track.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.gray.opacity(0.7))
                                .multilineTextAlignment(.center)
                                .lineLimit(3)
                                .padding(.horizontal, 8)
                        }
                        .opacity(0.5)
                    )
            }
        }
    }
}

// MARK: - Lazy Loading Helper for NavigationLink
// Prevents premature initialization of CardDetailsView in NavigationLink
private struct LazyCardDetailsView: View {
    let cardId: Int
    
    var body: some View {
        CardDetailsView(cardId: cardId)
    }
}

#Preview {
    NavigationView {
        ArtistDiscographyView(artistName: "Test Artist", artistId: nil, artistSpotifyId: nil, trackId: nil, isFromCollectPage: false)
    }
}

