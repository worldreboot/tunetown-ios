import SwiftUI
import UIKit

/// Opening a crate: the player swipes up on (or taps) the 3D crate, it hops open with a glow, and
/// the ten face-down cards rise out of it into a fan. The card ring (CardRingPickerView) then
/// takes over for the pick, the song guess and the reveal.
///
/// The server deals the cards (crate-deal) while the crate opens. If the deal isn't back by the
/// time the crate is open (for example while the artist's songs are still being prepared), the
/// crate rattles until it is.
struct CrateRevealView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    let crateImageUrl: String?
    let crateArtistName: String
    let onClose: () -> Void

    @State private var phase: CrateScenePhase = .idle
    @State private var dragOffset: CGSize = .zero
    @State private var hasSettledDeal = false
    @State private var hasCompleted = false
    @State private var isPastLiftThreshold = false
    @State private var hintBounce = false

    /// How far up (in points) a swipe must travel to open the crate.
    private let swipeDistance: CGFloat = 70

    private var tilt: CGPoint {
        CGPoint(
            x: max(-1, min(1, dragOffset.width / 140)),
            // Dragging up lifts the sleeves instead of tilting, so only downward drags tilt back.
            y: max(0, min(1, dragOffset.height / 180))
        )
    }

    private var lift: CGFloat {
        max(0, min(1, -dragOffset.height / (swipeDistance * 1.8)))
    }

    private var configuration: Crate3DConfiguration {
        // Real crates haven't been dealt yet, so their sleeves stay plain. The debug opener knows
        // its cards up front; it shows the ones that weren't pulled so the sleeves don't spoil it.
        let previews = viewModel.isRealCrate
            ? []
            : viewModel.drops.filter { !$0.isWinner }.prefix(10).map { Crate3DCardPreview(id: $0.id, imageUrl: $0.imageUrl) }
        return Crate3DConfiguration(imageUrl: crateImageUrl, artistName: crateArtistName, cardPreviews: previews)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // A warm pool of light where the crate stands.
            RadialGradient(
                colors: [Color(red: 0.55, green: 0.32, blue: 0.12).opacity(phase == .idle ? 0.28 : 0.42), .clear],
                center: UnitPoint(x: 0.5, y: 0.58),
                startRadius: 10,
                endRadius: 340
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.6), value: phase)

            // The debug opener knows the pulled card already: hint its rarity as the cards rise.
            RarityRevealGlow(
                rarityTier: viewModel.winnerDrop?.rarityTier,
                isActive: phase == .rising && viewModel.winnerDrop != nil
            )

            GeometryReader { geometry in
                let width = min(geometry.size.width, 430)
                let height = min(geometry.size.height * 0.8, width * 1.3)

                SceneKitCrateView(
                    configuration: configuration,
                    style: .stage,
                    phase: phase,
                    tilt: tilt,
                    lift: lift
                )
                .frame(width: width, height: height)
                .contentShape(Rectangle())
                .gesture(dragGesture)
                .position(x: geometry.size.width / 2, y: geometry.size.height * 0.5)
                .accessibilityElement()
                .accessibilityLabel("\(crateArtistName) crate")
                .accessibilityHint(phase == .idle ? "Double tap to open the crate." : "")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { openCrate() }
            }

            if phase == .idle {
                closeButton
                    .transition(.opacity)
            }

            VStack {
                Spacer()
                hint
                    .padding(.bottom, 42)
            }
            .allowsHitTesting(false)
        }
        .transition(.opacity)
        .onAppear {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                hintBounce = true
            }
        }
    }

    // MARK: - Pieces

    private var closeButton: some View {
        VStack {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.black.opacity(0.46))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
                }
                .accessibilityLabel("Close")

                Spacer()
            }
            .padding(.leading, 16)
            .padding(.top, 12)

            Spacer()
        }
    }

    @ViewBuilder
    private var hint: some View {
        switch phase {
        case .idle:
            VStack(spacing: 10) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundColor(.white.opacity(0.8))
                    .offset(y: hintBounce ? -6 : 2)
                hintCapsule {
                    Text("Swipe up to open the crate")
                        .font(.monumentExtended(size: 14))
                        .foregroundColor(.white.opacity(0.86))
                }
            }
            .transition(.opacity)
        case .waiting:
            hintCapsule {
                HStack(spacing: 10) {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(0.8)
                    Text(viewModel.isPreparingArtist ? "Getting \(crateArtistName)'s songs ready…" : "Dealing your cards…")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.86))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(.horizontal, 24)
            .transition(.opacity)
        case .opening, .rising:
            EmptyView()
        }
    }

    private func hintCapsule<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.42))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard phase == .idle else { return }
                dragOffset = value.translation
                // A click when the swipe has gone far enough to open.
                let pastThreshold = -value.translation.height >= swipeDistance
                if pastThreshold != isPastLiftThreshold {
                    isPastLiftThreshold = pastThreshold
                    if pastThreshold {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
                    }
                }
            }
            .onEnded { value in
                guard phase == .idle else { return }
                let translation = value.translation
                let isTap = abs(translation.width) < 10 && abs(translation.height) < 10
                let isMostlyVertical = abs(translation.height) > abs(translation.width) * 0.8
                let isSwipeUp = isMostlyVertical
                    && (translation.height <= -swipeDistance || value.predictedEndTranslation.height <= -swipeDistance * 2.6)
                isPastLiftThreshold = false
                dragOffset = .zero
                if isTap || isSwipeUp {
                    openCrate()
                }
            }
    }

    // MARK: - Opening

    private func openCrate() {
        guard phase == .idle, !hasCompleted else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 0.9)
        withAnimation(.easeOut(duration: 0.2)) {
            phase = .opening
        }
        hasSettledDeal = false

        Task { @MainActor in
            // Deal in the background while the crate opens.
            let deal = Task { @MainActor () -> Bool in
                let prepared = await viewModel.preparePackCardsForReveal()
                hasSettledDeal = true
                return prepared
            }

            // Let the crate unlock and open before deciding whether to wait for the deal.
            try? await Task.sleep(nanoseconds: UInt64(CrateOpenTiming.duration * 1_000_000_000))
            if !hasSettledDeal {
                withAnimation(.easeInOut(duration: 0.25)) {
                    phase = .waiting
                }
                playRattleHaptics()
            }

            let prepared = await deal.value
            guard prepared, viewModel.state == .packReveal else {
                // The view model has shown an error or the daily-limit paywall. Close the crate
                // again in case the player comes back to it.
                if viewModel.state == .packReveal {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        phase = .idle
                    }
                }
                return
            }

            withAnimation(.easeInOut(duration: 0.2)) {
                phase = .rising
            }
            playRiseHaptics()

            try? await Task.sleep(nanoseconds: UInt64((CrateRiseTiming.finished + 0.35) * 1_000_000_000))
            guard !hasCompleted else { return }
            hasCompleted = true
            viewModel.completePackReveal()
        }
    }

    /// Soft knocks in time with the crate rattling, for as long as it waits.
    private func playRattleHaptics() {
        Task { @MainActor in
            let knock = UIImpactFeedbackGenerator(style: .rigid)
            knock.prepare()
            try? await Task.sleep(nanoseconds: 550_000_000)
            while phase == .waiting {
                knock.impactOccurred(intensity: 0.45)
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard phase == .waiting else { return }
                knock.impactOccurred(intensity: 0.35)
                try? await Task.sleep(nanoseconds: 780_000_000)
            }
        }
    }

    /// A tick as each card clears the crate, building up, then a success tap once they're fanned.
    private func playRiseHaptics() {
        let tick = UIImpactFeedbackGenerator(style: .light)
        tick.prepare()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.8)
        for index in 0..<CrateRiseTiming.cardCount {
            DispatchQueue.main.asyncAfter(deadline: .now() + CrateRiseTiming.cardEmerges(index)) {
                tick.impactOccurred(intensity: 0.35 + CGFloat(index) * 0.06)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + CrateRiseTiming.finished) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}
