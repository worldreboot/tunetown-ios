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
            ? "Every card is a real song with its own number. Some are much rarer than others. Drag the card to tilt it, tap it for another."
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
    @State private var index = 0

    private let cards: [UserCard] = [
        sample(1, "Starboy", "The Weeknd", "https://i.scdn.co/image/ab67616d0000b2734718e2b124f79258be7bc452", "legendary", "#150a17", "#110812", 7),
        sample(2, "Please Please Please", "Sabrina Carpenter", "https://i.scdn.co/image/ab67616d0000b273fd8d7a8d96871e791cb1f626", "rare", "#2c5094", "#234076", 112),
        sample(3, "Supernatural", "NewJeans", "https://i.scdn.co/image/ab67616d0000b2737e1eeb0d7cc374a168369c80", "uncommon", "#896e20", "#6e581a", 480)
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

    var body: some View {
        GeometryReader { geometry in
            let height = min(geometry.size.height * 0.82, 380)
            let width = height * 0.68
            let card = cards[index]

            VStack(spacing: 14) {
                CardView(
                    card: card,
                    cardWidth: width,
                    cardHeight: height,
                    onPress: {
                        UISelectionFeedbackGenerator().selectionChanged()
                        index = (index + 1) % cards.count
                    },
                    enableScrollAnimation: true,
                    enable3DGestures: true
                )
                .frame(width: width, height: height)
                .id(card.id)

                Text(RarityColors.displayName(for: card.rarityTier).uppercased())
                    .font(.monumentExtended(size: 12))
                    .tracking(2)
                    .foregroundColor(RarityColors.swiftUIColor(for: card.rarityTier))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.vertical, 12)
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
