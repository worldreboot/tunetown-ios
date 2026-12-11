import SwiftUI
import AuthenticationServices
import Supabase
import CryptoKit
import QuartzCore

struct SplashScreen: View {
    @Binding var isAuthenticated: Bool
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var currentNonce: String?
    @State private var featuredCards: [UserCard] = []
    @State private var isLoadingCards = false // Set to false since we're using hardcoded cards
    @StateObject private var carouselController = CarouselAnimationController()

    /// As wide as a card in the Library grid (two columns), so the cards read at the same size.
    static var carouselCardWidth: CGFloat {
        let screenWidth = UIScreen.main.bounds.width
        return (screenWidth - 16) / 2 - 8
    }

    /// Short phones (iPhone SE and similar) get less spacing so the sign-in button stays on screen.
    private var isShortScreen: Bool { UIScreen.main.bounds.height < 700 }
    
    var body: some View {
        ZStack {
            LinearGradient(gradient: Gradient(colors: [.black, .black]), startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header
                HStack {
                    CachedAsyncImage(url: Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png")) { image in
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
                .padding(.top, isShortScreen ? 24 : 60)
                .padding(.bottom, isShortScreen ? 12 : 40)
                
                // Card Carousel - Animated Horizontal Scroll
                if isLoadingCards || featuredCards.isEmpty {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .frame(height: 400)
                } else {
                    let cardWidth = SplashScreen.carouselCardWidth
                    let cardHeight = cardWidth * 1.6
                    let spacing: CGFloat = 16
                    let itemWidth = cardWidth + spacing
                    let totalWidth = itemWidth * CGFloat(featuredCards.count)
                    // Add extra height for card effects:
                    // - Badge extends ~12px above card + glow effect (~20px more) = ~35px top
                    // - Epic aura blur radius 35px + shadow = ~50px bottom
                    let topEffectPadding: CGFloat = 35
                    let bottomEffectPadding: CGFloat = 50
                    // Legacy values kept for CarouselStrip compatibility (though not used internally anymore)
                    let auraPadding: CGFloat = bottomEffectPadding
                    let badgePadding: CGFloat = topEffectPadding
                    // Total carousel height = card height + effect paddings + some margin for the text overlay
                    let carouselHeight: CGFloat = cardHeight + topEffectPadding + bottomEffectPadding + 40
                    
                    ZStack(alignment: .top) {
                        CarouselStrip(
                            featuredCards: featuredCards,
                            scrollOffset: carouselController.scrollOffset,
                            cardWidth: cardWidth,
                            cardHeight: cardHeight,
                            spacing: spacing,
                            carouselHeight: carouselHeight,
                            badgePadding: badgePadding,
                            auraPadding: auraPadding
                        )
                        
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
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onAppear {
                        // Start animation when view appears
                        if totalWidth > 0 && !featuredCards.isEmpty {
                            carouselController.startAnimation(
                                totalWidth: totalWidth,
                                scrollDuration: 90.0
                            )
                            print("🎠 [SplashScreen] Carousel started with \(featuredCards.count) cards, totalWidth: \(totalWidth)")
                        } else {
                            print("⚠️ [SplashScreen] Carousel not started - cards: \(featuredCards.count), totalWidth: \(totalWidth)")
                        }
                    }
                    .onChange(of: featuredCards.count) { count in
                        // Restart animation when cards are loaded
                        if count > 0 {
                            let cardWidth = SplashScreen.carouselCardWidth
                            let spacing: CGFloat = 16
                            let itemWidth = cardWidth + spacing
                            let newTotalWidth = itemWidth * CGFloat(count)
                            
                            if newTotalWidth > 0 {
                                carouselController.startAnimation(
                                    totalWidth: newTotalWidth,
                                    scrollDuration: 90.0
                                )
                                print("🎠 [SplashScreen] Carousel restarted with \(count) cards")
                            }
                        }
                    }
                    .onDisappear {
                        Task { @MainActor in
                            carouselController.stopAnimation()
                        }
                    }
                    .padding(.top, isShortScreen ? 0 : 20)
                    .padding(.bottom, isShortScreen ? 12 : 40)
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
                .padding(.bottom, isShortScreen ? 24 : 50)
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
            // Use hardcoded cards for immediate loading
            debugAuth("SplashScreen appeared")
            loadHardcodedCards()
        }
        .onChange(of: isLoading) { newValue in
            debugAuth("local isLoading changed to \(newValue)")
        }
        .onChange(of: isAuthenticated) { newValue in
            debugAuth("binding isAuthenticated changed to \(newValue)")
        }
    }
    
    // Hardcoded cards for immediate loading (using actual backend data)
    private func loadHardcodedCards() {
        // Raw data from backend - will be converted to UserCard format
        let rawCards: [(trackId: String, title: String, coverUrl: String, rarity: String, bgColor: String, borderColor: String, albumSpotifyId: String, rarityScore: Double, artistName: String)] = [
            ("7CyPwkp0oE8Ro9Dd5CUDjW", "One Of The Girls (with JENNIE, Lily Rose Depp)", "https://i.scdn.co/image/ab67616d0000b273b0dd6a5cd1dec96c4119c262", "legendary", "#3c4948", "#303a3a", "7tzVd1fwkxsorytCBjEJkU", 91.99999993228319, "The Weeknd"),
            ("7MXVkk9YMctZqd1Srtv4MB", "Starboy", "https://i.scdn.co/image/ab67616d0000b2734718e2b124f79258be7bc452", "legendary", "#150a17", "#110812", "2ODvWsOgouMbaA5xf0RkJe", 91.0, "The Weeknd"),
            ("0FIDCNYYjNvPVimz5icugS", "Timeless (feat Playboi Carti)", "https://i.scdn.co/image/ab67616d0000b273982320da137d0de34410df61", "legendary", "#1f130a", "#190f08", "3OxfaVgvTxUTy7276t7SPU", 90.96797584168793, "The Weeknd"),
            ("1oAwsWBovWRIp7qLMGPIet", "Apocalypse", "https://i.scdn.co/image/ab67616d0000b273dfed999f959177dfc4f33cdc", "legendary", "#141414", "#101010", "5chTLnnxlxQVAgEv6YbEBe", 90.0, "Cigarettes After Sex"),
            ("0VjIjW4GlUZAMYd2vXMi3b", "Blinding Lights", "https://i.scdn.co/image/ab67616d0000b2738863bc11d2aa12b54f5aeb36", "legendary", "#201d12", "#1a170e", "4yP0hdKOZPNshxUOjY0cZj", 90.0, "The Weeknd"),
            ("0yuAWlxq59xT3agQ965OxE", "Sunsetz", "https://i.scdn.co/image/ab67616d0000b273dfed999f959177dfc4f33cdc", "rare", "#141414", "#101010", "5chTLnnxlxQVAgEv6YbEBe", 86.0, "Cigarettes After Sex"),
            ("2KhrPRV0V1FS2l4eQMJUWt", "Sweet", "https://i.scdn.co/image/ab67616d0000b273dfed999f959177dfc4f33cdc", "rare", "#141414", "#101010", "5chTLnnxlxQVAgEv6YbEBe", 85.0, "Cigarettes After Sex"),
            ("2xGjfbXZnI8uQDhukoQURQ", "K.", "https://i.scdn.co/image/ab67616d0000b273dfed999f959177dfc4f33cdc", "rare", "#141414", "#101010", "5chTLnnxlxQVAgEv6YbEBe", 85.0, "Cigarettes After Sex"),
            ("2BwO5K8Q7EPAJSGze3AAh9", "Manchild", "https://i.scdn.co/image/ab67616d0000b273b1863bf95557ea7f357c4947", "rare", "#3c201e", "#301a18", "1aqg30bNvLSWgShZgX4oop", 84.45273380497244, "Sabrina Carpenter"),
            ("2tHwzyyOLoWSFqYNjeVMzj", "Please Please Please", "https://i.scdn.co/image/ab67616d0000b273fd8d7a8d96871e791cb1f626", "rare", "#2c5094", "#234076", "3iPSVi54hsacKKl1xIR2eH", 83.99906808339186, "Sabrina Carpenter"),
            ("4tVVmShMF2PYdLqcejrsy2", "Goodbye", "https://i.scdn.co/image/ab67616d0000b273b1863bf95557ea7f357c4947", "uncommon", "#3c201e", "#301a18", "1aqg30bNvLSWgShZgX4oop", 78.45273380497244, "Sabrina Carpenter"),
            ("5B3GZOZYXNzWpUXQC42hxZ", "Sugar Talking", "https://i.scdn.co/image/ab67616d0000b273b1863bf95557ea7f357c4947", "uncommon", "#3c201e", "#301a18", "1aqg30bNvLSWgShZgX4oop", 78.45273380497244, "Sabrina Carpenter"),
            ("1PdUyYYw9sGU0yhLrpeHKt", "Never Getting Laid", "https://i.scdn.co/image/ab67616d0000b273b1863bf95557ea7f357c4947", "uncommon", "#3c201e", "#301a18", "1aqg30bNvLSWgShZgX4oop", 77.45273380497244, "Sabrina Carpenter"),
            ("6wkYQMrFfb0huLB5Qn19Iv", "We Almost Broke Up Again Last Night", "https://i.scdn.co/image/ab67616d0000b273b1863bf95557ea7f357c4947", "uncommon", "#3c201e", "#301a18", "1aqg30bNvLSWgShZgX4oop", 76.45273380497244, "Sabrina Carpenter"),
            ("5ocSQW5sIUIOFojwXEz9Ki", "Supernatural", "https://i.scdn.co/image/ab67616d0000b2737e1eeb0d7cc374a168369c80", "uncommon", "#896e20", "#6e581a", "1FVw30SoC91lq1UZ6N9rwN", 75.99980222848555, "NewJeans"),
            ("3hjWG1Wj0sXPXknoVTFCg6", "Dreaming of You", "https://i.scdn.co/image/ab67616d0000b273f20d15ff288e94492f7097eb", "common", "#737474", "#5c5d5d", "7Li2N39grodaHIg2QU7MSk", 67.0, "Cigarettes After Sex"),
            ("5AESgkEOkftzxGqIgqR0bt", "Dark Vacay", "https://i.scdn.co/image/ab67616d0000b273967004d2f641e38309a0b547", "common", "#272727", "#1f1f1f", "2nVPmbiBiR3CrAqDnw1inZ", 66.99963202611887, "Cigarettes After Sex"),
            ("2FW8dx8DPQjEBLOa3nIzNy", "I'm a Firefighter", "https://i.scdn.co/image/ab67616d0000b273f20d15ff288e94492f7097eb", "common", "#737474", "#5c5d5d", "7Li2N39grodaHIg2QU7MSk", 66.0, "Cigarettes After Sex"),
            ("4sjTEUQidmfdKzJ5YclilU", "Motion Picture Soundtrack", "https://i.scdn.co/image/ab67616d0000b273c1193bd23ab3d5ba57385466", "common", "#6b6b6b", "#565656", "0XZCWjwVhd4avyPV8UydhA", 65.99999676289754, "Cigarettes After Sex"),
            ("3xQgvGwf3KnaYry1bPsQIb", "Silver Sable", "https://i.scdn.co/image/ab67616d0000b273967004d2f641e38309a0b547", "common", "#272727", "#1f1f1f", "2nVPmbiBiR3CrAqDnw1inZ", 65.99963202611887, "Cigarettes After Sex")
        ]

        // Convert to UserCard format and arrange so epic is at position 5
        var allCards: [UserCard] = rawCards.map { raw in
            let trackIdHash = abs(raw.trackId.hashValue)
            return UserCard(
                id: trackIdHash,
                imageUrl: raw.coverUrl,
                trackName: raw.title,
                artistName: raw.artistName,
                rarityTier: normalizeRarity(raw.rarity),
                craftNumber: normalizeRarity(raw.rarity) == "epic" ? 42 : nil,
                paletteAlbumSpotifyId: raw.albumSpotifyId,
                albumArtPalettes: AlbumArtPalettes(backgroundColor: raw.bgColor, borderColor: raw.borderColor),
                droppedAt: nil
            )
        }
        
        // Separate epic cards from others
        var epicCards: [UserCard] = []
        var otherCards: [UserCard] = []
        for card in allCards {
            if normalizeRarity(card.rarityTier) == "epic" {
                epicCards.append(card)
            } else {
                otherCards.append(card)
            }
        }
        
        // Shuffle non-epic cards
        otherCards.shuffle()
        
        // Arrange: first 4 cards, then epic at position 5, then rest
        var arrangedCards: [UserCard] = []
        arrangedCards.append(contentsOf: Array(otherCards.prefix(4)))
        if let epicCard = epicCards.first {
            arrangedCards.append(epicCard) // 5th card is epic
        }
        arrangedCards.append(contentsOf: Array(otherCards.dropFirst(4)))
        
        // Ensure we have 20 cards
        if arrangedCards.count < 20 {
            let remaining = allCards.filter { card in
                !arrangedCards.contains { $0.id == card.id }
            }
            arrangedCards.append(contentsOf: Array(remaining.shuffled().prefix(20 - arrangedCards.count)))
        }
        
        featuredCards = Array(arrangedCards.prefix(20))
    }
    
    // Original async fetch function - kept for reference but not used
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
    
    
    
    func handleAppleSignInResult(_ result: Result<ASAuthorization, Error>) {
        debugAuth("handleAppleSignInResult entered")
        switch result {
        case .success(let authResults):
            debugAuth("Apple authorization succeeded; starting Supabase sign-in")
            isLoading = true
            Task {
                await logSignInStillRunning(after: 8)
            }

            Task {
                do {
                    debugAuth("extracting Apple credential")
                    guard let credential = authResults.credential as? ASAuthorizationAppleIDCredential,
                          let idToken = credential.identityToken,
                          let idTokenString = String(data: idToken, encoding: .utf8) else {
                        throw AuthError.missingIdToken
                    }
                    
                    // Sign in with Supabase. This call can otherwise leave the UI in a
                    // permanent loading state if the network/auth request never returns.
                    debugAuth("Supabase signInWithIdToken starting, hasNonce=\(currentNonce != nil)")
                    let session = try await withTimeout(seconds: 12, timeoutError: AuthError.supabaseTokenExchangeTimedOut) {
                        try await signInWithSupabase(idTokenString: idTokenString, nonce: currentNonce)
                    }
                    debugAuth("Supabase signInWithIdToken finished")
                    EventLogger.log("signed_in", [
                        "new_account": .bool(Date().timeIntervalSince(session.user.createdAt) < 120),
                        "from": .string("splash"),
                    ])
                    
                    // Identify user with Superwall for webhook mapping
                    // Reset first to clear any cached user ID (important after account deletion/switching)
                    let userId = session.user.id.uuidString
                    debugAuth("Superwall identify starting userId=\(userId)")
                    SuperwallManager.shared.identifyUser(supabaseUserId: userId, resetFirst: true)
                    
                    await MainActor.run {
                        debugAuth("clearing local sign-in loading and setting authenticated binding")
                        isLoading = false
                        isAuthenticated = true
                    }
                } catch {
                    debugAuth("sign-in failed: \(error.localizedDescription)")
                    await MainActor.run {
                        isLoading = false
                        errorMessage = error.localizedDescription
                    }
                }
            }
        case .failure(let error):
            debugAuth("Apple authorization failed: \(error.localizedDescription)")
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

    enum AuthError: LocalizedError {
        case missingIdToken
        case supabaseTokenExchangeTimedOut

        var errorDescription: String? {
            switch self {
            case .missingIdToken:
                return "Apple did not return an identity token. Please try again."
            case .supabaseTokenExchangeTimedOut:
                return "Sign in timed out while contacting Supabase. Please check your connection and try again."
            }
        }
    }

    private func signInWithSupabase(idTokenString: String, nonce: String?) async throws -> Session {
        if let nonce {
            return try await SupabaseManager.client.auth.signInWithIdToken(
                credentials: .init(provider: .apple, idToken: idTokenString, nonce: nonce)
            )
        }

        return try await SupabaseManager.client.auth.signInWithIdToken(
            credentials: .init(provider: .apple, idToken: idTokenString)
        )
    }

    private func withTimeout<Value>(
        seconds: UInt64,
        timeoutError: Error,
        operation: @escaping () async throws -> Value
    ) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask {
                try await operation()
            }

            group.addTask {
                try await Task.sleep(nanoseconds: seconds * 1_000_000_000)
                throw timeoutError
            }

            guard let value = try await group.next() else {
                throw timeoutError
            }

            group.cancelAll()
            return value
        }
    }

    @MainActor
    private func logSignInStillRunning(after seconds: UInt64) async {
        try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
        guard isLoading else { return }
        debugAuth("sign-in overlay still loading after \(seconds)s")
    }

    private func debugAuth(_ message: String) {
        Task { @MainActor in
            print("🧭 [SplashScreen] \(message) | localLoading=\(isLoading) bindingAuthenticated=\(isAuthenticated) hasNonce=\(currentNonce != nil) error=\(errorMessage ?? "nil")")
        }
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

// MARK: - Carousel Strip Component
struct CarouselStrip: View {
    let featuredCards: [UserCard]
    let scrollOffset: CGFloat
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let spacing: CGFloat
    let carouselHeight: CGFloat
    let badgePadding: CGFloat
    let auraPadding: CGFloat
    
    // View recycling logic
    private func calculateVisibleRange(offset: CGFloat, screenWidth: CGFloat, itemWidth: CGFloat, totalCards: Int) -> Range<Int> {
        // Guard against invalid inputs
        guard totalCards > 0, itemWidth > 0, screenWidth > 0 else {
            if totalCards > 0 { return 0..<min(10, totalCards) }
            return 0..<0
        }
        
        let padding = 5
        let leftVisibleBound = -offset
        let rightVisibleBound = -offset + screenWidth
        
        let leftCardIndex = Int((leftVisibleBound - CGFloat(padding) * itemWidth) / itemWidth)
        let rightCardIndex = Int((rightVisibleBound + CGFloat(padding) * itemWidth) / itemWidth) + 1
        
        var lowerBound = max(0, leftCardIndex)
        var upperBound = min(totalCards, max(lowerBound + 1, rightCardIndex))
        
        if lowerBound >= upperBound {
            lowerBound = 0
            upperBound = min(10, totalCards)
        }
        
        guard lowerBound < upperBound && upperBound <= totalCards else {
            return 0..<min(10, totalCards)
        }
        
        return lowerBound..<upperBound
    }
    
    var body: some View {
        // Extra space needed for effects: badge extends ~30px above, aura extends ~40px below
        let topEffectPadding: CGFloat = 35 // For badge + glow effects
        let bottomEffectPadding: CGFloat = 50 // For epic aura blur (radius 35 + margin)
        let effectCardHeight = cardHeight + topEffectPadding + bottomEffectPadding
        
        ZStack {
            GeometryReader { geometry in
                let screenWidth = max(geometry.size.width, UIScreen.main.bounds.width)
                let allCards = featuredCards + featuredCards + featuredCards
                let itemWidth = cardWidth + spacing
                
                let visibleRange = calculateVisibleRange(
                    offset: scrollOffset,
                    screenWidth: screenWidth,
                    itemWidth: itemWidth,
                    totalCards: allCards.count
                )
                
                HStack(alignment: .top, spacing: spacing) {
                    // Spacer for cards before visible range
                    if visibleRange.lowerBound > 0 {
                        Color.clear
                            .frame(width: CGFloat(visibleRange.lowerBound) * itemWidth, height: effectCardHeight)
                    }
                    
                    // Only render visible cards
                    ForEach(visibleRange, id: \.self) { index in
                        if index < allCards.count {
                            CardView(
                                card: allCards[index],
                                cardWidth: cardWidth,
                                cardHeight: cardHeight,
                                onPress: {},
                                enableScrollAnimation: true,
                                enable3DGestures: false,
                                repeatsTitleSlide: true
                            )
                            // Give cards enough vertical space for effects without clipping
                            .frame(width: cardWidth, height: effectCardHeight, alignment: .center)
                            // drawingGroup causes clipping - only use on non-epic cards
                            // Remove drawingGroup entirely to allow effects to render properly
                        }
                    }
                    
                    // Spacer for cards after visible range
                    if visibleRange.upperBound < allCards.count {
                        Color.clear
                            .frame(width: CGFloat(allCards.count - visibleRange.upperBound) * itemWidth, height: effectCardHeight)
                    }
                }
                .offset(x: scrollOffset)
                // Use minWidth to ensure container is at least screen width, alignment leading
                .frame(minWidth: geometry.size.width, alignment: .leading)
                .padding(.leading, cardWidth / 2) // Maintain left padding
                // Add significant right padding to prevent clipping of last card
                .padding(.trailing, cardWidth * 2) 
            }
            // NO clipping here - allow overflow
        }
        .frame(height: carouselHeight)
    }
}

// MARK: - Carousel Animation Controller

@MainActor
class CarouselAnimationController: ObservableObject {
    @Published var scrollOffset: CGFloat = 0
    
    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var currentOffset: CGFloat = 0
    private var totalWidth: CGFloat = 0
    private var scrollSpeedPerSecond: CGFloat = 0
    
    // Cache screen dimensions for performance
    private let screenCenter: CGFloat = UIScreen.main.bounds.width / 2
    private let cardWidth: CGFloat = SplashScreen.carouselCardWidth
    private let firstCardCenter: CGFloat = SplashScreen.carouselCardWidth / 2
    
    // Cache reset threshold calculation
    private var resetThreshold: CGFloat = 0
    private var resetOffset: CGFloat = 0
    
    func startAnimation(totalWidth: CGFloat, scrollDuration: TimeInterval) {
        stopAnimation()
        
        guard totalWidth > 0 else { return }
        
        self.totalWidth = totalWidth
        // Pre-calculate reset values for performance
        self.resetThreshold = -totalWidth * 2 + screenCenter - firstCardCenter
        self.resetOffset = -totalWidth + screenCenter - firstCardCenter
        
        // Calculate initial offset with centering
        self.currentOffset = resetOffset
        self.scrollSpeedPerSecond = totalWidth / scrollDuration
        self.scrollOffset = currentOffset
        self.lastTimestamp = CACurrentMediaTime()
        
        // Create display link target - call directly (we're already on main thread)
        let target = DisplayLinkTarget { [weak self] timestamp in
            // Direct call for best performance - no Task wrapper needed
            guard let self = self else { return }
            self.updateAnimation(timestamp: timestamp)
        }
        
        // Use CADisplayLink for frame-perfect sync with display refresh rate
        let link = CADisplayLink(target: target, selector: #selector(DisplayLinkTarget.tick(_:)))
        
        // Use maximum available frame rate (0 = system default, typically 120Hz on ProMotion displays)
        link.preferredFramesPerSecond = 0
        
        // Add to common modes so it continues during scrolling and other interactions
        link.add(to: .main, forMode: .common)
        
        self.displayLink = link
    }
    
    func stopAnimation() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = 0
    }
    
    private func updateAnimation(timestamp: CFTimeInterval) {
        guard lastTimestamp > 0 else {
            lastTimestamp = timestamp
            return
        }
        
        let deltaTime = timestamp - lastTimestamp
        lastTimestamp = timestamp
        
        // Update scroll offset based on actual elapsed time (smooth regardless of frame rate)
        currentOffset -= scrollSpeedPerSecond * CGFloat(deltaTime)
        
        // Reset to middle set when we've scrolled through one full set (seamless loop)
        // Use pre-calculated values for better performance
        if currentOffset <= resetThreshold {
            currentOffset = resetOffset
        }
        
        // Update published property - SwiftUI will batch updates efficiently
        scrollOffset = currentOffset
    }
    
    deinit {
        // Cleanup - CADisplayLink.invalidate() is thread-safe
        // Even though deinit runs on main actor, this is safe
        displayLink?.invalidate()
    }
}

// Helper class to bridge CADisplayLink target to Swift
private class DisplayLinkTarget: NSObject {
    let callback: (CFTimeInterval) -> Void
    
    init(callback: @escaping (CFTimeInterval) -> Void) {
        self.callback = callback
    }
    
    @objc func tick(_ displayLink: CADisplayLink) {
        callback(displayLink.timestamp)
    }
}

#Preview {
    SplashScreen(isAuthenticated: .constant(false))
}
