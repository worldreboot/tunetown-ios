import SwiftUI

// Views for the artist goal: a pack from an artist the player chose, paid for with the coins in
// their wallet once it covers the price (see ArtistGoal).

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
                    artistName: goal?.artistName ?? "Free pack",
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
                            Text("\(goal.artistName) pack")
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

                    Text("Play songs to fill it.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    Text("Earn a free pack")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                    Text("Open a pack, then play its songs to fill your goal.")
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

/// Asked from the "Get pack" button on Home. With enough coins in the wallet it offers to get the
/// pack with them; otherwise it shows how far along the wallet is and offers to go play for more.
/// Either way the player can pick another artist's pack.
struct ArtistGoalGetPackSheet: View {
    /// The goal with the wallet counted in (`withWallet`).
    let goal: ArtistGoal
    var isRedeeming: Bool = false
    var errorMessage: String? = nil
    let onRedeem: () -> Void
    let onStart: () -> Void
    let onChange: () -> Void
    let onCancel: () -> Void

    private var cost: Int { Int(goal.redeemCost.rounded(.up)) }

    private var explanation: String {
        if goal.canRedeem {
            return cost > 0
                ? "You have enough coins. Getting this pack takes \(cost) from your wallet."
                : "This pack is paid for. It's yours to take."
        }
        return "Play songs to earn coins. When your wallet has \(cost), you can get this pack."
    }

    var body: some View {
        VStack(spacing: 0) {
            ArtistGoalPack(imageUrl: goal.artistImageUrl, artistName: goal.artistName, height: 120)
                .padding(.top, 26)

            Text("Get the \(goal.artistName) pack?")
                .font(.monumentExtended(size: 18))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .padding(.top, 16)
                .padding(.horizontal, 24)

            Text(explanation)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.horizontal, 28)

            VStack(spacing: 8) {
                ArtistGoalProgressBar(fraction: goal.fraction, height: 12)
                HStack {
                    Text("\(Int(goal.coinsCounted.rounded(.down))) of \(Int(goal.target.rounded())) coins")
                        .foregroundColor(.white)
                    Spacer()
                    Text(goal.canRedeem ? "Ready" : "\(goal.coinsToGo) to go")
                        .foregroundColor(.white.opacity(0.65))
                }
                .font(.system(size: 13, weight: .semibold))
            }
            .padding(.top, 18)
            .padding(.horizontal, 28)
            .accessibilityElement(children: .combine)

            Spacer(minLength: 16)

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(red: 1, green: 0.45, blue: 0.45))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 10)
            }

            VStack(spacing: 10) {
                Button(action: goal.canRedeem ? onRedeem : onStart) {
                    ZStack {
                        if isRedeeming {
                            ProgressView().tint(.white)
                        } else {
                            Text(
                                goal.canRedeem
                                    ? (cost > 0 ? "GET PACK FOR \(cost) COINS" : "GET PACK")
                                    : "PLAY SONGS TO EARN IT"
                            )
                            .font(.monumentExtended(size: 14))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 12)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        LinearGradient(colors: [goalAccent, goalAccentLight], startPoint: .leading, endPoint: .trailing)
                    )
                    .clipShape(Capsule())
                }
                .disabled(isRedeeming)

                Button(action: onChange) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 13, weight: .bold))
                        Text("Choose a different pack")
                            .font(.system(size: 15, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.2), lineWidth: 1))
                }

                Button("Not now", action: onCancel)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                    .frame(height: 36)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.07, green: 0.06, blue: 0.11).ignoresSafeArea())
    }
}

/// A pack in the artist picker. The 3D model only exists while its row is on screen, so a long list
/// doesn't keep dozens of them running.
private struct ArtistGoalOptionPack: View {
    let option: ArtistGoalOption

    @State private var isOnScreen = false

    var body: some View {
        ZStack {
            if isOnScreen {
                // Framed the same way as a pack in the Artist Shop.
                SceneKitPackView(
                    configuration: Pack3DConfiguration(
                        imageUrl: option.artistImageUrl,
                        prizeImageUrl: option.artistImageUrl,
                        title: "tune64",
                        artistName: option.artistName,
                        showsPackLabels: true,
                        cardPreviews: []
                    ),
                    phase: .idle,
                    tilt: CGPoint(x: -0.12, y: 0.08),
                    isThumbnail: true
                )
                .frame(width: 92, height: 126)
                .scaleEffect(1.08)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .frame(width: 102, height: 134)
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
    @State private var searchText = ""
    @FocusState private var searchIsFocused: Bool
    /// Artists from the whole catalogue matching the search (with the goal_any_artist flag on).
    @State private var catalogueResults: [ArtistCrate] = []
    @State private var isSearchingCatalogue = false
    @State private var searchTask: Task<Void, Never>?
    @ObservedObject private var featureFlags = FeatureFlagService.shared

    private var searchesCatalogue: Bool { featureFlags.isOn(AppFlag.goalAnyArtist) }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Catalogue matches that aren't already listed among the player's own artists.
    private var otherArtists: [ArtistCrate] {
        guard searchesCatalogue else { return [] }
        let ownIds = Set(options.map(\.artistSpotifyId))
        let ownNames = Set(shownOptions.map { $0.artistName.lowercased() })
        return catalogueResults.filter { artist in
            if let canonical = artist.canonicalArtistId, ownIds.contains(canonical) { return false }
            return !ownNames.contains(artist.artistName.lowercased())
        }
    }

    private func searchChanged() {
        searchTask?.cancel()
        errorMessage = nil
        let query = trimmedSearch
        guard searchesCatalogue, query.count >= 2 else {
            catalogueResults = []
            isSearchingCatalogue = false
            return
        }
        isSearchingCatalogue = true
        searchTask = Task {
            // Wait for a pause in typing before asking the server.
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
            let found = (try? await ArtistSearchService.shared.searchArtists(query: query)) ?? []
            if Task.isCancelled { return }
            catalogueResults = found
            isSearchingCatalogue = false
        }
    }

    /// The options whose name contains what was typed, ignoring case and accents.
    private var shownOptions: [ArtistGoalOption] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return options }
        return options.filter {
            $0.artistName.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.gray)
            TextField("", text: $searchText, prompt: Text(searchesCatalogue ? "Search any artist" : "Search your artists").foregroundColor(.gray))
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white)
                .tint(goalAccent)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($searchIsFocused)
                .onSubmit { searchIsFocused = false }
            if !searchText.isEmpty {
                Button(action: { searchText = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.gray)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .frame(height: 44)
        .background(Color(red: 42 / 255, green: 42 / 255, blue: 42 / 255))
        .cornerRadius(12)
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    var body: some View {
        // Laid out like the Artist Shop: handle, close button, title, then a list of packs.
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.gray)
                .frame(width: 40, height: 5)
                .padding(.top, 8)
                .padding(.bottom, 20)

            HStack {
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark")
                        .font(.title2)
                        .foregroundColor(.white)
                        .padding(4)
                }
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)

            VStack(spacing: 12) {
                Text("Choose pack goal")
                    .font(.monumentExtended(size: 24))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 20)
                Text("Your progress carries over to the artist you pick.")
                    .font(.monumentExtended(size: 12))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)

            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: goalAccent))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if options.isEmpty && !searchesCatalogue {
                VStack(spacing: 12) {
                    Image(systemName: "music.note")
                        .font(.system(size: 48))
                        .foregroundColor(.gray)
                    Text("Open a pack first. Artists you collect show up here.")
                        .font(.monumentExtended(size: 16))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                searchField

                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(shownOptions) { option in
                            optionRow(option)
                        }

                        if !otherArtists.isEmpty {
                            if !shownOptions.isEmpty {
                                Text("More artists")
                                    .font(.monumentExtended(size: 12))
                                    .foregroundColor(.gray)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, 8)
                            }
                            ForEach(otherArtists) { artist in
                                catalogueRow(artist)
                            }
                        }

                        if isSearchingCatalogue && otherArtists.isEmpty {
                            ProgressView()
                                .tint(.white)
                                .padding(.top, 20)
                        } else if shownOptions.isEmpty && otherArtists.isEmpty && trimmedSearch.isEmpty {
                            Text("Search for an artist to work toward their pack.")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.gray)
                                .multilineTextAlignment(.center)
                                .padding(.top, 28)
                                .padding(.horizontal, 12)
                        } else if shownOptions.isEmpty && otherArtists.isEmpty && searchesCatalogue {
                            Text("No artist found for \"\(trimmedSearch)\".")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.gray)
                                .multilineTextAlignment(.center)
                                .padding(.top, 28)
                                .padding(.horizontal, 12)
                        } else if shownOptions.isEmpty && otherArtists.isEmpty {
                            Text("No artist you collect matches \"\(searchText.trimmingCharacters(in: .whitespacesAndNewlines))\".")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.gray)
                                .multilineTextAlignment(.center)
                                .padding(.top, 28)
                                .padding(.horizontal, 12)
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.red.opacity(0.9))
                                .padding(.top, 6)
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .onChange(of: searchText) { _ in searchChanged() }
        .onDisappear { searchTask?.cancel() }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { await loadOptions() }
    }

    private func optionRow(_ option: ArtistGoalOption) -> some View {
        let isCurrent = option.artistSpotifyId == currentGoal?.artistSpotifyId
        return Button {
            Task { await choose(option) }
        } label: {
            HStack(spacing: 14) {
                ArtistGoalOptionPack(option: option)

                VStack(alignment: .leading, spacing: 4) {
                    Text(option.artistName)
                        .font(.monumentExtended(size: 18))
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                        .lineLimit(2)
                    if isCurrent {
                        Text("Current goal")
                            .font(.monumentExtended(size: 11))
                            .foregroundColor(goalAccent)
                    }
                }

                Spacer()

                if savingArtistId == option.artistSpotifyId {
                    ProgressView().tint(.white)
                } else if isCurrent {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(goalAccent)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(red: 42 / 255, green: 42 / 255, blue: 42 / 255))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(goalAccent.opacity(isCurrent ? 0.9 : 0), lineWidth: 1.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(savingArtistId != nil || isCurrent)
    }

    /// An artist from the whole catalogue, shown like the player's own.
    private func catalogueRow(_ artist: ArtistCrate) -> some View {
        let rowId = "search-\(artist.id)"
        return Button {
            Task { await choose(artist, rowId: rowId) }
        } label: {
            HStack(spacing: 14) {
                ArtistGoalOptionPack(
                    option: ArtistGoalOption(
                        artistSpotifyId: rowId,
                        artistName: artist.artistName,
                        artistImageUrl: artist.imageUrl,
                        cardCount: 0
                    )
                )

                Text(artist.artistName)
                    .font(.monumentExtended(size: 18))
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                    .lineLimit(2)

                Spacer()

                if savingArtistId == rowId {
                    ProgressView().tint(.white)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(red: 42 / 255, green: 42 / 255, blue: 42 / 255))
            .cornerRadius(12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(savingArtistId != nil)
    }

    private func choose(_ artist: ArtistCrate, rowId: String) async {
        savingArtistId = rowId
        errorMessage = nil
        searchIsFocused = false
        defer { savingArtistId = nil }
        do {
            let goal = try await ArtistGoalService.shared.setGoal(searchResult: artist)
            onChosen(goal)
            dismiss()
        } catch {
            print("⚠️ [ArtistGoal] Failed to set goal from search: \(error)")
            errorMessage = "Couldn't switch to \(artist.artistName). Please try again."
        }
    }

    private func loadOptions() async {
        do {
            options = try await ArtistGoalService.shared.fetchOptions()
        } catch {
            print("⚠️ [ArtistGoal] Failed to load options: \(error)")
            options = []
        }
        if !featureFlags.hasLoaded { await featureFlags.load() }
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

/// Shown in the post-run popup: the bar fills with this run's coins. Says when the wallet now covers
/// the pack, and celebrates a pack an older server granted outright.
struct ArtistGoalRunSummary: View {
    let goal: ArtistGoal
    /// The popup offers to open the pack right there, so this asks instead of pointing at Home.
    var asksToOpen: Bool = false

    @State private var displayedFraction: Double
    @State private var showUnlocked = false

    init(goal: ArtistGoal, asksToOpen: Bool = false) {
        self.goal = goal
        self.asksToOpen = asksToOpen
        _displayedFraction = State(initialValue: goal.fractionBefore)
    }

    private var cratesGranted: Int { goal.cratesGranted ?? 0 }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ArtistGoalPack(imageUrl: goal.artistImageUrl, artistName: goal.artistName, height: 112)
                    .scaleEffect(showUnlocked ? 1.1 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(goal.artistName) pack")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if showUnlocked {
                        Text(unlockedText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(goalAccentLight)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if goal.applied == false && goal.canRedeem {
                        Text(asksToOpen ? "You have enough coins. Open it now?" : "You have enough coins. Get it on Home.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(goalAccentLight)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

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
            ? "\(cratesGranted) packs unlocked! They're waiting on Home."
            : "Pack unlocked! It's waiting on Home."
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
