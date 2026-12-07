import SwiftUI

/// Strength of the card's light and foil, as multipliers of the built-in values. Normally 1; the
/// Card Effects test screen changes them to try other looks.
@MainActor
final class CardFoilTuning: ObservableObject {
    static let shared = CardFoilTuning()

    @Published var light: Double = 1
    @Published var foil: Double = 1

    private init() {}
}

/// A test screen for the rarity effects: one large card shown as any rarity, with the light and
/// foil strength adjustable, next to the same card at grid size. Reached from Settings in
/// development builds.
struct CardEffectsTestView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var tuning = CardFoilTuning.shared
    @ObservedObject private var tilt = CardTilt.shared

    @State private var cards: [UserCard] = []
    @State private var cardIndex = 0
    @State private var rarity = "epic"
    /// Which card design is on show: the app's current one, or the full-art trial.
    @State private var style = "fullart"

    private let rarities = ["common", "uncommon", "rare", "epic"]

    /// The card on show: one of the player's own (for real cover art) dressed as the chosen rarity.
    private var card: UserCard {
        let source = cards.indices.contains(cardIndex) ? cards[cardIndex] : nil
        return UserCard(
            id: source?.id ?? 1,
            imageUrl: source?.imageUrl ?? "",
            trackName: source?.trackName ?? "Sample Song",
            artistName: source?.artistName ?? "Sample Artist",
            albumName: source?.albumName,
            rarityTier: rarity,
            craftNumber: source?.craftNumber ?? 7,
            spotifyPopularity: source?.spotifyPopularity,
            spotifyTrackId: source?.spotifyTrackId,
            paletteAlbumSpotifyId: nil,
            // The classic card gets no album colours, so each rarity shows its own background and
            // border; the full-art card uses the cover's colour to tint itself.
            albumArtPalettes: style == "fullart" ? source?.albumArtPalettes : nil,
            droppedAt: nil
        )
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        Picker("Rarity", selection: $rarity) {
                            ForEach(rarities, id: \.self) { tier in
                                Text(RarityColors.displayName(for: tier)).tag(tier)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker("Style", selection: $style) {
                            Text("Full art").tag("fullart")
                            Text("Classic").tag("classic")
                        }
                        .pickerStyle(.segmented)

                        Group {
                            if style == "fullart" {
                                FullArtCardView(card: card, cardWidth: 270, cardHeight: 378)
                            } else {
                                CardView(
                                    card: card,
                                    cardWidth: 270,
                                    cardHeight: 432,
                                    onPress: {},
                                    isInteractive: false,
                                    showsGloss: true
                                )
                            }
                        }
                        .id("large-" + style + rarity + "-" + String(cardIndex))
                        .padding(.vertical, 8)

                        Text("Tilt the phone to move the light")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))

                        if cards.count > 1 {
                            Button("Next card") {
                                cardIndex = (cardIndex + 1) % cards.count
                            }
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                        }

                        slider("Light", value: $tuning.light)
                        slider("Foil", value: $tuning.foil)

                        Button("Reset to built-in strength") {
                            tuning.light = 1
                            tuning.foil = 1
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))

                        Text(String(format: "tilt  x %+.2f   y %+.2f", tilt.x, tilt.y))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.white.opacity(0.5))

                        VStack(spacing: 8) {
                            Text("At grid size (no moving light)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white.opacity(0.6))
                            Group {
                                if style == "fullart" {
                                    FullArtCardView(card: card, cardWidth: 150, cardHeight: 210)
                                } else {
                                    CardView(
                                        card: card,
                                        cardWidth: 150,
                                        cardHeight: 240,
                                        onPress: {},
                                        enableScrollAnimation: false,
                                        isInteractive: false
                                    )
                                }
                            }
                            .id("small-" + style + rarity + "-" + String(cardIndex))
                        }
                        .padding(.top, 10)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }
            }
            .navigationTitle("Card Effects")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }
                        .foregroundColor(.white)
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .task {
            // Real cover art makes the effects much easier to judge than a blank card.
            if let mine = try? await JukeboxService.myCards(limit: 30), !mine.isEmpty {
                cards = mine
            }
        }
    }

    private func slider(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(format: "%@  ×%.2f", title, value.wrappedValue))
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(.white)
            Slider(value: value, in: 0...3)
                .tint(.white)
        }
    }
}

/// True in builds installed for development (the "Tune64 Dev" app), where test screens are shown.
enum DevBuild {
    static let isDev: Bool = {
        #if DEBUG
        return true
        #else
        let bundleId = Bundle.main.bundleIdentifier ?? ""
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
        return bundleId.contains("xtooldev") || name.hasSuffix(" Dev")
        #endif
    }()
}
