import SwiftUI
import UIKit

/// Three short hands-on pages: a card to tilt, a pack to turn, and four lanes to tap. Each shows
/// one part of the game by letting the player touch it.
struct OnboardingWelcomeView: View {
    let onContinue: () -> Void
    /// Nil hides the "I already have an account" link (the test screen).
    let onHaveAccount: (() -> Void)?
    /// The artist on the sample pack: the first suggested one, so it is a pack the player can pick.
    var sampleArtist: ArtistCrate? = nil

    @State private var page = 0
    private let pageCount = 3

    private var title: String {
        switch page {
        case 0: return "Collect songs as cards"
        case 1: return "Cards come in artist packs"
        default: return "Play your cards to earn coins"
        }
    }

    private var text: String {
        switch page {
        case 0: return "Every card is a real song with its own number. Some are much rarer than others. Drag the card to tilt it, tap it for another."
        case 1: return "Open an artist's pack and keep one of their songs. Drag the pack to turn it."
        default: return "Tap a lane as each note reaches the line. Coins from your runs earn you more packs. Try it."
        }
    }

    var body: some View {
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
                switch page {
                case 0: SampleCardTryout()
                case 1:
                    SamplePackTryout(
                        artistName: sampleArtist?.artistName ?? "The Weeknd",
                        imageUrl: sampleArtist?.imageUrl ?? "https://api.deezer.com/artist/4050205/image?size=big"
                    )
                default: RhythmTryout()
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

            OnboardingPrimaryButton(title: page == pageCount - 1 ? "PICK YOUR ARTIST" : "NEXT") {
                if page == pageCount - 1 {
                    onContinue()
                } else {
                    withAnimation(.easeInOut(duration: 0.25)) { page += 1 }
                }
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

// MARK: - Page 3: four lanes to tap

/// A few seconds of the rhythm game with no song: notes fall down four lanes on a loop and a tap
/// near the line counts as a hit.
private struct RhythmTryout: View {
    @State private var start = Date()
    @State private var hitNotes: Set<Int> = []
    @State private var coins = 0
    @State private var pressed: Set<Int> = []
    @State private var flashLane: Int?

    private let laneCount = 4
    private let pattern = [0, 2, 1, 3, 2, 0, 3, 1]
    /// Seconds between notes, and how long one takes to fall to the line.
    private let spacing = 0.7
    private let travel = 1.6
    /// How far from the line, in seconds, a tap still counts.
    private let window = 0.24

    private func noteTime(_ index: Int) -> Double { 1.2 + Double(index) * spacing }
    private func lane(_ index: Int) -> Int { pattern[index % pattern.count] }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.yellow)
                Text("\(coins)")
                    .font(.monumentExtended(size: 16))
                    .foregroundColor(.white)
                    .monospacedDigit()
            }
            .accessibilityLabel("\(coins) practice coins")

            GeometryReader { geometry in
                let laneWidth = geometry.size.width / CGFloat(laneCount)
                let lineY = geometry.size.height * 0.84

                TimelineView(.animation) { timeline in
                    let now = timeline.date.timeIntervalSince(start)
                    let first = max(0, Int((now - 0.5 - 1.2) / spacing))

                    ZStack(alignment: .topLeading) {
                        // Lanes
                        HStack(spacing: 0) {
                            ForEach(0..<laneCount, id: \.self) { lane in
                                Rectangle()
                                    .fill(Color.white.opacity(flashLane == lane ? 0.16 : (pressed.contains(lane) ? 0.1 : 0.04)))
                                    .overlay(alignment: .trailing) {
                                        if lane < laneCount - 1 {
                                            Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1)
                                        }
                                    }
                            }
                        }

                        // The line to hit on
                        Rectangle()
                            .fill(OnboardingStyle.gradient)
                            .frame(height: 4)
                            .offset(y: lineY - 2)

                        // Notes
                        ForEach(first..<(first + 6), id: \.self) { index in
                            let progress = (now - (noteTime(index) - travel)) / travel
                            if progress > 0, progress < 1.18, !hitNotes.contains(index) {
                                Capsule()
                                    .fill(OnboardingStyle.gradient)
                                    .frame(width: laneWidth * 0.7, height: 22)
                                    .offset(
                                        x: CGFloat(lane(index)) * laneWidth + laneWidth * 0.15,
                                        y: CGFloat(progress) * lineY - 11
                                    )
                                    .opacity(progress > 1.05 ? 0.35 : 1)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
                .overlay {
                    // One touch target per lane; a touch counts the moment it lands.
                    HStack(spacing: 0) {
                        ForEach(0..<laneCount, id: \.self) { lane in
                            Color.clear
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { _ in
                                            guard !pressed.contains(lane) else { return }
                                            pressed.insert(lane)
                                            tap(lane)
                                        }
                                        .onEnded { _ in pressed.remove(lane) }
                                )
                                .accessibilityLabel("Lane \(lane + 1)")
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
        .onAppear { start = Date() }
    }

    private func tap(_ tappedLane: Int) {
        let now = Date().timeIntervalSince(start)
        let nearest = Int(((now - 1.2) / spacing).rounded())
        for index in [nearest - 1, nearest, nearest + 1] where index >= 0 {
            guard lane(index) == tappedLane,
                  !hitNotes.contains(index),
                  abs(noteTime(index) - now) <= window else { continue }
            hitNotes.insert(index)
            if hitNotes.count > 64 { hitNotes = hitNotes.filter { $0 >= index - 8 } }
            coins += 1
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.8)
            flashLane = tappedLane
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                if flashLane == tappedLane { flashLane = nil }
            }
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.3)
    }
}
