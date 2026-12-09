import SwiftUI

/// Five slots in play order, a transition meter between each pair, the live score and Submit.
struct MixtapeBuilderView: View {
    @ObservedObject var model: MixtapesViewModel
    @State private var pickingSlot: PickingSlot?

    private struct PickingSlot: Identifiable {
        let index: Int
        var id: Int { index }
    }

    var body: some View {
        VStack(spacing: 14) {
            CollectorPanel {
                VStack(spacing: 6) {
                    ForEach(model.slots.indices, id: \.self) { index in
                        slotRow(index)
                        if index < model.slots.count - 1 {
                            TransitionMeter(state: model.transition(after: index))
                        }
                    }
                }
            }

            scorePanel

            CollectorErrorText(message: model.submitError)

            CollectorPrimaryButton(
                title: model.isComplete ? "Submit mixtape" : "Fill all \(model.slotCount) slots",
                systemImage: "paperplane.fill",
                isLoading: model.isSubmitting,
                isDisabled: !model.isComplete
            ) {
                Task { await model.submit() }
            }
            Text("One mixtape a day. Smooth transitions: BPMs within \(Int(model.config?.smoothBpm ?? 3)) or the same genre.")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .sheet(item: $pickingSlot) { slot in
            MixtapeCardPicker(model: model, slot: slot.index) { card in
                model.set(card, at: slot.index)
                pickingSlot = nil
            }
        }
    }

    @ViewBuilder
    private func slotRow(_ index: Int) -> some View {
        let card = model.slots[index]
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(.monumentExtended(size: 14))
                .foregroundColor(.white.opacity(0.5))
                .frame(width: 16)

            Button {
                pickingSlot = PickingSlot(index: index)
            } label: {
                HStack(spacing: 10) {
                    if let card {
                        MixtapeCover(url: card.imageUrl, size: 48, rarity: card.rarityTier)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(card.trackName ?? "Unknown")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(card.artistName ?? "")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.6))
                                .lineLimit(1)
                            TrackStatChips(stats: model.stats(for: card))
                        }
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                                .foregroundColor(.white.opacity(0.3))
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white.opacity(0.6))
                        }
                        .frame(width: 48, height: 48)
                        Text("Add a card")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white.opacity(0.6))
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(card.map { "Slot \(index + 1): \($0.trackName ?? "card"). Change" } ?? "Slot \(index + 1): add a card")

            if card != nil {
                VStack(spacing: 2) {
                    Button { model.move(from: index, by: -1) } label: {
                        Image(systemName: "chevron.up").frame(width: 26, height: 20)
                    }
                    .disabled(index == 0)
                    .accessibilityLabel("Move up")
                    Button { model.move(from: index, by: 1) } label: {
                        Image(systemName: "chevron.down").frame(width: 26, height: 20)
                    }
                    .disabled(index == model.slots.count - 1)
                    .accessibilityLabel("Move down")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.white.opacity(0.7))
                Button { model.set(nil, at: index) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.white.opacity(0.4))
                }
                .accessibilityLabel("Remove card")
            }
        }
    }

    private var scorePanel: some View {
        CollectorPanel {
            VStack(spacing: 8) {
                HStack {
                    Text(model.isComplete ? "SCORE" : "SCORE SO FAR")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(1.5)
                        .foregroundColor(.white.opacity(0.55))
                    Spacer()
                    if model.previewLoading { ProgressView().scaleEffect(0.7).tint(.white) }
                }
                if let preview = model.preview {
                    MixtapeScoreRows(
                        themeFit: preview.themeFit,
                        rarityBonus: preview.rarityBonus,
                        smoothCount: preview.smoothCount,
                        multiplier: preview.multiplier,
                        transitionBonus: preview.transitionBonus,
                        votes: nil,
                        total: preview.total,
                        viralBonus: preview.viralBonus ?? 0
                    )
                } else {
                    Text("Add cards to see how they score for today's theme.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// Theme fit, rarity, transitions, votes and the total, one per line.
struct MixtapeScoreRows: View {
    let themeFit: Int
    let rarityBonus: Int
    let smoothCount: Int
    let multiplier: Double
    let transitionBonus: Int
    let votes: (wins: Int, points: Int)?
    let total: Int
    /// Live Meta: +2 per Viral card.
    var viralBonus: Int = 0

    var body: some View {
        VStack(spacing: 6) {
            row("Theme fit", "\(themeFit)")
            row("Rarity bonus", "+\(rarityBonus)")
            if viralBonus > 0 {
                row("Viral bonus", "+\(viralBonus)", color: LiveMetaStyle.viral)
            }
            row(
                "Smooth transitions ×\(String(format: "%.1f", multiplier))",
                "+\(transitionBonus)",
                color: smoothCount > 0 ? MixtapeStyle.smooth : .white.opacity(0.75)
            )
            if let votes {
                row("Votes (\(votes.wins) wins)", "+\(votes.points)", color: CollectorStyle.pink)
            }
            Divider().background(Color.white.opacity(0.15))
            HStack {
                Text("Total")
                    .font(.monumentExtended(size: 14))
                    .foregroundColor(.white)
                Spacer()
                Text("\(total)")
                    .font(.monumentExtended(size: 22))
                    .foregroundColor(CollectorStyle.gold)
            }
        }
    }

    private func row(_ label: String, _ value: String, color: Color = .white.opacity(0.75)) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .foregroundColor(color)
    }
}

/// The player's opened cards, with stats, to fill a slot.
struct MixtapeCardPicker: View {
    @ObservedObject var model: MixtapesViewModel
    let slot: Int
    let onPick: (MixtapePickableCard) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    private var filtered: [MixtapePickableCard] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return model.myCards }
        return model.myCards.filter {
            ($0.trackName ?? "").lowercased().contains(query) || ($0.artistName ?? "").lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                if model.cardsLoading && model.myCards.isEmpty {
                    ProgressView().tint(.white)
                } else if let error = model.cardsError, model.myCards.isEmpty {
                    VStack(spacing: 12) {
                        CollectorErrorText(message: error)
                        Button("Try again") { Task { await model.loadCardsIfNeeded() } }
                            .foregroundColor(.white)
                    }
                    .padding()
                } else if model.myCards.isEmpty {
                    Text("You don't have any opened cards yet. Open a crate first.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filtered) { card in
                                cell(card)
                            }
                        }
                        .padding(12)
                        // Live Meta: Viral auras and Legacy badges on the cards.
                        .liveStatusStore(.shared)
                    }
                }
            }
            .navigationTitle("Slot \(slot + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "Song or artist")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }.foregroundColor(.white)
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .task { await model.loadCardsIfNeeded() }
    }

    private func cell(_ card: MixtapePickableCard) -> some View {
        let allowed = model.canPick(card, for: slot)
        return Button {
            onPick(card)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                CardView(
                    card: card.toUserCard(),
                    cardWidth: 104,
                    cardHeight: 160,
                    onPress: { if allowed { onPick(card) } },
                    enableScrollAnimation: false,
                    borderWidth: 6,
                    isInteractive: false
                )
                .frame(width: 104, height: 160)
                TrackStatChips(stats: model.stats(for: card))
            }
            .opacity(allowed ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .disabled(!allowed)
        .accessibilityLabel("\(card.trackName ?? "Card") by \(card.artistName ?? "unknown artist")")
    }
}
