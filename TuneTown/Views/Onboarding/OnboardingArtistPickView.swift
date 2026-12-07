import SwiftUI

/// "Who do you want first?" Suggested artists, plus the Artist Shop's search. Works signed out.
struct OnboardingArtistPickView: View {
    @ObservedObject var onboarding: OnboardingService
    let onBack: () -> Void

    @State private var query = ""
    @State private var results: [ArtistCrate] = []
    @State private var isSearching = false
    @State private var searchFailed = false
    @FocusState private var isSearchFocused: Bool
    /// The artist just tapped, shown large so the player can confirm it or go back.
    @State private var pending: ArtistCrate?

    private var isShowingSearch: Bool { query.trimmingCharacters(in: .whitespaces).count >= 2 }
    private var artists: [ArtistCrate] {
        isShowingSearch && !searchFailed ? results : onboarding.suggestedArtists
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Back")
                Spacer()
            }
            .padding(.horizontal, 8)

            VStack(spacing: 8) {
                Text("Pick your first artist")
                    .font(.monumentExtended(size: 22))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Text("Their pack is yours, free. It's also the pack your coins work toward.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.gray)
                    .padding(.leading, 12)
                TextField("Search for any artist...", text: $query)
                    .font(.monumentExtended(size: 16))
                    .foregroundColor(.white)
                    .focused($isSearchFocused)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .padding(.vertical, 10)
                if !query.isEmpty {
                    Button(action: { query = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                            .padding(.trailing, 12)
                    }
                    .accessibilityLabel("Clear search")
                }
            }
            .background(OnboardingStyle.panel)
            .cornerRadius(12)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            if isSearching && results.isEmpty {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: OnboardingStyle.accent))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isShowingSearch && !searchFailed && results.isEmpty {
                message("No artists found. Try another name.")
            } else if artists.isEmpty {
                message("Search for an artist to get started.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        Text(heading)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.55))
                            .frame(maxWidth: .infinity, alignment: .leading)

                        ForEach(artists) { artist in
                            row(artist)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .task(id: query) { await search() }
        .overlay {
            if let pending {
                OnboardingPackConfirmView(
                    artist: pending,
                    onConfirm: { onboarding.choose(pending) },
                    onBack: {
                        withAnimation(.easeInOut(duration: 0.25)) { self.pending = nil }
                    }
                )
                .transition(.opacity)
            }
        }
    }

    private var heading: String {
        if searchFailed { return "Search isn't working right now. Pick one of these instead." }
        return isShowingSearch ? "Results" : "Popular right now"
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.monumentExtended(size: 14))
            .foregroundColor(.gray)
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ artist: ArtistCrate) -> some View {
        Button {
            isSearchFocused = false
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(.easeInOut(duration: 0.25)) { pending = artist }
        } label: {
            HStack(spacing: 14) {
                OnScreenPack(crate: artist)

                VStack(alignment: .leading, spacing: 6) {
                    Text(artist.artistName)
                        .font(.monumentExtended(size: 18))
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("FREE PACK")
                        .font(.monumentExtended(size: 10))
                        .tracking(1)
                        .foregroundColor(OnboardingStyle.accentLight)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white.opacity(0.4))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(OnboardingStyle.panel)
            .cornerRadius(12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else {
            results = []
            isSearching = false
            searchFailed = false
            return
        }

        isSearching = true
        // Wait for a pause in typing, as the Artist Shop does.
        try? await Task.sleep(nanoseconds: 300_000_000)
        guard !Task.isCancelled else { return }

        do {
            let found = try await ArtistSearchService.shared.searchArtists(query: text, allowSignedOut: true)
            guard !Task.isCancelled else { return }
            results = found
            searchFailed = false
        } catch {
            guard !Task.isCancelled else { return }
            print("⚠️ [Onboarding] Artist search failed: \(error)")
            results = []
            searchFailed = true
        }
        isSearching = false
    }
}

/// A pack in the list. The 3D model only exists while its row is on screen.
private struct OnScreenPack: View {
    let crate: ArtistCrate
    @State private var isOnScreen = false

    var body: some View {
        ZStack {
            if isOnScreen {
                ArtistCratePackView(crate: crate)
            }
        }
        .frame(width: 102, height: 134)
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
    }
}

/// The tapped artist's pack, large: "is this the one?", with a way back to the list.
private struct OnboardingPackConfirmView: View {
    let artist: ArtistCrate
    let onConfirm: () -> Void
    let onBack: () -> Void

    @State private var drag: CGSize = .zero
    @State private var grown = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button(action: onBack) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 15, weight: .bold))
                            Text("Back")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundColor(.white.opacity(0.8))
                        .frame(height: 44)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)

                SceneKitPackView(
                    configuration: Pack3DConfiguration(
                        imageUrl: artist.imageUrl,
                        prizeImageUrl: artist.imageUrl,
                        title: "tune64",
                        artistName: artist.artistName,
                        showsPackLabels: true,
                        cardPreviews: []
                    ),
                    phase: .idle,
                    tilt: CGPoint(
                        x: max(-1, min(1, drag.width / 140)),
                        y: max(-1, min(1, drag.height / 180))
                    )
                )
                .allowsHitTesting(false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Grows from the size it had in the list.
                .scaleEffect(grown ? 1 : 0.35)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag = $0.translation }
                        .onEnded { _ in
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { drag = .zero }
                        }
                )
                .accessibilityLabel("\(artist.artistName) pack")

                VStack(spacing: 10) {
                    Text("\(artist.artistName) pack")
                        .font(.monumentExtended(size: 22))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    Text("Is this the pack you want? It's free, and it's the pack your coins will work toward.")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)

                OnboardingPrimaryButton(title: "YES, THIS PACK", action: onConfirm)
                    .padding(.horizontal, 20)

                Button("Pick someone else", action: onBack)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.65))
                    .padding(.vertical, 14)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { grown = true }
        }
    }
}
