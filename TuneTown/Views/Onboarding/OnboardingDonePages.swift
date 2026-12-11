import SwiftUI
import UIKit

/// The end of the tutorial: eight short screens, one for each part of the game the player now has
/// (play for coins, the goal bar, the Artist Shop, opening packs, the collection, artist
/// leaderboards, the profile space, trading). Each shows the app's own view for
/// that part, moving by itself with sample data. Nothing here reads or changes the account.
struct OnboardingDoneView: View {
    /// The artist the player picked: their name and pack are used where a goal is shown.
    let artist: ArtistCrate?
    /// Artists for the shop screen's search.
    let suggested: [ArtistCrate]
    let onFinish: () -> Void

    @State private var page = 0
    private let pageCount = 8

    private var artistName: String { artist?.artistName ?? "artist" }

    private var title: String {
        switch page {
        case 0: return "Play any card you own"
        case 1: return "Fill the bar, get a pack"
        case 2: return "Any artist, in the shop"
        case 3: return "Tear open your packs"
        case 4: return "Build your collection"
        case 5: return "Climb the leaderboards"
        case 6: return "Make your space yours"
        default: return "Trade with other players"
        }
    }

    private var text: String {
        switch page {
        case 0: return "Every card is a song you can play, and every run pays coins."
        case 1: return "Coins fill the bar on Home. A full bar is a free \(artistName) pack."
        case 2: return "Search the Artist Shop for anyone you like. Coins buy their pack."
        case 3: return "Tap a pack, tear the top off along the line, and pick one of the cards inside to keep."
        case 4: return "Every card you keep lands in your Library, sorted by artist."
        case 5: return "Every artist has a leaderboard. The more of their songs you collect, the higher you place."
        case 6: return "Pin your favourite artists and albums to your profile, and pick its colour."
        default: return "List cards you'd swap, or make an offer on someone's listing, to finish your collection."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("You're in")
                .font(.monumentExtended(size: 20))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) {
                    if page < pageCount - 1 {
                        Button("Skip", action: onFinish)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .padding(.horizontal, 20)
                    }
                }
                .padding(.top, 18)

            HStack(spacing: 6) {
                ForEach(0..<pageCount, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? OnboardingStyle.accent : Color.white.opacity(0.2))
                        .frame(width: index == page ? 22 : 8, height: 6)
                }
            }
            .padding(.top, 14)
            .animation(.easeInOut(duration: 0.2), value: page)
            .accessibilityLabel("Page \(page + 1) of \(pageCount)")

            // The visual is laid over a flexible space, so one that is taller than the space is
            // cut off at the bottom and can never push the button off the screen.
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) {
                    switch page {
                    case 0: DonePlayVisual()
                    case 1: DoneGoalVisual(artist: artist)
                    case 2: DoneShopVisual(artists: suggested)
                    case 3: DoneUnpackVisual(artist: artist)
                    case 4: DoneCollectionVisual()
                    case 5: DoneLeaderboardVisual(artistName: artist?.artistName)
                    case 6: DoneSpaceVisual(artist: artist, suggested: suggested)
                    default: DoneTradeVisual()
                    }
                }
                .clipped()
            .id(page)
            .transition(.opacity)
            .allowsHitTesting(page == 1)
            .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text(title)
                    .font(.monumentExtended(size: 20))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
                Text(text)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .frame(height: 124, alignment: .top)

            OnboardingPrimaryButton(title: page == pageCount - 1 ? "START PLAYING" : "NEXT") {
                if page == pageCount - 1 {
                    onFinish()
                } else {
                    withAnimation(.easeInOut(duration: 0.25)) { page += 1 }
                }
            }
            .padding(.horizontal, 20)

            Button("Back") {
                withAnimation(.easeInOut(duration: 0.25)) { page -= 1 }
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white.opacity(0.65))
            .padding(.vertical, 14)
            .opacity(page > 0 ? 1 : 0)
            .disabled(page == 0)
        }
    }
}

// MARK: - Sample data

private enum DoneSamples {
    static func card(
        _ id: Int, _ track: String, _ artist: String, _ image: String,
        _ rarity: String, _ background: String, _ border: String, _ number: Int
    ) -> UserCard {
        UserCard(
            id: id,
            imageUrl: image,
            trackName: track,
            artistName: artist,
            rarityTier: rarity,
            craftNumber: number,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: AlbumArtPalettes(backgroundColor: background, borderColor: border),
            droppedAt: nil
        )
    }

    static let starboy = card(901, "Starboy", "The Weeknd", "https://i.scdn.co/image/ab67616d0000b2734718e2b124f79258be7bc452", "legendary", "#150a17", "#110812", 7)
    static let please = card(902, "Please Please Please", "Sabrina Carpenter", "https://i.scdn.co/image/ab67616d0000b273fd8d7a8d96871e791cb1f626", "rare", "#2c5094", "#234076", 112)
    static let dreaming = card(904, "Dreaming of You", "Cigarettes After Sex", "https://i.scdn.co/image/ab67616d0000b273f20d15ff288e94492f7097eb", "common", "#737474", "#5c5d5d", 2140)
    static let manchild = card(905, "Manchild", "Sabrina Carpenter", "https://i.scdn.co/image/ab67616d0000b273b1863bf95557ea7f357c4947", "rare", "#3c201e", "#301a18", 96)
    static let blinding = card(906, "Blinding Lights", "The Weeknd", "https://i.scdn.co/image/ab67616d0000b2738863bc11d2aa12b54f5aeb36", "legendary", "#201d12", "#1a170e", 31)
    static let supernatural = card(903, "Supernatural", "NewJeans", "https://i.scdn.co/image/ab67616d0000b2737e1eeb0d7cc374a168369c80", "uncommon", "#896e20", "#6e581a", 480)

    static func drop(_ card: UserCard) -> DropDetails {
        DropDetails(
            id: card.id,
            userId: nil,
            trackName: card.trackName,
            artistName: card.artistName,
            imageUrl: card.imageUrl,
            rarityTier: card.rarityTier,
            mintNumber: nil,
            craftNumber: card.craftNumber,
            albumArtPalettes: card.albumArtPalettes
        )
    }

    /// A listing like the ones on the Trade tab, from a made-up player.
    static let listing = TradeListingBundle(
        id: "onboarding-sample",
        listerUserId: "onboarding-sample-user",
        wantsDescription: "Looking for any Sabrina Carpenter rares",
        createdAt: nil,
        isActive: true,
        updatedAt: nil,
        profiles: ProfileStub(
            username: "vinylfox",
            avatarUrl: "https://i.scdn.co/image/ab67616d0000b2737e1eeb0d7cc374a168369c80",
            fullName: nil
        ),
        tradeListingItems: [
            ListingItem(id: 1, userDropId: nil, userInventoryId: nil, drop: drop(starboy), inventoryItem: nil),
            ListingItem(id: 2, userDropId: nil, userInventoryId: nil, drop: drop(supernatural), inventoryItem: nil)
        ]
    )

    /// Used when the server's list hasn't loaded.
    static let artists: [ArtistCrate] = [
        ("Taylor Swift", 12246), ("Drake", 246791), ("The Weeknd", 4050205), ("Ariana Grande", 1562681)
    ].map { name, deezerId in
        ArtistCrate(
            id: deezerId,
            artistName: name,
            artistSpotifyId: String(deezerId),
            price: 100,
            dropCount: 10,
            imageUrl: "https://api.deezer.com/artist/\(deezerId)/image?size=big"
        )
    }
}

// MARK: - 1. Play a card, earn coins

/// A card is "played" every few seconds: it dips as if tapped, coins fall and the total goes up.
private struct DonePlayVisual: View {
    @State private var pressed = false
    @State private var coins: Double = 0
    @State private var shower = 0

    var body: some View {
        GeometryReader { geometry in
            let height = min(geometry.size.height * 0.68, 290)
            let width = height * 0.68

            ZStack {
                VStack(spacing: 18) {
                    CardView(
                        card: DoneSamples.please,
                        cardWidth: width,
                        cardHeight: height,
                        onPress: {},
                        enableScrollAnimation: true,
                        isInteractive: false,
                        // A long title slides to its end and back for as long as the card shows.
                        repeatsTitleSlide: true
                    )
                    .frame(width: width, height: height)
                    .overlay(
                        Image(systemName: "play.fill")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 64, height: 64)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Circle())
                            .scaleEffect(pressed ? 0.8 : 1)
                            .offset(y: -height * 0.2)
                    )
                    .scaleEffect(pressed ? 0.94 : 1)
                    .rotationEffect(.degrees(pressed ? -2 : 0))

                    CurrencyDisplay(amount: coins, size: .large)
                        .contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if shower > 0 {
                    CoinShowerView(count: 10)
                        .id(shower)
                }
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 800_000_000)
                withAnimation(.spring(response: 0.22, dampingFraction: 0.6)) { pressed = true }
                try? await Task.sleep(nanoseconds: 200_000_000)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { pressed = false }
                shower += 1
                try? await Task.sleep(nanoseconds: 700_000_000)
                withAnimation(.easeOut(duration: 0.8)) { coins += 12 }
                try? await Task.sleep(nanoseconds: 2_300_000_000)
            }
        }
    }
}

// MARK: - 2. The goal bar

/// The post-run goal summary filling to the top and unlocking a pack. Tap to see it again.
private struct DoneGoalVisual: View {
    let artist: ArtistCrate?
    @State private var replay = 0

    private var goal: ArtistGoal? {
        var fields: [String: Any] = [
            "crate_id": 0,
            "artist_name": artist?.artistName ?? "The Weeknd",
            "artist_image_url": artist?.imageUrl ?? "https://api.deezer.com/artist/4050205/image?size=big",
            "progress": 4,
            "target": 30,
            "goals_completed": 1,
            "applied": true,
            "earned": 14,
            "progress_before": 20,
            "target_before": 30,
            "crates_granted": 1
        ]
        if let artistId = artist?.artistSpotifyId { fields["artist_spotify_id"] = artistId }
        guard let data = try? JSONSerialization.data(withJSONObject: fields) else { return nil }
        return try? JSONDecoder().decode(ArtistGoal.self, from: data)
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 6) {
                Text("+14")
                    .font(.monumentExtended(size: 22))
                    .foregroundColor(.white)
                Text("coins from a run")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
            }

            if let goal {
                ArtistGoalRunSummary(goal: goal)
                    .id(replay)
                    .padding(.horizontal, 28)
            }

            Text("Tap to see it again")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.4))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { replay += 1 }
    }
}

// MARK: - 3. The Artist Shop

/// The shop's search, typing artist names by itself; the shop's own rows narrow down as it types.
private struct DoneShopVisual: View {
    let artists: [ArtistCrate]
    @State private var typed = ""

    private var pool: [ArtistCrate] {
        Array((artists.isEmpty ? DoneSamples.artists : artists).prefix(6))
    }

    private var shown: [ArtistCrate] {
        let query = typed.lowercased()
        let matches = query.isEmpty ? pool : pool.filter { $0.artistName.lowercased().hasPrefix(query) }
        return Array(matches.prefix(3))
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.gray)
                    .padding(.leading, 12)
                Text(typed.isEmpty ? "Search for any artist..." : typed)
                    .font(.monumentExtended(size: 16))
                    .foregroundColor(typed.isEmpty ? .gray : .white)
                    .lineLimit(1)
                    .padding(.vertical, 12)
                Spacer()
            }
            .background(OnboardingStyle.panel)
            .cornerRadius(12)

            ForEach(shown) { artist in
                ArtistCrateCard(crate: artist, onTap: {})
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .opacity
                    ))
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: shown.map(\.id))
        // The list runs off the bottom of its area: fade it out instead of cutting it.
        .mask(
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: 0.82),
                    .init(color: .clear, location: 1)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .task {
            var index = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                let name = pool[index % pool.count].artistName
                for character in name {
                    guard !Task.isCancelled else { return }
                    typed.append(character)
                    try? await Task.sleep(nanoseconds: 110_000_000)
                }
                try? await Task.sleep(nanoseconds: 1_700_000_000)
                while !typed.isEmpty {
                    guard !Task.isCancelled else { return }
                    typed.removeLast()
                    try? await Task.sleep(nanoseconds: 35_000_000)
                }
                index += 1
            }
        }
    }
}

// MARK: - 4. Trading

/// A listing as the Trade tab shows it slides in, then one of the player's cards comes up to it
/// as an offer.
private struct DoneTradeVisual: View {
    @State private var listingIn = false
    @State private var offerIn = false
    @State private var pulse = false

    var body: some View {
        GeometryReader { geometry in
            let scale = min(0.82, geometry.size.height / 480)
            let offerWidth: CGFloat = 96

            ZStack {
                SocialTradeCard(
                    listing: DoneSamples.listing,
                    onPress: {},
                    onTradePress: {},
                    onUserPress: nil,
                    onRemoveFromMarket: nil,
                    isLiked: false,
                    likesCount: 0,
                    commentsCount: 0,
                    isVisible: true,
                    currentUserId: nil
                )
                .frame(width: UIScreen.main.bounds.width - 40)
                .fixedSize(horizontal: false, vertical: true)
                .scaleEffect(scale)
                .offset(x: listingIn ? 0 : geometry.size.width)

                // The player's own card, offered for the listing.
                VStack(spacing: 6) {
                    CardView(
                        card: DoneSamples.please,
                        cardWidth: offerWidth,
                        cardHeight: offerWidth / 0.68,
                        onPress: {},
                        enableScrollAnimation: true,
                        isInteractive: false,
                        // A long title slides to its end and back for as long as the card shows.
                        repeatsTitleSlide: true
                    )
                    .frame(width: offerWidth, height: offerWidth / 0.68)
                    Text("YOUR OFFER")
                        .font(.monumentExtended(size: 9))
                        .tracking(1)
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(OnboardingStyle.accent)
                        .clipShape(Capsule())
                }
                .rotationEffect(.degrees(offerIn ? -9 : -30))
                .shadow(color: .black.opacity(0.6), radius: 12, y: 6)
                .position(
                    x: offerIn ? offerWidth * 0.62 + 6 : -offerWidth,
                    y: offerIn ? geometry.size.height - offerWidth * 0.95 : geometry.size.height + offerWidth
                )
                // The listing card sets its own stacking order (1), which put it above this.
                .zIndex(10)

                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundColor(.white)
                    .frame(width: 46, height: 46)
                    .background(OnboardingStyle.gradient)
                    .clipShape(Circle())
                    .scaleEffect(offerIn ? (pulse ? 1.14 : 0.96) : 0.01)
                    .opacity(offerIn ? 1 : 0)
                    .position(x: offerWidth * 1.42, y: geometry.size.height - offerWidth * 1.3)
                    .zIndex(11)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { listingIn = true }
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.72)) { offerIn = true }
            try? await Task.sleep(nanoseconds: 500_000_000)
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

// MARK: - Opening a pack

/// The real 3D pack opening itself: it turns, a finger tears the top off along the line, and the
/// cards come out. Then it starts again with a fresh pack.
///
/// The cards are the pack artist's own songs (their most played, from the music catalogue the
/// packs are built on). If those can't be loaded the pack opens without cards on show: another
/// artist's songs are never put in it.
struct DoneUnpackVisual: View {
    private let packArtistName: String
    private let packImageUrl: String
    /// The artist's id in the catalogue, when the pack has one.
    private let catalogueArtistId: String?

    /// With no artist picked (which the tutorial doesn't allow) the pack shown is The Weeknd's,
    /// so the songs are too.
    init(artist: ArtistCrate?) {
        packArtistName = artist?.artistName ?? "The Weeknd"
        packImageUrl = artist?.imageUrl ?? "https://api.deezer.com/artist/4050205/image?size=big"
        if let artist {
            if artist.provider?.lowercased() == "deezer",
               let id = artist.providerArtistId, !id.isEmpty, id.allSatisfy(\.isNumber) {
                catalogueArtistId = id
            } else {
                catalogueArtistId = nil
            }
        } else {
            catalogueArtistId = "4050205"
        }
    }

    /// A pack the player owns. Its songs are shown only when `catalogueArtistId` is known.
    init(artistName: String, imageUrl: String?, catalogueArtistId: String?) {
        packArtistName = artistName
        packImageUrl = imageUrl ?? ""
        self.catalogueArtistId = catalogueArtistId
    }

    @State private var phase: Pack3DRevealPhase = .idle
    @State private var tear: CGFloat = 0
    @State private var showFinger = false
    @State private var cycle = 0
    /// The pack artist's songs as cards. Empty until loaded, or if they couldn't be.
    @State private var cards: [UserCard] = []

    private let packSize = CGSize(width: 240, height: 330)

    private struct TopTracks: Decodable {
        let data: [Track]

        struct Track: Decodable {
            let title: String
            let artist: Artist?
            let album: Album?
        }
        struct Artist: Decodable { let id: Int }
        struct Album: Decodable {
            let coverBig: String?
            enum CodingKeys: String, CodingKey { case coverBig = "cover_big" }
        }
    }

    private func loadCards() async {
        guard cards.isEmpty, let id = catalogueArtistId,
              let url = URL(string: "https://api.deezer.com/artist/\(id)/top?limit=10") else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 4
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let top = try? JSONDecoder().decode(TopTracks.self, from: data) else { return }

        // Songs where this artist is the main artist, not a guest on someone else's.
        let own = top.data.filter { track in
            track.album?.coverBig != nil && track.artist.map { String($0.id) == id } == true
        }
        let rarities = ["legendary", "rare", "uncommon", "common", "rare"]
        let numbers = [12, 148, 603, 2417, 87]
        cards = own.prefix(5).enumerated().map { index, track in
            UserCard(
                id: 950 + index,
                imageUrl: track.album?.coverBig ?? "",
                trackName: track.title,
                artistName: packArtistName,
                rarityTier: rarities[index],
                craftNumber: numbers[index],
                paletteAlbumSpotifyId: nil,
                albumArtPalettes: AlbumArtPalettes(backgroundColor: "#1c1c24", borderColor: "#15151b"),
                droppedAt: nil
            )
        }
    }

    private var configuration: Pack3DConfiguration {
        let image = packImageUrl
        return Pack3DConfiguration(
            imageUrl: image,
            prizeImageUrl: image,
            title: "tune64",
            artistName: packArtistName,
            showsPackLabels: true,
            cardPreviews: cards.map { card in
                Pack3DCardPreview(
                    id: String(card.id),
                    card: card,
                    title: card.trackName,
                    artistName: card.artistName,
                    imageUrl: card.imageUrl,
                    rarityTier: card.rarityTier,
                    backgroundColor: card.albumArtPalettes?.backgroundColor ?? "#23243A",
                    borderColor: card.albumArtPalettes?.borderColor ?? "#7F6CFF"
                )
            }
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = min(1, geometry.size.height / (packSize.height + 30))
            // Where the tear line sits on the pack, as the real opening screen places it.
            let lineY = packSize.height * 0.31 + 24

            ZStack(alignment: .topLeading) {
                SceneKitPackView(configuration: configuration, phase: phase, tilt: .zero)
                    .id(cycle)
                    .frame(width: packSize.width, height: packSize.height)

                Image(systemName: "hand.point.up.left.fill")
                    .font(.system(size: 34))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.7), radius: 6, y: 3)
                    .position(x: 24 + (packSize.width - 48) * tear + 12, y: lineY + 18)
                    .opacity(showFinger ? 1 : 0)
            }
            .frame(width: packSize.width, height: packSize.height)
            .scaleEffect(scale)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .task {
            // The songs are loaded before the first opening, so the pack isn't rebuilt part-way.
            await loadCards()
            if !cards.isEmpty { cycle += 1 }
            while !Task.isCancelled {
                phase = .idle
                tear = 0
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                guard !Task.isCancelled else { return }

                // Tap: the pack turns to face the player and shows its tear line.
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.55)
                phase = .tearPrompt
                try? await Task.sleep(nanoseconds: 900_000_000)
                withAnimation(.easeOut(duration: 0.2)) { showFinger = true }
                try? await Task.sleep(nanoseconds: 300_000_000)

                // The finger runs along the line.
                let steps = 36
                for step in 1...steps {
                    guard !Task.isCancelled else { return }
                    let progress = CGFloat(step) / CGFloat(steps)
                    tear = progress
                    phase = .tearing(progress)
                    try? await Task.sleep(nanoseconds: 28_000_000)
                }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.85)
                phase = .tornOff
                withAnimation(.easeOut(duration: 0.25)) { showFinger = false }
                try? await Task.sleep(nanoseconds: 720_000_000)
                guard !Task.isCancelled else { return }

                // The cards come out, as long as the real opening gives them.
                phase = .opening
                try? await Task.sleep(nanoseconds: 5_200_000_000)
                cycle += 1
            }
        }
    }
}

// MARK: - 5. The collection

/// Cards drop into a grid one by one while the count goes up, then it starts over. The grid is
/// the Library's: two cards a row at the Library's card size, scrolling up as rows fill.
private struct DoneCollectionVisual: View {
    @State private var shown = 0

    private let cards = [
        DoneSamples.starboy, DoneSamples.please, DoneSamples.supernatural,
        DoneSamples.dreaming, DoneSamples.blinding, DoneSamples.manchild
    ]

    var body: some View {
        GeometryReader { geometry in
            // The Library's own sizes: 8 points of padding, two columns, 4 around each card.
            let gap: CGFloat = 8
            let width = (geometry.size.width - 16) / 2 - 8
            let height = width * 1.6
            // The row being filled sits at the top; earlier rows have scrolled out above it.
            let row = max(0, (shown - 1) / 2)
            let scrolled = CGFloat(row) * (height + gap)

            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Text("LIBRARY")
                        .font(.monumentExtended(size: 12))
                        .tracking(2)
                        .foregroundColor(.white.opacity(0.6))
                    ArtistGoalProgressBar(fraction: Double(shown) / Double(cards.count), height: 8)
                    Text("\(shown) cards")
                        .font(.monumentExtended(size: 12))
                        .foregroundColor(.white)
                        .contentTransition(.numericText())
                        .frame(width: 78, alignment: .trailing)
                }
                .padding(.horizontal, 20)
                .animation(.easeOut(duration: 0.3), value: shown)

                VStack(spacing: gap) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: gap) {
                            ForEach(0..<2, id: \.self) { column in
                                let index = row * 2 + column
                                let isIn = index < shown
                                CardView(
                                    card: cards[index],
                                    cardWidth: width,
                                    cardHeight: height,
                                    onPress: {},
                                    enableScrollAnimation: true,
                                    isInteractive: false,
                                    // A long title slides to its end and back for as long as the card shows.
                                    repeatsTitleSlide: true
                                )
                                .frame(width: width, height: height)
                                .scaleEffect(isIn ? 1 : 0.4)
                                .rotationEffect(.degrees(isIn ? 0 : (column == 1 ? 10 : -14)))
                                .offset(y: isIn ? 0 : -geometry.size.height * 0.5)
                                .opacity(isIn ? 1 : 0)
                                .animation(.spring(response: 0.5, dampingFraction: 0.7), value: isIn)
                            }
                        }
                    }
                }
                .padding(.top, 16)
                .offset(y: -scrolled)
                .animation(.spring(response: 0.6, dampingFraction: 0.85), value: row)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                for count in 1...cards.count {
                    guard !Task.isCancelled else { return }
                    shown = count
                    UISelectionFeedbackGenerator().selectionChanged()
                    // A longer look once a row is complete, before the next row scrolls in.
                    try? await Task.sleep(nanoseconds: count % 2 == 0 ? 1_300_000_000 : 450_000_000)
                }
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                shown = 0
            }
        }
    }
}

// MARK: - 6. Artist leaderboards

/// The artist leaderboard's own rows, with "you" collecting more songs and climbing past the
/// other players.
private struct DoneLeaderboardVisual: View {
    let artistName: String?
    @State private var yourTracks = 9

    private struct Player {
        let name: String
        let tracks: Int
    }

    private let others = [
        Player(name: "vinylfox", tracks: 41),
        Player(name: "bassline", tracks: 33),
        Player(name: "nightowl", tracks: 24),
        Player(name: "moonpop", tracks: 16)
    ]
    private let coreTracks = 50.0

    private var entries: [ArtistLeaderboardEntry] {
        let players = (others + [Player(name: "you", tracks: yourTracks)]).sorted { $0.tracks > $1.tracks }
        return players.enumerated().map { index, player in
            let percent = Double(player.tracks) / coreTracks * 100
            let key = percent >= 80 ? "epic" : percent >= 55 ? "rare" : percent >= 30 ? "uncommon" : "common"
            return ArtistLeaderboardEntry(
                id: player.name,
                rank: index + 1,
                userId: player.name,
                username: player.name,
                avatarUrl: nil,
                collectedCoreTracks: player.tracks,
                progressRankDisplay: RarityColors.displayName(for: key),
                progressRankKey: key,
                totalValue: 0,
                cardValue: 0,
                coins: 0,
                coreCompletionPercent: percent
            )
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let rowHeight: CGFloat = 96
            let scale = min(1, (geometry.size.height - 40) / (rowHeight * 5))

            VStack(spacing: 10) {
                Text("\((artistName ?? "ARTIST").uppercased()) COLLECTORS")
                    .font(.monumentExtended(size: 12))
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                VStack(spacing: 10) {
                    ForEach(entries) { entry in
                        ArtistLeaderboardRow(entry: entry)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(OnboardingStyle.accentLight, lineWidth: entry.id == "you" ? 2 : 0)
                            )
                            .zIndex(entry.id == "you" ? 1 : 0)
                    }
                }
                .frame(width: (geometry.size.width - 40) / scale)
                .fixedSize(horizontal: false, vertical: true)
                .scaleEffect(scale)
                .frame(width: geometry.size.width - 40, height: rowHeight * 5 * scale, alignment: .center)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .animation(.spring(response: 0.55, dampingFraction: 0.8), value: yourTracks)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                for _ in 0..<4 {
                    guard !Task.isCancelled else { return }
                    yourTracks += 9
                    UISelectionFeedbackGenerator().selectionChanged()
                    try? await Task.sleep(nanoseconds: 1_100_000_000)
                }
                try? await Task.sleep(nanoseconds: 2_200_000_000)
                yourTracks = 9
            }
        }
    }
}

// MARK: - 7. The profile space

/// The profile space's own tiles dropping in, then going into edit mode (the wobble and the edit
/// buttons) while the background runs through a few colours.
private struct DoneSpaceVisual: View {
    let artist: ArtistCrate?
    let suggested: [ArtistCrate]

    @State private var shown = 0
    @State private var editing = false
    @State private var colour = 0

    private let colours: [Color] = [
        Color(red: 0.10, green: 0.10, blue: 0.14),
        Color(red: 0.20, green: 0.11, blue: 0.36),
        Color(red: 0.36, green: 0.10, blue: 0.24),
        Color(red: 0.07, green: 0.24, blue: 0.30)
    ]

    private func tile(
        _ id: String, _ type: String,
        artist artistName: String? = nil, artistImage: String? = nil,
        album: String? = nil, albumImage: String? = nil, background: String? = nil, icon: String? = nil
    ) -> SpaceTile {
        SpaceTile(
            id: id, userId: "onboarding", tileType: type, positionOrder: nil, createdAt: "",
            artistName: artistName, artistSpotifyId: nil, artistImageUrl: artistImage, textColor: "#FFFFFF",
            songName: nil, songSpotifyId: nil, songImageUrl: nil, rarityTier: nil, craftNumber: nil,
            backgroundColor: background, borderColor: nil,
            albumName: album, albumSpotifyId: nil, albumImageUrl: albumImage, iconColor: icon,
            backgroundImageUrl: albumImage,
            pictureUrl: nil, pictureName: nil
        )
    }

    private var tiles: [SpaceTile] {
        let pool = suggested.isEmpty ? DoneSamples.artists : suggested
        let first = artist ?? pool[0]
        let second = pool.first { $0.artistName != first.artistName } ?? pool[0]
        return [
            tile("a1", "artist", artist: first.artistName, artistImage: first.imageUrl),
            tile("b1", "album", artist: "The Weeknd", album: "Starboy",
                 albumImage: DoneSamples.starboy.imageUrl, background: "#150a17", icon: "#FF6EC7"),
            tile("b2", "album", artist: "NewJeans", album: "Supernatural",
                 albumImage: DoneSamples.supernatural.imageUrl, background: "#896e20", icon: "#FFFFFF"),
            tile("a2", "artist", artist: second.artistName, artistImage: second.imageUrl)
        ]
    }

    var body: some View {
        GeometryReader { geometry in
            let gap: CGFloat = 12
            let side = max(60, min((geometry.size.width - 72 - gap) / 2, (geometry.size.height - 96 - gap) / 2))
            let all = tiles

            VStack(spacing: 12) {
                Text(editing ? "EDITING YOUR SPACE" : "YOUR SPACE")
                    .font(.monumentExtended(size: 12))
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.7))

                VStack(spacing: gap) {
                    ForEach(0..<2, id: \.self) { row in
                        HStack(spacing: gap) {
                            ForEach(0..<2, id: \.self) { column in
                                let index = row * 2 + column
                                let isIn = index < shown
                                SpaceTileView(
                                    tile: all[index],
                                    width: side,
                                    height: side,
                                    isEditingMode: editing,
                                    isDragging: false,
                                    onDelete: {},
                                    onEdit: {}
                                )
                                .scaleEffect(isIn ? 1 : 0.3)
                                .opacity(isIn ? 1 : 0)
                                .animation(.spring(response: 0.45, dampingFraction: 0.65), value: isIn)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(colours[colour % colours.count])
            )
            .animation(.easeInOut(duration: 0.6), value: colour)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            for count in 1...4 {
                guard !Task.isCancelled else { return }
                shown = count
                try? await Task.sleep(nanoseconds: 260_000_000)
            }
            try? await Task.sleep(nanoseconds: 900_000_000)
            editing = true
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                colour += 1
            }
        }
    }
}
