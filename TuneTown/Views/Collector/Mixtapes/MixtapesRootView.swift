import SwiftUI

/// Entry screen for Mixtapes, opened from Home's Play section: today's theme and deadlines, then
/// Build (5-card mixtape), Vote (blind DJ battles) and Ranks (leaderboard and last results).
struct MixtapesRootView: View {
    @StateObject private var model = MixtapesViewModel()
    @StateObject private var mashup = MixtapeMashupPlayer()

    var body: some View {
        CollectorScreen(title: "Mixtapes", subtitle: HomeGame.mixtapes.tagline) {
            if let today = model.today, let tournament = today.tournament {
                themeHeader(tournament, config: today.config)

                Picker("Section", selection: $model.tab) {
                    ForEach(MixtapesViewModel.Tab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                switch model.tab {
                case .build:
                    if let mine = today.myMixtape {
                        MyMixtapeView(mixtape: mine, config: today.config, mashup: mashup)
                    } else if tournament.isSubmitting {
                        MixtapeBuilderView(model: model)
                    } else {
                        closedPanel("Submissions are closed for today. Vote on the battles, and come back tomorrow for a new theme.")
                    }
                case .vote:
                    if tournament.isVotingOpen {
                        MixtapeVoteView(model: model, mashup: mashup)
                    } else {
                        closedPanel("Voting has closed. Results are on the way.")
                    }
                case .ranks:
                    MixtapeLeaderboardView(today: today)
                }
            } else if model.isLoading {
                ProgressView().tint(.white).padding(.top, 60)
            } else {
                VStack(spacing: 12) {
                    CollectorErrorText(message: model.loadError ?? "Couldn't load today's mixtape battle.")
                    CollectorPrimaryButton(title: "Try again", systemImage: "arrow.clockwise") {
                        Task { await model.load() }
                    }
                }
                .padding(.top, 40)
            }
        }
        .task { if model.today == nil { await model.load() } }
        .refreshable { await model.load() }
        .onChange(of: model.tab) { _ in mashup.stop() }
        .onDisappear { mashup.stop() }
    }

    private func themeHeader(_ tournament: MixtapeTournament, config: MixtapeConfig?) -> some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("TODAY'S THEME")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(1.5)
                        .foregroundColor(.white.opacity(0.55))
                    Spacer()
                    if tournament.isSubmitting, let deadline = tournament.submitDeadline {
                        MixtapeCountdown(label: "Entries close in", date: deadline)
                    } else if tournament.isVotingOpen, let deadline = tournament.votingDeadline {
                        MixtapeCountdown(label: "Voting ends in", date: deadline)
                    }
                }
                Text(tournament.title)
                    .font(.monumentExtended(size: 22))
                    .foregroundColor(.white)
                Text(tournament.description)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                HStack(spacing: 6) {
                    ForEach(tournament.rules.chips, id: \.self) { chip in
                        MixtapeChip(text: chip, color: CollectorStyle.pink)
                    }
                    Spacer(minLength: 0)
                    Text("\(tournament.entries) entries")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func closedPanel(_ text: String) -> some View {
        CollectorPanel {
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }
}
