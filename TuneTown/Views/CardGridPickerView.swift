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
    @State private var selectedIndex: Int?
    @State private var showPickedCard = false
    @State private var pickedFaceUp = false
    @State private var revealRest = false
    @State private var showContinue = false
    @State private var hasPlayedIntro = false

    private let selectionHaptic = UISelectionFeedbackGenerator()
    private let headerHeight: CGFloat = 118
    private let panelHeight: CGFloat = 196

    private var count: Int { max(viewModel.ringCardCount, 1) }
    private var hasPicked: Bool { viewModel.pickedRingIndex != nil }
    private var peekState: CratePeekState? { viewModel.peekState?.enabled == true ? viewModel.peekState : nil }

    var body: some View {
        GeometryReader { geometry in
            let layout = GridLayout(
                count: count,
                area: CGRect(
                    x: 0,
                    y: headerHeight,
                    width: geometry.size.width,
                    height: max(120, geometry.size.height - headerHeight - panelHeight)
                )
            )
            // Where the torn pack's mouth is on screen (the tear line of the zoomed-in pack).
            let mouth = CGPoint(
                x: geometry.size.width / 2,
                y: geometry.size.height - max(86, geometry.safeAreaInsets.bottom + 70)
            )

            ZStack {
                VStack(spacing: 0) {
                    header
                        .padding(.top, 22)
                        .padding(.horizontal, 24)
                        .frame(height: headerHeight, alignment: .top)

                    Spacer(minLength: 0)

                    panel
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                        .frame(height: panelHeight, alignment: .bottom)
                }
                .opacity(dealt ? 1 : 0)
                .animation(.easeOut(duration: 0.35).delay(emergesFromPack ? 0.75 : 0), value: dealt)

                ForEach(0..<count, id: \.self) { index in
                    let isSelected = selectedIndex == index && !hasPicked
                    gridCard(index: index, width: layout.cardWidth, height: layout.cardHeight)
                        .frame(width: layout.cardWidth, height: layout.cardHeight)
                        .scaleEffect(dealt ? (isSelected ? 1.07 : 1) : 0.42)
                        .rotationEffect(.degrees(dealt ? 0 : Double((index % 5) - 2) * 7))
                        .opacity(dealt ? 1 : 0)
                        .position(dealt ? layout.center(of: index) : mouth)
                        .zIndex(isSelected ? 2 : 1)
                        .animation(
                            emergesFromPack
                                ? .spring(response: 0.55, dampingFraction: 0.8).delay(Double(index) * 0.06)
                                : nil,
                            value: dealt
                        )
                        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: selectedIndex)
                        .onTapGesture { tap(index) }
                        .accessibilityElement()
                        .accessibilityLabel(accessibilityLabel(for: index))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { tap(index) }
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

    /// Where each card sits: rows of up to `columns`, the last row centred, sized to fit `area`.
    private struct GridLayout {
        let count: Int
        let area: CGRect
        let columns: Int
        let rows: Int
        let cardWidth: CGFloat
        let cardHeight: CGFloat
        let gap: CGFloat = 12

        init(count: Int, area: CGRect) {
            self.count = count
            self.area = area
            let columns = count <= 4 ? 2 : count <= 9 ? 3 : count <= 12 ? 4 : 5
            let rows = Int((Double(count) / Double(columns)).rounded(.up))
            self.columns = columns
            self.rows = rows
            let byWidth = (area.width - 32 - CGFloat(columns - 1) * 12) / CGFloat(columns)
            let byHeight = (area.height - 12 - CGFloat(rows - 1) * 12) / CGFloat(rows) / 1.5
            cardWidth = max(40, min(byWidth, byHeight, 130))
            cardHeight = cardWidth * 1.5
        }

        func center(of index: Int) -> CGPoint {
            let row = index / columns
            let column = index % columns
            let inRow = min(columns, count - row * columns)
            let rowWidth = CGFloat(inRow) * cardWidth + CGFloat(inRow - 1) * gap
            let gridHeight = CGFloat(rows) * cardHeight + CGFloat(rows - 1) * gap
            return CGPoint(
                x: area.midX - rowWidth / 2 + cardWidth / 2 + CGFloat(column) * (cardWidth + gap),
                y: area.midY - gridHeight / 2 + cardHeight / 2 + CGFloat(row) * (cardHeight + gap)
            )
        }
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
            RoundedRectangle(cornerRadius: min(28, width * 0.22), style: .continuous)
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
        guard emergesFromPack else {
            dealt = true
            return
        }
        // Start from the pack's mouth, then let the cards fly out one after another, with a light
        // tap for each.
        let taps = UIImpactFeedbackGenerator(style: .light)
        taps.prepare()
        DispatchQueue.main.async {
            dealt = true
        }
        for index in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12 + Double(index) * 0.06) {
                taps.impactOccurred(intensity: 0.4)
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

/// The back of a face-down card, built like the front: artwork on top fading into a bordered panel
/// with the title below. The artwork is the tune64 icon on the app's purple and pink, the title is
/// the tune64 name. On top go the card's number in the grid and a sticker for each fact peeked at.
private struct CardBackView: View {
    let artistName: String
    var number: Int?
    var stickers: [CratePeek] = []
    var width: CGFloat = 118

    private var height: CGFloat { width * 1.5 }
    // The front's corner radius and border width, eased down on small cards.
    private var cornerRadius: CGFloat { min(28, width * 0.22) }
    private var borderWidth: CGFloat { min(12, width * 0.09) }
    private let background = Color(red: 0.07, green: 0.06, blue: 0.16)

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                artwork
                panel
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))

            VStack {
                Spacer()
                title
                    .frame(width: width, height: height * 0.4)
            }
        }
        .frame(width: width, height: height)
        .overlay(numberLabel, alignment: .topLeading)
        .overlay(stickerStack.padding(.bottom, height * 0.36), alignment: .bottomLeading)
    }

    /// The top of the card, where the front has the album art.
    private var artwork: some View {
        ZStack {
            LinearGradient(
                colors: [CollectorStyle.indigo, CollectorStyle.purple, CollectorStyle.pink],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color.white.opacity(0.35), Color.clear],
                center: .center,
                startRadius: 0,
                endRadius: width * 0.5
            )
            Image("app-icon-transparent")
                .resizable()
                .scaledToFit()
                .frame(width: width * 0.78, height: width * 0.78)
                .shadow(color: Color.black.opacity(0.35), radius: width * 0.03, y: width * 0.02)
            // Fades into the panel below, as the front's art does.
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .clear, location: 0.55),
                    .init(color: background, location: 1.0),
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: width, height: height * 0.6)
        .clipped()
    }

    /// The bottom of the card: the front's panel and open-topped border, in tune64 purple.
    private var panel: some View {
        ZStack {
            background
            AnimatedBorderView(
                borderType: .silver,
                borderWidth: borderWidth,
                cornerRadius: cornerRadius,
                customBorderColor: "#7F6CFF",
                topLeadingRadius: 0,
                topTrailingRadius: 0,
                bottomLeadingRadius: cornerRadius,
                bottomTrailingRadius: cornerRadius,
                isOpenTop: true,
                isPaused: true
            )
        }
        .frame(width: width, height: height * 0.4)
        .drawingGroup()
    }

    private var title: some View {
        VStack(spacing: width * 0.025) {
            Text("TUNE64")
                .font(.monumentExtended(size: max(9, width / 15 * 1.5)))
                .fontWeight(.bold)
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white, Color(red: 0.86, green: 0.82, blue: 1.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(artistName.uppercased())
                .font(.system(size: max(6, width / 15 * 0.95), weight: .semibold))
                .tracking(0.8)
                .foregroundColor(CollectorStyle.pink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, borderWidth + width * 0.05)
        .padding(.bottom, borderWidth * 0.6)
    }

    @ViewBuilder
    private var numberLabel: some View {
        if let number {
            Text("\(number)")
                .font(.system(size: max(9, width * 0.11), weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .frame(minWidth: width * 0.2, minHeight: width * 0.2)
                .background(Circle().fill(Color.black.opacity(0.45)))
                .padding(width * 0.05)
        }
    }

    private var stickerStack: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(stickers, id: \.self) { peek in
                Text(peek.stickerText)
                    .font(.system(size: max(8, width * 0.1), weight: .heavy, design: .rounded))
                    .foregroundColor(.black.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(stickerColor(peek.attribute).opacity(peek.isUnknown ? 0.55 : 1))
                    )
            }
        }
        .padding(.horizontal, width * 0.06)
    }
}
