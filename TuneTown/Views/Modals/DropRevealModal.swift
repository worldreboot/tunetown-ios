import SwiftUI

struct DropRevealModal: View {
    let drop: Drop
    @Binding var isVisible: Bool
    let onClose: () -> Void
    let onNextDrop: (() -> Void)?
    let hasNextDrop: Bool
    
    @State private var cardScale: CGFloat = 0.5
    @State private var detailsVisible = false

    /// The drop as a card. Drops don't carry a craft number or album colors, so the badge is
    /// hidden and the card uses its rarity's own colors.
    private var card: UserCard {
        UserCard(
            id: drop.id,
            imageUrl: drop.imageUrl ?? "",
            trackName: drop.trackName,
            artistName: drop.artistName,
            albumName: drop.albumName,
            rarityTier: drop.rarityTier,
            craftNumber: nil,
            spotifyPopularity: drop.spotifyPopularity,
            spotifyTrackId: drop.spotifyTrackId,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: nil,
            droppedAt: drop.droppedAt
        )
    }

    var body: some View {
        if isVisible {
            ZStack {
                Color.black.opacity(0.88)
                    .ignoresSafeArea()
                    .onTapGesture {
                        onClose()
                    }

                VStack(spacing: 14) {
                    Text(RarityColors.displayName(for: drop.rarityTier).uppercased())
                        .font(.monumentExtended(size: 16))
                        .tracking(3)
                        .foregroundColor(RarityColors.swiftUIColor(for: drop.rarityTier))
                        .opacity(detailsVisible ? 1 : 0)

                    CardView(
                        card: card,
                        cardWidth: 240,
                        cardHeight: 360,
                        onPress: {},
                        isInteractive: false,
                        showsCraftBadge: false
                    )
                    .scaleEffect(cardScale)
                    .background(
                        ZStack {
                            RarityRevealGlow(rarityTier: drop.rarityTier, isActive: true)
                            RarityBurst(rarityTier: drop.rarityTier)
                        }
                    )

                    if let albumName = drop.albumName, !albumName.isEmpty {
                        Text(albumName)
                            .font(.custom("Satoshi-Regular", size: 14))
                            .foregroundColor(.white.opacity(0.7))
                            .lineLimit(1)
                            .padding(.horizontal, 32)
                            .opacity(detailsVisible ? 1 : 0)
                    }

                    HStack(spacing: 12) {
                        Button(action: onClose) {
                            Text("CLOSE")
                                .font(.monumentExtended(size: 14))
                                .foregroundColor(.white)
                                .frame(height: 50)
                                .padding(.horizontal, 26)
                                .background(Color.white.opacity(0.12))
                                .cornerRadius(25)
                        }

                        if let onNext = onNextDrop, hasNextDrop {
                            Button(action: onNext) {
                                HStack(spacing: 8) {
                                    Text("NEXT DROP")
                                        .font(.monumentExtended(size: 14))
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 14, weight: .bold))
                                }
                                .foregroundColor(.white)
                                .frame(height: 50)
                                .padding(.horizontal, 26)
                                .background(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 127/255, green: 108/255, blue: 255/255),
                                            Color(red: 155/255, green: 89/255, blue: 182/255),
                                            Color(red: 231/255, green: 76/255, blue: 60/255)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(25)
                            }
                        }
                    }
                    .padding(.top, 6)
                    .opacity(detailsVisible ? 1 : 0)
                }
                .padding(.horizontal, 16)
            }
            .transition(.opacity)
            .onAppear {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                    cardScale = 1.0
                }
                withAnimation(.easeOut(duration: 0.4).delay(0.25)) {
                    detailsVisible = true
                }
            }
        }
    }
}

#Preview {
    DropRevealModal(
        drop: Drop(
            id: 1,
            userId: "test",
            spotifyTrackId: nil as String?,
            trackName: "Test Track",
            artistName: "Test Artist",
            albumName: "Test Album",
            imageUrl: nil as String?,
            spotifyPopularity: nil as Int?,
            rarityTier: "common",
            sourceData: nil as [String: AnyCodable]?,
            droppedAt: "",
            isOpened: true
        ),
        isVisible: .constant(true),
        onClose: {},
        onNextDrop: nil as (() -> Void)?,
        hasNextDrop: false
    )
}

