import SwiftUI
import Supabase

struct ArtistDiscographyView: View {
    let artistName: String
    let artistId: String?
    let artistSpotifyId: String?
    let trackId: String? // For highlighting and scrolling to a specific track
    
    @Environment(\.dismiss) private var dismiss
    @State private var discographyData: DiscographyData?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var groupedRows: [GridRowItem] = []
    @State private var highlightedTrackId: String?
    @State private var scrollToTrackId: String?
    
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
                VStack(spacing: 16) {
                    Text(errorMessage)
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
            } else if let data = discographyData {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 24) {
                        // Artist Header
                        VStack(spacing: 16) {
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
                        
                            // Tracks Grid with Album Headers
                            tracksGridView(data: data, scrollProxy: proxy)
                                .padding(.bottom, 100)
                        }
                    }
                    .onChange(of: scrollToTrackId) { newTrackId in
                        if let trackId = newTrackId {
                            withAnimation {
                                proxy.scrollTo("track-\(trackId)", anchor: .center)
                            }
                            // Clear after scrolling
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                scrollToTrackId = nil
                            }
                        }
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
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
        .overlay(
            // Floating action button
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button(action: {
                        dismiss()
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.backward")
                                .font(.system(size: 16, weight: .semibold))
                            Text("Back")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 28)
                                .fill(Color.white.opacity(0.1))
                                .background(
                                    RoundedRectangle(cornerRadius: 28)
                                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                )
                        )
                        .shadow(color: .black.opacity(0.2), radius: 12, x: 0, y: 4)
                    }
                    .padding(.trailing, 24)
                    .padding(.bottom, 24)
                }
            }
        )
        .onAppear {
            Task {
                await fetchDiscography()
                if let trackId = trackId {
                    highlightedTrackId = trackId
                    scrollToTrackId = trackId
                }
            }
        }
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
    private func groupTracksByAlbum(tracks: [TrackData]) -> [GridRowItem] {
        var rows: [GridRowItem] = []
        var currentAlbum: String? = nil
        
        for track in tracks {
            let albumName = track.albumName ?? "Unknown Album"
            
            // Add album header if this is a new album
            if currentAlbum != albumName {
                currentAlbum = albumName
                rows.append(.header(AlbumHeader(
                    albumName: albumName,
                    albumImageUrl: track.albumImageUrl,
                    releaseDate: track.releaseDate
                )))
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
        
        if sections.isEmpty {
            VStack(spacing: 16) {
                Text("No tracks found")
                    .font(.system(size: 16))
                    .foregroundColor(.gray)
                    .padding(.top, 40)
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 16) {
                ForEach(sections) { section in
                    if let header = section.header {
                        AlbumHeaderView(header: header)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, gridPadding)
                            .padding(.top, 8)
                    }
                    
                    // Render tracks in rows of 2
                    VStack(spacing: wrapperMargin * 2) {
                        ForEach(Array(stride(from: 0, to: section.tracks.count, by: 2)), id: \.self) { startIndex in
                            let rowTracks = Array(section.tracks[startIndex..<min(startIndex + 2, section.tracks.count)])
                            HStack(spacing: wrapperMargin * 2) {
                                ForEach(rowTracks) { track in
                                    trackCardView(for: track, data: data, isHighlighted: highlightedTrackId == track.id)
                                }
                                if rowTracks.count == 1 {
                                    Spacer()
                                }
                            }
                            .padding(.horizontal, gridPadding)
                        }
                    }
                }
            }
        }
    }
    
    // Helper to create track card view
    @ViewBuilder
    private func trackCardView(for track: TrackData, data: DiscographyData, isHighlighted: Bool) -> some View {
        let isOwned = data.ownedTrackIds.contains(track.id)
        let cardImageUrl = data.ownedDropImageUrls[track.id] ?? track.imageUrl
        let cardId = track.cardId ?? 0
        
        Group {
            if isOwned && cardId > 0 {
                NavigationLink(destination: CardDetailsView(cardId: cardId)) {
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
                }
                .buttonStyle(PlainButtonStyle())
                .id("track-\(track.id)")
            } else {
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
    
    private func fetchDiscography() async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }
        
        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else {
                await MainActor.run {
                    errorMessage = "User not authenticated"
                    isLoading = false
                }
                return
            }
            
            var deezerArtistId: String? = nil
            var artistSpotifyIdentifier = artistSpotifyId ?? artistId
            var artistDisplayName = artistName
            var artistImageUrl: String? = nil
            var fetchedTracks: [TrackData] = []
            
            // Resolve artist ID - try artistId first, then artistSpotifyId
            let artistIdentifierToUse = artistId ?? artistSpotifyId
            
            if let normalizedArtistId = artistIdentifierToUse {
                let isNumericDeezerId = normalizedArtistId.allSatisfy { $0.isNumber }
                
                if isNumericDeezerId {
                    deezerArtistId = normalizedArtistId
                } else {
                    // Try to look up artist in artists table
                    struct ArtistRow: Codable {
                        let spotifyArtistId: String?
                        let deezerId: Int64?  // bigint in database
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
                    
                    do {
                        let rows: [ArtistRow] = try await SupabaseManager.client
                            .from("artists")
                            .select("spotify_artist_id, deezer_id, name, image_url, picture_url")
                            .eq("spotify_artist_id", value: normalizedArtistId)
                            .limit(1)
                            .execute()
                            .value
                        
                        if let row = rows.first {
                            artistSpotifyIdentifier = row.spotifyArtistId ?? artistSpotifyIdentifier
                            if let deezerId = row.deezerId {
                                deezerArtistId = String(deezerId)  // Convert bigint to String for deezer_artists/deezer_artist_tracks
                            }
                            if let name = row.name {
                                artistDisplayName = name
                            }
                            artistImageUrl = row.pictureUrl ?? row.imageUrl
                        }
                    } catch {
                        print("Error looking up artist: \(error)")
                    }
                }
                
                // Fetch Deezer tracks
                if let deezerId = deezerArtistId {
                    struct DeezerArtist: Codable {
                        let deezerId: String  // text in database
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
                            .eq("deezer_id", value: deezerId)  // deezer_id is text, so use String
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
                                .eq("artist_deezer_id", value: deezerId)  // artist_deezer_id is text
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
            
            if let spotifyId = artistSpotifyIdentifier {
                struct ProgressRow: Codable {
                    let artistXp: Int?
                    let collectedCoreTracks: Int?
                    let progressRankKey: String?
                    let progressRankDisplay: String?
                    let nextRankDisplay: String?
                    let nextRankMinCompletionPercent: Double?
                    let completionPercentUntilNextRank: Double?
                    let coreCompletionPercent: Double?
                    
                    enum CodingKeys: String, CodingKey {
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
                
                let progressRows: [ProgressRow] = (try? await SupabaseManager.client
                    .from("user_artist_progress")
                    .select("artist_xp, collected_core_tracks, progress_rank_key, progress_rank_display, next_rank_display, next_rank_min_completion_percent, completion_percent_until_next_rank, core_completion_percent")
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
            var ownedTrackIds: Set<String> = []
            var ownedDropImageUrls: [String: String] = [:]
            var ownedCraftNumbers: [String: Int] = [:]
            var ownedCardIds: [String: Int] = [:]
            
            if let spotifyId = artistSpotifyIdentifier {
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
                
                let owned: [OwnedDrop] = (try? await SupabaseManager.client
                    .from("user_drops")
                    .select("id, spotify_track_id, image_url, craft_number")
                    .eq("user_id", value: user.id)
                    .eq("artist_spotify_id", value: spotifyId)
                    .execute()
                    .value) ?? []
                
                let trackIds = Set(fetchedTracks.map { $0.id })
                for drop in owned {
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
            print("DEBUG: Spotify ID: \(artistSpotifyIdentifier ?? "none")")
            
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
        } catch {
            print("Error in fetchDiscography: \(error)")
            await MainActor.run {
                errorMessage = "Failed to load discography: \(error.localizedDescription)"
                isLoading = false
            }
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

private struct DiscographyData {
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
}

private struct TrackData: Identifiable {
    let id: String
    let name: String
    let imageUrl: String
    let rarityTier: String
    let releaseDate: String?
    let albumArtPalettes: AlbumArtPalettes?
    let albumName: String?
    let albumImageUrl: String?
    var cardId: Int? = nil // Will be resolved from owned drops if needed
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
                .shadow(color: isHighlighted ? Color(red: 127/255, green: 108/255, blue: 255/255) : .clear, radius: isHighlighted ? 12 : 0, x: 0, y: isHighlighted ? 10 : 0)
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
                    .shadow(color: isHighlighted ? Color(red: 127/255, green: 108/255, blue: 255/255) : .clear, radius: isHighlighted ? 12 : 0, x: 0, y: isHighlighted ? 10 : 0)
            }
        }
    }
}

#Preview {
    NavigationView {
        ArtistDiscographyView(artistName: "Test Artist", artistId: nil, artistSpotifyId: nil, trackId: nil)
    }
}

