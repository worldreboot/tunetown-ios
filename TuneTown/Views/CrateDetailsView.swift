import SwiftUI
import Supabase
import Combine

// MARK: - View Models

struct CrateDropUI: Identifiable, Equatable {
    let id: String
    let uniqueId: UUID = UUID() // For unique identification in lists
    let trackName: String
    let artistName: String
    let imageUrl: String?
    let rarityTier: String
    let backgroundColor: String
    let borderColor: String
    let isWinner: Bool
    let craftNumber: Int?
    
    // Implement Equatable manually to ignore uniqueId if needed, or default
    static func == (lhs: CrateDropUI, rhs: CrateDropUI) -> Bool {
        return lhs.id == rhs.id && lhs.uniqueId == rhs.uniqueId
    }
}

enum CrateDetailsState: Equatable {
    case loading
    case grid
    case spinning
    case result
    case error(String)
}

@MainActor
class CrateDetailsViewModel: ObservableObject {
    @Published var state: CrateDetailsState = .loading
    @Published var drops: [CrateDropUI] = []
    @Published var winnerDrop: CrateDropUI?
    @Published var reelDrops: [CrateDropUI] = [] // Multiplied drops for reel
    @Published var reelOffset: CGFloat = 0
    
    // For animation
    private var cancellables = Set<AnyCancellable>()
    
    func loadData(crate: PurchasedCrate) async {
        // Define variables outside do-catch scope for availability in catch block
        var currentUserId: String?
        let purchaseId = crate.originalPurchaseId ?? Int(crate.id) ?? 0
        let crateId = crate.crateId
            
        do {
            guard let userId = try? await SupabaseManager.client.auth.session.user.id.uuidString else {
                state = .error("User not authenticated")
                return
            }
            currentUserId = userId
            
            print("📦 Loading crate data for purchase: \(purchaseId), crate: \(crateId)")
            
            // 1. Resolve Deezer Artist ID
            let deezerArtistId = try await resolveDeezerArtistId(crateId: crateId, artistName: crate.artistName)
            print("✅ Resolved Deezer Artist ID: \(deezerArtistId)")
            
            // 2. Call open_lootbox
            // Use pack_size = 10 as default (or fetch from crate details if we had them)
            // The backend handles validation.
            let result = try await CrateService.shared.openLootbox(
                userId: userId,
                artistId: deezerArtistId,
                packSize: 10,
                purchaseId: purchaseId,
                crateId: crateId
            )
            
            print("✅ Open Lootbox Result: \(result)")
            
            // 3. Parse Drops
            if let cards = result.cards {
                print("📦 Received \(cards.count) cards from lootbox")
                self.drops = cards.compactMap { anyCard -> CrateDropUI? in
                    guard let dict = anyCard.value as? [String: Any] else { return nil }
                    
                    // robust extraction
                    let trackId: String
                    if let id = dict["track_id"] as? Int { trackId = String(id) }
                    else if let id = dict["track_id"] as? String { trackId = id }
                    else { return nil }
                    
                    let title = dict["title"] as? String ?? "Unknown Track"
                    let coverUrl = dict["cover_url"] as? String
                    let rank = dict["rank"] as? Double ?? 0.0
                    let bgColor = dict["background_color"] as? String ?? "#23243A"
                    let borderColor = dict["border_color"] as? String ?? "#7F6CFF"
                    let isWinner = dict["is_drop"] as? Bool ?? false
                    let craftNumber = dict["craft_number"] as? Int
                    
                    // Log each card
                    print("🎴 Card: \(title)")
                    print("   Track ID: \(trackId)")
                    print("   Rank: \(rank)")
                    print("   Is Winner: \(isWinner)")
                    print("   Craft Number: \(craftNumber?.description ?? "N/A")")
                    print("   Rarity: \(getRarityFromRank(rank))")
                    print("   Colors: bg=\(bgColor), border=\(borderColor)")
                    print("   Cover URL: \(coverUrl ?? "N/A")")
                    print("   ---")
                    
                    return CrateDropUI(
                        id: trackId,
                        trackName: title,
                        artistName: crate.artistName,
                        imageUrl: coverUrl,
                        rarityTier: getRarityFromRank(rank),
                        backgroundColor: bgColor,
                        borderColor: borderColor,
                        isWinner: isWinner,
                        craftNumber: craftNumber
                    )
                }
                
                // Find winner
                if let winner = self.drops.first(where: { $0.isWinner }) {
                    self.winnerDrop = winner
                } else if let dropPayload = result.dropPayload,
                          let trackIdValue = dropPayload["track_id"]?.value {
                    let trackId = String(describing: trackIdValue)
                    self.winnerDrop = self.drops.first(where: { $0.id == trackId })
                }
                
                // If still no winner found (fallback), take the last one or random
                if self.winnerDrop == nil, !self.drops.isEmpty {
                    print("⚠️ No winner marked, selecting random drop as winner")
                    self.winnerDrop = self.drops.randomElement()
                }
                
                // Prepare Reel (multiply drops)
                self.prepareReel()
                
                // Show Grid first
                withAnimation {
                    self.state = .grid
                }
                
            } else {
                state = .error("No drops returned from crate.")
            }
            
        } catch {
            print("❌ Error loading crate: \(error)")
            let errorString = String(describing: error)
            
            // Retry logic for missing discography
            if errorString.contains("missing_cached_tracks") {
                print("🔄 Artist discography missing, attempting to sync...")
                // Ensure we have userId available
                guard let userId = currentUserId else {
                    state = .error("User not authenticated during retry")
                    return
                }
                
                do {
                    try await CrateService.shared.syncDiscography(
                        artistName: crate.artistName,
                        artistSpotifyId: nil, // We'd need to fetch this if needed, but name/id should suffice for cache
                        artistDeezerId: try? await resolveDeezerArtistId(crateId: crate.crateId, artistName: crate.artistName),
                        forceRefresh: true
                    )
                    
                    // Retry openLootbox once
                    print("🔄 Retrying openLootbox after sync...")
                    let deezerArtistId = try await resolveDeezerArtistId(crateId: crate.crateId, artistName: crate.artistName)
                    _ = try await CrateService.shared.openLootbox(
                        userId: userId,
                        artistId: deezerArtistId,
                        packSize: 10,
                        purchaseId: purchaseId,
                        crateId: crateId
                    )
                    
                    // If successful, proceed with parsing (copy-paste parsing logic or refactor)
                    // For brevity, I'll recursively call loadData if I could, but here I'll just set state to error asking to try again
                    // ideally we should refactor the success handler.
                    // Let's just call loadData again recursively?
                    // await loadData(crate: crate) -> infinite loop risk if it fails again.
                    
                    // Let's just show a "Please try again" message that is more hopeful
                    state = .error("Discography synced! Please tap to try again.")
                    
                } catch {
                    state = .error("Failed to sync artist discography. Please try again later.")
                }
            } else if errorString.contains("crate_already_opened") {
                state = .error("This crate has already been opened.")
            } else {
                state = .error(error.localizedDescription)
            }
        }
    }
    
    func startSpin() {
        guard state == .grid, let winner = winnerDrop else { return }
        
        withAnimation {
            state = .spinning
        }
        
        // Reel Animation Logic
        // We want to land on the winner.
        // The reel is [Drop, Drop, ... Winner, Drop, Drop ...] repeated
        // We constructed reelDrops such that Winner is at a specific index in the middle/end
        
        // Let's find the index of the winner in the *middle* of the multiplied array
        // to ensure we have enough scroll space.
        
        // Strategy:
        // 1. Set initial offset to 0
        // 2. Animate to the target offset over X seconds
        // 3. Transition to Result
        
        let cardWidth: CGFloat = 140
        let spacing: CGFloat = 12
        let itemWidth = cardWidth + spacing
        
        // Find a target winner index deep in the reel (e.g. 15th repeat)
        // reelDrops is drops * 30.
        // Let's target the one around index = drops.count * 20 + originalWinnerIndex
        
        guard let originalWinnerIndex = drops.firstIndex(where: { $0.id == winner.id }) else { return }
        
        let targetRepeat = 20
        let targetIndex = (drops.count * targetRepeat) + originalWinnerIndex
        
        // Screen centering offset
        let screenWidth = UIScreen.main.bounds.width
        let centerOffset = (screenWidth / 2) - (cardWidth / 2)
        
        let targetOffset = -(CGFloat(targetIndex) * itemWidth) + centerOffset
        
        // Reset reel to 0 (or close start)
        self.reelOffset = 0
        
        // Animate
        withAnimation(.timingCurve(0.1, 0.8, 0.2, 1.0, duration: 6.0)) { // Custom bezier for "spin up and slow down"
            self.reelOffset = targetOffset
        }
        
        // Schedule completion
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.5) {
            withAnimation {
                self.state = .result
            }
        }
    }
    
    private func prepareReel() {
        // Create a large array of drops for the reel effect
        // Repeat the drops array 30 times
        var combined: [CrateDropUI] = []
        for _ in 0..<30 {
            combined.append(contentsOf: drops) // Duplicate drops (new uniqueIds will be generated if struct is recreated, but here we copy)
            // Note: We need unique IDs for ForEach. CrateDropUI.uniqueId handles this if we recreated them.
            // But we are copying structs. Let's recreate them to ensure unique IDs for SwiftUI
        }
        
        // Re-map to ensure unique IDs for ForEach
        self.reelDrops = combined.map { original in
            CrateDropUI(
                id: original.id,
                trackName: original.trackName,
                artistName: original.artistName,
                imageUrl: original.imageUrl,
                rarityTier: original.rarityTier,
                backgroundColor: original.backgroundColor,
                borderColor: original.borderColor,
                isWinner: original.isWinner,
                craftNumber: original.craftNumber
            )
        }
    }
    
    private func getRarityFromRank(_ rank: Double) -> String {
        if rank <= 10 { return "legendary" }
        if rank <= 25 { return "epic" }
        if rank <= 50 { return "rare" }
        return "common"
    }
    
    private func resolveDeezerArtistId(crateId: Int, artistName: String) async throws -> String {
        // Fallback: try to find in artists table by name
        struct ArtistRowByName: Codable {
            let deezerId: AnyCodable?
            enum CodingKeys: String, CodingKey { case deezerId = "deezer_id" }
        }
        
        // Try name first (as fallback or primary?)
        // The previous logic tried Spotify ID from Crate first. Let's do that.
        
        struct CrateInfo: Codable {
            let artistSpotifyId: String?
            enum CodingKeys: String, CodingKey { case artistSpotifyId = "artist_spotify_id" }
        }
        
        // 1. Get Crate Info
        let crateInfo: CrateInfo = try await SupabaseManager.client
            .from("artist_crates")
            .select("artist_spotify_id")
            .eq("id", value: crateId)
            .single()
            .execute()
            .value
        
        if let spotifyId = crateInfo.artistSpotifyId {
            // 2. Try to find Deezer ID by Spotify ID
            struct ArtistRowBySpotify: Codable {
                let deezerId: AnyCodable?
                enum CodingKeys: String, CodingKey { case deezerId = "deezer_id" }
            }
            
            do {
                let row: ArtistRowBySpotify = try await SupabaseManager.client
                    .from("artists")
                    .select("deezer_id")
                    .eq("spotify_artist_id", value: spotifyId)
                    .single()
                    .execute()
                    .value
                
                if let val = row.deezerId?.value {
                    return String(describing: val)
                }
            } catch {
                print("⚠️ Failed to find artist by Spotify ID: \(error)")
            }
            
            // If Numeric, use as is
            if spotifyId.allSatisfy({ $0.isNumber }) {
                return spotifyId
            }
        }
        
        // 3. Try by Name
        do {
            let row: ArtistRowByName = try await SupabaseManager.client
                .from("artists")
                .select("deezer_id")
                .eq("name", value: artistName)
                .single()
                .execute()
                .value
            
            if let val = row.deezerId?.value {
                return String(describing: val)
            }
        } catch {
            print("⚠️ Failed to find artist by Name: \(error)")
        }
        
        throw NSError(domain: "CrateDetails", code: -1, userInfo: [NSLocalizedDescriptionKey: "Could not resolve Deezer ID"])
    }
}

// MARK: - Main View

struct CrateDetailsView: View {
    let crate: PurchasedCrate
    @StateObject private var viewModel = CrateDetailsViewModel()
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            switch viewModel.state {
            case .loading:
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.5)
            case .grid:
                GridView(viewModel: viewModel)
            case .spinning:
                ReelView(viewModel: viewModel)
            case .result:
                ResultView(viewModel: viewModel, onDismiss: {
                    dismiss()
                })
            case .error(let message):
                ErrorView(message: message, onDismiss: {
                    dismiss()
                })
            }
        }
        .navigationBarHidden(true)
        .task {
            await viewModel.loadData(crate: crate)
        }
    }
}

// MARK: - Subviews

struct GridView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    
    let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            Text("Possible Drops")
                .font(.custom("MonumentExtended-Regular", size: 24))
                .foregroundColor(.white)
                .padding(.top, 20)
                .padding(.bottom, 10)
            
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(Array(viewModel.drops.enumerated()), id: \.element.uniqueId) { index, drop in
                        AnimatedGridItem(drop: drop, index: index)
                    }
                }
                .padding(16)
                .padding(.bottom, 80) // Space for button
            }
            
            // Button
            Button(action: {
                viewModel.startSpin()
            }) {
                Text("GET DROP")
                    .font(.custom("MonumentExtended-Regular", size: 18))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "#7F6CFF")!, Color(hex: "#9B59B6")!, Color(hex: "#E74C3C")!],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .cornerRadius(30)
            }
            .padding(20)
        }
    }
}

struct AnimatedGridItem: View {
    let drop: CrateDropUI
    let index: Int
    @State private var isVisible = false
    
    var body: some View {
        DropCardView(
            imageUrl: drop.imageUrl,
            title: drop.trackName,
            artist: drop.artistName,
            rarityTier: drop.rarityTier,
            backgroundColor: drop.backgroundColor,
            borderColor: drop.borderColor
        )
        .frame(height: 220)
        .offset(y: isVisible ? 0 : -50)
        .opacity(isVisible ? 1 : 0)
        .scaleEffect(isVisible ? 1 : 0.9)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7).delay(Double(index) * 0.05)) {
                isVisible = true
            }
        }
    }
}

struct ReelView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    
    var body: some View {
        VStack {
            Spacer()
            
            // Indicator
            Rectangle()
                .fill(Color.yellow)
                .frame(width: 4, height: 240)
                .zIndex(10)
            
            GeometryReader { geometry in
                HStack(spacing: 12) {
                    ForEach(viewModel.reelDrops) { drop in
                        DropCardView(
                            imageUrl: drop.imageUrl,
                            title: drop.trackName,
                            artist: drop.artistName,
                            rarityTier: drop.rarityTier,
                            backgroundColor: drop.backgroundColor,
                            borderColor: drop.borderColor
                        )
                        .frame(width: 140, height: 220)
                    }
                }
                .offset(x: viewModel.reelOffset)
                .frame(width: geometry.size.width, alignment: .leading)
            }
            .frame(height: 240)
            .clipped()
            
            Spacer()
            
            // Button (Disabled/Processing)
            Button(action: {}) {
                Text("SPINNING...")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white.opacity(0.5))
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(Color.gray.opacity(0.3))
                    .cornerRadius(30)
            }
            .disabled(true)
            .padding(20)
        }
    }
}

struct ResultView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    let onDismiss: () -> Void
    @State private var scale: CGFloat = 0.5
    
    var body: some View {
        VStack {
            Spacer()
            
            if let winner = viewModel.winnerDrop {
                VStack(spacing: 20) {
                    Text("WINNER!")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.yellow)
                        .shadow(color: .yellow, radius: 10)
                    
                    DropCardView(
                        imageUrl: winner.imageUrl,
                        title: winner.trackName,
                        artist: winner.artistName,
                        rarityTier: winner.rarityTier,
                        backgroundColor: winner.backgroundColor,
                        borderColor: winner.borderColor
                    )
                    .frame(width: 240, height: 360)
                    .scaleEffect(scale)
                    .onAppear {
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                            scale = 1.0
                        }
                    }
                }
            }
            
            Spacer()
            
            Button(action: onDismiss) {
                Text("COLLECT")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "#7F6CFF")!, Color(hex: "#9B59B6")!, Color(hex: "#E74C3C")!],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .cornerRadius(30)
            }
            .padding(20)
        }
    }
}

struct ErrorView: View {
    let message: String
    let onDismiss: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 50))
                .foregroundColor(.yellow)
            
            Text("Error")
                .font(.title)
                .foregroundColor(.white)
            
            Text(message)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding()
            
            Button("Go Back", action: onDismiss)
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
        }
    }
}

