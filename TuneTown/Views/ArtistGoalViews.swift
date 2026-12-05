import SwiftUI

// Views for the artist goal: coins from runs fill a meter toward a crate from an artist the
// player chose (see ArtistGoal).

private let goalAccent = Color(red: 127 / 255, green: 108 / 255, blue: 255 / 255)
private let goalAccentLight = Color(red: 1.0, green: 0.43, blue: 0.78)

struct ArtistGoalProgressBar: View {
    let fraction: Double
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [goalAccent, goalAccentLight],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(height, geometry.size.width * CGFloat(min(1, max(0, fraction)))))
                    .opacity(fraction > 0 ? 1 : 0)
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel("Goal progress")
        .accessibilityValue("\(Int((min(1, max(0, fraction)) * 100).rounded())) percent")
    }
}

/// The next crate's pack: the same 3D model shown on Home and when opening a crate.
private struct ArtistGoalPack: View {
    let imageUrl: String?
    let artistName: String
    /// How tall the pack itself looks.
    let height: CGFloat

    var body: some View {
        // The model fills about half the height of its scene; the rest is empty space around it.
        // Draw the scene at full size, but only take up the pack's own space in the layout.
        SceneKitPackView(
            configuration: Pack3DConfiguration(
                imageUrl: imageUrl,
                prizeImageUrl: nil,
                title: "tune64",
                artistName: artistName,
                showsPackLabels: true,
                cardPreviews: []
            ),
            phase: .idle,
            tilt: .zero
        )
        .frame(width: height * 1.6, height: height * 2)
        .frame(width: height * 0.76, height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Home screen card: who the player is working toward, how far along, and a way to go play.
struct ArtistGoalCard: View {
    let goal: ArtistGoal?
    let onPlay: () -> Void
    let onChangeArtist: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onChangeArtist) {
                ArtistGoalPack(
                    imageUrl: goal?.artistImageUrl,
                    artistName: goal?.artistName ?? "Free crate",
                    height: 104
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Change goal artist")

            VStack(alignment: .leading, spacing: 7) {
                if let goal {
                    Button(action: onChangeArtist) {
                        HStack(spacing: 4) {
                            Text("\(goal.artistName) crate")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white.opacity(0.55))
                        }
                    }
                    .buttonStyle(.plain)

                    ArtistGoalProgressBar(fraction: goal.fraction, height: 8)

                    Text("\(goal.coinsToGo) coins to go. Play songs to fill it.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    Text("Earn a free crate")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                    Text("Open a crate, then play its songs to fill your goal.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)

            Button(action: onPlay) {
                Image(systemName: "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .background(
                        LinearGradient(colors: [goalAccentLight, goalAccent], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .clipShape(Circle())
            }
            .accessibilityLabel("Play songs")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }
}

/// A pack in the artist picker. The 3D model only exists while its row is on screen, so a long list
/// doesn't keep dozens of them running.
private struct ArtistGoalOptionPack: View {
    let option: ArtistGoalOption
    private let height: CGFloat = 92

    @State private var isOnScreen = false

    var body: some View {
        ZStack {
            if isOnScreen {
                ArtistGoalPack(
                    imageUrl: option.artistImageUrl,
                    artistName: option.artistName,
                    height: height
                )
            }
        }
        .frame(width: height * 0.76, height: height)
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
    }
}

/// Lets the player point their goal at another artist they collect. Progress carries over.
struct ArtistGoalPickerSheet: View {
    let currentGoal: ArtistGoal?
    let onChosen: (ArtistGoal) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var options: [ArtistGoalOption] = []
    @State private var isLoading = true
    @State private var savingArtistId: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()

                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else if options.isEmpty {
                    Text("Open a crate first. Artists you collect show up here.")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(32)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            Text("Your progress carries over to the artist you pick.")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.6))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.bottom, 4)

                            ForEach(options) { option in
                                optionRow(option)
                            }

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.red.opacity(0.9))
                                    .padding(.top, 6)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle("Work toward")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundColor(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await loadOptions() }
    }

    private func optionRow(_ option: ArtistGoalOption) -> some View {
        let isCurrent = option.artistSpotifyId == currentGoal?.artistSpotifyId
        return Button {
            Task { await choose(option) }
        } label: {
            HStack(spacing: 12) {
                ArtistGoalOptionPack(option: option)
                VStack(alignment: .leading, spacing: 3) {
                    Text(option.artistName)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(option.cardCount == 1 ? "1 card collected" : "\(option.cardCount) cards collected")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                }
                Spacer()
                if savingArtistId == option.artistSpotifyId {
                    ProgressView().tint(.white)
                } else if isCurrent {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(goalAccent)
                }
            }
            .padding(12)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white.opacity(isCurrent ? 0.1 : 0.05))
            )
        }
        .buttonStyle(.plain)
        .disabled(savingArtistId != nil || isCurrent)
    }

    private func loadOptions() async {
        do {
            options = try await ArtistGoalService.shared.fetchOptions()
        } catch {
            print("⚠️ [ArtistGoal] Failed to load options: \(error)")
            options = []
        }
        isLoading = false
    }

    private func choose(_ option: ArtistGoalOption) async {
        savingArtistId = option.artistSpotifyId
        errorMessage = nil
        defer { savingArtistId = nil }
        do {
            if let goal = try await ArtistGoalService.shared.setGoal(artistSpotifyId: option.artistSpotifyId) {
                onChosen(goal)
            }
            dismiss()
        } catch {
            print("⚠️ [ArtistGoal] Failed to set goal: \(error)")
            errorMessage = "Couldn't switch to \(option.artistName). Please try again."
        }
    }
}

/// Shown in the post-run popup: the bar fills with this run's coins, and celebrates a granted crate.
struct ArtistGoalRunSummary: View {
    let goal: ArtistGoal

    @State private var displayedFraction: Double
    @State private var showUnlocked = false

    init(goal: ArtistGoal) {
        self.goal = goal
        _displayedFraction = State(initialValue: goal.fractionBefore)
    }

    private var cratesGranted: Int { goal.cratesGranted ?? 0 }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ArtistGoalPack(imageUrl: goal.artistImageUrl, artistName: goal.artistName, height: 112)
                    .scaleEffect(showUnlocked ? 1.1 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(goal.artistName) crate")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(showUnlocked ? unlockedText : "\(goal.coinsToGo) coins to go")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(showUnlocked ? goalAccentLight : .white.opacity(0.65))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)

                    ArtistGoalProgressBar(fraction: displayedFraction, height: 10)
                        .padding(.top, 6)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.white.opacity(0.06))
        )
        .onAppear(perform: animate)
    }

    private var unlockedText: String {
        cratesGranted > 1
            ? "\(cratesGranted) crates unlocked! They're waiting on Home."
            : "Crate unlocked! It's waiting on Home."
    }

    private func animate() {
        guard cratesGranted > 0 else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                withAnimation(.easeOut(duration: 0.9)) { displayedFraction = goal.fraction }
            }
            return
        }

        // Fill to the top, celebrate, then show where the next crate starts.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            withAnimation(.easeIn(duration: 0.7)) { displayedFraction = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { showUnlocked = true }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            displayedFraction = 0
            withAnimation(.easeOut(duration: 0.6)) { displayedFraction = goal.fraction }
        }
    }
}
