import SwiftUI
import AuthenticationServices
import Supabase
import CryptoKit

struct SplashScreen: View {
    @Binding var isAuthenticated: Bool
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var currentNonce: String?
    @State private var featuredCards: [UserCard] = []
    @State private var isLoadingCards = true
    @State private var scrollOffset: CGFloat = 0
    @State private var carouselTimer: Timer?
    
    var body: some View {
        ZStack {
            LinearGradient(gradient: Gradient(colors: [.black, .black]), startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            
            VStack {
                // Header
                HStack {
                    AsyncImage(url: Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png")) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } placeholder: {
                        Image(systemName: "music.note.circle.fill")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .foregroundColor(.white)
                    }
                    .frame(width: 40, height: 40)
                    
                    Text("tune64")
                        .font(.monumentExtended(size: 32))
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .tracking(1)
                }
                .padding(.top, 60)
                
                // Card Carousel - Animated Horizontal Scroll
                if isLoadingCards || featuredCards.isEmpty {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .frame(height: 400)
                } else {
                    let cardWidth = min(UIScreen.main.bounds.width * 0.35, 140)
                    let cardHeight = min(UIScreen.main.bounds.width * 0.35 * 1.6, 224)
                    let spacing: CGFloat = 16
                    let itemWidth = cardWidth + spacing
                    let totalWidth = itemWidth * CGFloat(featuredCards.count)
                    // Add extra height for epic card aura (aura extends ~20px above and below)
                    let auraPadding: CGFloat = 40
                    let carouselHeight: CGFloat = 300 + auraPadding
                    
                    ZStack(alignment: .top) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: spacing) {
                                // Duplicate cards multiple times for seamless loop
                                ForEach(featuredCards + featuredCards + featuredCards) { card in
                                    CardView(
                                        card: card,
                                        cardWidth: cardWidth,
                                        cardHeight: cardHeight,
                                        onPress: {},
                                        enableScrollAnimation: true,
                                        enable3DGestures: false
                                    )
                                }
                            }
                            .offset(x: scrollOffset)
                            .padding(.vertical, auraPadding / 2) // Add vertical padding for aura
                        }
                        .disabled(true) // Disable user interaction
                        .frame(height: carouselHeight)
                        
                        // Overlaid text on top of carousel - split into 3 lines
                        VStack(spacing: 6) {
                            Text("Collect")
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                            Text("& trade")
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                            Text("your songs.")
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 20)
                    }
                    .frame(height: carouselHeight)
                    .onAppear {
                        // Start from the middle set
                        scrollOffset = -totalWidth
                        startCarouselAnimation(totalWidth: totalWidth)
                    }
                    .onDisappear {
                        stopCarouselAnimation()
                    }
                }
                
                // Auth Buttons
                VStack(spacing: 16) {
                    // Apple Sign In
                    SignInWithAppleButton(.signIn) { request in
                        // Generate nonce synchronously (not using actor-isolated method)
                        let nonce = generateRandomNonce()
                        currentNonce = nonce
                        request.requestedScopes = [.fullName, .email]
                        request.nonce = sha256(nonce)
                    } onCompletion: { result in
                        handleAppleSignInResult(result)
                    }
                    .signInWithAppleButtonStyle(.whiteOutline)
                    .frame(height: 50)
                    .cornerRadius(30)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 50)
            }
            
            if isLoading {
                Color.black.opacity(0.5).ignoresSafeArea()
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            }
            
            if let error = errorMessage {
                VStack {
                    Spacer()
                    Text(error)
                        .foregroundColor(.white)
                        .padding()
                        .background(Color.red.opacity(0.8))
                        .cornerRadius(10)
                        .padding(.bottom, 20)
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        errorMessage = nil
                    }
                }
            }
        }
        .onAppear {
            Task {
                await fetchFeaturedCards()
            }
        }
    }
    
    private func fetchFeaturedCards() async {
        isLoadingCards = true
        do {
            // Fetch featured cards from spotify_artist_tracks
            // Join with spotify_artists to get artist name
            struct SpotifyTrackResponse: Codable {
                let trackId: String
                let title: String
                let coverUrl: String?
                let rarity: String?
                let backgroundColor: String?
                let borderColor: String?
                let albumSpotifyId: String?
                let rarityScore: Double?
                let artist: SpotifyArtistInfo?
                
                enum CodingKeys: String, CodingKey {
                    case trackId = "track_id"
                    case title
                    case coverUrl = "cover_url"
                    case rarity
                    case backgroundColor = "background_color"
                    case borderColor = "border_color"
                    case albumSpotifyId = "album_spotify_id"
                    case rarityScore = "rarity_score"
                    case artist = "spotify_artists"
                }
            }
            
            struct SpotifyArtistInfo: Codable {
                let name: String
            }
            
            // Fetch a mix of all rarities
            // Get some from each rarity tier
            // Note: Database stores "legendary" for epic cards, not "epic"
            let rarityTiers = ["legendary", "rare", "uncommon", "common"]
            var allCards: [UserCard] = []
            
            for rarity in rarityTiers {
                let response: [SpotifyTrackResponse] = try await SupabaseManager.client
                    .from("spotify_artist_tracks")
                    .select("""
                        track_id,
                        title,
                        cover_url,
                        rarity,
                        background_color,
                        border_color,
                        album_spotify_id,
                        rarity_score,
                        spotify_artists (
                            name
                        )
                    """)
                    .eq("rarity", value: rarity)
                    .order("rarity_score", ascending: false)
                    .limit(5) // Get 5 from each rarity
                    .execute()
                    .value
                
                let cards = response.compactMap { track -> UserCard? in
                    // Convert track_id (String) to Int by hashing
                    let trackIdHash = abs(track.trackId.hashValue)
                    
                    // Get artist name from join or use fallback
                    let artistName = track.artist?.name ?? "Unknown Artist"
                    
                    // Skip if no cover URL
                    guard let coverUrl = track.coverUrl, !coverUrl.isEmpty else { return nil }
                    
                    // Create palette from colors
                    let palettes: AlbumArtPalettes?
                    if let bgColor = track.backgroundColor, let borderCol = track.borderColor {
                        palettes = AlbumArtPalettes(
                            backgroundColor: bgColor,
                            borderColor: borderCol
                        )
                    } else {
                        palettes = nil
                    }
                    
                    return UserCard(
                        id: trackIdHash,
                        imageUrl: coverUrl,
                        trackName: track.title,
                        artistName: artistName,
                        rarityTier: normalizeRarity(track.rarity),
                        craftNumber: nil, // Not available in spotify_artist_tracks
                        paletteAlbumSpotifyId: track.albumSpotifyId,
                        albumArtPalettes: palettes,
                        droppedAt: nil // Not available in spotify_artist_tracks
                    )
                }
                
                allCards.append(contentsOf: cards)
            }
            
            // Arrange cards so the 5th card is epic
            var arrangedCards: [UserCard] = []
            var epicCards: [UserCard] = []
            var otherCards: [UserCard] = []
            
            // Separate epic cards from others
            for card in allCards {
                if normalizeRarity(card.rarityTier) == "epic" {
                    epicCards.append(card)
                } else {
                    otherCards.append(card)
                }
            }
            
            // Shuffle non-epic cards
            otherCards.shuffle()
            
            // Ensure we have at least one epic card
            guard let epicCard = epicCards.first else {
                // If no epic cards, just use shuffled cards
                await MainActor.run {
                    featuredCards = Array(allCards.shuffled().prefix(20))
                    isLoadingCards = false
                }
                return
            }
            
            // Build the arrangement: first 4 cards, then epic at position 5, then rest
            arrangedCards.append(contentsOf: Array(otherCards.prefix(4)))
            arrangedCards.append(epicCard) // 5th card is epic
            arrangedCards.append(contentsOf: Array(otherCards.dropFirst(4)))
            
            // If we have more cards, add them (shuffled)
            if arrangedCards.count < 20 {
                let remaining = allCards.filter { card in
                    !arrangedCards.contains { $0.id == card.id }
                }
                arrangedCards.append(contentsOf: Array(remaining.shuffled().prefix(20 - arrangedCards.count)))
            }
            
            await MainActor.run {
                // Take up to 20 cards with epic at position 5
                featuredCards = Array(arrangedCards.prefix(20))
                isLoadingCards = false
            }
        } catch {
            print("Error fetching featured cards: \(error)")
            await MainActor.run {
                isLoadingCards = false
                // Continue with empty cards - will show fallback UI
            }
        }
    }
    
    private func startCarouselAnimation(totalWidth: CGFloat) {
        stopCarouselAnimation()
        
        guard totalWidth > 0 else { return }
        
        let scrollDuration: TimeInterval = 30.0 // 30 seconds to scroll through one set of cards
        let framesPerSecond: Double = 60.0
        let frameInterval = 1.0 / framesPerSecond
        let scrollSpeed = totalWidth / scrollDuration / framesPerSecond // pixels per frame
        
        // Start from the middle set (second set of duplicated cards)
        scrollOffset = -totalWidth
        
        carouselTimer = Timer.scheduledTimer(withTimeInterval: frameInterval, repeats: true) { [self] timer in
            scrollOffset -= scrollSpeed
            
            // Reset to middle set when we've scrolled through one full set
            if scrollOffset <= -totalWidth * 2 {
                scrollOffset = -totalWidth
            }
        }
    }
    
    private func stopCarouselAnimation() {
        carouselTimer?.invalidate()
        carouselTimer = nil
    }
    
    
    func handleAppleSignInResult(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authResults):
            isLoading = true
            Task {
                do {
                    guard let credential = authResults.credential as? ASAuthorizationAppleIDCredential,
                          let idToken = credential.identityToken,
                          let idTokenString = String(data: idToken, encoding: .utf8) else {
                        throw AuthError.missingIdToken
                    }
                    
                    // Sign in with Supabase
                    if let nonce = currentNonce {
                        let _ = try await SupabaseManager.client.auth.signInWithIdToken(credentials: .init(provider: .apple, idToken: idTokenString, nonce: nonce))
                    } else {
                        let _ = try await SupabaseManager.client.auth.signInWithIdToken(credentials: .init(provider: .apple, idToken: idTokenString))
                    }
                    
                    // Identify user with Superwall for webhook mapping
                    // Reset first to clear any cached user ID (important after account deletion/switching)
                    if let user = try? await SupabaseManager.client.auth.session.user {
                        SuperwallManager.shared.identifyUser(supabaseUserId: user.id.uuidString, resetFirst: true)
                    }
                    
                    await MainActor.run {
                        isLoading = false
                        isAuthenticated = true
                    }
                } catch {
                    await MainActor.run {
                        isLoading = false
                        errorMessage = error.localizedDescription
                    }
                }
            }
        case .failure(let error):
            // Handle user cancellation gracefully
            let nsError = error as NSError
            if nsError.domain == "com.apple.AuthenticationServices.AuthorizationError" && nsError.code == 1000 {
                // User canceled - don't show error message
                isLoading = false
                return
            }
            if nsError.domain == "AKAuthenticationError" && nsError.code == -7026 {
                // User canceled or dismissed - don't show error message
                isLoading = false
                return
            }
            // For other errors, show the message
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }
    
    enum AuthError: Error {
        case missingIdToken
    }
    
    private func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashedData = SHA256.hash(data: inputData)
        return hashedData.compactMap { String(format: "%02x", $0) }.joined()
    }
    
    private func generateRandomNonce() -> String {
        // Generate random nonce synchronously (not actor-isolated)
        let length = 32
        let letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        return String((0..<length).map { _ in letters.randomElement()! })
    }
}



#Preview {
    SplashScreen(isAuthenticated: .constant(false))
}
