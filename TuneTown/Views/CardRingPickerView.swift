import SwiftUI
import UIKit

/// Opening a crate: the dealt cards lie face down in a ring. The player spins it, taps the card in
/// front to keep it, then sees the rest of the crate turn over.
///
/// The server deals the cards (crate-deal), each drawn on the published odds, and only reveals
/// them once one is picked (crate-pick). The pick is real: the kept card is the one at that spot.
struct CardRingPickerView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    let artistName: String

    /// Ring angle in degrees. Card `i` sits at `i * step + rotation`; 0 is the front.
    @State private var rotation: Double = 0
    @State private var dragStartRotation: Double?
    @State private var lastFrontIndex = 0
    @State private var showPickedCard = false
    @State private var pickedFaceUp = false
    @State private var revealRest = false
    @State private var showContinue = false
    @State private var hasPlayedIntro = false

    private let selectionHaptic = UISelectionFeedbackGenerator()
    private let degreesPerPoint = 0.45

    private var count: Int { max(viewModel.ringCardCount, 1) }
    private var step: Double { 360.0 / Double(count) }
    private var hasPicked: Bool { viewModel.pickedRingIndex != nil }

    private var frontIndex: Int {
        let raw = Int((-rotation / step).rounded())
        return ((raw % count) + count) % count
    }

    var body: some View {
        GeometryReader { geometry in
            let cardWidth = min(118, geometry.size.width * 0.3)
            let cardHeight = cardWidth * 1.5
            let radius = min(geometry.size.width * 0.38, 170)

            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 0) {
                    header
                        .padding(.top, 28)
                        .padding(.horizontal, 24)

                    Spacer(minLength: 12)

                    ring(cardWidth: cardWidth, cardHeight: cardHeight, radius: radius)
                        .frame(width: geometry.size.width, height: cardHeight * 1.45)

                    Spacer(minLength: 12)

                    footer
                        .padding(.horizontal, 24)
                        .padding(.bottom, 36)
                }

                if showPickedCard, let winner = viewModel.winnerDrop {
                    pickedOverlay(winner)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .zIndex(10)
                }
            }
        }
        .onAppear(perform: playIntro)
        .onChange(of: viewModel.guessRevealPending) { pending in
            if pending { revealGuessedCard() }
        }
    }

    // MARK: - Ring

    private func ring(cardWidth: CGFloat, cardHeight: CGFloat, radius: CGFloat) -> some View {
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                let angle = normalized(Double(index) * step + rotation)
                let radians = angle * .pi / 180
                let depth = cos(radians) // 1 at the front, -1 at the back
                let nearness = (depth + 1) / 2

                ringCard(index: index, width: cardWidth, height: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .rotation3DEffect(.degrees(angle * 0.55), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                    .scaleEffect(0.6 + 0.4 * nearness)
                    .offset(x: CGFloat(sin(radians)) * radius, y: CGFloat(-nearness) * 14)
                    .opacity(0.45 + 0.55 * nearness)
                    .zIndex(depth)
                    .onTapGesture { tap(index) }
                    .accessibilityElement()
                    .accessibilityLabel(accessibilityLabel(for: index))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { tap(index) }
            }
        }
        .contentShape(Rectangle())
        .gesture(spinGesture)
    }

    @ViewBuilder
    private func ringCard(index: Int, width: CGFloat, height: CGFloat) -> some View {
        let drop = viewModel.drops.indices.contains(index) && hasPicked ? viewModel.drops[index] : nil
        let isPicked = viewModel.pickedRingIndex == index
        let highlight = isPicked && revealRest ? RarityColors.swiftUIColor(for: drop?.rarityTier) : Color.clear

        FlipCard(isFaceUp: revealRest && drop != nil) {
            if let drop {
                CardView(
                    card: drop.toUserCard(),
                    cardWidth: width,
                    cardHeight: height,
                    onPress: {},
                    isInteractive: false,
                    animationsPaused: true,
                    showsCraftBadge: isPicked
                )
            } else {
                Color.clear
            }
        } back: {
            CardBackView(artistName: artistName)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(highlight, lineWidth: 3)
        )
        .opacity(revealRest && !isPicked ? 0.85 : 1)
    }

    private var spinGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                guard !hasPicked, !viewModel.isPickingCard else { return }
                if dragStartRotation == nil {
                    dragStartRotation = rotation
                    selectionHaptic.prepare()
                }
                rotation = (dragStartRotation ?? rotation) + Double(value.translation.width) * degreesPerPoint
                tickIfFrontChanged()
            }
            .onEnded { value in
                guard !hasPicked, !viewModel.isPickingCard else {
                    dragStartRotation = nil
                    return
                }
                let start = dragStartRotation ?? rotation
                let projected = start + Double(value.predictedEndTranslation.width) * degreesPerPoint
                dragStartRotation = nil
                withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) {
                    rotation = (projected / step).rounded() * step
                }
                lastFrontIndex = frontIndex
            }
    }

    // MARK: - Header and footer

    private var header: some View {
        VStack(spacing: 8) {
            Text(revealRest ? "THE REST OF THE CRATE" : "PICK A CARD")
                .font(.monumentExtended(size: 20))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)

            Text(revealRest
                 ? "You kept the highlighted card."
                 : FeatureFlagService.shared.isOn(.soundcheck)
                    ? "Spin the ring and tap the card in front, then name its song. The faster you name it, the rarer it is."
                    : "Spin the ring and tap the card in front. Every card has the same odds.")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white.opacity(0.65))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var footer: some View {
        if showContinue {
            Button {
                viewModel.finishCardRing()
            } label: {
                Text("CONTINUE")
                    .font(.monumentExtended(size: 18))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(
                        LinearGradient(
                            colors: [Color(red: 127 / 255, green: 108 / 255, blue: 1), Color(red: 1, green: 0.43, blue: 0.78)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .cornerRadius(30)
            }
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        } else if viewModel.isPickingCard {
            ProgressView()
                .tint(.white)
                .frame(height: 60)
        } else if !hasPicked {
            Text("Tap the front card to keep it")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.75))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.08))
                .clipShape(Capsule())
                .frame(height: 60)
        } else {
            Color.clear.frame(height: 60)
        }
    }

    // MARK: - Picked card

    private func pickedOverlay(_ winner: CrateDropUI) -> some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()

            RarityRevealGlow(rarityTier: winner.rarityTier, isActive: pickedFaceUp)

            VStack(spacing: 14) {
                Text(RarityColors.displayName(for: winner.rarityTier).uppercased())
                    .font(.monumentExtended(size: 16))
                    .tracking(3)
                    .foregroundColor(RarityColors.swiftUIColor(for: winner.rarityTier))
                    .opacity(pickedFaceUp ? 1 : 0)

                // Drop guess: how fast the song was named, e.g. "Named in 1s — Epic".
                if let line = viewModel.guessResultLine {
                    Text(line)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                        .opacity(pickedFaceUp ? 1 : 0)
                }

                FlipCard(isFaceUp: pickedFaceUp) {
                    CardView(
                        card: winner.toUserCard(),
                        cardWidth: 220,
                        cardHeight: 330,
                        onPress: {},
                        isInteractive: false
                    )
                } back: {
                    CardBackView(artistName: artistName)
                }
                .frame(width: 220, height: 330)
            }
        }
    }

    // MARK: - Actions

    private func tap(_ index: Int) {
        guard !hasPicked, !viewModel.isPickingCard else { return }
        if index == frontIndex {
            pick(index)
        } else {
            bringToFront(index)
        }
    }

    private func bringToFront(_ index: Int) {
        let target = -Double(index) * step
        let delta = normalized(target - rotation)
        selectionHaptic.selectionChanged()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
            rotation += delta
        }
        lastFrontIndex = index
    }

    private func pick(_ index: Int) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.85)
        Task { @MainActor in
            // In a drop guess this is false until the song has been named; the reveal then starts
            // from `guessRevealPending`.
            guard await viewModel.pickRingCard(at: index) else { return }
            await revealPickedCard()
        }
    }

    /// A drop guess has finished: turn the card in front over with the guess's result line.
    private func revealGuessedCard() {
        viewModel.consumeGuessReveal()
        if let picked = viewModel.pickedRingIndex, picked != frontIndex {
            // Face the kept card (a resumed guess opens the ring straight on it, with no intro).
            rotation = -Double(picked) * step
            lastFrontIndex = picked
        }
        Task { @MainActor in
            await revealPickedCard()
        }
    }

    /// Shows the kept card big, turns it over with its rarity, then turns the rest of the crate.
    private func revealPickedCard() async {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            showPickedCard = true
        }
        try? await Task.sleep(nanoseconds: 450_000_000)
        withAnimation(.easeInOut(duration: 0.6)) {
            pickedFaceUp = true
        }
        try? await Task.sleep(nanoseconds: 550_000_000)
        playRarityHaptics(for: viewModel.winnerDrop?.rarityTier)

        // A drop guess adds a result line to read, so the card stays up a little longer.
        try? await Task.sleep(nanoseconds: viewModel.guessResultLine != nil ? 2_300_000_000 : 1_600_000_000)
        withAnimation(.easeInOut(duration: 0.35)) {
            showPickedCard = false
        }
        withAnimation(.easeInOut(duration: 0.7).delay(0.2)) {
            revealRest = true
        }
        try? await Task.sleep(nanoseconds: 900_000_000)
        withAnimation(.easeOut(duration: 0.3)) {
            showContinue = true
        }
    }

    private func playIntro() {
        guard !hasPlayedIntro else { return }
        hasPlayedIntro = true
        if viewModel.guessRevealPending {
            // A resumed drop guess: the card is already chosen, so skip the spin and reveal it.
            revealGuessedCard()
            return
        }
        rotation = 180
        withAnimation(.spring(response: 1.1, dampingFraction: 0.78)) {
            rotation = 0
        }
        lastFrontIndex = 0
        selectionHaptic.prepare()
    }

    private func tickIfFrontChanged() {
        let front = frontIndex
        guard front != lastFrontIndex else { return }
        lastFrontIndex = front
        selectionHaptic.selectionChanged()
    }

    private func playRarityHaptics(for rarity: String?) {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let level = RarityColors.revealLevel(for: rarity)
        guard level >= 2 else { return }
        let heavy = UIImpactFeedbackGenerator(style: .heavy)
        heavy.prepare()
        let beats = level >= 3 ? 3 : 1
        for beat in 0..<beats {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14 + Double(beat) * 0.16) {
                heavy.impactOccurred(intensity: 1.0)
            }
        }
    }

    private func accessibilityLabel(for index: Int) -> String {
        if revealRest, viewModel.drops.indices.contains(index) {
            let drop = viewModel.drops[index]
            let kept = viewModel.pickedRingIndex == index ? ", kept" : ""
            return "\(drop.trackName), \(RarityColors.displayName(for: drop.rarityTier))\(kept)"
        }
        return index == frontIndex ? "Face-down card, in front. Double tap to keep it." : "Face-down card \(index + 1)"
    }

    /// Wraps an angle into -180...180.
    private func normalized(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value > 180 { value -= 360 }
        if value < -180 { value += 360 }
        return value
    }
}

/// Shows `back` until `isFaceUp`, then turns over to `front`.
private struct FlipCard<Front: View, Back: View>: View {
    let isFaceUp: Bool
    @ViewBuilder let front: () -> Front
    @ViewBuilder let back: () -> Back

    var body: some View {
        ZStack {
            back()
                .opacity(isFaceUp ? 0 : 1)
            front()
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(isFaceUp ? 1 : 0)
        }
        .rotation3DEffect(.degrees(isFaceUp ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    }
}

/// The back of a face-down card.
private struct CardBackView: View {
    let artistName: String

    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(
                LinearGradient(
                    colors: [Color(red: 0.17, green: 0.12, blue: 0.38), Color(red: 0.05, green: 0.05, blue: 0.12)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        LinearGradient(
                            colors: [Color(red: 127 / 255, green: 108 / 255, blue: 1), Color(red: 1, green: 0.43, blue: 0.78)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
            )
            .overlay(
                VStack(spacing: 6) {
                    Image(systemName: "music.note")
                        .font(.system(size: 22, weight: .bold))
                    Text("tune64")
                        .font(.monumentExtended(size: 13))
                    Text(artistName.uppercased())
                        .font(.system(size: 8, weight: .bold))
                        .tracking(1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .foregroundColor(.white.opacity(0.85))
                .padding(8)
            )
    }
}
