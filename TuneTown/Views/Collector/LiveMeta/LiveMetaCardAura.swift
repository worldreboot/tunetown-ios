import SwiftUI

enum LiveMetaStyle {
    /// Viral: a bright green-teal.
    static let viral = Color(red: 0.20, green: 0.95, blue: 0.70)
    static let viralDeep = Color(red: 0.05, green: 0.75, blue: 0.85)
    /// Legacy: warm vintage gold.
    static let legacy = Color(red: 0.93, green: 0.76, blue: 0.45)
}

extension View {
    /// Live Meta's card decoration: a pulsing green-teal aura and a VIRAL badge while the card's song
    /// is Viral, and a LEGACY badge for classics. Kept as its own modifier so CardView only needs one
    /// line; it draws nothing unless a screen provided a `LiveStatusStore` (see `.liveStatusStore`).
    ///
    /// `cardSize` is the card face; `centerOffsetY` moves the decoration onto the face when the view
    /// it's applied to is taller than the card (CardView pads 16pt above the card).
    func liveMetaAura(
        trackId: String?,
        cardSize: CGSize,
        cornerRadius: CGFloat = 28,
        centerOffsetY: CGFloat = 0,
        paused: Bool = false
    ) -> some View {
        modifier(LiveMetaAuraModifier(
            trackId: trackId,
            cardSize: cardSize,
            cornerRadius: cornerRadius,
            centerOffsetY: centerOffsetY,
            paused: paused
        ))
    }
}

private struct LiveMetaAuraModifier: ViewModifier {
    let trackId: String?
    let cardSize: CGSize
    let cornerRadius: CGFloat
    let centerOffsetY: CGFloat
    let paused: Bool

    @Environment(\.liveStatusStore) private var store

    func body(content: Content) -> some View {
        if let store, let trackId, !trackId.isEmpty {
            content
                .background(
                    LiveMetaGlow(store: store, trackId: trackId, cardSize: cardSize, cornerRadius: cornerRadius, paused: paused)
                        .offset(y: centerOffsetY)
                )
                .overlay(
                    LiveMetaBadges(store: store, trackId: trackId, cardSize: cardSize)
                        .offset(y: centerOffsetY)
                )
                .task(id: trackId) { store.request([trackId]) }
        } else {
            content
        }
    }
}

/// The pulsing glow behind a Viral card.
private struct LiveMetaGlow: View {
    @ObservedObject var store: LiveStatusStore
    let trackId: String
    let cardSize: CGSize
    let cornerRadius: CGFloat
    let paused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    private var animates: Bool { !paused && !reduceMotion }

    var body: some View {
        if store.status(for: trackId)?.isViral == true {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            ZStack {
                shape
                    .stroke(
                        LinearGradient(
                            colors: [LiveMetaStyle.viral, LiveMetaStyle.viralDeep, LiveMetaStyle.viral],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 10
                    )
                    .blur(radius: 12)
                    .opacity(animates ? (pulsing ? 0.95 : 0.45) : 0.75)
                shape
                    .stroke(LiveMetaStyle.viral.opacity(0.85), lineWidth: 2)
                    .padding(-3)
            }
            .frame(width: cardSize.width, height: cardSize.height)
            .scaleEffect(animates && pulsing ? 1.035 : 1.0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { startPulse() }
            .onChange(of: paused) { _ in startPulse() }
        }
    }

    private func startPulse() {
        guard animates else {
            pulsing = false
            return
        }
        pulsing = false
        withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
            pulsing = true
        }
    }
}

/// VIRAL (with the gain) and LEGACY badges in the card's top-left corner.
private struct LiveMetaBadges: View {
    @ObservedObject var store: LiveStatusStore
    let trackId: String
    let cardSize: CGSize

    private var fontSize: CGFloat { max(7, min(11, cardSize.width * 0.055)) }

    var body: some View {
        if let status = store.status(for: trackId), status.isViral || status.legacy {
            VStack(alignment: .leading, spacing: 3) {
                if status.isViral {
                    badge(
                        icon: "flame.fill",
                        text: status.gain > 0 ? "VIRAL +\(status.gain)" : "VIRAL",
                        foreground: .black,
                        background: LinearGradient(
                            colors: [LiveMetaStyle.viral, LiveMetaStyle.viralDeep],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .accessibilityLabel(status.gain > 0 ? "Viral, popularity up \(status.gain)" : "Viral")
                }
                if status.legacy {
                    badge(
                        icon: nil,
                        text: "LEGACY",
                        foreground: LiveMetaStyle.legacy,
                        background: LinearGradient(colors: [Color.black.opacity(0.75)], startPoint: .leading, endPoint: .trailing)
                    )
                    .overlay(Capsule().stroke(LiveMetaStyle.legacy.opacity(0.8), lineWidth: 1))
                    .accessibilityLabel("Legacy card: its popularity never drops")
                }
            }
            .padding(.top, cardSize.height * 0.035)
            .padding(.leading, cardSize.width * 0.05)
            .frame(width: cardSize.width, height: cardSize.height, alignment: .topLeading)
            .allowsHitTesting(false)
        }
    }

    private func badge(icon: String?, text: String, foreground: Color, background: LinearGradient) -> some View {
        HStack(spacing: 2) {
            if let icon {
                Image(systemName: icon).font(.system(size: fontSize, weight: .black))
            }
            Text(text)
                .font(.system(size: fontSize, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundColor(foreground)
        .padding(.horizontal, fontSize * 0.6)
        .padding(.vertical, fontSize * 0.25)
        .background(Capsule().fill(background))
        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
    }
}
