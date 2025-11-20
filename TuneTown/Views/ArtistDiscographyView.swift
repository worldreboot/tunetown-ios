import SwiftUI
import Supabase

struct ArtistDiscographyView: View {
    let artistName: String
    let artistId: String?
    let artistSpotifyId: String?
    
    @Environment(\.dismiss) private var dismiss
    @State private var discographyData: DiscographyData?
    @State private var isLoading = true
    @State private var errorMessage: String?
    
    // Grid layout constants
    private let numColumns = 2
    private let gridPadding: CGFloat = 8
    private let wrapperMargin: CGFloat = 4
    
    private var cardWidth: CGFloat {
        let screenWidth = UIScreen.main.bounds.width
        let availableWidth = screenWidth - (gridPadding * 2) - 30
        let columnWidth = availableWidth / CGFloat(numColumns)
        return columnWidth - (wrapperMargin * 2)
    }
    
    private var cardHeight: CGFloat {
        cardWidth * 1.8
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
                ScrollView {
                    VStack(spacing: 24) {
                        // Artist Header
                        VStack(spacing: 16) {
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
                                .frame(width: 120, height: 120)
                                .clipShape(Circle())
                            } else {
                                Image(systemName: "music.note")
                                    .font(.system(size: 60))
                                    .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                    .frame(width: 120, height: 120)
                            }
                            
                            Text(data.artistDisplayName)
                                .font(.custom("MonumentExtended-Regular", size: 28))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                            
                            // Rank/Progress Display
                            if let rankDisplay = data.progressRankDisplay {
                                HStack(spacing: 8) {
                                    Image(systemName: "diamond.fill")
                                        .foregroundColor(rankColor(data.progressRankKey))
                                        .font(.system(size: 14))
                                    
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(rankDisplay)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(rankColor(data.progressRankKey))
                                        
                                        Text("\(formatPercent(data.completionPercent)) collected")
                                            .font(.system(size: 12))
                                            .foregroundColor(.gray)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(Color.white.opacity(0.05))
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(rankColor(data.progressRankKey).opacity(0.3), lineWidth: 1)
                                )
                            }
                            
                            if let totalTracks = data.totalTrackCount, totalTracks > 0 {
                                Text("\(data.ownedCount) / \(totalTracks) tracks")
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                            }
                        }
                        .padding(.top, 20)
                        .padding(.horizontal, 20)
                        
                        // Tracks Grid
                        LazyVGrid(columns: [
                            GridItem(.flexible(), spacing: wrapperMargin * 2),
                            GridItem(.flexible(), spacing: wrapperMargin * 2)
                        ], spacing: wrapperMargin * 2) {
                            ForEach(data.trackList) { track in
                                let isOwned = data.ownedTrackIds.contains(track.id)
                                let cardImageUrl = data.ownedDropImageUrls[track.id] ?? track.imageUrl
                                let cardId = track.cardId ?? 0
                                
                                if isOwned && cardId > 0 {
                                    NavigationLink(destination: CardDetailsView(cardId: cardId)) {
                                        CardView(
                                            card: UserCard(
                                                id: cardId,
                                                imageUrl: cardImageUrl,
                                                trackName: track.name,
                                                artistName: data.artistDisplayName,
                                                rarityTier: track.rarityTier,
                                                craftNumber: data.ownedCraftNumbers[track.id],
                                                paletteAlbumSpotifyId: nil,
                                                albumArtPalettes: track.albumArtPalettes,
                                                droppedAt: nil
                                            ),
                                            cardWidth: cardWidth,
                                            cardHeight: cardHeight,
                                            onPress: {}
                                        )
                                    }
                                } else {
                                    CardView(
                                        card: UserCard(
                                            id: Int(track.id.replacingOccurrences(of: "track-", with: "")) ?? 0,
                                            imageUrl: cardImageUrl,
                                            trackName: track.name,
                                            artistName: data.artistDisplayName,
                                            rarityTier: track.rarityTier,
                                            craftNumber: nil,
                                            paletteAlbumSpotifyId: nil,
                                            albumArtPalettes: track.albumArtPalettes,
                                            droppedAt: nil
                                        ),
                                        cardWidth: cardWidth,
                                        cardHeight: cardHeight,
                                        onPress: {}
                                    )
                                    .opacity(0.6)
                                }
                            }
                        }
                        .padding(.horizontal, gridPadding)
                        .padding(.bottom, 100)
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
            // Back button overlay
            VStack {
                HStack {
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "arrow.back")
                            .foregroundColor(.white)
                            .font(.system(size: 24))
                            .frame(width: 44, height: 44)
                            .background(Color(red: 34/255, green: 36/255, blue: 58/255).opacity(0.85))
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 2)
                    }
                    .padding(.leading, 18)
                    .padding(.top, 38)
                    
                    Spacer()
                }
                Spacer()
            }
        )
        .onAppear {
            Task {
                await fetchDiscography()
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
            
            // Resolve artist ID
            if let normalizedArtistId = artistId {
                let isNumericDeezerId = normalizedArtistId.allSatisfy { $0.isNumber }
                
                if isNumericDeezerId {
                    deezerArtistId = normalizedArtistId
                } else {
                    struct ArtistRow: Codable {
                        let spotifyArtistId: String?
                        let deezerId: String?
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
                    
                    let artistRow: ArtistRow? = try? await SupabaseManager.client
                        .from("artists")
                        .select("spotify_artist_id, deezer_id, name, image_url, picture_url")
                        .eq("spotify_artist_id", value: normalizedArtistId)
                        .single()
                        .execute()
                        .value
                    
                    if let row = artistRow {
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
                
                // Fetch Deezer tracks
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
                    
                    let deezerArtist: DeezerArtist? = try? await SupabaseManager.client
                        .from("deezer_artists")
                        .select("deezer_id, name, picture_url")
                        .eq("deezer_id", value: deezerId)
                        .single()
                        .execute()
                        .value
                    
                    if let artist = deezerArtist {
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
                                albumArtPalettes: palettes
                            )
                        }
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
                
                let cacheRow: CacheRow? = try? await SupabaseManager.client
                    .from("artist_discography_cache")
                    .select("artist_id, discography_data, track_count")
                    .eq("artist_name", value: artistName)
                    .single()
                    .execute()
                    .value
                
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
            var coreCompletionPercent: Double? = nil
            
            if let spotifyId = artistSpotifyIdentifier {
                struct ProgressRow: Codable {
                    let artistXp: Int?
                    let collectedCoreTracks: Int?
                    let progressRankKey: String?
                    let progressRankDisplay: String?
                    let coreCompletionPercent: Double?
                    
                    enum CodingKeys: String, CodingKey {
                        case artistXp = "artist_xp"
                        case collectedCoreTracks = "collected_core_tracks"
                        case progressRankKey = "progress_rank_key"
                        case progressRankDisplay = "progress_rank_display"
                        case coreCompletionPercent = "core_completion_percent"
                    }
                }
                
                let progress: ProgressRow? = try? await SupabaseManager.client
                    .from("user_artist_progress")
                    .select("artist_xp, collected_core_tracks, progress_rank_key, progress_rank_display, core_completion_percent")
                    .eq("user_id", value: user.id)
                    .eq("artist_spotify_id", value: spotifyId)
                    .single()
                    .execute()
                    .value
                
                if let prog = progress {
                    artistLevel = prog.artistXp != nil ? getLevelFromXP(prog.artistXp!) : 1
                    uniqueTrackCount = prog.collectedCoreTracks
                    progressRankKey = prog.progressRankKey
                    progressRankDisplay = prog.progressRankDisplay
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
                    completionPercent: completion
                )
                self.isLoading = false
            }
        } catch {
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
    let completionPercent: Double
}

private struct TrackData: Identifiable {
    let id: String
    let name: String
    let imageUrl: String
    let rarityTier: String
    let releaseDate: String?
    let albumArtPalettes: AlbumArtPalettes?
    var cardId: Int? = nil // Will be resolved from owned drops if needed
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

private struct AnyCodable: Codable {}

#Preview {
    NavigationView {
        ArtistDiscographyView(artistName: "Test Artist", artistId: nil, artistSpotifyId: nil)
    }
}

