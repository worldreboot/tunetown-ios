import SwiftUI
import UIKit

/// Three short hands-on pages: a card to tilt, a pack to turn, and a practice round on the real
/// rhythm game. Each shows one part of the game by letting the player touch it.
struct OnboardingWelcomeView: View {
    let onContinue: () -> Void
    /// Nil hides the "I already have an account" link (the test screen).
    let onHaveAccount: (() -> Void)?
    /// The artist on the sample pack: the first suggested one, so it is a pack the player can pick.
    var sampleArtist: ArtistCrate? = nil

    @State private var page = 0
    private let pageCount = 3

    private var title: String {
        page == 0 ? "Collect songs as cards" : "Cards come in artist packs"
    }

    private var text: String {
        page == 0
            ? "Every card is a real song with its own number. Some are much rarer than others. Tap a card to bring it forward, drag it to tilt it."
            : "Open an artist's pack and keep one of their songs. Drag the pack to turn it."
    }

    var body: some View {
        if page == pageCount - 1 {
            // The last page is the real rhythm game, full screen.
            OnboardingRhythmDemoView(
                onContinue: onContinue,
                onBack: { withAnimation(.easeInOut(duration: 0.25)) { page -= 1 } },
                sampleArtist: sampleArtist
            )
        } else {
            pages
        }
    }

    private var pages: some View {
        VStack(spacing: 0) {
            Text("tune64")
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
                if page == 0 {
                    SampleCardTryout()
                } else {
                    SamplePackTryout(
                        artistName: sampleArtist?.artistName ?? "The Weeknd",
                        imageUrl: sampleArtist?.imageUrl ?? "https://api.deezer.com/artist/4050205/image?size=big"
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(page)
            .transition(.opacity)

            VStack(spacing: 10) {
                Text(title)
                    .font(.monumentExtended(size: 20))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Text(text)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .frame(height: 132, alignment: .top)

            OnboardingPrimaryButton(title: "NEXT") {
                withAnimation(.easeInOut(duration: 0.25)) { page += 1 }
            }
            .padding(.horizontal, 20)

            if let onHaveAccount {
                Button("I already have an account", action: onHaveAccount)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.65))
                    .padding(.vertical, 14)
            } else {
                Color.clear.frame(height: 46)
            }
        }
    }
}

// MARK: - Page 1: a card to tilt

private struct SampleCardTryout: View {
    /// Which card is at the front. It starts on the legendary one in the middle.
    @State private var front = 2
    /// False while the cards are still one stack in the middle, before they fan out.
    @State private var spread = false
    /// The fan turns through the cards by itself until the player touches it.
    @State private var touched = false

    /// One hand with every rarity in it, from different artists.
    private let cards: [UserCard] = [
        sample(1, "Dreaming of You", "Cigarettes After Sex", "https://i.scdn.co/image/ab67616d0000b273f20d15ff288e94492f7097eb", "common", "#737474", "#5c5d5d", 2140),
        sample(2, "Please Please Please", "Sabrina Carpenter", "https://i.scdn.co/image/ab67616d0000b273fd8d7a8d96871e791cb1f626", "rare", "#2c5094", "#234076", 112),
        sample(3, "Starboy", "The Weeknd", "https://i.scdn.co/image/ab67616d0000b2734718e2b124f79258be7bc452", "legendary", "#150a17", "#110812", 7),
        sample(4, "Supernatural", "NewJeans", "https://i.scdn.co/image/ab67616d0000b2737e1eeb0d7cc374a168369c80", "uncommon", "#896e20", "#6e581a", 480),
        sample(5, "Manchild", "Sabrina Carpenter", "https://i.scdn.co/image/ab67616d0000b273b1863bf95557ea7f357c4947", "rare", "#3c201e", "#301a18", 96)
    ]

    private static func sample(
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

    /// How far a card sits from the front one, wrapped so two are always on each side.
    private func distance(_ index: Int) -> Int {
        let count = cards.count
        return ((index - front + count / 2) % count + count) % count - count / 2
    }

    var body: some View {
        GeometryReader { geometry in
            let height = min(geometry.size.height * 0.74, 340)
            let width = height * 0.68
            let frontCard = cards[front]
            // A card only runs its rarity effects (glow, sheen, foil) when it is drawn at least
            // 230 points wide, so each is drawn at that size and scaled down to fit.
            let drawnWidth = max(width, 240)
            let drawnHeight = drawnWidth / 0.68
            let fit = width / drawnWidth

            VStack(spacing: 14) {
                ZStack {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                        let away = distance(index)
                        let isFront = away == 0
                        CardView(
                            card: card,
                            cardWidth: drawnWidth,
                            cardHeight: drawnHeight,
                            onPress: {
                                touched = true
                                guard !isFront else { return }
                                UISelectionFeedbackGenerator().selectionChanged()
                                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { front = index }
                            },
                            // The same for every card: switching these rebuilds the card, which
                            // made it fade out and back in as it moved.
                            enableScrollAnimation: true,
                            enable3DGestures: true,
                            // Only at the front: from behind, the glow lit the cards around it.
                            showsAura: isFront && spread,
                            showsGloss: false
                        )
                        .frame(width: drawnWidth, height: drawnHeight)
                        .scaleEffect(fit * (spread ? 1 - CGFloat(abs(away)) * 0.13 : 0.72))
                        .rotationEffect(.degrees(spread ? Double(away) * 7 : 0))
                        .offset(
                            x: spread ? CGFloat(away) * width * 0.34 : 0,
                            y: spread ? CGFloat(abs(away)) * 16 : 0
                        )
                        .brightness(isFront ? 0 : -0.12 * Double(abs(away)))
                        .zIndex(Double(-abs(away)))
                        // The outer cards leave the stack a beat after the inner ones.
                        .animation(
                            .spring(response: 0.6, dampingFraction: 0.72).delay(Double(abs(away)) * 0.09),
                            value: spread
                        )
                        .accessibilityLabel("\(card.trackName ?? "Card"), \(RarityColors.displayName(for: card.rarityTier))")
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: height + 24)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 4).onChanged { _ in touched = true }
                )

                Text(RarityColors.displayName(for: frontCard.rarityTier).uppercased())
                    .font(.monumentExtended(size: 12))
                    .tracking(2)
                    .foregroundColor(RarityColors.swiftUIColor(for: frontCard.rarityTier))
                    .id(frontCard.id)
                    .transition(.opacity)
                    .opacity(spread ? 1 : 0)
                    .animation(.easeOut(duration: 0.3).delay(0.4), value: spread)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.vertical, 12)
        .clipped()
        .task {
            // Fan out from the middle, then turn through the hand so every rarity gets a look.
            try? await Task.sleep(nanoseconds: 350_000_000)
            spread = true
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            while !Task.isCancelled, !touched {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) {
                    front = (front + 1) % cards.count
                }
                try? await Task.sleep(nanoseconds: 2_200_000_000)
            }
        }
    }
}

// MARK: - Page 2: a pack to turn

private struct SamplePackTryout: View {
    let artistName: String
    let imageUrl: String

    @State private var drag: CGSize = .zero

    var body: some View {
        SceneKitPackView(
            configuration: Pack3DConfiguration(
                imageUrl: imageUrl,
                prizeImageUrl: imageUrl,
                title: "tune64",
                artistName: artistName,
                showsPackLabels: true,
                cardPreviews: []
            ),
            phase: .idle,
            tilt: CGPoint(
                x: max(-1, min(1, drag.width / 140)),
                y: max(-1, min(1, drag.height / 180))
            )
        )
        .allowsHitTesting(false)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag = $0.translation }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { drag = .zero }
                }
        )
        .accessibilityLabel("\(artistName) pack")
    }
}
