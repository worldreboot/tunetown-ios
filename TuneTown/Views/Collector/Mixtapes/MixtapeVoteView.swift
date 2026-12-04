import SwiftUI

/// Blind DJ battle: two other players' mixtapes side by side. Play each 15-second mashup, then
/// swipe toward the one with the better vibe (or tap Pick).
struct MixtapeVoteView: View {
    @ObservedObject var model: MixtapesViewModel
    @ObservedObject var mashup: MixtapeMashupPlayer

    @State private var dragX: CGFloat = 0
    private let swipeThreshold: CGFloat = 90

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Which mixtape has the better vibe?")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                if let left = model.votesLeft {
                    MixtapeChip(text: "\(left) votes left", color: CollectorStyle.pink)
                }
            }

            if let pair = model.pair, pair.count == 2 {
                battle(pair)
            } else if model.pairLoading || !model.pairLoaded {
                ProgressView().tint(.white).frame(height: 240)
            } else {
                emptyState
            }

            CollectorErrorText(message: model.voteError)
        }
        .task {
            if !model.pairLoaded { await model.loadPair() }
        }
        .onDisappear { mashup.stop() }
    }

    private func battle(_ pair: [VoteMixtape]) -> some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                column(pair[0], side: "Left", highlighted: dragX < -20)
                column(pair[1], side: "Right", highlighted: dragX > 20)
            }
            .offset(x: dragX * 0.35)
            .rotationEffect(.degrees(Double(dragX) / 40))
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: dragX)
            .gesture(
                DragGesture(minimumDistance: 15)
                    .onChanged { value in
                        // Only sideways drags pick; vertical ones are left to the scroll view.
                        if abs(value.translation.width) > abs(value.translation.height) {
                            dragX = value.translation.width
                        }
                    }
                    .onEnded { value in
                        let width = value.translation.width
                        dragX = 0
                        if width <= -swipeThreshold {
                            pick(pair[0])
                        } else if width >= swipeThreshold {
                            pick(pair[1])
                        }
                    }
            )
            .disabled(model.isVoting)
            .opacity(model.isVoting ? 0.5 : 1)

            HStack(spacing: 6) {
                Image(systemName: "arrow.left")
                Text("Swipe toward the mixtape you prefer")
                Image(systemName: "arrow.right")
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.white.opacity(0.5))
        }
    }

    private func column(_ mixtape: VoteMixtape, side: String, highlighted: Bool) -> some View {
        let playing = mashup.isPlaying(mixtape.id)
        return VStack(spacing: 8) {
            Text(side.uppercased())
                .font(.system(size: 10, weight: .heavy))
                .tracking(1.5)
                .foregroundColor(.white.opacity(0.5))
            ForEach(Array(mixtape.cards.enumerated()), id: \.offset) { index, card in
                HStack(spacing: 8) {
                    MixtapeCover(url: card.coverUrl, size: 36, rarity: card.rarity)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.white, lineWidth: playing && mashup.currentIndex == index ? 2 : 0)
                        )
                    VStack(alignment: .leading, spacing: 1) {
                        Text(card.title ?? "Unknown")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(card.artistName ?? "")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            Button {
                mashup.toggle(mixtapeId: mixtape.id, trackIds: mixtape.cards.map(\.trackId))
            } label: {
                HStack(spacing: 6) {
                    if mashup.isLoading(mixtape.id) {
                        ProgressView().scaleEffect(0.7).tint(.white)
                    } else {
                        Image(systemName: playing ? "stop.fill" : "play.fill")
                    }
                    Text(playing ? "Stop" : "Play mashup")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.white)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playing ? "Stop \(side.lowercased()) mashup" : "Play \(side.lowercased()) mashup")

            Button {
                pick(mixtape)
            } label: {
                Text("Pick")
                    .font(.monumentExtended(size: 12))
                    .foregroundColor(.white)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(Capsule().fill(CollectorStyle.ctaGradient))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Vote for the \(side.lowercased()) mixtape")
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(CollectorStyle.panel)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(highlighted ? CollectorStyle.pink : CollectorStyle.panelStroke, lineWidth: highlighted ? 2 : 1)
                )
        )
    }

    private var emptyState: some View {
        CollectorPanel {
            VStack(spacing: 10) {
                Image(systemName: model.votesLeft == 0 ? "moon.zzz.fill" : "music.note.list")
                    .font(.system(size: 26))
                    .foregroundColor(.white.opacity(0.6))
                Text(model.votesLeft == 0
                     ? "You've used all your votes today. Come back tomorrow."
                     : "No more matchups right now. Check back when more players have entered.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                if model.votesLeft != 0 {
                    Button("Check again") { Task { await model.loadPair() } }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(CollectorStyle.pink)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func pick(_ mixtape: VoteMixtape) {
        mashup.stop()
        Task { await model.vote(for: mixtape) }
    }
}
