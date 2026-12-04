import SwiftUI

/// Posting a bounty: pick cards and/or coins to offer, then the artist (and optionally the song)
/// wanted and the lowest rarity accepted. The server locks the cards and holds the coins until the
/// bounty is filled, cancelled or expires.
struct PostBountyView: View {
    let onPosted: () -> Void

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var flags = FeatureFlagService.shared

    @State private var offeredCards: [StoreCard] = []
    @State private var coinsText = ""
    @State private var showCardPicker = false

    @State private var artistQuery = ""
    @State private var artistResults: [ArtistCrate] = []
    @State private var isSearching = false
    @State private var artist: ArtistCrate?
    @State private var songs: [BountyArtistSong] = []
    @State private var isLoadingSongs = false
    @State private var song: BountyArtistSong?
    @State private var minRarity = "common"
    @State private var note = ""

    @State private var isPosting = false
    @State private var errorMessage: String?

    private var coins: Int { max(0, Int(coinsText.trimmingCharacters(in: .whitespaces)) ?? 0) }
    private var maxCards: Int { Int(flags.number(.bountiesSets, "max_offered_cards", fallback: 5)) }
    private var canPost: Bool { artist != nil && (!offeredCards.isEmpty || coins > 0) }

    var body: some View {
        NavigationView {
            CollectorScreen(title: "Post a bounty", subtitle: "Offer cards or coins for the card you're after.") {
                offerSection
                wantSection
                noteSection
                CollectorErrorText(message: errorMessage)
                CollectorPrimaryButton(
                    title: "Post bounty",
                    systemImage: "megaphone.fill",
                    isLoading: isPosting,
                    isDisabled: !canPost
                ) {
                    Task { await post() }
                }
                Text("Your offered cards and coins are held until the bounty is filled, you cancel it, or it expires.")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.5))
                    .multilineTextAlignment(.center)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundColor(.white)
                }
            }
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showCardPicker) {
            BountyCardPicker(selected: $offeredCards, maxCards: maxCards)
        }
        .task(id: artistQuery) { await search() }
    }

    // MARK: Sections

    private var offerSection: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("You offer")
                if !offeredCards.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(offeredCards) { card in
                                CardView(card: card.toUserCard(), cardWidth: 70, cardHeight: 109, onPress: {}, enableScrollAnimation: false, borderWidth: 5, isInteractive: false)
                                    .frame(width: 70, height: 109)
                            }
                        }
                    }
                }
                Button {
                    showCardPicker = true
                } label: {
                    Label(offeredCards.isEmpty ? "Choose cards" : "Change cards (\(offeredCards.count)/\(maxCards))", systemImage: "rectangle.stack.badge.plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1))
                }
                HStack {
                    Image(systemName: "dollarsign.circle.fill").foregroundColor(CollectorStyle.gold).accessibilityHidden(true)
                    TextField("Coins (optional)", text: $coinsText)
                        .keyboardType(.numberPad)
                        .foregroundColor(.white)
                        .accessibilityLabel("Coins to offer")
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            }
        }
    }

    private var wantSection: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("You want")
                if let artist {
                    HStack(spacing: 10) {
                        BountyArtwork(url: artist.imageUrl, size: 40, circle: true)
                        Text(artist.artistName)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                        Button {
                            self.artist = nil
                            song = nil
                            songs = []
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.white.opacity(0.5))
                        }
                        .accessibilityLabel("Choose a different artist")
                    }
                    songPicker
                } else {
                    TextField("Search for an artist", text: $artistQuery)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .foregroundColor(.white)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
                    if isSearching {
                        ProgressView().tint(.white)
                    }
                    ForEach(artistResults.prefix(8)) { result in
                        Button {
                            artist = result
                            artistResults = []
                            Task { await loadSongs(for: result) }
                        } label: {
                            HStack(spacing: 10) {
                                BountyArtwork(url: result.imageUrl, size: 34, circle: true)
                                Text(result.artistName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("Lowest rarity you'll accept")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white.opacity(0.6))
                Picker("Lowest rarity", selection: $minRarity) {
                    ForEach(RecordStoreRarity.pickerOptions, id: \.self) { rarity in
                        Text(RecordStoreRarity.label(for: rarity)).tag(rarity)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    @ViewBuilder
    private var songPicker: some View {
        if isLoadingSongs {
            ProgressView().tint(.white)
        } else if !songs.isEmpty {
            Menu {
                Button("Any song") { song = nil }
                ForEach(songs) { item in
                    Button(item.title) { song = item }
                }
            } label: {
                HStack {
                    Text(song.map { "Song: \($0.title)" } ?? "Any song by this artist")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").foregroundColor(.white.opacity(0.5))
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            }
        } else {
            Text("We don't have this artist's songs yet, so bounties for them can't be posted.")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.6))
        }
    }

    private var noteSection: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("Note (optional)")
                TextField("e.g. Need this one for my set!", text: $note)
                    .foregroundColor(.white)
                    .onChange(of: note) { value in
                        if value.count > 140 { note = String(value.prefix(140)) }
                    }
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .heavy))
            .tracking(1.5)
            .foregroundColor(.white.opacity(0.55))
    }

    // MARK: Actions

    private func search() async {
        let query = artistQuery.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2, artist == nil else {
            artistResults = []
            return
        }
        // Debounce: the task restarts on every keystroke.
        try? await Task.sleep(nanoseconds: 350_000_000)
        if Task.isCancelled { return }
        isSearching = true
        do {
            artistResults = try await ArtistSearchService.shared.searchArtists(query: query)
        } catch {
            if !Task.isCancelled { artistResults = [] }
        }
        isSearching = false
    }

    /// The artist id the server knows: the Spotify id when the search has resolved one.
    private func serverArtistId(_ artist: ArtistCrate) -> String {
        artist.canonicalArtistId ?? artist.artistSpotifyId
    }

    private func loadSongs(for artist: ArtistCrate) async {
        isLoadingSongs = true
        song = nil
        do {
            songs = try await RecordStoreService.shared.artistSongs(artistId: serverArtistId(artist)).songs
        } catch {
            songs = []
            errorMessage = error.localizedDescription
        }
        isLoadingSongs = false
    }

    private func post() async {
        guard let artist else { return }
        isPosting = true
        errorMessage = nil
        do {
            _ = try await RecordStoreService.shared.postBounty(
                cardIds: offeredCards.map(\.userDropId),
                coins: coins,
                artistId: serverArtistId(artist),
                trackId: song?.trackId,
                minRarity: minRarity,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : note
            )
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onPosted()
        } catch {
            errorMessage = error.localizedDescription
        }
        isPosting = false
    }
}

/// Multi-select of the player's available cards, up to maxCards.
private struct BountyCardPicker: View {
    @Binding var selected: [StoreCard]
    let maxCards: Int

    @Environment(\.dismiss) private var dismiss
    @State private var cards: [StoreCard] = []
    @State private var picked: [StoreCard] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var search = ""

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    private var filtered: [StoreCard] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return cards }
        return cards.filter {
            ($0.title ?? "").lowercased().contains(query) || ($0.artistName ?? "").lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationView {
            CollectorScreen(title: "Your cards", subtitle: "Pick up to \(maxCards). Cards listed or in a trade can't be offered.") {
                TextField("Search your cards", text: $search)
                    .foregroundColor(.white)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
                CollectorErrorText(message: errorMessage)
                if isLoading {
                    ProgressView().tint(.white)
                } else if cards.isEmpty {
                    Text("You have no free cards to offer.")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.7))
                } else {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(filtered) { card in
                            let isPicked = picked.contains(card)
                            CardView(card: card.toUserCard(), cardWidth: 96, cardHeight: 149, onPress: { toggle(card) }, enableScrollAnimation: false, borderWidth: 6)
                                .frame(width: 96, height: 149)
                                .overlay(alignment: .topTrailing) {
                                    if isPicked {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 22))
                                            .foregroundColor(CollectorStyle.pink)
                                            .background(Circle().fill(Color.white))
                                            .padding(4)
                                            .allowsHitTesting(false)
                                    }
                                }
                                .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
                                .accessibilityLabel("\(card.title ?? "Card"), \(RarityColors.displayName(for: card.rarity))")
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundColor(.white)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done (\(picked.count))") {
                        selected = picked
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
        }
        .navigationViewStyle(.stack)
        .task {
            picked = selected
            do {
                cards = try await RecordStoreService.shared.myAvailableCards()
            } catch {
                errorMessage = RecordStoreService.mapError(error).localizedDescription
            }
            isLoading = false
        }
    }

    private func toggle(_ card: StoreCard) {
        if let index = picked.firstIndex(of: card) {
            picked.remove(at: index)
        } else if picked.count < maxCards {
            picked.append(card)
        }
    }
}
