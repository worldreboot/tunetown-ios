import SwiftUI

/// "Name that song": shown right after a crate card is picked. The card's song plays for 1 s, then
/// 3 s, 5 s and 10 s as the player skips or guesses wrong; naming it sooner makes the card rarer.
/// Missing every stage still gives the card, as Common. Reuses the daily Soundcheck's stage bar,
/// play button and search panel.
struct DropGuessView: View {
    @StateObject private var model: DropGuessViewModel

    private let accent = Color(red: 0.12, green: 0.75, blue: 0.55)

    init(state: DropGuessState, onFinished: @escaping (DropGuessState) -> Void) {
        _model = StateObject(wrappedValue: DropGuessViewModel(state: state, onFinished: onFinished))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 14) {
                header
                    .padding(.top, 20)

                SoundcheckStageBar(
                    stagesMs: model.state.stages,
                    rarities: model.state.rarities,
                    currentStage: model.state.currentStage,
                    isPlaying: model.state.isPlaying,
                    guesses: model.state.guesses ?? [],
                    accent: accent
                )

                SoundcheckPlayButton(
                    player: model.player,
                    seconds: model.clipSeconds,
                    isLoading: model.isLoadingClip,
                    accent: accent
                ) {
                    Task { await model.togglePlay() }
                }

                statusLine
                    .frame(minHeight: 18)

                // The time left to answer this stage. The space is kept while a clip loads so
                // the screen doesn't jump when the countdown appears.
                ZStack {
                    if let deadline = model.stageDeadline, model.outcome == nil {
                        StageCountdown(deadline: deadline, total: model.stageSeconds, accent: accent)
                    }
                }
                .frame(height: 16)

                SoundcheckSearchPanel(
                    query: $model.query,
                    results: model.visibleSongs,
                    isSearching: model.isSearching,
                    isSubmitting: model.isSubmitting,
                    showsNoResults: !model.query.trimmingCharacters(in: .whitespaces).isEmpty,
                    skipTitle: model.skipTitle,
                    accent: accent,
                    placeholder: "Search \(artistName)'s songs",
                    showsArtist: false,
                    scrollsResults: true,
                    onGuess: { song in Task { await model.guess(song) } },
                    onSkip: { Task { await model.skip() } }
                )
                .frame(maxHeight: .infinity)
                .disabled(model.outcome != nil)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            if let outcome = model.outcome {
                outcomeBanner(outcome)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.outcome != nil)
        .task { await model.start() }
        .onDisappear { model.stop() }
    }

    private var artistName: String {
        model.state.artistName ?? "the artist"
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("NAME THAT SONG")
                .font(.monumentExtended(size: 22))
                .foregroundColor(.white)
            if let name = model.state.artistName {
                Text("by \(name)")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
            }
            Text("Your card is one of their songs. Name it fast for a rarer card.")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if let error = model.errorMessage {
            CollectorErrorText(message: error)
        } else if let feedback = model.feedback {
            Text("\(feedback) — listen again")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Color(red: 1, green: 0.45, blue: 0.45))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        } else {
            Text("Worth \(RarityColors.displayName(for: DropGuessRules.rarity(forStage: model.state.currentStage, rarities: model.state.rarities))) if you name it now")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.6))
        }
    }

    private func outcomeBanner(_ outcome: DropGuessState) -> some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: outcome.isWon ? "checkmark.circle.fill" : outcome.isNoPreview ? "speaker.slash.fill" : "xmark.circle.fill")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundColor(outcome.isWon ? accent : .white.opacity(0.8))
                Text(outcome.isWon ? "GOT IT!" : outcome.isNoPreview ? "NO PREVIEW" : "MISSED")
                    .font(.monumentExtended(size: 24))
                    .foregroundColor(.white)
                Text(outcome.resultLine)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(RarityColors.swiftUIColor(for: outcome.finalRarity))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                if let answer = outcome.answer, !outcome.isNoPreview {
                    Text("It was \u{201C}\(answer.title)\u{201D}")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Resumes a guess the player left unfinished (the app was closed mid-guess), outside the crate
/// screen: the guess, then the card it earned.
struct DropGuessResumeView: View {
    let state: DropGuessState
    let onClose: () -> Void

    @State private var finished: DropGuessState?

    var body: some View {
        ZStack {
            DropGuessView(state: state) { result in
                withAnimation { finished = result }
            }
            if let finished {
                if let card = finished.card {
                    CollectorRevealView(
                        card: card,
                        headline: finished.isNoPreview ? "New card" : finished.resultLine,
                        detail: finished.isNoPreview
                            ? "\(finished.resultLine). \(card.title) by \(card.artistName) is yours."
                            : "\(card.title) by \(card.artistName) is yours."
                    ) {
                        onClose()
                    }
                    .transition(.opacity)
                } else {
                    Color.black.ignoresSafeArea()
                        .onAppear(perform: onClose)
                }
            }
        }
        .onDisappear { DropGuessResume.release(state.guessId) }
    }
}

/// Counts down the time left to answer a stage: a bar that drains and the seconds remaining. Both
/// turn red for the last ten seconds.
private struct StageCountdown: View {
    let deadline: Date
    let total: Double
    let accent: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let left = max(0, deadline.timeIntervalSince(context.date))
            let fraction = total > 0 ? min(1, left / total) : 0
            let color = left <= 10 ? Color(red: 1, green: 0.4, blue: 0.4) : accent

            HStack(spacing: 8) {
                Image(systemName: "timer")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(color)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(color)
                            .frame(width: geometry.size.width * fraction)
                    }
                }
                .frame(height: 6)
                Text("\(Int(left.rounded(.up)))s")
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(color)
                    .frame(width: 34, alignment: .trailing)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Time left to answer")
        .accessibilityValue("\(Int(max(0, deadline.timeIntervalSinceNow).rounded(.up))) seconds")
    }
}

/// Onboarding tutorial: what the guess is and what each stage is worth, shown before the first
/// clip plays.
struct DropGuessTutorialIntro: View {
    let state: DropGuessState
    let onStart: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                Text("NAME THAT SONG")
                    .font(.monumentExtended(size: 24))
                    .foregroundColor(.white)
                    .padding(.bottom, 10)

                Text("You'll hear a short clip of your card's song. Find the song in the search. The less you need to hear, the rarer your card.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 24)

                VStack(spacing: 10) {
                    ForEach(Array(state.stages.enumerated()), id: \.offset) { index, stageMs in
                        let rarity = DropGuessRules.rarity(forStage: index, rarities: state.rarities)
                        HStack {
                            Text("Named after \(SoundcheckShare.seconds(stageMs))")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                            Spacer()
                            Text(RarityColors.displayName(for: rarity).uppercased())
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundColor(RarityColors.swiftUIColor(for: rarity))
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 46)
                        .background(Color.white.opacity(0.07))
                        .cornerRadius(12)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 18)

                Text("A wrong guess or a skip plays a longer clip. Each clip has a time limit. Miss them all and you still keep the card, as Common.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 28)

                Button(action: onStart) {
                    Text("PLAY THE CLIP")
                        .font(.monumentExtended(size: 18))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "#7F6CFF")!, Color(hex: "#9B59B6")!, Color(hex: "#E74C3C")!],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(30)
                }
                .padding(.horizontal, 20)
            }
        }
        .preferredColorScheme(.dark)
    }
}
