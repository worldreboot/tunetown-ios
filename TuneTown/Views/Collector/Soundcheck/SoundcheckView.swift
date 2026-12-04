import SwiftUI

/// The daily Soundcheck: hear a 1-second clip of a mystery song, search for it, or skip to hear
/// more (3 s, 5 s, 10 s). The sooner the right answer, the rarer the card.
struct SoundcheckView: View {
    @StateObject private var model = SoundcheckViewModel()

    private let accent = Color(red: 0.12, green: 0.75, blue: 0.55)

    var body: some View {
        CollectorScreen(title: "Soundcheck", subtitle: "Name today's song. The sooner you know it, the rarer the card.") {
            if let puzzle = model.puzzle {
                content(puzzle)
            } else if model.isLoading {
                ProgressView().tint(.white).padding(.top, 40)
            } else {
                CollectorPanel {
                    VStack(spacing: 12) {
                        CollectorErrorText(message: model.errorMessage ?? "Couldn't load today's Soundcheck.")
                        CollectorPrimaryButton(title: "Try again", systemImage: "arrow.clockwise") {
                            Task { await model.load() }
                        }
                    }
                }
            }
        }
        .task { await model.load() }
        .onDisappear { model.stop() }
        .overlay {
            if let card = model.revealedCard {
                CollectorRevealView(
                    card: card,
                    headline: "You got it!",
                    detail: "\(card.title) by \(card.artistName) is yours."
                ) {
                    model.revealedCard = nil
                }
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func content(_ puzzle: SoundcheckPuzzle) -> some View {
        SoundcheckStageBar(puzzle: puzzle, accent: accent)

        SoundcheckPlayButton(
            player: model.player,
            seconds: SoundcheckShare.seconds(puzzle.clipMs ?? puzzle.stages[min(puzzle.currentStage, puzzle.stages.count - 1)]),
            isLoading: model.isLoadingClip,
            accent: accent
        ) {
            Task { await model.togglePlay() }
        }

        CollectorErrorText(message: model.errorMessage)

        if puzzle.isPlaying {
            guessPanel(puzzle)
        } else {
            resultPanel(puzzle)
        }

        if let guesses = puzzle.guesses, !guesses.isEmpty {
            historyPanel(guesses, puzzle: puzzle)
        }
    }

    // MARK: - Guessing

    private func guessPanel(_ puzzle: SoundcheckPuzzle) -> some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.white.opacity(0.5))
                    TextField("Search a song or artist", text: $model.query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundColor(.white)
                    if model.isSearching {
                        ProgressView().tint(.white).scaleEffect(0.8)
                    } else if !model.query.isEmpty {
                        Button {
                            model.query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.white.opacity(0.5))
                        }
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))

                if !model.results.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(model.results) { result in
                            Button {
                                Task { await model.guess(result) }
                            } label: {
                                HStack {
                                    Text("\(result.title) — \(result.artistName)")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 8)
                                    Image(systemName: "arrow.up.circle.fill")
                                        .foregroundColor(accent)
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(model.isSubmitting)
                            .accessibilityLabel("Guess \(result.title) by \(result.artistName)")
                            Divider().background(Color.white.opacity(0.1))
                        }
                    }
                } else if model.query.trimmingCharacters(in: .whitespaces).count >= 2 && !model.isSearching {
                    Text("No songs found.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                }

                Button {
                    Task { await model.skip() }
                } label: {
                    HStack {
                        if model.isSubmitting { ProgressView().tint(.white) }
                        Text(skipTitle(puzzle))
                            .font(.system(size: 14, weight: .bold))
                    }
                    .foregroundColor(.white.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                }
                .disabled(model.isSubmitting)
            }
        }
    }

    private func skipTitle(_ puzzle: SoundcheckPuzzle) -> String {
        if puzzle.isLastStage { return "Give up and reveal" }
        let next = puzzle.stages[puzzle.currentStage + 1]
        return "Skip — hear \(SoundcheckShare.seconds(next))"
    }

    // MARK: - Result

    @ViewBuilder
    private func resultPanel(_ puzzle: SoundcheckPuzzle) -> some View {
        CollectorPanel {
            VStack(spacing: 14) {
                if puzzle.isWon, let stage = puzzle.solvedStage {
                    Text("Got it in \(SoundcheckShare.seconds(puzzle.stages[min(stage, puzzle.stages.count - 1)]))!")
                        .font(.monumentExtended(size: 18))
                        .foregroundColor(accent)
                } else {
                    Text("Not this time")
                        .font(.monumentExtended(size: 18))
                        .foregroundColor(.white)
                }

                if let reveal = puzzle.reveal {
                    HStack(spacing: 12) {
                        AsyncImage(url: reveal.coverUrl.flatMap(URL.init(string:))) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Color.white.opacity(0.08)
                        }
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(reveal.title)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(2)
                            Text(reveal.artistName)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.7))
                            if let album = reveal.albumName {
                                Text(album)
                                    .font(.system(size: 12))
                                    .foregroundColor(.white.opacity(0.5))
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }

                if let card = puzzle.card {
                    Button {
                        model.revealedCard = card
                    } label: {
                        Text("View your \(RarityColors.displayName(for: card.rarity)) card")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(RarityColors.swiftUIColor(for: card.rarity))
                    }
                }

                if let text = model.shareText {
                    ShareLink(item: text) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.monumentExtended(size: 15))
                            .foregroundColor(.white)
                            .padding(.vertical, 13)
                            .frame(maxWidth: .infinity)
                            .background(CollectorStyle.ctaGradient)
                            .cornerRadius(25)
                    }
                    Text(SoundcheckShare.squares(guesses: puzzle.guesses ?? [], stageCount: puzzle.stages.count))
                        .font(.system(size: 22))
                        .accessibilityHidden(true)
                }

                comeBackTomorrow(puzzle)
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func comeBackTomorrow(_ puzzle: SoundcheckPuzzle) -> some View {
        VStack(spacing: 4) {
            Text("Come back tomorrow for a new song")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.7))
            if let next = puzzle.nextPuzzleDate, next > Date() {
                HStack(spacing: 4) {
                    Text("Next Soundcheck in")
                    Text(next, style: .timer).monospacedDigit()
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.5))
            }
        }
    }

    // MARK: - History

    private func historyPanel(_ guesses: [SoundcheckGuess], puzzle: SoundcheckPuzzle) -> some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text("YOUR GUESSES")
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.5))
                ForEach(guesses) { guess in
                    HStack(spacing: 10) {
                        Image(systemName: guess.correct ? "checkmark.circle.fill" : guess.skipped ? "forward.fill" : "xmark.circle.fill")
                            .foregroundColor(guess.correct ? accent : guess.skipped ? .white.opacity(0.5) : Color(red: 1, green: 0.4, blue: 0.4))
                            .frame(width: 20)
                        Text(SoundcheckShare.seconds(puzzle.stages[min(guess.stage, puzzle.stages.count - 1)]))
                            .font(.system(size: 12, weight: .bold).monospacedDigit())
                            .foregroundColor(.white.opacity(0.5))
                            .frame(width: 30, alignment: .leading)
                        Text(guess.skipped ? "Skipped" : "\(guess.title ?? "?") — \(guess.artistName ?? "?")")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white.opacity(guess.skipped ? 0.55 : 0.9))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The stages across the top: clip length and the rarity a right answer there earns.
struct SoundcheckStageBar: View {
    let puzzle: SoundcheckPuzzle
    let accent: Color

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(puzzle.stages.enumerated()), id: \.offset) { index, ms in
                VStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(fill(for: index))
                        .frame(height: 8)
                    Text(SoundcheckShare.seconds(ms))
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundColor(index == puzzle.currentStage && puzzle.isPlaying ? .white : .white.opacity(0.55))
                    Text(RarityColors.displayName(for: puzzle.rarity(forStage: index)))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(RarityColors.swiftUIColor(for: puzzle.rarity(forStage: index)).opacity(0.9))
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func fill(for index: Int) -> Color {
        if let guess = puzzle.guesses?.first(where: { $0.stage == index }) {
            if guess.correct { return accent }
            return guess.skipped ? Color.white.opacity(0.35) : Color(red: 1, green: 0.4, blue: 0.4)
        }
        if puzzle.isPlaying && index == puzzle.currentStage { return .white }
        return Color.white.opacity(0.12)
    }
}

/// The big round play button with a ring that fills as the clip plays.
struct SoundcheckPlayButton: View {
    @ObservedObject var player: PreviewPlayer
    let seconds: String
    let isLoading: Bool
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [accent, accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 128, height: 128)
                Circle()
                    .trim(from: 0, to: player.isPlaying ? player.progress : 0)
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 142, height: 142)
                    .animation(.linear(duration: 0.1), value: player.progress)
                if isLoading {
                    ProgressView().tint(.white).scaleEffect(1.4)
                } else {
                    VStack(spacing: 2) {
                        Image(systemName: player.isPlaying ? "stop.fill" : "play.fill")
                            .font(.system(size: 40, weight: .bold))
                        Text(seconds)
                            .font(.system(size: 13, weight: .heavy))
                    }
                    .foregroundColor(.white)
                }
            }
            .frame(width: 150, height: 150)
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .accessibilityLabel(player.isPlaying ? "Stop the clip" : "Play the \(seconds) clip")
        .padding(.vertical, 6)
    }
}
