import SwiftUI
import Supabase

struct ArtistLeaderboardEntry: Identifiable {
    let id: String
    let rank: Int
    let userId: String
    let username: String
    let avatarUrl: String?
    let collectedCoreTracks: Int
    let progressRankDisplay: String?
    let progressRankKey: String?
    let totalValue: Double
    let cardValue: Double
    let coins: Double
    let coreCompletionPercent: Double?
}

struct ArtistLeaderboardsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hideTabBar) private var hideTabBar
    
    @State private var entries: [ArtistLeaderboardEntry] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var currentPage = 0
    @State private var hasMore = true
    @State private var selectedArtist: ArtistOption? = nil
    @State private var showArtistSearch = false
    @State private var artistSearchQuery = ""
    @State private var availableArtists: [ArtistOption] = []
    @State private var isLoadingArtists = false
    private let pageSize = 20
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if isLoading && selectedArtist != nil {
                VStack(spacing: 20) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    Text("Loading leaderboard...")
                        .foregroundColor(.white)
                }
            } else if let error = errorMessage {
                VStack(spacing: 20) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 50))
                        .foregroundColor(.red)
                    Text("Error loading leaderboard")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    Button("Retry") {
                        if let artist = selectedArtist {
                            Task {
                                await loadLeaderboard(page: 0, reset: true, artistId: artist.artistSpotifyId)
                            }
                        }
                    }
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(8)
                }
            } else {
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        Button(action: {
                            dismiss()
                        }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        
                        Spacer()
                        
                        Text("Artist Leaderboard")
                            .font(.monumentExtended(size: 24))
                            .foregroundColor(.white)
                        
                        Spacer()
                        
                        // Invisible button for balance
                        Button(action: {}) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.clear)
                        }
                        .disabled(true)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Artist Selector
                    if selectedArtist == nil {
                        VStack(spacing: 16) {
                            Text("Select an Artist")
                                .font(.headline)
                                .foregroundColor(.white)
                                .padding(.top, 20)
                            
                            // Search bar
                            HStack {
                                Image(systemName: "magnifyingglass")
                                    .foregroundColor(.gray)
                                TextField("Search for an artist", text: $artistSearchQuery)
                                    .foregroundColor(.white)
                                    .onChange(of: artistSearchQuery) { newValue in
                                        if newValue.count >= 2 {
                                            Task {
                                                await searchArtists(query: newValue)
                                            }
                                        } else {
                                            availableArtists = []
                                        }
                                    }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(12)
                            .padding(.horizontal, 20)
                            
                            // Artist list
                            if isLoadingArtists {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .padding()
                            } else if !availableArtists.isEmpty {
                                ScrollView {
                                    LazyVStack(spacing: 12) {
                                        ForEach(availableArtists) { artist in
                                            Button(action: {
                                                selectedArtist = artist
                                                Task {
                                                    await loadLeaderboard(page: 0, reset: true, artistId: artist.artistSpotifyId)
                                                }
                                            }) {
                                                HStack(spacing: 12) {
                                                    if let imageUrl = artist.imageUrl, let url = URL(string: imageUrl) {
                                                        CachedAsyncImage(url: url) { image in
                                                            image
                                                                .resizable()
                                                                .aspectRatio(contentMode: .fill)
                                                        } placeholder: {
                                                            RoundedRectangle(cornerRadius: 8)
                                                                .fill(Color.gray.opacity(0.3))
                                                        }
                                                        .frame(width: 50, height: 50)
                                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                                    } else {
                                                        RoundedRectangle(cornerRadius: 8)
                                                            .fill(Color.gray.opacity(0.3))
                                                            .frame(width: 50, height: 50)
                                                            .overlay(
                                                                Image(systemName: "music.note")
                                                                    .foregroundColor(.gray)
                                                            )
                                                    }
                                                    
                                                    Text(artist.artistName)
                                                        .font(.system(size: 16, weight: .medium))
                                                        .foregroundColor(.white)
                                                    
                                                    Spacer()
                                                }
                                                .padding(.horizontal, 16)
                                                .padding(.vertical, 12)
                                                .background(Color.white.opacity(0.1))
                                                .cornerRadius(12)
                                            }
                                            .buttonStyle(PlainButtonStyle())
                                        }
                                    }
                                    .padding(.horizontal, 20)
                                }
                            } else if !artistSearchQuery.isEmpty && !isLoadingArtists {
                                Text("No artists found")
                                    .foregroundColor(.gray)
                                    .padding()
                            }
                        }
                    } else {
                        // Selected artist header
                        if let artist = selectedArtist {
                            HStack(spacing: 12) {
                                if let imageUrl = artist.imageUrl, let url = URL(string: imageUrl) {
                                    CachedAsyncImage(url: url) { image in
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color.gray.opacity(0.3))
                                    }
                                    .frame(width: 50, height: 50)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                } else {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color.gray.opacity(0.3))
                                        .frame(width: 50, height: 50)
                                        .overlay(
                                            Image(systemName: "music.note")
                                                .foregroundColor(.gray)
                                        )
                                }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(artist.artistName)
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundColor(.white)
                                }
                                
                                Spacer()
                                
                                Button(action: {
                                    selectedArtist = nil
                                    entries = []
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.gray)
                                        .font(.system(size: 24))
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(Color.white.opacity(0.05))
                        }
                        
                        // Leaderboard list
                        if entries.isEmpty && !isLoading {
                            VStack(spacing: 20) {
                                Image(systemName: "trophy")
                                    .font(.system(size: 60))
                                    .foregroundColor(.gray)
                                Text("No entries yet")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                Text("Be the first to collect tracks for this artist!")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 12) {
                                    ForEach(entries) { entry in
                                        ArtistLeaderboardRow(entry: entry)
                                    }
                                    
                                    // Load more button
                                    if hasMore {
                                        Button(action: {
                                            if let artist = selectedArtist {
                                                Task {
                                                    await loadLeaderboard(page: currentPage + 1, reset: false, artistId: artist.artistSpotifyId)
                                                }
                                            }
                                        }) {
                                            Text("Load More")
                                                .font(.system(size: 16, weight: .medium))
                                                .foregroundColor(.white)
                                                .padding(.vertical, 12)
                                                .padding(.horizontal, 24)
                                                .background(Color.white.opacity(0.1))
                                                .cornerRadius(8)
                                        }
                                        .padding(.top, 8)
                                    }
                                }
                                .padding()
                            }
                        }
                    }
                }
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            hideTabBar?(true)
        }
        .onDisappear {
            hideTabBar?(false)
        }
    }
    
    private func searchArtists(query: String) async {
        isLoadingArtists = true
        do {
            let artists: [Artist] = try await SupabaseManager.client
                .from("artists")
                .select("spotify_artist_id, name, image_url")
                .ilike("name", pattern: "%\(query)%")
                .limit(20)
                .execute()
                .value
            
            await MainActor.run {
                availableArtists = artists.map { artist in
                    ArtistOption(
                        artistName: artist.name,
                        artistSpotifyId: artist.spotifyArtistId,
                        imageUrl: artist.imageUrl
                    )
                }
                isLoadingArtists = false
            }
        } catch {
            await MainActor.run {
                isLoadingArtists = false
            }
        }
    }
    
    private func loadLeaderboard(page: Int, reset: Bool, artistId: String) async {
        if reset {
            await MainActor.run {
                isLoading = true
                errorMessage = nil
                entries = []
                currentPage = 0
                hasMore = true
            }
        }
        
        do {
            let from = page * pageSize
            let to = from + pageSize - 1
            
            // Use RPC function to get artist-specific leaderboard
            let leaderboardData: [ArtistTracksLeaderboardRPC] = try await SupabaseManager.client
                .rpc("get_artist_tracks_leaderboard", params: [
                    "p_artist_spotify_id": AnyCodable(artistId),
                    "p_from": AnyCodable(from),
                    "p_to": AnyCodable(to)
                ])
                .execute()
                .value
            
            let newEntries = leaderboardData
                .map { item in
                    ArtistLeaderboardEntry(
                        id: item.userId,
                        rank: item.rankNum,
                        userId: item.userId,
                        username: item.fullName?.trimmingCharacters(in: .whitespaces) ?? item.username ?? "N/A",
                        avatarUrl: item.avatarUrl,
                        collectedCoreTracks: item.collectedCoreTracks,
                        progressRankDisplay: item.progressRankDisplay,
                        progressRankKey: item.progressRankKey,
                        totalValue: item.totalValue,
                        cardValue: item.cardValue,
                        coins: item.coins,
                        coreCompletionPercent: item.coreCompletionPercent
                    )
                }
            
            await MainActor.run {
                if reset {
                    entries = newEntries
                } else {
                    entries.append(contentsOf: newEntries)
                }
                currentPage = page
                hasMore = newEntries.count == pageSize
                isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }
}

struct Artist: Codable {
    let spotifyArtistId: String
    let name: String
    let imageUrl: String?
    
    enum CodingKeys: String, CodingKey {
        case spotifyArtistId = "spotify_artist_id"
        case name
        case imageUrl = "image_url"
    }
}

struct ArtistTracksLeaderboardRPC: Codable {
    let userId: String
    let username: String?
    let fullName: String?
    let avatarUrl: String?
    let collectedCoreTracks: Int
    let progressRankDisplay: String?
    let progressRankKey: String?
    let rankNum: Int
    let totalValue: Double
    let cardValue: Double
    let coins: Double
    let coreCompletionPercent: Double?
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case username
        case fullName = "full_name"
        case avatarUrl = "avatar_url"
        case collectedCoreTracks = "collected_core_tracks"
        case progressRankDisplay = "progress_rank_display"
        case progressRankKey = "progress_rank_key"
        case rankNum = "rank_num"
        case totalValue = "total_value"
        case cardValue = "card_value"
        case coins
        case coreCompletionPercent = "core_completion_percent"
    }
}

struct ArtistLeaderboardRow: View {
    let entry: ArtistLeaderboardEntry
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank
            Text("#\(entry.rank)")
                .font(.monumentExtended(size: 18))
                .foregroundColor(rankColor(entry.rank))
                .frame(width: 50, alignment: .leading)
            
            // Avatar with rarity border and badge (matching LibraryView style)
            ZStack {
                if let avatarUrl = entry.avatarUrl, let url = URL(string: avatarUrl) {
                    CachedAsyncImage(url: url) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.gray.opacity(0.3))
                    }
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 56, height: 56)
                        .overlay(
                            Text(String(entry.username.prefix(1)).uppercased())
                                .font(.monumentExtended(size: 22))
                                .foregroundColor(.white)
                        )
                }
            }
            .frame(width: 56, height: 56)
            .background(Color.white.opacity(0.05))
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(getRarityBorderColor(entry.progressRankKey), lineWidth: 4)
            )
            .overlay(
                // Rarity Badge - Bottom Center, protruding downward
                Group {
                    if let rankDisplay = entry.progressRankDisplay {
                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                RarityTierBadge(
                                    rarityKey: entry.progressRankKey,
                                    displayText: rankDisplay,
                                    fontSize: 10
                                )
                                Spacer()
                            }
                        }
                        .offset(y: 6) // Protrude downward
                    }
                }
                .frame(width: 56, height: 56)
            )
            
            // Username
            Text(entry.username)
                .font(.monumentExtended(size: 16))
                .foregroundColor(.white)
                .lineLimit(1)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            
            // Tracks and Completion Percentage
            VStack(alignment: .trailing, spacing: 4) {
                // Tracks
                HStack(spacing: 4) {
                    Image(systemName: "music.note")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.7))
                    Text("\(entry.collectedCoreTracks)")
                        .font(.monumentExtended(size: 14))
                        .foregroundColor(.white.opacity(0.8))
                }
                
                // Completion Percentage
                if let completionPercent = entry.coreCompletionPercent {
                    Text(formatPercentage(completionPercent))
                        .font(.monumentExtended(size: 12))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
            .frame(width: 100, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color.white.opacity(0.1))
        .cornerRadius(12)
    }
    
    private func rankColor(_ rank: Int) -> Color {
        switch rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return Color(red: 0.8, green: 0.5, blue: 0.2) // Bronze
        default: return .white
        }
    }
    
    private func rankColorFromKey(_ key: String?) -> Color {
        guard let key = key else { return .gray }
        switch key.lowercased() {
        case "legendary": return Color(red: 1.0, green: 0.84, blue: 0.0) // Gold
        case "mythic": return Color(red: 0.93, green: 0.51, blue: 0.93) // Purple
        case "epic": return Color(red: 0.65, green: 0.16, blue: 0.16) // Red
        case "rare": return Color(red: 0.0, green: 0.48, blue: 1.0) // Blue
        case "uncommon": return Color(red: 0.0, green: 0.78, blue: 0.33) // Green
        case "common": return Color.gray
        default: return .gray
        }
    }
    
    private func getRarityBorderColor(_ rarityKey: String?) -> Color {
        guard let rarityKey = rarityKey else {
            return Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2)
        }
        
        // Map rarity tier to border style (matching LibraryView artist card mapping)
        // common → bronze (craft3), uncommon → silver (craft2), rare → gold (craft1), epic → epic
        let normalizedKey = rarityKey.lowercased()
        let badgeStyle: PremiumBadgeVisual
        
        switch normalizedKey {
        case "epic", "legendary":
            badgeStyle = PremiumBadgeStyles.epic
        case "rare":
            badgeStyle = PremiumBadgeStyles.craft1 // Gold
        case "uncommon":
            badgeStyle = PremiumBadgeStyles.craft2 // Silver
        case "common":
            badgeStyle = PremiumBadgeStyles.craft3 // Bronze
        default:
            badgeStyle = PremiumBadgeStyles.craft3 // Default to bronze
        }
        
        return Color(hex: badgeStyle.borderColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2)
    }
    
    private func formatValue(_ value: Double) -> String {
        if value >= 1000000 {
            return String(format: "%.1fM", value / 1000000)
        } else if value >= 1000 {
            return String(format: "%.1fK", value / 1000)
        } else {
            return String(format: "%.0f", value)
        }
    }
    
    private func formatPercentage(_ percent: Double) -> String {
        return String(format: "%.1f%%", percent)
    }
}

// MARK: - Rarity Tier Badge
struct RarityTierBadge: View {
    let rarityKey: String?
    let displayText: String
    let fontSize: CGFloat
    
    // Map rarity key to display text (common → Bronze, uncommon → Silver, rare → Gold, epic → Epic)
    private var mappedDisplayText: String {
        guard let rarityKey = rarityKey else {
            return "Bronze"
        }
        
        let normalizedKey = rarityKey.lowercased()
        switch normalizedKey {
        case "epic", "legendary":
            return "Epic"
        case "rare":
            return "Gold"
        case "uncommon":
            return "Silver"
        case "common":
            return "Bronze"
        default:
            return "Bronze"
        }
    }
    
    private var badgeStyle: PremiumBadgeVisual {
        guard let rarityKey = rarityKey else {
            return PremiumBadgeStyles.craft3 // Default to bronze
        }
        
        let normalizedKey = rarityKey.lowercased()
        switch normalizedKey {
        case "epic", "legendary":
            return PremiumBadgeStyles.epic
        case "rare":
            return PremiumBadgeStyles.craft1 // Gold
        case "uncommon":
            return PremiumBadgeStyles.craft2 // Silver
        case "common":
            return PremiumBadgeStyles.craft3 // Bronze
        default:
            return PremiumBadgeStyles.craft3 // Default to bronze
        }
    }
    
    private var pillHeight: CGFloat {
        fontSize * 2.2
    }
    
    private var horizontalPadding: CGFloat {
        fontSize * 0.8
    }
    
    private var pillCornerRadius: CGFloat {
        pillHeight / 2
    }
    
    var body: some View {
        Text(mappedDisplayText)
            .font(.monumentExtended(size: fontSize))
            .foregroundColor(Color(hex: badgeStyle.textColor) ?? .black)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, fontSize * 0.25)
            .frame(height: pillHeight)
            .fixedSize(horizontal: true, vertical: false)
            .background(
                RoundedRectangle(cornerRadius: pillCornerRadius)
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color(hex: badgeStyle.gradient[0]) ?? Color.clear,
                                Color(hex: badgeStyle.gradient[1]) ?? Color.clear
                            ]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: pillCornerRadius)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1.2)
            )
    }
}

#Preview {
    ArtistLeaderboardsView()
}
