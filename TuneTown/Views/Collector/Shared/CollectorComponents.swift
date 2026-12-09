import SwiftUI

/// Shared pieces for the collector-loop screens (Soundcheck, crate digging, radio, scanning,
/// captures, mixtapes, the record store, jukeboxes), styled like the rest of Home.
enum CollectorStyle {
    static let pink = Color(red: 1.0, green: 0.43, blue: 0.78)
    static let purple = Color(red: 0.5, green: 0.42, blue: 1.0)
    static let indigo = Color(red: 0.31, green: 0.27, blue: 0.90)
    static let gold = Color(red: 1.0, green: 0.84, blue: 0.0)
    static let panel = Color.white.opacity(0.06)
    static let panelStroke = Color.white.opacity(0.1)

    static var ctaGradient: LinearGradient {
        LinearGradient(colors: [pink, purple, indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The rounded translucent panel ArtistGoalCard uses.
struct CollectorPanel<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(CollectorStyle.panel)
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(CollectorStyle.panelStroke, lineWidth: 1))
            )
    }
}

/// The pink-purple capsule button used for main actions.
struct CollectorPrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var isLoading = false
    var isDisabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().tint(.white)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title).font(.monumentExtended(size: 15))
            }
            .foregroundColor(.white)
            .padding(.vertical, 13)
            .padding(.horizontal, 30)
            .frame(maxWidth: .infinity)
            .background(CollectorStyle.ctaGradient)
            .cornerRadius(25)
            .opacity(isDisabled ? 0.45 : 1)
        }
        .disabled(isDisabled || isLoading)
    }
}

/// Full-screen black backdrop with a title, for every collector screen.
struct CollectorScreen<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    VStack(spacing: 6) {
                        Text(title)
                            .font(.monumentExtended(size: 26))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                        if let subtitle {
                            Text(subtitle)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.65))
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(.top, 8)
                    content
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// A short error line in the app's red, for failed calls.
struct CollectorErrorText: View {
    let message: String?

    var body: some View {
        if let message {
            Text(message)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color(red: 1, green: 0.45, blue: 0.45))
                .multilineTextAlignment(.center)
        }
    }
}

/// Shows a card the player just earned: the card itself on a glow in its rarity's colour.
struct CollectorRevealView: View {
    let card: GrantedCard
    var headline: String = "New card"
    var detail: String? = nil
    let onDone: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.92).ignoresSafeArea()
            VStack(spacing: 18) {
                Text(headline)
                    .font(.monumentExtended(size: 22))
                    .foregroundColor(.white)
                Text(RarityColors.displayName(for: card.rarity).uppercased())
                    .font(.system(size: 13, weight: .heavy))
                    .tracking(2)
                    .foregroundColor(RarityColors.swiftUIColor(for: card.rarity))
                ZStack {
                    RarityRevealGlow(rarityTier: card.rarity, isActive: shown, diameter: 420)
                    CardView(card: card.toUserCard(), cardWidth: 200, cardHeight: 310, onPress: {})
                        .scaleEffect(shown ? 1 : 0.6)
                        .opacity(shown ? 1 : 0)
                }
                .frame(height: 340)
                if let detail {
                    Text(detail)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                CollectorPrimaryButton(title: "Nice", action: onDone)
                    .padding(.horizontal, 40)
            }
        }
        .onAppear {
            let level = RarityColors.revealLevel(for: card.rarity)
            UIImpactFeedbackGenerator(style: level >= 2 ? .heavy : .medium).impactOccurred()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { shown = true }
        }
    }
}

/// Placeholder body for a feature whose screen isn't built yet.
struct CollectorComingSoonView: View {
    let feature: HomeGame

    var body: some View {
        CollectorScreen(title: feature.title, subtitle: feature.tagline) {
            CollectorPanel {
                Text("Coming soon.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
