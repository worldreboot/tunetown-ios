import SwiftUI
import UIKit

/// Opening a crate: the dealt cards come out of the torn pack face down and land in a grid. The
/// player can peek at facts about a card (its year, album or BPM, like Crate Digging), keeps one,
/// names its song if the drop guess is on, then sees the rest of the pack turn over.
///
/// The server deals the cards (crate-deal), each drawn on the published odds, answers peeks
/// (crate-peek) and only reveals the cards once one is picked (crate-pick). The pick is real: the
/// kept card is the one at that spot.
struct CardGridPickerView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    let artistName: String
    /// True when shown over the torn pack: the cards start at the pack's mouth and fly to their
    /// places. Otherwise they're simply there (a resumed drop guess).
    var emergesFromPack = false

    @State private var dealt = false
    @State private var fallsIn = false
    @State private var selectedIndex: Int?
    @State private var showPickedCard = false
    @State private var pickedFaceUp = false
    @State private var revealRest = false
    @State private var showContinue = false
    @State private var hasPlayedIntro = false

    private let selectionHaptic = UISelectionFeedbackGenerator()
    // The grid of the original pack opening: two cards a row, falling in one after another.
    private let gridPadding: CGFloat = 8
    private let cardMargin: CGFloat = 4
    private let fallStagger: Double = 0.3

    private var count: Int { max(viewModel.ringCardCount, 1) }
    private var rowCount: Int { (count + 1) / 2 }
    private var hasPicked: Bool { viewModel.pickedRingIndex != nil }
    private var peekState: CratePeekState? { viewModel.peekState?.enabled == true ? viewModel.peekState : nil }

    var body: some View {
        GeometryReader { geometry in
            let cardWidth = max(60, (geometry.size.width - gridPadding * 2) / 2 - cardMargin * 2)
            let cardHeight = cardWidth * 1.5

            ZStack {
                VStack(spacing: 0) {
                    header
                        .padding(.top, 14)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 10)

                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: cardMargin * 2) {
                                ForEach(0..<rowCount, id: \.self) { row in
                                    HStack(spacing: cardMargin * 2) {
                                        ForEach(row * 2..<min(count, row * 2 + 2), id: \.self) { index in
                                            cell(index: index, width: cardWidth, height: cardHeight, proxy: proxy)
                                        }
                                    }
                                    .id("row-\(row)")
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 12)
                            .padding(.bottom, 24)
                        }
                    }

                    panel
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                        .padding(.bottom, 16)
                }
                .opacity(dealt ? 1 : 0)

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

    private func cell(index: Int, width: CGFloat, height: CGFloat, proxy: ScrollViewProxy) -> some View {
        let isSelected = selectedIndex == index && !hasPicked
        return FallInCard(
            index: index,
            animates: fallsIn,
            staggerDelay: fallStagger,
            onStart: {
                // Follow the falling cards down the grid, as the original opening did.
                guard rowCount > 2, selectedIndex == nil else { return }
                withAnimation(.easeInOut(duration: 0.5)) {
                    proxy.scrollTo("row-\(index / 2)", anchor: .center)
                }
            },
            onLanded: {
                // Once the last card is down, go back to the top to choose.
                guard index == count - 1, rowCount > 2, selectedIndex == nil else { return }
                withAnimation(.easeInOut(duration: 0.6)) {
                    proxy.scrollTo("row-0", anchor: .top)
                }
            }
        ) {
            gridCard(index: index, width: width, height: height)
                .frame(width: width, height: height)
        }
        .scaleEffect(isSelected ? 1.03 : 1)
        .zIndex(isSelected ? 2 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: selectedIndex)
        .padding(cardMargin)
        .onTapGesture { tap(index) }
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel(for: index))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tap(index) }
    }

    // MARK: - Cards

    @ViewBuilder
    private func gridCard(index: Int, width: CGFloat, height: CGFloat) -> some View {
        let drop = viewModel.drops.indices.contains(index) && hasPicked ? viewModel.drops[index] : nil
        let isPicked = viewModel.pickedRingIndex == index
        let isSelected = selectedIndex == index && !hasPicked
        let highlight: Color = isPicked && revealRest
            ? RarityColors.swiftUIColor(for: drop?.rarityTier)
            : isSelected ? Color.white : Color.clear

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
            CardBackView(
                artistName: artistName,
                number: index + 1,
                stickers: peekState?.peeks(at: index) ?? [],
                width: width
            )
        }
        .overlay(
            RoundedRectangle(cornerRadius: min(28, width * 0.14), style: .continuous)
                .stroke(highlight, lineWidth: 3)
        )
        .opacity(revealRest && !isPicked ? 0.85 : 1)
    }

    // MARK: - Header and panel

    private var header: some View {
        VStack(spacing: 8) {
            Text(revealRest ? "THE REST OF THE PACK" : "PICK A CARD")
                .font(.monumentExtended(size: 20))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)

            Text(headerHint)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white.opacity(0.65))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var headerHint: String {
        if revealRest { return "You kept the highlighted card." }
        let guesses = FeatureFlagService.shared.isOn(.soundcheck)
        switch (peekState != nil, guesses) {
        case (true, true):
            return "Peek at a card's facts, keep one, then name its song. The faster you name it, the rarer it is."
        case (true, false):
            return "Peek at a card's facts, then keep the one you want."
        case (false, true):
            return "Choose a card, then name its song. The faster you name it, the rarer it is."
        case (false, false):
            return "Choose a card to keep. Every card has the same odds."
        }
    }

    @ViewBuilder
    private var panel: some View {
        if showContinue {
            gradientButton("CONTINUE") { viewModel.finishCardRing() }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
        } else if viewModel.isPickingCard {
            ProgressView()
                .tint(.white)
                .frame(height: 60)
        } else if hasPicked {
            Color.clear.frame(height: 60)
        } else if let selectedIndex {
            VStack(spacing: 12) {
                if let peekState {
                    peekPanel(peekState, index: selectedIndex)
                }
                gradientButton("KEEP CARD \(selectedIndex + 1)") { pick(selectedIndex) }
            }
        } else {
            Text(peekState != nil ? "Tap a card to peek at it or keep it" : "Tap a card to choose it")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.75))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.08))
                .clipShape(Capsule())
                .frame(height: 60)
        }
    }

    private func gradientButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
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
    }

    // MARK: - Peeking

    private func peekPanel(_ state: CratePeekState, index: Int) -> some View {
        let cost: Double = state.nextPeekCost ?? 0
        let counterColor: Color = viewModel.peekError != nil
            ? Color(red: 1, green: 0.45, blue: 0.45)
            : cost > 0 ? CollectorStyle.gold : Color(red: 0.45, green: 0.9, blue: 0.6)
        let attributes: [String] = state.attributes ?? ["year", "album", "bpm"]

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("PEEK AT CARD \(index + 1)")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(1)
                    .foregroundColor(.white.opacity(0.8))
                Spacer()
                Text(viewModel.peekError ?? peekCounterText(state))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(counterColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            HStack(spacing: 8) {
                ForEach(attributes, id: \.self) { attribute in
                    peekChip(attribute, state: state, index: index)
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.07))
        .cornerRadius(14)
    }

    private func peekCounterText(_ state: CratePeekState) -> String {
        let cost = state.nextPeekCost ?? 0
        if cost <= 0 {
            return "\(state.freePeeksLeft ?? 0) of \(state.freePeeks ?? 0) free peeks left"
        }
        return "\(Int(cost)) coins a peek"
    }

    private func peekChip(_ attribute: String, state: CratePeekState, index: Int) -> some View {
        let revealed: CratePeek? = state.peek(at: index, attribute: attribute)
        let isLoading: Bool = viewModel.peekingKey == "\(index)-\(attribute)"
        let title: String = attribute == "bpm" ? "BPM" : attribute.capitalized
        let icon: String = attribute == "year" ? "calendar" : attribute == "bpm" ? "metronome" : "opticaldisc"
        let cost: Double = state.nextPeekCost ?? 0
        let fill: Color = revealed != nil
            ? stickerColor(attribute).opacity(revealed?.isUnknown == true ? 0.55 : 1)
            : Color.white.opacity(0.12)
        let label: String = revealed.map { "\(title): \($0.isUnknown ? "unknown" : $0.value)" } ?? "Peek at the \(title)"
        let hint: String = revealed != nil ? "" : cost > 0 ? "Costs \(Int(cost)) coins" : "Free"

        return Button {
            Task { await viewModel.peekRingCard(at: index, attribute: attribute) }
        } label: {
            HStack(spacing: 5) {
                if isLoading {
                    ProgressView().tint(.white).scaleEffect(0.7)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .bold))
                }
                Text(revealed?.stickerText ?? title)
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.leading)
            }
            .foregroundColor(revealed != nil ? .black.opacity(0.85) : .white)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(RoundedRectangle(cornerRadius: 10).fill(fill))
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(revealed != nil || viewModel.peekingKey != nil)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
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
                    CardBackView(artistName: artistName, width: 220)
                }
                .frame(width: 220, height: 330)
            }
        }
    }

    // MARK: - Actions

    private func tap(_ index: Int) {
        guard dealt, !hasPicked, !viewModel.isPickingCard else { return }
        selectionHaptic.selectionChanged()
        viewModel.peekError = nil
        selectedIndex = selectedIndex == index ? nil : index
    }

    private func pick(_ index: Int) {
        guard !hasPicked, !viewModel.isPickingCard, viewModel.peekingKey == nil else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.85)
        Task { @MainActor in
            // In a drop guess this is false until the song has been named; the reveal then starts
            // from `guessRevealPending`.
            guard await viewModel.pickRingCard(at: index) else { return }
            await revealPickedCard()
        }
    }

    /// A drop guess has finished: turn the kept card over with the guess's result line.
    private func revealGuessedCard() {
        viewModel.consumeGuessReveal()
        Task { @MainActor in
            await revealPickedCard()
        }
    }

    /// Shows the kept card big, turns it over with its rarity, then turns the rest of the pack.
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
        selectionHaptic.prepare()
        if viewModel.guessRevealPending {
            // A resumed drop guess: the card is already chosen, so reveal it.
            dealt = true
            revealGuessedCard()
            return
        }
        fallsIn = emergesFromPack
        dealt = true
        guard emergesFromPack else { return }
        // A light tap as each card lands.
        let taps = UIImpactFeedbackGenerator(style: .light)
        taps.prepare()
        for index in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * fallStagger + 0.45) {
                taps.impactOccurred(intensity: 0.5)
            }
        }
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
        let facts = (peekState?.peeks(at: index) ?? []).map(\.stickerText).joined(separator: ", ")
        let selected = selectedIndex == index ? ", selected" : ""
        return "Face-down card \(index + 1)\(selected)" + (facts.isEmpty ? "" : ". \(facts)")
    }
}

/// The sticker colour for a peeked fact, as on Crate Digging's sleeves.
private func stickerColor(_ attribute: String) -> Color {
    switch attribute {
    case "year": return CollectorStyle.gold
    case "bpm": return Color(red: 0.45, green: 0.9, blue: 1.0)
    default: return CollectorStyle.pink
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

/// Drops its card in from above with a spin and a bounce, the way the original pack opening dealt
/// its cards: one after another, `staggerDelay` apart.
private struct FallInCard<Content: View>: View {
    let index: Int
    let animates: Bool
    let staggerDelay: Double
    var onStart: () -> Void = {}
    var onLanded: () -> Void = {}
    @ViewBuilder let content: () -> Content

    @State private var translateY: CGFloat = 0
    @State private var scale: CGFloat = 1
    @State private var opacity: Double = 1
    @State private var rotation: Double = 0
    @State private var hasAnimated = false

    private let dropDuration: Double = 0.7

    var body: some View {
        content()
            .offset(y: translateY)
            .opacity(opacity)
            .scaleEffect(scale)
            .rotationEffect(.degrees(rotation))
            .onAppear(perform: fall)
    }

    private func fall() {
        guard animates, !hasAnimated else { return }
        hasAnimated = true

        // Start above the slot, small and tilted, without animating into that pose.
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            translateY = -160
            scale = 0.4
            opacity = 0
            rotation = -12
        }

        let delay = Double(index) * staggerDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            onStart()
            withAnimation(.easeOut(duration: 0.4)) { opacity = 1 }
            withAnimation(.easeOut(duration: dropDuration)) { translateY = 0 }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { rotation = 0 }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { scale = 1.04 }
        }
        // The bounce as it lands.
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + dropDuration) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.64)) { translateY = -4 }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { scale = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + dropDuration + 0.3) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.67)) { translateY = 0 }
            onLanded()
        }
    }
}

/// The back of a face-down card: a dark tune64 card with a glowing rim, record grooves around the
/// tune64 icon, and the wordmark. On top go the card's number in the grid (in two corners, like a
/// playing card) and a sticker for each fact peeked at.
private struct CardBackView: View {
    let artistName: String
    var number: Int?
    var stickers: [CratePeek] = []
    var width: CGFloat = 118

    private var height: CGFloat { width * 1.5 }
    private var cornerRadius: CGFloat { min(28, width * 0.14) }
    private var rim: CGFloat { max(3, width * 0.035) }
    private var inset: CGFloat { rim + width * 0.045 }

    private static let cyan = Color(red: 0.36, green: 0.86, blue: 1.0)
    private var rimGradient: LinearGradient {
        LinearGradient(
            colors: [Self.cyan, CollectorStyle.purple, CollectorStyle.pink, CollectorStyle.purple, Self.cyan],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        artwork
            .frame(width: width, height: height)
            // Drawn once into an image: a grid of these scrolls and scales as single layers.
            .drawingGroup()
            .overlay(stickerStack, alignment: .bottomLeading)
    }

    private var artwork: some View {
        ZStack {
            // The card stock: deep indigo falling to near black.
            LinearGradient(
                colors: [
                    Color(red: 0.17, green: 0.12, blue: 0.42),
                    Color(red: 0.08, green: 0.06, blue: 0.2),
                    Color(red: 0.03, green: 0.03, blue: 0.09),
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // A glow behind the icon.
            RadialGradient(
                colors: [CollectorStyle.purple.opacity(0.7), CollectorStyle.pink.opacity(0.18), .clear],
                center: UnitPoint(x: 0.5, y: 0.42),
                startRadius: 0,
                endRadius: width * 0.78
            )

            // Record grooves around the icon.
            ZStack {
                ForEach(0..<9, id: \.self) { ring in
                    Circle()
                        .stroke(Color.white.opacity(ring % 3 == 0 ? 0.13 : 0.06), lineWidth: max(0.5, width * 0.006))
                        .frame(width: width * (0.66 + 0.14 * CGFloat(ring)), height: width * (0.66 + 0.14 * CGFloat(ring)))
                }
            }
            .offset(y: -height * 0.08)

            // A sheen across the top corner.
            LinearGradient(
                colors: [Color.white.opacity(0.14), .clear],
                startPoint: .topLeading,
                endPoint: UnitPoint(x: 0.6, y: 0.5)
            )

            // A fine inner frame.
            RoundedRectangle(cornerRadius: max(2, cornerRadius - inset * 0.7), style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: max(0.5, width * 0.006))
                .padding(inset)

            VStack(spacing: 0) {
                medallion
                    .padding(.top, height * 0.13)
                Spacer(minLength: 0)
                wordmark
                    .padding(.bottom, height * 0.115)
            }

            cornerNumbers
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(rimGradient, lineWidth: rim)
        )
    }

    /// The tune64 icon, ringed like a record's label.
    private var medallion: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.35))
            Circle()
                .strokeBorder(rimGradient, lineWidth: max(1, width * 0.012))
            Image("app-icon-transparent")
                .resizable()
                .scaledToFit()
                .padding(-width * 0.05)
        }
        .frame(width: width * 0.6, height: width * 0.6)
    }

    private var wordmark: some View {
        VStack(spacing: width * 0.03) {
            Text("TUNE64")
                .font(.monumentExtended(size: max(8, width * 0.115)))
                .fontWeight(.bold)
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Capsule()
                .fill(rimGradient)
                .frame(width: width * 0.3, height: max(1, width * 0.012))
            Text(artistName.uppercased())
                .font(.system(size: max(6, width * 0.058), weight: .semibold))
                .tracking(width * 0.012)
                .foregroundColor(.white.opacity(0.62))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, inset + width * 0.04)
    }

    /// The card's number in the top-left corner and, upside down, in the bottom-right.
    @ViewBuilder
    private var cornerNumbers: some View {
        if let number {
            let label = Text("\(number)")
                .font(.monumentExtended(size: max(8, width * 0.085)))
                .foregroundColor(.white.opacity(0.9))
            ZStack {
                label
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                label
                    .rotationEffect(.degrees(180))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .padding(inset + width * 0.035)
        }
    }

    private var stickerStack: some View {
        VStack(alignment: .leading, spacing: max(2, width * 0.015)) {
            ForEach(stickers, id: \.self) { peek in
                Text(peek.stickerText)
                    .font(.system(size: max(8, width * 0.075), weight: .heavy, design: .rounded))
                    .foregroundColor(.black.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, width * 0.035)
                    .padding(.vertical, width * 0.012)
                    .background(
                        RoundedRectangle(cornerRadius: width * 0.03)
                            .fill(stickerColor(peek.attribute).opacity(peek.isUnknown ? 0.7 : 1))
                    )
                    .rotationEffect(.degrees(-3))
            }
        }
        .padding(.leading, inset + width * 0.02)
        .padding(.bottom, height * 0.3)
    }
}
