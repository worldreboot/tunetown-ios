import SwiftUI

/// Today's top 20 (live) and the last finished tournament's winners.
struct MixtapeLeaderboardView: View {
    let today: MixtapeTodayResponse

    var body: some View {
        VStack(spacing: 14) {
            if let results = today.lastResults {
                lastResults(results)
            }

            CollectorPanel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("TODAY'S TOP 20")
                            .font(.system(size: 11, weight: .heavy))
                            .tracking(1.5)
                            .foregroundColor(.white.opacity(0.55))
                        Spacer()
                        if let prizes = today.config?.prizes, !prizes.isEmpty {
                            Text("Prizes: " + prizes.map { "\($0)" }.joined(separator: " / ") + " coins")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(CollectorStyle.gold)
                        }
                    }
                    let entries = today.leaderboard ?? []
                    if entries.isEmpty {
                        Text("No mixtapes yet. Be the first!")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.6))
                    } else {
                        ForEach(entries) { entry in
                            MixtapeLeaderboardRow(entry: entry)
                        }
                    }
                }
            }
        }
    }

    private func lastResults(_ results: MixtapeLastResults) -> some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text("LAST BATTLE · \(results.tournament.title.uppercased())")
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(1.5)
                    .foregroundColor(.white.opacity(0.55))
                if let mine = results.mine {
                    HStack {
                        Text(mine.rank.map { "You finished #\($0)" } ?? "You took part")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                        if let prize = mine.prize, prize > 0 {
                            MixtapeChip(text: "+\(prize) coins", color: CollectorStyle.gold)
                        }
                    }
                }
                if results.top.isEmpty {
                    Text("Nobody entered.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                } else {
                    ForEach(results.top) { entry in
                        MixtapeLeaderboardRow(entry: entry)
                    }
                }
            }
        }
    }
}

struct MixtapeLeaderboardRow: View {
    let entry: MixtapeLeaderboardEntry

    var body: some View {
        HStack(spacing: 10) {
            Text("\(entry.rank)")
                .font(.monumentExtended(size: 14))
                .foregroundColor(MixtapeStyle.medal(entry.rank))
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.isMe ? "\(entry.username) (you)" : entry.username)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(entry.isMe ? CollectorStyle.pink : .white)
                    .lineLimit(1)
                HStack(spacing: 3) {
                    ForEach(Array((entry.covers ?? []).prefix(5).enumerated()), id: \.offset) { _, cover in
                        MixtapeCover(url: cover, size: 22)
                    }
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(entry.finalScore)")
                    .font(.monumentExtended(size: 15))
                    .foregroundColor(.white)
                Text("\(entry.voteWins) votes" + (entry.prize.map { " · +\($0)" } ?? ""))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.55))
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
