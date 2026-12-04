import SwiftUI

/// Entry screen for the Jukebox feature, opened from Home's Play section: the player's own
/// station editor (3 slots filled from their cards), the royalties it has earned, and the songs
/// they saved from other players' stations.
struct JukeboxRootView: View {
    @ObservedObject private var flags = FeatureFlagService.shared
    @StateObject private var playback = JukeboxPlayback()
    @StateObject private var savedPlayer = PreviewPlayer()

    @State private var slots: [UserCard?] = []
    @State private var savedSlots: [Int?] = []
    @State private var likeCount = 0
    @State private var royalties = JukeboxRoyalties()
    @State private var savedSongs: [SavedSong] = []
    @State private var playingSavedId: String?

    @State private var isLoading = true
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var notice: String?
    @State private var pickingSlot: PickTarget?

    private struct PickTarget: Identifiable {
        let index: Int
        var id: Int { index }
    }

    private var slotCount: Int {
        max(1, Int(flags.number(.jukebox, "slots", fallback: 3)))
    }

    private var dailyCap: Int {
        Int(flags.number(.jukebox, "daily_royalty_cap", fallback: 50))
    }

    private var draftIds: [Int?] { slots.map { $0?.id } }
    private var hasChanges: Bool { draftIds != savedSlots }

    var body: some View {
        CollectorScreen(
            title: "Jukebox",
            subtitle: "Put your favourite cards on your station. When visitors like it or find a new song on it, you both earn royalties."
        ) {
            if isLoading {
                ProgressView().tint(.white).padding(.top, 40)
            } else {
                royaltiesPanel
                stationPanel
                savedSongsPanel
            }
        }
        .sheet(item: $pickingSlot) { target in
            JukeboxCardPicker(takenIds: Set(slots.compactMap { $0?.id })) { card in
                place(card, at: target.index)
            }
        }
        .task { await load() }
        .onDisappear {
            playback.stop()
            savedPlayer.stop()
        }
    }

    // MARK: - Panels

    private var royaltiesPanel: some View {
        CollectorPanel {
            HStack(spacing: 0) {
                stat(value: "\(Int(royalties.today))/\(dailyCap)", label: "Royalties today")
                Divider().frame(height: 34).background(Color.white.opacity(0.2))
                stat(value: "\(Int(royalties.total))", label: "Royalties total")
                Divider().frame(height: 34).background(Color.white.opacity(0.2))
                stat(value: "\(likeCount)", label: "Likes")
            }
        }
    }

    private func stat(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.monumentExtended(size: 18))
                .foregroundColor(CollectorStyle.gold)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var stationPanel: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("YOUR STATION")
                        .font(.system(size: 12, weight: .heavy))
                        .tracking(2)
                        .foregroundColor(.white.opacity(0.55))
                    Spacer()
                    Button {
                        if playback.isRunning {
                            playback.stop()
                        } else {
                            savedPlayer.stop()
                            playingSavedId = nil
                            playback.setTracks(slots.compactMap { $0?.jukeboxTrack })
                            playback.start()
                        }
                    } label: {
                        Label(playback.isRunning ? "Stop" : "Preview", systemImage: playback.isRunning ? "stop.fill" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .disabled(slots.allSatisfy { $0 == nil })
                }

                HStack(alignment: .top, spacing: 10) {
                    ForEach(slots.indices, id: \.self) { index in
                        slotView(index)
                    }
                }

                if playback.isRunning, let current = playback.current {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Now playing: \(current.title) · \(current.artistName)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.8))
                            .lineLimit(1)
                        JukeboxProgressBar(player: playback.player)
                    }
                }

                CollectorErrorText(message: errorMessage)
                if let notice {
                    Text(notice)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(CollectorStyle.gold)
                }

                CollectorPrimaryButton(
                    title: "Save station",
                    systemImage: "hifispeaker.fill",
                    isLoading: isSaving,
                    isDisabled: !hasChanges,
                    action: { Task { await save() } }
                )
            }
        }
    }

    private func slotView(_ index: Int) -> some View {
        let card = slots[index]
        let isPlaying = playback.isRunning && card?.jukeboxTrack != nil && playback.current?.trackId == card?.spotifyTrackId
        return VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                if let card {
                    CardView(
                        card: card,
                        cardWidth: 96,
                        cardHeight: 148,
                        onPress: { pickingSlot = PickTarget(index: index) },
                        enableScrollAnimation: false,
                        borderWidth: 6,
                        animationsPaused: true
                    )
                    Button {
                        slots[index] = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                            .background(Circle().fill(Color.black))
                    }
                    .offset(x: 6, y: -6)
                    .accessibilityLabel("Remove \(card.trackName) from slot \(index + 1)")
                } else {
                    Button {
                        pickingSlot = PickTarget(index: index)
                    } label: {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                            .foregroundColor(.white.opacity(0.35))
                            .frame(width: 96, height: 148)
                            .overlay(Image(systemName: "plus").font(.system(size: 22, weight: .bold)).foregroundColor(.white.opacity(0.7)))
                    }
                    .accessibilityLabel("Add a card to slot \(index + 1)")
                }
            }
            Text(isPlaying ? "Playing" : "Slot \(index + 1)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(isPlaying ? CollectorStyle.pink : .white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
    }

    private var savedSongsPanel: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text("SAVED SONGS")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.55))
                if savedSongs.isEmpty {
                    Text("Tap + on a song playing on someone's jukebox to save it here.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                } else {
                    ForEach(savedSongs) { song in
                        savedRow(song)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func savedRow(_ song: SavedSong) -> some View {
        let isPlaying = playingSavedId == song.trackId && savedPlayer.isPlaying
        return HStack(spacing: 12) {
            CachedAsyncImage(url: song.coverUrl.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.white.opacity(0.08)
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title ?? "Unknown song")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(song.artistName ?? "")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer()
            Button {
                Task { await toggleSaved(song) }
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .accessibilityLabel(isPlaying ? "Pause \(song.title ?? "song")" : "Play \(song.title ?? "song")")
            Button {
                Task { await remove(song) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel("Remove \(song.title ?? "song") from saved songs")
        }
    }

    // MARK: - Actions

    private func load() async {
        if !flags.hasLoaded { await flags.load() }
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            isLoading = false
            errorMessage = "Please sign in again."
            return
        }
        do {
            let station = try await JukeboxService.station(ownerId: user.id.uuidString)
            apply(station)
        } catch {
            errorMessage = error.localizedDescription
            slots = Array(repeating: nil, count: slotCount)
            savedSlots = slots.map { $0?.id }
        }
        royalties = (try? await JukeboxService.royalties()) ?? royalties
        savedSongs = (try? await JukeboxService.savedSongs()) ?? []
        isLoading = false
    }

    /// Lays the server's station out in its slots.
    private func apply(_ station: JukeboxStation) {
        var laidOut: [UserCard?] = Array(repeating: nil, count: max(station.slots, 1))
        for card in station.cards where laidOut.indices.contains(card.slot - 1) {
            laidOut[card.slot - 1] = card.toUserCard()
        }
        slots = laidOut
        savedSlots = laidOut.map { $0?.id }
        likeCount = station.likeCount
    }

    private func place(_ card: UserCard, at index: Int) {
        guard slots.indices.contains(index) else { return }
        slots[index] = card
        notice = nil
    }

    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let station = try await JukeboxService.setStation(dropIds: draftIds)
            apply(station)
            playback.setTracks(slots.compactMap { $0?.jukeboxTrack })
            notice = station.cards.isEmpty ? "Your station is off the air." : "Your station is on air. Visitors hear it on your profile."
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    private func toggleSaved(_ song: SavedSong) async {
        if playingSavedId == song.trackId && savedPlayer.isPlaying {
            savedPlayer.stop()
            playingSavedId = nil
            return
        }
        playback.stop()
        playingSavedId = song.trackId
        guard let url = try? await ClipService.previewURL(trackId: song.trackId) else {
            playingSavedId = nil
            errorMessage = "No preview for this song right now."
            return
        }
        guard playingSavedId == song.trackId else { return }
        savedPlayer.play(url: url, duration: JukeboxPlayback.secondsPerSong)
    }

    private func remove(_ song: SavedSong) async {
        do {
            try await JukeboxService.removeSavedSong(trackId: song.trackId)
            if playingSavedId == song.trackId {
                savedPlayer.stop()
                playingSavedId = nil
            }
            savedSongs.removeAll { $0.trackId == song.trackId }
        } catch {
            errorMessage = "Couldn't remove that song. Please try again."
        }
    }

    /// set_jukebox errors arrive as Postgres messages; show something a player can read.
    private static func message(for error: Error) -> String {
        let raw = String(describing: error)
        if raw.contains("card_not_owned") { return "One of those cards isn't yours any more." }
        if raw.contains("too_many_cards") { return "Your station has room for 3 cards." }
        if raw.contains("duplicate_card") { return "Each card can only fill one slot." }
        if raw.contains("feature_disabled") { return "Jukeboxes aren't available right now." }
        return "Couldn't save your station. Please try again."
    }
}
