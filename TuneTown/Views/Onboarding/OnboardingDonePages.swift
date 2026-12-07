import SwiftUI
import UIKit

/// The end of the tutorial: four short screens, one for each part of the loop the player now has
/// (play for coins, the goal bar, the Artist Shop, trading). Each shows the app's own view for
/// that part, moving by itself with sample data. Nothing here reads or changes the account.
struct OnboardingDoneView: View {
    /// The artist the player picked: their name and pack are used where a goal is shown.
    let artist: ArtistCrate?
    /// Artists for the shop screen's search.
    let suggested: [ArtistCrate]
    let onFinish: () -> Void

    @State private var page = 0
    private let pageCount = 4

    private var artistName: String { artist?.artistName ?? "artist" }

    private var title: String {
        switch page {
        case 0: return "Play any card you own"
        case 1: return "Fill the bar, get a pack"
        case 2: return "Any artist, in the shop"
        default: return "Trade with other players"
        }
    }

    private var text: String {
        switch page {
        case 0: return "Every card is a song you can play, and every run pays coins."
        case 1: return "Coins fill the bar on Home. A full bar is a free \(artistName) pack."
        case 2: return "Search the Artist Shop for anyone you like. Coins buy their pack."
        default: return "List cards you'd swap, or make an offer on someone's listing, to finish your collection."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("You're in")
                .font(.monumentExtended(size: 20))
                .foregroundColor(.white)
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

            ZStack {
                switch page {
                case 0: DonePlayVisual()
                case 1: DoneGoalVisual(artist: artist)
                case 2: DoneShopVisual(artists: suggested)
                default: DoneTradeVisual()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                        enableScrollAnimation: false,
                        isInteractive: false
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
                        enableScrollAnimation: false,
                        isInteractive: false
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

                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundColor(.white)
                    .frame(width: 46, height: 46)
                    .background(OnboardingStyle.gradient)
                    .clipShape(Circle())
                    .scaleEffect(offerIn ? (pulse ? 1.14 : 0.96) : 0.01)
                    .opacity(offerIn ? 1 : 0)
                    .position(x: offerWidth * 1.42, y: geometry.size.height - offerWidth * 1.3)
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
