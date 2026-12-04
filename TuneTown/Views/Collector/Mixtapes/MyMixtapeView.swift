import SwiftUI

/// The player's entry for today: its songs with what each scored, the transitions, votes and rank.
struct MyMixtapeView: View {
    let mixtape: MyMixtape
    let config: MixtapeConfig?
    @ObservedObject var mashup: MixtapeMashupPlayer

    var body: some View {
        VStack(spacing: 14) {
            CollectorPanel {
                VStack(spacing: 10) {
                    HStack {
                        Text("YOUR MIXTAPE")
                            .font(.system(size: 11, weight: .heavy))
                            .tracking(1.5)
                            .foregroundColor(.white.opacity(0.55))
                        Spacer()
                        if let rank = mixtape.rank {
                            Text("#\(rank)")
                                .font(.monumentExtended(size: 18))
                                .foregroundColor(MixtapeStyle.medal(rank))
                                .accessibilityLabel("Rank \(rank)")
                        }
                    }
                    ForEach(Array(mixtape.cards.enumerated()), id: \.offset) { index, card in
                        cardRow(card, score: score(for: card))
                        if index < mixtape.cards.count - 1 {
                            TransitionMeter(state: transitionState(after: index))
                        }
                    }
                    Button {
                        mashup.toggle(mixtapeId: mixtape.id, trackIds: mixtape.cards.map(\.trackId))
                    } label: {
                        Label(
                            mashup.isPlaying(mixtape.id) ? "Stop" : (mashup.isLoading(mixtape.id) ? "Loading…" : "Play mashup"),
                            systemImage: mashup.isPlaying(mixtape.id) ? "stop.fill" : "play.fill"
                        )
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 16)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }
            }

            CollectorPanel {
                MixtapeScoreRows(
                    themeFit: mixtape.breakdown?.themeFit ?? mixtape.baseScore,
                    rarityBonus: mixtape.breakdown?.rarityBonus ?? 0,
                    smoothCount: mixtape.breakdown?.smoothCount ?? 0,
                    multiplier: mixtape.transitionMultiplier,
                    transitionBonus: mixtape.transitionBonus,
                    votes: (wins: mixtape.voteWins, points: mixtape.voteScore),
                    total: mixtape.finalScore,
                    viralBonus: mixtape.breakdown?.viralBonus ?? 0
                )
            }

            Text("Each vote your mixtape wins adds \(config?.votePoints ?? 2) points. Vote on other players' mixtapes in the Vote tab.")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
    }

    private func score(for card: MixtapeCard) -> MixtapeCardScore? {
        mixtape.breakdown?.cards.first { $0.dropId == card.dropId }
    }

    private func transitionState(after index: Int) -> SlotTransition {
        guard let transitions = mixtape.breakdown?.transitions, transitions.indices.contains(index) else { return .unknown }
        let t = transitions[index]
        let diff = t.bpmDiff.map { "\(Int($0)) BPM apart" }
        if t.smooth {
            return .smooth(t.reason == "genre" ? "Same genre" : (diff ?? "Matching BPM"))
        }
        return diff.map { .rough($0) } ?? .unknown
    }

    private func cardRow(_ card: MixtapeCard, score: MixtapeCardScore?) -> some View {
        HStack(spacing: 10) {
            MixtapeCover(url: card.coverUrl, size: 44, rarity: card.rarity)
            VStack(alignment: .leading, spacing: 3) {
                Text(card.title ?? "Unknown")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(card.artistName ?? "")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
                TrackStatChips(card: card)
            }
            Spacer(minLength: 0)
            if let score {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("+\(score.points)")
                        .font(.monumentExtended(size: 14))
                        .foregroundColor(.white)
                    Text("fit \(score.fit)/20")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.55))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
