import SwiftUI
import UIKit

/// Opening a crate: the dealt cards wait face down in a stack where the torn pack was, the player
/// pulls them out one tap at a time, and they then spread into a grid. The
/// player can peek at facts about a card (its year, album or cover, like Crate Digging), keeps one,
/// names its song if the drop guess is on, then sees the rest of the pack turn over.
///
/// The server deals the cards (crate-deal), each drawn on the published odds, answers peeks
/// (crate-peek) and only reveals the cards once one is picked (crate-pick). The pick is real: the
/// kept card is the one at that spot.
struct CardGridPickerView: View {
    @ObservedObject var viewModel: CrateDetailsViewModel
    let artistName: String
    /// The pack artist's picture, shown on the backs of the face-down cards.
    var artistImageUrl: String? = nil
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
    /// How many cards have been pulled out of the stack onto the pile.
    @State private var pulled = 0
    /// The cards are in the grid, ready to pick from (straight away when they don't fly out).
    @State private var spread = false
    /// The stack has risen out of the torn pack.
    @State private var stackUp = false
    @State private var showRays = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let pullHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let landHaptic = UIImpactFeedbackGenerator(style: .soft)
    private let selectionHaptic = UISelectionFeedbackGenerator()
    // The grid of the original pack opening: two cards a row.
    private let gridPadding: CGFloat = 8
    private let cardMargin: CGFloat = 4
    private let gridTopPadding: CGFloat = 12
    private let headerHeight: CGFloat = 96
    /// Cards fly out of the pack only when shown over it, and not when a finished guess is resumed.
    private var fliesOut: Bool { emergesFromPack && !viewModel.guessRevealPending }

    private var count: Int { max(viewModel.ringCardCount, 1) }
    private var rowCount: Int { (count + 1) / 2 }
    /// The cards are still being pulled out of the pack, one tap each.
    private var isPulling: Bool { fliesOut && !spread }
    private var hasPicked: Bool { viewModel.pickedRingIndex != nil }
    private var peekState: CratePeekState? { viewModel.peekState?.enabled == true ? viewModel.peekState : nil }

    var body: some View {
        GeometryReader { geometry in
            let cardWidth = max(60, (geometry.size.width - gridPadding * 2) / 2 - cardMargin * 2)
            let cardHeight = cardWidth * 1.5
            // The torn pack's mouth, in the scrolling grid's coordinates (the grid starts under the
            // header and runs to the bottom of the screen, so the mouth is inside it).
            let layout = PullLayout(
                mouth: CGPoint(
                    x: geometry.size.width / 2,
                    y: geometry.size.height - max(86, geometry.safeAreaInsets.bottom + 70)
                ),
                stack: CGPoint(
                    x: geometry.size.width / 2,
                    y: geometry.size.height - 96 - cardHeight * PullLayout.stackScale / 2
                ),
                pile: CGPoint(
                    x: geometry.size.width / 2,
                    y: headerHeight + 20 + cardHeight * PullLayout.pileScale / 2
                )
            )

            ZStack {
                // Light rays behind the stack while the cards are pulled. An overlay, because the
                // rays are wider than the screen and would otherwise widen this stack.
                Color.clear
                    .overlay(
                        ZStack {
                            if showRays {
                                PackRays()
                                    .offset(y: layout.stack.y - geometry.size.height / 2)
                                    .transition(.opacity)
                            }
                        }
                        .animation(.easeOut(duration: 0.5), value: showRays)
                    )
                    .allowsHitTesting(false)

                VStack(spacing: 0) {
                    header
                        .padding(.top, 14)
                        .padding(.horizontal, 24)
                        .frame(height: headerHeight, alignment: .top)
                        .opacity(dealt ? 1 : 0)
                        .animation(.easeOut(duration: 0.35).delay(fliesOut ? 0.3 : 0), value: dealt)

                    ScrollView(showsIndicators: false) {
                        VStack(spacing: cardMargin * 2) {
                            ForEach(0..<rowCount, id: \.self) { row in
                                HStack(spacing: cardMargin * 2) {
                                    ForEach(row * 2..<min(count, row * 2 + 2), id: \.self) { index in
                                        cell(
                                            index: index,
                                            width: cardWidth,
                                            height: cardHeight,
                                            layout: layout,
                                            gridWidth: geometry.size.width
                                        )
                                    }
                                }
                                // Later rows are drawn over earlier ones, so a card leaving the
                                // pack passes in front of the cards already down.
                                .zIndex(Double(row))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, gridTopPadding)
                        // Room to scroll the last row clear of the panel.
                        .padding(.bottom, 210)
                    }
                    .accessibilityHidden(isPulling)
                }

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    panel
                        .padding(.horizontal, 20)
                        .padding(.top, 34)
                        .padding(.bottom, 16)
                        .frame(maxWidth: .infinity)
                        .background(
                            LinearGradient(
                                gradient: Gradient(stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: Color.black.opacity(0.92), location: 0.3),
                                    .init(color: .black, location: 1),
                                ]),
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .ignoresSafeArea(edges: .bottom)
                            .allowsHitTesting(false)
                        )
                }
                // Comes in once the cards are out, so it doesn't cover the pack's mouth.
                .opacity(spread ? 1 : 0)
                .animation(.easeOut(duration: 0.35).delay(fliesOut ? 0.5 : 0), value: spread)

                if isPulling {
                    pullStage(layout: layout, size: geometry.size, cardWidth: cardWidth, cardHeight: cardHeight)
                        .zIndex(5)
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

    private func cell(index: Int, width: CGFloat, height: CGFloat, layout: PullLayout, gridWidth: CGFloat) -> some View {
        let isSelected = selectedIndex == index && !hasPicked
        // Where this card's slot is in the grid, to know how far it is from the pack's mouth.
        let row = index / 2
        let cellWidth = width + cardMargin * 2
        let cellHeight = height + cardMargin * 2
        let inRow = min(2, count - row * 2)
        let side: CGFloat = inRow == 1 ? 0 : (index % 2 == 0 ? -1 : 1)
        let slot = CGPoint(
            x: gridWidth / 2 + side * (cellWidth + cardMargin * 2) / 2,
            y: gridTopPadding + CGFloat(row) * (cellHeight + cardMargin * 2) + cellHeight / 2
        )
        // The grid starts under the header, so the pile is that much higher in its coordinates.
        let pile = layout.pilePoint(index)
        return OutOfPackCard(
            index: index,
            animates: fliesOut,
            released: spread,
            fromOffset: CGSize(width: pile.x - slot.x, height: pile.y - headerHeight - slot.y),
            fromScale: PullLayout.pileScale,
            fromRotation: PullLayout.pileTurn(index)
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
                artistImageUrl: artistImageUrl,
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

    // MARK: - Pulling the cards out

    /// The cards as they leave the pack: a face-down stack where the pack's mouth was. Each tap
    /// pulls the top card up, spinning, onto a pile. Once all are out they spread into the grid.
    private func pullStage(layout: PullLayout, size: CGSize, cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        let left = count - pulled
        return ZStack {
            if stackUp {
                PullFlash()
            }

            ForEach(0..<count, id: \.self) { index in
                pullCard(index: index, layout: layout, size: size, cardWidth: cardWidth, cardHeight: cardHeight)
            }

            VStack(spacing: 4) {
                Text("TAP TO PULL A CARD")
                    .font(.monumentExtended(size: 13))
                    .foregroundColor(.white)
                Text(left == 1 ? "1 card left" : "\(left) cards left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.65))
            }
            .offset(y: layout.stack.y + cardHeight * PullLayout.stackScale / 2 + 44 - size.height / 2)
            .opacity(stackUp && left > 0 ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: stackUp)
            .animation(.easeOut(duration: 0.25), value: left > 0)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .onTapGesture(perform: pullNext)
        .accessibilityElement()
        .accessibilityLabel("Stack of face-down cards, \(left) left")
        .accessibilityHint("Pulls out the next card")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, pullNext)
    }

    private func pullCard(index: Int, layout: PullLayout, size: CGSize, cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        let isPulled = index < pulled
        let point: CGPoint = isPulled ? layout.pilePoint(index) : stackUp ? layout.stackPoint(index) : layout.mouth
        let scale: CGFloat = isPulled ? PullLayout.pileScale : stackUp ? PullLayout.stackScale : 0.3
        let turn: Double = isPulled ? PullLayout.pileTurn(index) : PullLayout.stackTurn(index)
        return CardBackView(artistName: artistName, artistImageUrl: artistImageUrl, width: cardWidth)
            .frame(width: cardWidth, height: cardHeight)
            .scaleEffect(scale)
            // One full turn on the way up, as if flicked out of the stack.
            .rotation3DEffect(.degrees(isPulled && !reduceMotion ? 360 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .rotationEffect(.degrees(turn))
            .offset(x: point.x - size.width / 2, y: point.y - size.height / 2)
            .opacity(stackUp || isPulled ? 1 : 0)
            // The next card to pull is on top of the stack; the last one pulled is on top of the pile.
            .zIndex(isPulled ? Double(100 + index) : Double(50 - index))
            .animation(.spring(response: 0.55, dampingFraction: 0.78), value: isPulled)
            .animation(.spring(response: 0.5, dampingFraction: 0.72).delay(Double(count - 1 - index) * 0.03), value: stackUp)
    }

    private func pullNext() {
        guard stackUp, !spread, pulled < count else { return }
        pulled += 1
        pullHaptic.impactOccurred(intensity: 0.7)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
            landHaptic.impactOccurred(intensity: 0.8)
        }
        if pulled == count {
            EventLogger.log("cards_pulled_out", ["cards": .number(Double(count))])
            // Let the last card land, then lay them all out to pick from.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                guard !spread else { return }
                spread = true
                showRays = false
            }
        }
    }

    // MARK: - Header and panel

    private var header: some View {
        VStack(spacing: 8) {
            Text(revealRest ? "THE REST OF THE PACK" : isPulling ? (count == 1 ? "1 CARD INSIDE" : "\(count) CARDS INSIDE") : "PICK A CARD")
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
        if isPulling { return "Pull them out one by one, then keep one." }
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
                gradientButton("KEEP THIS CARD") { pick(selectedIndex) }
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
        let attributes: [String] = state.attributes ?? ["year", "album", "cover"]

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("PEEK AT THIS CARD")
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
        let icon: String = attribute == "year" ? "calendar"
            : attribute == "bpm" ? "metronome"
            : attribute == "cover" ? "photo" : "opticaldisc"
        let coverGrid = revealed?.coverGrid
        let cost: Double = state.nextPeekCost ?? 0
        let fill: Color = revealed != nil
            ? stickerColor(attribute).opacity(revealed?.isUnknown == true ? 0.55 : 1)
            : Color.white.opacity(0.12)
        let label: String = revealed.map {
            $0.attribute == "album" || $0.attribute == "cover" ? $0.spokenText
                : $0.isUnknown ? "\(title): unknown" : "\(title): \($0.value)"
        } ?? "Peek at the \(title)"
        let hint: String = revealed != nil ? "" : cost > 0 ? "Costs \(Int(cost)) coins" : "Free"

        return Button {
            Task { await viewModel.peekRingCard(at: index, attribute: attribute) }
        } label: {
            HStack(spacing: 5) {
                if isLoading {
                    ProgressView().tint(.white).scaleEffect(0.7)
                } else if let coverGrid {
                    PixelCoverView(side: coverGrid.side, colors: coverGrid.colors)
                        .frame(width: 22, height: 22)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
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

            // An overlay, so the glow (wider than the screen) doesn't widen this stack.
            Color.clear
                .overlay(RarityRevealGlow(rarityTier: winner.rarityTier, isActive: pickedFaceUp))
                .allowsHitTesting(false)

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
                    CardBackView(artistName: artistName, artistImageUrl: artistImageUrl, width: 220)
                }
                .frame(width: 220, height: 330)
            }
        }
    }

    // MARK: - Actions

    private func tap(_ index: Int) {
        guard spread, !hasPicked, !viewModel.isPickingCard else { return }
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
            spread = true
            revealGuessedCard()
            return
        }
        let flies = fliesOut
        dealt = true
        guard flies else {
            spread = true
            return
        }
        // The stack rises out of the torn pack, then waits to be tapped.
        pullHaptic.prepare()
        landHaptic.prepare()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            stackUp = true
            showRays = true
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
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
        let facts = (peekState?.peeks(at: index) ?? []).map(\.spokenText).joined(separator: ", ")
        let selected = selectedIndex == index ? ", selected" : ""
        return "Face-down card \(index + 1)\(selected)" + (facts.isEmpty ? "" : ". \(facts)")
    }
}

/// The sticker colour for a peeked fact, as on Crate Digging's sleeves.
private func stickerColor(_ attribute: String) -> Color {
    switch attribute {
    case "cover": return .white
    case "year": return CollectorStyle.gold
    case "bpm": return Color(red: 0.45, green: 0.9, blue: 1.0)
    default: return CollectorStyle.pink
    }
}

/// A cover peek: a part of the cover as big square pixels. `colors` holds `side` × `side` cells,
/// row by row from the top left, each 0xRRGGBB.
private struct PixelCoverView: View {
    let side: Int
    let colors: [UInt32]

    var body: some View {
        Canvas { context, size in
            guard side > 0, colors.count == side * side else { return }
            let cellWidth = size.width / CGFloat(side)
            let cellHeight = size.height / CGFloat(side)
            for row in 0..<side {
                for column in 0..<side {
                    let rgb = colors[row * side + column]
                    let color = Color(
                        red: Double((rgb >> 16) & 0xff) / 255,
                        green: Double((rgb >> 8) & 0xff) / 255,
                        blue: Double(rgb & 0xff) / 255
                    )
                    // Slightly oversized so no hairlines show between cells.
                    let rect = CGRect(
                        x: CGFloat(column) * cellWidth,
                        y: CGFloat(row) * cellHeight,
                        width: cellWidth + 0.5,
                        height: cellHeight + 0.5
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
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

/// Where the face-down cards sit while they are pulled out of the pack, in the screen's
/// coordinates: the pack's mouth they rise from, the stack they wait in and the pile they land on.
private struct PullLayout {
    let mouth: CGPoint
    let stack: CGPoint
    let pile: CGPoint

    /// Sizes of a card in the stack and on the pile, as a share of its size in the grid.
    static let stackScale: CGFloat = 0.56
    static let pileScale: CGFloat = 0.7

    private static let pileTurns: [Double] = [-7, 5, -3, 8, -5, 3, -8, 6]
    private static let pileShifts: [CGFloat] = [-6, 8, -3, 5, -8, 4, 7, -5]
    private static let stackTurns: [Double] = [0, -4, 3, -2, 5, -3, 2, -5]

    /// Each card lands a little askew, so the pile looks hand-dropped.
    static func pileTurn(_ index: Int) -> Double { pileTurns[index % pileTurns.count] }
    static func stackTurn(_ index: Int) -> Double { stackTurns[index % stackTurns.count] }

    func pilePoint(_ index: Int) -> CGPoint {
        let shifts = Self.pileShifts
        return CGPoint(
            x: pile.x + shifts[index % shifts.count],
            y: pile.y + shifts[(index + 3) % shifts.count] * 0.5
        )
    }

    /// The first card to pull is on top; the ones under it show a sliver below.
    func stackPoint(_ index: Int) -> CGPoint {
        CGPoint(x: stack.x, y: stack.y + CGFloat(min(index, 6)) * 2.5)
    }
}

/// Slowly turning light rays with a glow at the centre, behind the stack of cards.
private struct PackRays: View {
    @State private var turning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let gradient: Gradient = {
        let ray = Color(red: 0.66, green: 0.6, blue: 1).opacity(0.26)
        let rays = 12
        var stops: [Gradient.Stop] = []
        for index in 0..<rays {
            let start = Double(index) / Double(rays)
            let width = 1 / Double(rays)
            stops.append(.init(color: .clear, location: start))
            stops.append(.init(color: ray, location: start + width * 0.2))
            stops.append(.init(color: ray, location: start + width * 0.45))
            stops.append(.init(color: .clear, location: start + width * 0.65))
        }
        stops.append(.init(color: .clear, location: 1))
        return Gradient(stops: stops)
    }()

    var body: some View {
        ZStack {
            AngularGradient(gradient: Self.gradient, center: .center)
                .mask(
                    RadialGradient(
                        colors: [.white, .white.opacity(0.55), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 420
                    )
                )
                .rotationEffect(.degrees(turning ? 360 : 0))
                .animation(reduceMotion ? nil : .linear(duration: 44).repeatForever(autoreverses: false), value: turning)

            RadialGradient(
                colors: [Color.white.opacity(0.34), Color(red: 0.5, green: 0.42, blue: 1).opacity(0.16), .clear],
                center: .center,
                startRadius: 0,
                endRadius: 190
            )
        }
        .frame(width: 840, height: 840)
        .onAppear { turning = true }
    }
}

/// A short flash as the stack comes out of the pack.
private struct PullFlash: View {
    @State private var faded = false

    var body: some View {
        Color.white
            .opacity(faded ? 0 : 0.32)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeOut(duration: 0.45)) { faded = true }
            }
    }
}

/// A card of the grid that was pulled out of the pack. Until `released` it is hidden and held in
/// its pose on the pile (the pulling stage draws the cards then); once released it flies from the
/// pile to its place in the grid, one card just after another.
private struct OutOfPackCard<Content: View>: View {
    let index: Int
    let animates: Bool
    let released: Bool
    let fromOffset: CGSize
    let fromScale: CGFloat
    let fromRotation: Double
    @ViewBuilder let content: () -> Content

    var body: some View {
        let held = animates && !released
        content()
            .scaleEffect(held ? fromScale : 1)
            .rotationEffect(.degrees(held ? fromRotation : 0))
            .offset(held ? fromOffset : .zero)
            .animation(
                animates ? .spring(response: 0.6, dampingFraction: 0.8).delay(Double(index) * 0.05) : nil,
                value: released
            )
            // Not animated: the card takes over from the pulling stage's copy in the same frame.
            .opacity(held ? 0 : 1)
    }
}

/// The tune64 icon for the card backs, loaded once. It is looked up by name and then straight from
/// the app's files, and scaled down from its 1024pt original so a grid of backs stays cheap.
private enum Tune64Icon {
    static let image: UIImage? = {
        let source = UIImage(named: "app-icon-transparent")
            ?? Bundle.main.path(forResource: "app-icon-transparent", ofType: "png").flatMap { UIImage(contentsOfFile: $0) }
            ?? UIImage(named: "app-icon")
            ?? Bundle.main.path(forResource: "app-icon", ofType: "png").flatMap { UIImage(contentsOfFile: $0) }
        guard let source else { return nil }
        let size = CGSize(width: 320, height: 320)
        return UIGraphicsImageRenderer(size: size).image { _ in
            source.draw(in: CGRect(origin: .zero, size: size))
        }
    }()
}

/// The colour of an artist's picture, for the rim of the card backs that show it: the picture's
/// average colour, made vivid enough to read as a border. Worked out once per picture.
@MainActor
enum ArtistPictureTint {
    private static var cache: [String: Color] = [:]

    static func cached(_ url: String?) -> Color? {
        guard let url else { return nil }
        return cache[url]
    }

    static func tint(for url: String) async -> Color? {
        if let known = cache[url] { return known }
        guard let image = await ImageService.shared.loadImage(from: url), let cgImage = image.cgImage else { return nil }

        // The whole picture drawn into one pixel is its average colour.
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))

        let average = UIColor(
            red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1
        )
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        // A grey picture stays grey; a coloured one is pushed toward its colour.
        let vivid = saturation < 0.08 ? saturation : min(0.85, max(0.45, saturation * 1.6))
        let color = Color(hue: Double(hue), saturation: Double(vivid), brightness: Double(min(0.8, max(0.5, brightness))))
        cache[url] = color
        return color
    }
}

/// The back of a face-down card: a dark tune64 card with a glowing rim, record grooves around the
/// tune64 icon, and the wordmark. On top goes a sticker for each fact peeked at.
struct CardBackView: View {
    let artistName: String
    /// The pack artist's picture. When given (and it loads) it is the card's back; without it
    /// the back is the tune64 design.
    var artistImageUrl: String? = nil
    var stickers: [CratePeek] = []
    var width: CGFloat = 118

    private var height: CGFloat { width * 1.5 }
    private var cornerRadius: CGFloat { min(28, width * 0.14) }
    private var rim: CGFloat { max(3, width * 0.035) }
    private var inset: CGFloat { rim + width * 0.045 }

    /// The artist picture's colour, once worked out: the rim then matches the picture, the way a
    /// card's border matches its cover.
    @State private var pictureTint: Color?

    private static let cyan = Color(red: 0.36, green: 0.86, blue: 1.0)
    private var rimGradient: LinearGradient {
        if let tint = pictureTint ?? ArtistPictureTint.cached(artistImageUrl) {
            return LinearGradient(colors: [tint, tint], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        return defaultRimGradient
    }
    private var defaultRimGradient: LinearGradient {
        LinearGradient(
            colors: [Self.cyan, CollectorStyle.purple, CollectorStyle.pink, CollectorStyle.purple, Self.cyan],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        artwork
            // Drawn once into an image: a grid of these scrolls and scales as single layers.
            .drawingGroup()
            // The icon and wordmark go on top of that image, so they stay sharp.
            .overlay(
                VStack(spacing: 0) {
                    medallion
                        .padding(.top, height * 0.12)
                    Spacer(minLength: 0)
                    wordmark
                        .padding(.bottom, height * 0.13)
                }
            )
            .overlay(artistCover)
            .overlay(stickerStack, alignment: .bottomLeading)
            .frame(width: width, height: height)
            .task(id: artistImageUrl) {
                guard let artistImageUrl, !artistImageUrl.isEmpty else { return }
                pictureTint = await ArtistPictureTint.tint(for: artistImageUrl)
            }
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
            // The rings are bigger than the card. Without this they set the card's layout size,
            // and everything else was drawn to that wider size.
            .frame(width: width, height: height)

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

        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(defaultRimGradient, lineWidth: rim)
        )
    }

    /// The artist's picture over the whole back, inside the rim, with the print texture and
    /// nothing else. Until it loads (or if it can't) nothing is drawn and the tune64 back shows.
    @ViewBuilder
    private var artistCover: some View {
        if let artistImageUrl, !artistImageUrl.isEmpty, let url = URL(string: artistImageUrl) {
            CachedAsyncImage(url: url) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: width, height: height)
                    // Print texture, as on a card's cover: film grain and a halftone dot screen.
                    .overlay(CoverPrintTexture())
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(rimGradient, lineWidth: rim)
                    )
            } placeholder: {
                Color.clear
            }
            .frame(width: width, height: height)
        }
    }

    /// The tune64 icon, at the centre of the record grooves.
    private var medallion: some View {
        ZStack {
            if let icon = Tune64Icon.image {
                Image(uiImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(-width * 0.06)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: width * 0.3, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .frame(width: width * 0.7, height: width * 0.7)
    }

    private var wordmark: some View {
        VStack(spacing: width * 0.03) {
            // Written as on the home page: lowercase, in the title font at its own weight.
            Text("tune64")
                .font(.monumentExtended(size: max(8, width * 0.17)))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(.horizontal, inset + width * 0.04)
    }

    private var stickerStack: some View {
        VStack(alignment: .leading, spacing: max(2, width * 0.015)) {
            ForEach(stickers, id: \.self) { peek in
                if let grid = peek.coverGrid {
                    // The cover peek is a picture, not words: the pixelated part, like a photo
                    // stuck to the card.
                    PixelCoverView(side: grid.side, colors: grid.colors)
                        .frame(width: width * 0.36, height: width * 0.36)
                        .clipShape(RoundedRectangle(cornerRadius: width * 0.02))
                        .padding(width * 0.018)
                        .background(RoundedRectangle(cornerRadius: width * 0.03).fill(Color.white))
                        .rotationEffect(.degrees(-3))
                } else {
                Text(peek.stickerText)
                    .font(.system(size: max(8, width * 0.075), weight: .heavy, design: .rounded))
                    .foregroundColor(.black.opacity(0.85))
                    // An album's blanks can run long, so they may wrap; the rest stay on a line.
                    .lineLimit(peek.attribute == "album" ? 4 : 1)
                    .fixedSize(horizontal: false, vertical: true)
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
        }
        .padding(.leading, inset + width * 0.02)
        .padding(.bottom, height * 0.3)
    }
}
