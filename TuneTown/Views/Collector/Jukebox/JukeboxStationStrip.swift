import SwiftUI

/// A player's jukebox at the top of their profile: it plays the station's songs back to back,
/// and lets a visitor like the station (heart) or save a song they don't own (+). Both pay the
/// visitor and the owner royalties. On your own profile it plays and has an Edit button that
/// opens the station editor; while your station is empty it shows a "set up" row instead. This is
/// the only way into the editor (the jukebox has no tile on Home).
///
/// Shows nothing while the jukebox flag is off, or on someone else's profile while their station
/// is empty, so ProfileView can always include it.
struct JukeboxStationStrip: View {
    let ownerId: String?

    @ObservedObject private var flags = FeatureFlagService.shared
    @StateObject private var playback = JukeboxPlayback()
    @State private var station: JukeboxStation?
    @State private var isReacting = false
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var isEditing = false

    var body: some View {
        // A VStack (not a Group) so the load task runs even while nothing is shown.
        VStack(spacing: 0) {
            if flags.isOn(.jukebox), let station, !station.cards.isEmpty {
                content(station)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
            } else if flags.isOn(.jukebox), let station, station.isMine {
                setUpRow
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
            }
        }
        .task(id: ownerId) { await load() }
        .fullScreenCover(isPresented: $isEditing, onDismiss: {
            // The editor may have changed the station.
            Task { await load() }
        }) {
            HomeGameCover(game: .jukebox) { isEditing = false }
        }
        .onDisappear {
            playback.stop()
            toastTask?.cancel()
        }
    }

    // MARK: - Layout

    /// Your own profile with an empty station: one row that opens the editor.
    private var setUpRow: some View {
        Button {
            isEditing = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "hifispeaker.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(CollectorStyle.pink)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Set up your jukebox")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                    Text("Pick cards for visitors to hear on your profile")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white.opacity(0.5))
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(CollectorStyle.panel)
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(CollectorStyle.pink.opacity(0.35), lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private func content(_ station: JukeboxStation) -> some View {
        let card = currentCard(in: station)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "hifispeaker.fill")
                    .font(.system(size: 12, weight: .bold))
                Text(heading(for: station))
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(1.5)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "heart.fill")
                    .font(.system(size: 10))
                Text("\(station.likeCount)")
                    .font(.system(size: 11, weight: .bold))
                    .accessibilityLabel("\(station.likeCount) likes")
                if station.isMine {
                    Button {
                        playback.stop()
                        isEditing = true
                    } label: {
                        Text("Edit")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                    .padding(.leading, 6)
                    .accessibilityLabel("Edit your jukebox")
                }
            }
            .foregroundColor(.white.opacity(0.6))

            HStack(spacing: 12) {
                CachedAsyncImage(url: (card?.coverUrl).flatMap(URL.init(string:))) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.white.opacity(0.08)
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(RarityColors.swiftUIColor(for: card?.rarity ?? "common"), lineWidth: 2)
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(card?.title ?? "")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(card?.artistName ?? "")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                        .lineLimit(1)
                    JukeboxProgressBar(player: playback.player)
                        .padding(.top, 4)
                }

                if !station.isMine, let card {
                    reactionButtons(station: station, card: card)
                }
            }

            HStack(spacing: 18) {
                Button { playback.previous() } label: { Image(systemName: "backward.fill") }
                    .accessibilityLabel("Previous song")
                Button { playback.toggle() } label: {
                    Group {
                        if playback.isLoading {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: playback.isRunning ? "pause.fill" : "play.fill")
                        }
                    }
                    .frame(width: 22, height: 22)
                }
                .accessibilityLabel(playback.isRunning ? "Pause station" : "Play station")
                Button { playback.next() } label: { Image(systemName: "forward.fill") }
                    .accessibilityLabel("Next song")
                Spacer()
                slotDots(count: station.cards.count)
            }
            .font(.system(size: 16, weight: .bold))
            .foregroundColor(.white)

            if let toast {
                Text(toast)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(CollectorStyle.gold)
                    .transition(.opacity)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(CollectorStyle.panel)
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(CollectorStyle.pink.opacity(0.35), lineWidth: 1))
        )
    }

    private func reactionButtons(station: JukeboxStation, card: JukeboxCard) -> some View {
        HStack(spacing: 10) {
            Button {
                Task { await like() }
            } label: {
                Image(systemName: station.likedToday ? "heart.fill" : "heart")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(station.likedToday ? CollectorStyle.pink : .white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .disabled(isReacting || station.likedToday)
            .accessibilityLabel(station.likedToday ? "You liked this station today" : "Like this station")

            Button {
                Task { await save(card) }
            } label: {
                Image(systemName: saveIcon(card))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(card.iOwn || card.iSaved ? .white.opacity(0.45) : .white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .disabled(isReacting || card.iOwn || card.iSaved)
            .accessibilityLabel(card.iOwn ? "You own this song" : card.iSaved ? "Saved" : "Save this song")
        }
    }

    private func heading(for station: JukeboxStation) -> String {
        if station.isMine { return "YOUR JUKEBOX" }
        guard let username = station.username, !username.isEmpty else { return "JUKEBOX" }
        return "@\(username.uppercased())'S JUKEBOX"
    }

    private func saveIcon(_ card: JukeboxCard) -> String {
        if card.iOwn { return "rectangle.stack.fill" }
        return card.iSaved ? "checkmark" : "plus"
    }

    private func slotDots(count: Int) -> some View {
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { position in
                Circle()
                    .fill(position == playback.index ? CollectorStyle.pink : Color.white.opacity(0.25))
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }

    private func currentCard(in station: JukeboxStation) -> JukeboxCard? {
        station.cards.indices.contains(playback.index) ? station.cards[playback.index] : station.cards.first
    }

    // MARK: - Actions

    private func load() async {
        guard let ownerId, !ownerId.isEmpty else { return }
        if !flags.hasLoaded { await flags.load() }
        guard flags.isOn(.jukebox) else { return }
        do {
            let loaded = try await JukeboxService.station(ownerId: ownerId)
            station = loaded
            playback.setTracks(loaded.cards.map(\.track))
            // Visitors hear the station straight away; your own plays when you press play.
            if !loaded.isMine && !loaded.cards.isEmpty && !playback.isRunning {
                playback.start()
            }
        } catch {
            print("⚠️ [JukeboxStationStrip] Could not load station: \(error)")
        }
    }

    private func like() async {
        guard let ownerId, !isReacting else { return }
        isReacting = true
        defer { isReacting = false }
        do {
            let result = try await JukeboxService.like(ownerId: ownerId)
            station?.likedToday = true
            if let count = result.likeCount { station?.likeCount = count }
            if result.alreadyLiked == true {
                show("You already liked this station today.")
            } else if let royalty = result.royalty, royalty > 0 {
                show("Liked! +\(Int(royalty)) coins for you and the DJ.")
            } else {
                show("Liked!")
            }
        } catch {
            show(error.localizedDescription)
        }
    }

    private func save(_ card: JukeboxCard) async {
        guard let ownerId, !isReacting else { return }
        isReacting = true
        defer { isReacting = false }
        do {
            let result = try await JukeboxService.save(ownerId: ownerId, trackId: card.trackId)
            markSaved(card.trackId)
            if let royalty = result.royalty, royalty > 0 {
                show("Saved! New discovery: +\(Int(royalty)) coins for you and the DJ.")
            } else {
                show("Saved to your songs.")
            }
        } catch {
            show(error.localizedDescription)
        }
    }

    private func markSaved(_ trackId: String) {
        guard var current = station else { return }
        for position in current.cards.indices where current.cards[position].trackId == trackId {
            current.cards[position].iSaved = true
        }
        station = current
    }

    private func show(_ message: String) {
        toastTask?.cancel()
        withAnimation { toast = message }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if Task.isCancelled { return }
            withAnimation { toast = nil }
        }
    }
}
