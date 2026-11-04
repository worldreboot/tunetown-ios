import SwiftUI
import UIKit

struct TradeContentDebugView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var username = "tune.curator"
    @State private var fullName = "Tune Curator"
    @State private var avatarUrl = "https://images.unsplash.com/photo-1494790108377-be9c29b29330?auto=format&fit=crop&w=160&q=80"
    @State private var wantsDescription = "Looking for rare pop drops, clean album art, or anything with a strong collector story."
    @State private var createdMinutesAgo = 12

    @State private var currentUserId: String?
    @State private var artistSearchText = ""
    @State private var artistResults: [ArtistCrate] = []
    @State private var selectedArtists: [ArtistCrate] = []
    @State private var tracks: [TradeContentDiscographyTrack] = []
    @State private var offeredTrackIds: Set<String> = []
    @State private var requestedTrackIds: Set<String> = []
    @State private var craftNumbers: [String: Int] = [:]
    @State private var trackSearchText = ""
    @State private var isSearchingArtists = false
    @State private var isLoadingTracks = false
    @State private var isSyncingDiscography = false
    @State private var syncStatusText = "Select an artist"
    @State private var syncStatusDetail: String?
    @State private var syncStatusKind: TradeContentSyncStatusKind = .idle
    @State private var loadError: String?

    @State private var showCopiedToast = false
    @State private var showScreenshotPreview = false
    @State private var didLoadFeaturedOfferPreset = false
    @State private var seed = 0

    private var offeredTracks: [TradeContentDiscographyTrack] {
        tracks.filter { offeredTrackIds.contains($0.id) }
    }

    private var requestedTracks: [TradeContentDiscographyTrack] {
        tracks.filter { requestedTrackIds.contains($0.id) }
    }

    private var filteredTracks: [TradeContentDiscographyTrack] {
        let query = trackSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return tracks }

        return tracks.filter { track in
            [
                track.title,
                track.artistName,
                track.albumTitle,
                track.rarity,
                track.id
            ]
            .compactMap { $0?.lowercased() }
            .contains { $0.contains(query) }
        }
    }

    private var previewOffer: TradeOffer {
        let createdAt = Calendar.current.date(byAdding: .minute, value: -createdMinutesAgo, to: Date()) ?? Date()
        return TradeOffer(
            id: "debug-\(seed)",
            fromUserId: "debug-proposer",
            toUserId: currentUserId ?? "debug-receiver",
            wantsDescription: wantsDescription.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: createdAt.ISO8601Format(),
            profiles: ProfileStub(
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                avatarUrl: avatarUrl.trimmingCharacters(in: .whitespacesAndNewlines),
                fullName: fullName.trimmingCharacters(in: .whitespacesAndNewlines)
            ),
            offeredItems: offeredTracks.enumerated().map { index, track in
                TradeOfferItem(
                    id: index + 1,
                    userDropId: track.previewDropId,
                    drop: track.dropDetails(
                        userId: "debug-proposer",
                        craftNumber: craftNumber(for: track)
                    )
                )
            },
            requestedItems: requestedTracks.enumerated().map { index, track in
                TradeOfferItem(
                    id: index + 101,
                    userDropId: track.previewDropId,
                    drop: track.dropDetails(
                        userId: currentUserId,
                        craftNumber: craftNumber(for: track)
                    )
                )
            },
            currencyOffered: nil
        )
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        fixedOfferSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 16)
                }
            }
        }
        .task {
            await loadCurrentUserProfile()
            await loadFeaturedOfferPresetIfNeeded()
        }
        .fullScreenCover(isPresented: $showScreenshotPreview) {
            TradeOfferScreenshotPreview(
                offer: previewOffer,
                onDismiss: { showScreenshotPreview = false }
            )
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: { dismiss() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Trade Offer")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                Text("Olivia Rodrigo for Taylor Swift")
                    .font(.system(size: 12))
                    .foregroundColor(Color.white.opacity(0.55))
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Color.black)
    }

    private var fixedOfferSection: some View {
        Group {
            if isLoadingTracks {
                VStack(spacing: 12) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    Text("Loading trade offer")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.78))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 80)
            } else if let loadError {
                emptyState(
                    icon: "exclamationmark.triangle",
                    title: "Could not load offer",
                    message: loadError
                )
                .padding(.vertical, 64)
            } else {
                FixedTradeOfferCard(offer: previewOffer)
            }
        }
    }

    private var previewSection: some View {
        DebugPanel(title: "Preview") {
            if offeredTracks.isEmpty && requestedTracks.isEmpty {
                emptyState(
                    icon: "arrow.left.arrow.right",
                    title: "Build an offer",
                    message: "Search an artist and choose songs for the offering and requested sides."
                )
            } else {
                OfferCardView(
                    offer: previewOffer,
                    viewMode: .incoming,
                    onAccept: {},
                    onDecline: {},
                    onCancel: {}
                )
            }
        }
    }

    private var artistSection: some View {
        DebugPanel(title: "Artist") {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    DebugTextField(title: "Search artists", text: $artistSearchText)

                    Button(action: {
                        Task {
                            await searchArtists()
                        }
                    }) {
                        Image(systemName: "magnifyingglass")
                            .frame(width: 42, height: 42)
                    }
                    .buttonStyle(DebugIconButtonStyle())
                    .disabled(artistSearchText.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 || isSearchingArtists)
                    .opacity(artistSearchText.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 ? 0.45 : 1)
                    .padding(.top, 20)
                }

                if isSearchingArtists {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                } else if !artistResults.isEmpty {
                    ForEach(artistResults.prefix(8)) { artist in
                        Button(action: {
                            Task {
                                await toggleArtistSelection(artist)
                            }
                        }) {
                            artistRow(artist)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }

                if !selectedArtists.isEmpty {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            Text("Selected: \(selectedArtists.count) artist\(selectedArtists.count == 1 ? "" : "s")")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white.opacity(0.78))
                                .lineLimit(1)
                            Spacer()
                            Button(action: {
                                Task {
                                    await syncSelectedArtists()
                                }
                            }) {
                                if isSyncingDiscography {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                        .scaleEffect(0.72)
                                } else {
                                    Label("Sync", systemImage: "arrow.triangle.2.circlepath")
                                }
                            }
                            .buttonStyle(DebugCompactButtonStyle())
                            .disabled(isSyncingDiscography)
                        }

                        selectedArtistsRow
                        syncStatusRow
                    }
                }
            }
        }
    }

    private var tradeDetailsSection: some View {
        DebugPanel(title: "Trade") {
            VStack(spacing: 12) {
                DebugTextField(title: "Username", text: $username)
                DebugTextField(title: "Display name", text: $fullName)
                DebugTextField(title: "Avatar URL", text: $avatarUrl)
                DebugTextEditor(title: "Offer message", text: $wantsDescription, height: 92)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Sent \(createdMinutesAgo)m ago")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.78))
                        Spacer()
                    }
                    Slider(value: Binding(
                        get: { Double(createdMinutesAgo) },
                        set: { createdMinutesAgo = Int($0.rounded()) }
                    ), in: 0...240, step: 1)
                    .tint(Color(red: 127/255, green: 108/255, blue: 255/255))
                }
            }
        }
    }

    private var tracksSection: some View {
        DebugPanel(title: "Discography Songs") {
            VStack(spacing: 10) {
                DebugTextField(title: "Search songs", text: $trackSearchText)

                if isLoadingTracks {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                } else if let loadError {
                    emptyState(icon: "exclamationmark.triangle", title: "Could not load songs", message: loadError)
                } else if selectedArtists.isEmpty {
                    emptyState(icon: "person.crop.circle.badge.questionmark", title: "No artists selected", message: "Search and select one or more artists to load backend discography songs.")
                } else if tracks.isEmpty {
                    emptyState(icon: "tray", title: "No cached songs", message: "Use Sync, then refresh when this artist's Spotify discography finishes preparing.")
                } else if filteredTracks.isEmpty {
                    emptyState(icon: "magnifyingglass", title: "No matches", message: "Try a different song, album, rarity, or track ID.")
                } else {
                    HStack {
                        Text("\(filteredTracks.count) song\(filteredTracks.count == 1 ? "" : "s") available")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.52))
                        Spacer()
                    }

                    LazyVStack(spacing: 10) {
                        ForEach(filteredTracks) { track in
                            trackRow(track)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Button(action: randomizeSelectedTracks) {
                        Label("Pick Songs", systemImage: "shuffle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DebugActionButtonStyle())
                    .disabled(tracks.isEmpty)
                    .opacity(tracks.isEmpty ? 0.45 : 1)

                    Button(action: clearSelectedTracks) {
                        Label("Clear", systemImage: "xmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DebugActionButtonStyle(isDestructive: true))
                    .disabled(offeredTrackIds.isEmpty && requestedTrackIds.isEmpty)
                    .opacity(offeredTrackIds.isEmpty && requestedTrackIds.isEmpty ? 0.45 : 1)
                }
            }
        }
    }

    private var utilitySection: some View {
        DebugPanel(title: "Export") {
            VStack(spacing: 10) {
                Button(action: copyTradeJSON) {
                    Label("Copy Offer JSON", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DebugActionButtonStyle())
                .disabled(offeredTracks.isEmpty && requestedTracks.isEmpty)
                .opacity(offeredTracks.isEmpty && requestedTracks.isEmpty ? 0.45 : 1)

                Button(action: { showScreenshotPreview = true }) {
                    Label("Screenshot Preview", systemImage: "rectangle.inset.filled")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DebugActionButtonStyle())
                .disabled(offeredTracks.isEmpty && requestedTracks.isEmpty)
                .opacity(offeredTracks.isEmpty && requestedTracks.isEmpty ? 0.45 : 1)

                Button(action: resetTrade) {
                    Label("Reset", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DebugActionButtonStyle())

                Button(action: {
                    Task {
                        await reloadSelectedArtistTracks()
                    }
                }) {
                    Label("Refresh Songs", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DebugActionButtonStyle())
                .disabled(selectedArtists.isEmpty)
                .opacity(selectedArtists.isEmpty ? 0.45 : 1)
            }
        }
    }

    private var selectedArtistsRow: some View {
        VStack(spacing: 8) {
            ForEach(selectedArtists) { artist in
                HStack(spacing: 10) {
                    CachedAsyncImage(url: URL(string: artist.imageUrl ?? "")) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().aspectRatio(contentMode: .fill)
                        default:
                            Color.white.opacity(0.12)
                                .overlay(Image(systemName: "person.fill").foregroundColor(.white.opacity(0.55)))
                        }
                    }
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 7))

                    Text(artist.artistName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.86))
                        .lineLimit(1)

                    Spacer()

                    Button(action: { removeSelectedArtist(artist) }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(DebugMiniIconButtonStyle())
                }
                .padding(8)
                .background(Color.white.opacity(0.07))
                .cornerRadius(8)
            }
        }
    }

    private var syncStatusRow: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: syncStatusKind.iconName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(syncStatusKind.color)
                .frame(width: 18, height: 18)

            VStack(alignment: .leading, spacing: 3) {
                Text(syncStatusText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.86))

                if let syncStatusDetail, !syncStatusDetail.isEmpty {
                    Text(syncStatusDetail)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.56))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer()
        }
        .padding(10)
        .background(syncStatusKind.color.opacity(0.13))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(syncStatusKind.color.opacity(0.28), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private func artistRow(_ artist: ArtistCrate) -> some View {
        HStack(spacing: 12) {
            CachedAsyncImage(url: URL(string: artist.imageUrl ?? "")) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Color.white.opacity(0.12)
                        .overlay(Image(systemName: "person.fill").foregroundColor(.white.opacity(0.55)))
                }
            }
            .frame(width: 42, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text(artist.artistName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text([artist.provider, artist.providerArtistId ?? artist.artistSpotifyId, spotifyIdForTracks(from: artist)].compactMap { $0 }.joined(separator: " • "))
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer()

            if isArtistSelected(artist) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
            }
        }
        .padding(10)
        .background(isArtistSelected(artist) ? Color.white.opacity(0.12) : Color.white.opacity(0.06))
        .cornerRadius(12)
    }

    private func trackRow(_ track: TradeContentDiscographyTrack) -> some View {
        HStack(spacing: 12) {
            CachedAsyncImage(url: URL(string: track.imageUrl ?? "")) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Color.white.opacity(0.12)
                        .overlay(Image(systemName: "music.note").foregroundColor(.white.opacity(0.55)))
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title ?? "Unknown Track")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("\(track.artistName ?? "Unknown Artist") • \(normalizeRarity(track.rarity).uppercased()) • \(track.source.rawValue)")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.55))
                    .lineLimit(1)

                if offeredTrackIds.contains(track.id) || requestedTrackIds.contains(track.id) {
                    craftControl(for: track)
                }
            }

            Spacer()

            VStack(spacing: 6) {
                Button(action: { toggleOfferedTrack(track) }) {
                    Text("Offer")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(offeredTrackIds.contains(track.id) ? .white : .white.opacity(0.68))
                        .frame(width: 58, height: 26)
                        .background(offeredTrackIds.contains(track.id) ? Color(red: 76/255, green: 175/255, blue: 80/255).opacity(0.55) : Color.white.opacity(0.08))
                        .cornerRadius(8)
                }

                Button(action: { toggleRequestedTrack(track) }) {
                    Text("Want")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(requestedTrackIds.contains(track.id) ? .white : .white.opacity(0.68))
                        .frame(width: 58, height: 26)
                        .background(requestedTrackIds.contains(track.id) ? Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.58) : Color.white.opacity(0.08))
                        .cornerRadius(8)
                }
            }
        }
        .padding(10)
        .background((offeredTrackIds.contains(track.id) || requestedTrackIds.contains(track.id)) ? Color.white.opacity(0.12) : Color.white.opacity(0.06))
        .cornerRadius(12)
    }

    private func craftControl(for track: TradeContentDiscographyTrack) -> some View {
        HStack(spacing: 8) {
            Text("Craft")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.72))
                .lineLimit(1)

            TextField("1", text: Binding(
                get: { String(craftNumber(for: track)) },
                set: { setCraftNumber(for: track, text: $0) }
            ))
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.white)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .frame(width: 54, height: 24)
            .background(Color.white.opacity(0.10))
            .cornerRadius(7)

            Button(action: { adjustCraftNumber(for: track, delta: -1) }) {
                Image(systemName: "minus")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(DebugMiniIconButtonStyle())

            Button(action: { adjustCraftNumber(for: track, delta: 1) }) {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(DebugMiniIconButtonStyle())
        }
        .padding(.top, 3)
    }

    private func emptyState(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.white.opacity(0.55))
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
            Text(message)
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.55))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    private func loadCurrentUserProfile() async {
        do {
            let user = try await SupabaseManager.client.auth.session.user
            let userId = user.id.uuidString
            let profile = try? await ProfileService.shared.fetchUserProfile(userId: userId)

            await MainActor.run {
                currentUserId = userId
                if let profile {
                    username = profile.username ?? username
                    fullName = profile.fullName ?? profile.username ?? fullName
                    avatarUrl = profile.avatarUrl ?? avatarUrl
                }
            }
        } catch {
            await MainActor.run {
                loadError = error.localizedDescription
            }
        }
    }

    private func searchArtists() async {
        let query = artistSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2 else { return }

        await MainActor.run {
            isSearchingArtists = true
            loadError = nil
        }

        do {
            let results = try await ArtistSearchService.shared.searchArtists(query: query)
            await MainActor.run {
                artistResults = results
                isSearchingArtists = false
            }
        } catch {
            await MainActor.run {
                artistResults = []
                loadError = error.localizedDescription
                isSearchingArtists = false
            }
        }
    }

    private func loadFeaturedOfferPresetIfNeeded() async {
        guard !didLoadFeaturedOfferPreset else { return }

        await MainActor.run {
            didLoadFeaturedOfferPreset = true
            isLoadingTracks = true
            loadError = nil
            syncStatusText = "Loading preset offer"
            syncStatusDetail = "Fetching Olivia Rodrigo and Taylor Swift drops from the backend."
            syncStatusKind = .loading
        }

        do {
            let offeredTrack = try await fetchSpecificSpotifyTrack(
                artistName: TradeContentFeaturedOffer.olivia.artistName,
                artistSpotifyId: TradeContentFeaturedOffer.olivia.artistSpotifyId,
                trackId: TradeContentFeaturedOffer.oliviaTheCureTrackId
            )

            var requestedTrack = try await fetchSpecificSpotifyTrack(
                artistName: TradeContentFeaturedOffer.taylor.artistName,
                artistSpotifyId: TradeContentFeaturedOffer.taylor.artistSpotifyId,
                trackId: TradeContentFeaturedOffer.taylorIKnewItTrackId
            )

            if requestedTrack == nil {
                try await CrateService.shared.syncDiscography(
                    artistName: TradeContentFeaturedOffer.taylor.artistName,
                    artistSpotifyId: TradeContentFeaturedOffer.taylor.artistSpotifyId,
                    artistDeezerId: nil,
                    forceRefresh: true
                )
                requestedTrack = try await fetchSpecificSpotifyTrack(
                    artistName: TradeContentFeaturedOffer.taylor.artistName,
                    artistSpotifyId: TradeContentFeaturedOffer.taylor.artistSpotifyId,
                    trackId: TradeContentFeaturedOffer.taylorIKnewItTrackId
                )
            }

            guard let offeredTrack, let requestedTrack else {
                throw TradeContentFeaturedOfferError.missingTrack
            }

            await MainActor.run {
                selectedArtists = [TradeContentFeaturedOffer.olivia, TradeContentFeaturedOffer.taylor]
                tracks = [offeredTrack, requestedTrack]
                seedCraftNumbers(for: tracks)
                craftNumbers[offeredTrack.id] = 7
                craftNumbers[requestedTrack.id] = 4
                offeredTrackIds = [offeredTrack.id]
                requestedTrackIds = [requestedTrack.id]
                wantsDescription = "need that new taylor drop so bad... the cure for i knew it, i knew you?"
                username = "brie"
                fullName = "Brie"
                createdMinutesAgo = 3
                trackSearchText = ""
                isLoadingTracks = false
                syncStatusText = "Preset offer ready"
                syncStatusDetail = "Offering Olivia Rodrigo - the cure for Taylor Swift - I Knew It, I Knew You."
                syncStatusKind = .ready
                seed += 1
            }
        } catch {
            await MainActor.run {
                isLoadingTracks = false
                loadError = error.localizedDescription
                syncStatusText = "Preset offer failed"
                syncStatusDetail = error.localizedDescription
                syncStatusKind = .failed
            }
        }
    }

    private func fetchSpecificSpotifyTrack(
        artistName: String,
        artistSpotifyId: String,
        trackId: String
    ) async throws -> TradeContentDiscographyTrack? {
        struct SpotifyTrackRow: Codable {
            let trackId: String
            let title: String?
            let albumTitle: String?
            let coverUrl: String?
            let rarity: String?
            let rarityScore: Double?
            let backgroundColor: String?
            let borderColor: String?

            enum CodingKeys: String, CodingKey {
                case trackId = "track_id"
                case title
                case albumTitle = "album_title"
                case coverUrl = "cover_url"
                case rarity
                case rarityScore = "rarity_score"
                case backgroundColor = "background_color"
                case borderColor = "border_color"
            }
        }

        let rows: [SpotifyTrackRow] = try await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("track_id, title, album_title, cover_url, rarity, rarity_score, background_color, border_color")
            .eq("artist_spotify_id", value: artistSpotifyId)
            .eq("track_id", value: trackId)
            .limit(1)
            .execute()
            .value

        return rows.first.map { row in
            TradeContentDiscographyTrack(
                source: .spotifyArtistTracks,
                trackId: row.trackId,
                title: row.title,
                artistName: artistName,
                albumTitle: row.albumTitle,
                imageUrl: row.coverUrl,
                rarity: row.rarity ?? rarity(fromScore: row.rarityScore),
                backgroundColor: row.backgroundColor,
                borderColor: row.borderColor,
                artistId: artistSpotifyId
            )
        }
    }

    private func isArtistSelected(_ artist: ArtistCrate) -> Bool {
        selectedArtists.contains { $0.id == artist.id }
    }

    private func toggleArtistSelection(_ artist: ArtistCrate) async {
        if isArtistSelected(artist) {
            await MainActor.run {
                removeSelectedArtist(artist)
            }
            return
        }

        await MainActor.run {
            selectedArtists.append(artist)
            loadError = nil
            syncStatusText = "Checking discography"
            syncStatusDetail = "Loading cached songs for \(artist.artistName)."
            syncStatusKind = .loading
        }

        await loadTracks(for: artist, replaceExistingArtistTracks: false)
    }

    private func removeSelectedArtist(_ artist: ArtistCrate) {
        selectedArtists.removeAll { $0.id == artist.id }
        guard let spotifyId = spotifyIdForTracks(from: artist) else {
            return
        }

        tracks.removeAll { $0.artistId == spotifyId }
        cleanSelectionsAgainstLoadedTracks()
        if selectedArtists.isEmpty {
            syncStatusText = "Select artists"
            syncStatusDetail = nil
            syncStatusKind = .idle
        } else {
            syncStatusText = "Discographies ready"
            syncStatusDetail = "Loaded \(tracks.count) cached songs from \(selectedArtists.count) artists."
            syncStatusKind = tracks.isEmpty ? .empty : .ready
        }
        seed += 1
    }

    private func reloadSelectedArtistTracks() async {
        guard !selectedArtists.isEmpty else { return }
        await MainActor.run {
            tracks = []
            loadError = nil
            isLoadingTracks = true
            syncStatusText = "Refreshing songs"
            syncStatusDetail = "Fetching cached rows for \(selectedArtists.count) selected artists."
            syncStatusKind = .loading
        }

        for artist in selectedArtists {
            await loadTracks(for: artist, replaceExistingArtistTracks: false, showLoadingState: false)
        }

        await MainActor.run {
            isLoadingTracks = false
            applyAggregateSyncStatus()
        }
    }

    private func syncSelectedArtists() async {
        guard !selectedArtists.isEmpty else { return }

        await MainActor.run {
            isLoadingTracks = true
            isSyncingDiscography = true
            loadError = nil
            syncStatusText = "Starting sync"
            syncStatusDetail = "Requesting backend refreshes for \(selectedArtists.count) selected artists."
            syncStatusKind = .syncing
        }

        do {
            for artist in selectedArtists {
                try await CrateService.shared.syncDiscography(
                    artistName: artist.artistName,
                    artistSpotifyId: spotifyIdForTracks(from: artist),
                    artistDeezerId: artist.provider == "deezer" ? artist.providerArtistId : nil,
                    forceRefresh: false
                )
                await pollDiscographySync(for: artist)
            }

            await MainActor.run {
                isLoadingTracks = false
                isSyncingDiscography = false
                applyAggregateSyncStatus()
            }
        } catch {
            await MainActor.run {
                loadError = error.localizedDescription
                syncStatusText = "Sync failed"
                syncStatusDetail = error.localizedDescription
                syncStatusKind = .failed
                isLoadingTracks = false
                isSyncingDiscography = false
            }
        }
    }

    private func loadTracks(
        for artist: ArtistCrate,
        replaceExistingArtistTracks: Bool = true,
        showLoadingState: Bool = true
    ) async {
        if showLoadingState {
            await MainActor.run {
                isLoadingTracks = true
                loadError = nil
                syncStatusText = "Loading songs"
                syncStatusDetail = "Fetching cached Spotify rows for \(artist.artistName)."
                syncStatusKind = .loading
            }
        }

        do {
            let backendStatus = await fetchBackendSyncStatus(for: artist)
            let loaded = try await fetchSpotifyTracks(for: artist)

            await MainActor.run {
                mergeTracks(loaded, for: artist, replaceExistingArtistTracks: replaceExistingArtistTracks)
                seedCraftNumbers(for: loaded)
                seedOfferSelectionIfNeeded()
                if showLoadingState {
                    isLoadingTracks = false
                }
                isSyncingDiscography = false
                applySyncStatus(backendStatus: backendStatus, trackCount: loaded.count, artistName: artist.artistName)
                seed += 1
            }
        } catch {
            await MainActor.run {
                loadError = error.localizedDescription
                syncStatusText = "Could not load sync status"
                syncStatusDetail = error.localizedDescription
                syncStatusKind = .failed
                if showLoadingState {
                    isLoadingTracks = false
                }
                isSyncingDiscography = false
            }
        }
    }

    private func pollDiscographySync(for artist: ArtistCrate) async {
        for attempt in 1...6 {
            let backendStatus = await fetchBackendSyncStatus(for: artist)
            let loaded = (try? await fetchSpotifyTracks(for: artist)) ?? []

            await MainActor.run {
                mergeTracks(loaded, for: artist, replaceExistingArtistTracks: true)
                seedCraftNumbers(for: loaded)
                seedOfferSelectionIfNeeded()
                applySyncStatus(backendStatus: backendStatus, trackCount: loaded.count, artistName: artist.artistName)
                syncStatusDetail = loaded.isEmpty
                    ? "Waiting for backend rows. Poll \(attempt) of 6."
                    : "Loaded \(loaded.count) cached songs for \(artist.artistName)."
                isLoadingTracks = loaded.isEmpty
                seed += 1
            }

            let normalizedStatus = backendStatus?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !loaded.isEmpty || normalizedStatus == "completed" || normalizedStatus == "failed" {
                break
            }

            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }

        await MainActor.run {
            isLoadingTracks = false
            isSyncingDiscography = false
            if tracks.isEmpty && syncStatusKind != .failed {
                syncStatusText = "Sync still preparing"
                syncStatusDetail = "No cached songs are available yet. Refresh again in a moment."
                syncStatusKind = .syncing
            }
        }
    }

    private func fetchBackendSyncStatus(for artist: ArtistCrate) async -> String? {
        struct SpotifyArtistStatusRow: Codable {
            let syncStatus: String?

            enum CodingKeys: String, CodingKey {
                case syncStatus = "sync_status"
            }
        }

        guard let spotifyId = spotifyIdForTracks(from: artist) else {
            return nil
        }

        let row: SpotifyArtistStatusRow? = try? await SupabaseManager.client
            .from("spotify_artists")
            .select("sync_status")
            .eq("spotify_id", value: spotifyId)
            .single()
            .execute()
            .value

        return row?.syncStatus
    }

    private func applySyncStatus(backendStatus: String?, trackCount: Int, artistName: String) {
        let normalizedStatus = backendStatus?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if trackCount > 0 {
            syncStatusText = "Discography ready"
            syncStatusDetail = "Loaded \(trackCount) cached Spotify songs for \(artistName). Total pool: \(tracks.count)."
            syncStatusKind = .ready
            return
        }

        switch normalizedStatus {
        case "syncing", "queued", "pending", "processing":
            syncStatusText = "Discography syncing"
            syncStatusDetail = "\(artistName) backend status: \(normalizedStatus ?? "syncing")."
            syncStatusKind = .syncing
        case "failed", "error":
            syncStatusText = "Discography sync failed"
            syncStatusDetail = "\(artistName) backend status: \(normalizedStatus ?? "failed")."
            syncStatusKind = .failed
        case .some(let status):
            syncStatusText = "No cached songs yet"
            syncStatusDetail = "\(artistName) backend status: \(status). Use Sync or Refresh."
            syncStatusKind = .empty
        case nil:
            syncStatusText = "No sync status"
            syncStatusDetail = "\(artistName) has no Spotify sync row yet. Try Sync."
            syncStatusKind = .empty
        }
    }

    private func spotifyIdForTracks(from artist: ArtistCrate) -> String? {
        func clean(_ value: String?) -> String? {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty || trimmed.hasPrefix("deezer_") ? nil : trimmed
        }

        if let canonicalId = clean(artist.canonicalArtistId) {
            return canonicalId
        }

        guard artist.provider != "deezer" else {
            return nil
        }

        return clean(artist.artistSpotifyId)
    }

    private func fetchSpotifyTracks(for artist: ArtistCrate) async throws -> [TradeContentDiscographyTrack] {
        struct SpotifyTrackRow: Codable {
            let trackId: String
            let title: String?
            let albumTitle: String?
            let coverUrl: String?
            let releaseDate: String?
            let rarity: String?
            let rarityScore: Double?
            let backgroundColor: String?
            let borderColor: String?

            enum CodingKeys: String, CodingKey {
                case trackId = "track_id"
                case title
                case albumTitle = "album_title"
                case coverUrl = "cover_url"
                case releaseDate = "release_date"
                case rarity
                case rarityScore = "rarity_score"
                case backgroundColor = "background_color"
                case borderColor = "border_color"
            }
        }

        guard let spotifyId = spotifyIdForTracks(from: artist) else { return [] }

        let rows: [SpotifyTrackRow] = try await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("track_id, title, album_title, cover_url, release_date, rarity, rarity_score, background_color, border_color")
            .eq("artist_spotify_id", value: spotifyId)
            .order("release_date", ascending: true)
            .order("rarity_score", ascending: false)
            .execute()
            .value

        return rows.map { row in
            TradeContentDiscographyTrack(
                source: .spotifyArtistTracks,
                trackId: row.trackId,
                title: row.title,
                artistName: artist.artistName,
                albumTitle: row.albumTitle,
                imageUrl: row.coverUrl,
                rarity: row.rarity ?? rarity(fromScore: row.rarityScore),
                backgroundColor: row.backgroundColor,
                borderColor: row.borderColor,
                artistId: spotifyId
            )
        }
    }

    private func seedOfferSelection(from loadedTracks: [TradeContentDiscographyTrack]) {
        offeredTrackIds = Set(loadedTracks.prefix(1).map(\.id))
        requestedTrackIds = Set(loadedTracks.dropFirst().prefix(1).map(\.id))
    }

    private func seedOfferSelectionIfNeeded() {
        guard offeredTrackIds.isEmpty && requestedTrackIds.isEmpty else { return }
        seedOfferSelection(from: tracks)
    }

    private func mergeTracks(
        _ loadedTracks: [TradeContentDiscographyTrack],
        for artist: ArtistCrate,
        replaceExistingArtistTracks: Bool
    ) {
        guard let spotifyId = spotifyIdForTracks(from: artist) else {
            return
        }

        if replaceExistingArtistTracks {
            tracks.removeAll { $0.artistId == spotifyId }
        }

        let existingIds = Set(tracks.map(\.id))
        tracks.append(contentsOf: loadedTracks.filter { !existingIds.contains($0.id) })
        tracks.sort {
            ($0.artistName ?? "") == ($1.artistName ?? "")
                ? ($0.title ?? "") < ($1.title ?? "")
                : ($0.artistName ?? "") < ($1.artistName ?? "")
        }
        cleanSelectionsAgainstLoadedTracks()
    }

    private func cleanSelectionsAgainstLoadedTracks() {
        let loadedIds = Set(tracks.map(\.id))
        offeredTrackIds = offeredTrackIds.intersection(loadedIds)
        requestedTrackIds = requestedTrackIds.intersection(loadedIds)
    }

    private func applyAggregateSyncStatus() {
        if tracks.isEmpty {
            syncStatusText = "No cached songs yet"
            syncStatusDetail = "Selected \(selectedArtists.count) artist\(selectedArtists.count == 1 ? "" : "s"). Use Sync or try Refresh."
            syncStatusKind = .empty
        } else {
            syncStatusText = "Discographies ready"
            syncStatusDetail = "Loaded \(tracks.count) cached songs from \(selectedArtists.count) selected artist\(selectedArtists.count == 1 ? "" : "s")."
            syncStatusKind = .ready
        }
    }

    private func seedCraftNumbers(for loadedTracks: [TradeContentDiscographyTrack]) {
        for track in loadedTracks where craftNumbers[track.id] == nil {
            craftNumbers[track.id] = track.defaultCraftNumber
        }
    }

    private func craftNumber(for track: TradeContentDiscographyTrack) -> Int {
        craftNumbers[track.id] ?? track.defaultCraftNumber
    }

    private func adjustCraftNumber(for track: TradeContentDiscographyTrack, delta: Int) {
        let next = min(max(craftNumber(for: track) + delta, 1), 9_999)
        craftNumbers[track.id] = next
        seed += 1
    }

    private func setCraftNumber(for track: TradeContentDiscographyTrack, text: String) {
        let digits = text.filter(\.isNumber)
        guard let value = Int(digits) else {
            craftNumbers[track.id] = 1
            seed += 1
            return
        }

        craftNumbers[track.id] = min(max(value, 1), 9_999)
        seed += 1
    }

    private func toggleOfferedTrack(_ track: TradeContentDiscographyTrack) {
        if offeredTrackIds.contains(track.id) {
            offeredTrackIds.remove(track.id)
        } else {
            guard offeredTrackIds.count < 4 else { return }
            offeredTrackIds.insert(track.id)
            requestedTrackIds.remove(track.id)
        }
        seed += 1
    }

    private func toggleRequestedTrack(_ track: TradeContentDiscographyTrack) {
        if requestedTrackIds.contains(track.id) {
            requestedTrackIds.remove(track.id)
        } else {
            guard requestedTrackIds.count < 4 else { return }
            requestedTrackIds.insert(track.id)
            offeredTrackIds.remove(track.id)
        }
        seed += 1
    }

    private func randomizeSelectedTracks() {
        guard !tracks.isEmpty else { return }
        let shuffled = tracks.shuffled()
        let offeredCount = min(Int.random(in: 1...4), shuffled.count)
        offeredTrackIds = Set(shuffled.prefix(offeredCount).map(\.id))

        let remaining = shuffled.filter { !offeredTrackIds.contains($0.id) }
        let requestedCount = min(Int.random(in: 1...4), remaining.count)
        requestedTrackIds = Set(remaining.prefix(requestedCount).map(\.id))
        seed += 1
    }

    private func clearSelectedTracks() {
        offeredTrackIds = []
        requestedTrackIds = []
        seed += 1
    }

    private func resetTrade() {
        wantsDescription = "Looking for rare pop drops, clean album art, or anything with a strong collector story."
        createdMinutesAgo = 12
        trackSearchText = ""
        seedOfferSelection(from: tracks)
        seed += 1
    }

    private func randomizeTrade() {
        wantsDescription = TradeContentDebugData.tradeCopy.randomElement() ?? wantsDescription
        createdMinutesAgo = Int.random(in: 1...180)
        randomizeSelectedTracks()
    }

    private func copyTradeJSON() {
        let payload = TradeContentDebugExportPayload(
            username: username,
            fullName: fullName,
            avatarUrl: avatarUrl,
            wantsDescription: wantsDescription,
            createdMinutesAgo: createdMinutesAgo,
            artists: selectedArtists.map(TradeContentExportArtist.init),
            offeredTracks: offeredTracks.map { TradeContentExportTrack(track: $0, craftNumber: craftNumber(for: $0)) },
            requestedTracks: requestedTracks.map { TradeContentExportTrack(track: $0, craftNumber: craftNumber(for: $0)) }
        )

        guard let data = try? JSONEncoder.debugPretty.encode(payload),
              let json = String(data: data, encoding: .utf8) else {
            return
        }

        UIPasteboard.general.string = json
        withAnimation(.easeOut(duration: 0.18)) {
            showCopiedToast = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeIn(duration: 0.18)) {
                showCopiedToast = false
            }
        }
    }

    private func rarity(fromScore score: Double?) -> String {
        guard let score else { return "common" }
        if score <= 10 { return "legendary" }
        if score <= 25 { return "epic" }
        if score <= 50 { return "rare" }
        return "common"
    }

}

private enum TradeContentTrackSource: String, Codable {
    case spotifyArtistTracks = "spotify_artist_tracks"
}

private enum TradeContentSyncStatusKind {
    case idle
    case loading
    case syncing
    case ready
    case empty
    case failed

    var iconName: String {
        switch self {
        case .idle:
            return "circle"
        case .loading:
            return "arrow.clockwise"
        case .syncing:
            return "arrow.triangle.2.circlepath"
        case .ready:
            return "checkmark.circle.fill"
        case .empty:
            return "tray"
        case .failed:
            return "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .idle:
            return .white.opacity(0.42)
        case .loading:
            return Color(red: 127/255, green: 108/255, blue: 255/255)
        case .syncing:
            return Color(red: 255/255, green: 193/255, blue: 7/255)
        case .ready:
            return Color(red: 76/255, green: 217/255, blue: 100/255)
        case .empty:
            return Color(red: 160/255, green: 160/255, blue: 160/255)
        case .failed:
            return Color(red: 255/255, green: 88/255, blue: 88/255)
        }
    }
}

private struct TradeContentDiscographyTrack: Codable, Identifiable, Hashable {
    let source: TradeContentTrackSource
    let trackId: String
    let title: String?
    let artistName: String?
    let albumTitle: String?
    let imageUrl: String?
    let rarity: String?
    let backgroundColor: String?
    let borderColor: String?
    let artistId: String

    var id: String {
        "\(source.rawValue):\(trackId)"
    }

    var previewDropId: Int {
        stablePositiveId(from: id)
    }

    var defaultCraftNumber: Int {
        (previewDropId % 500) + 1
    }

    private var palette: AlbumArtPalettes? {
        if backgroundColor != nil || borderColor != nil {
            return AlbumArtPalettes(backgroundColor: backgroundColor, borderColor: borderColor)
        }
        return nil
    }

    func dropDetails(userId: String?, craftNumber: Int) -> DropDetails {
        DropDetails(
            id: previewDropId,
            userId: userId,
            trackName: title,
            artistName: artistName,
            imageUrl: imageUrl,
            rarityTier: rarity,
            mintNumber: previewDropId,
            craftNumber: craftNumber,
            albumArtPalettes: palette
        )
    }

    private func stablePositiveId(from string: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in string.utf8 {
            hash ^= UInt32(byte)
            hash &*= 16_777_619
        }
        return Int(hash & 0x7fff_ffff)
    }
}

private struct TradeContentDebugExportPayload: Codable {
    let username: String
    let fullName: String
    let avatarUrl: String
    let wantsDescription: String
    let createdMinutesAgo: Int
    let artists: [TradeContentExportArtist]
    let offeredTracks: [TradeContentExportTrack]
    let requestedTracks: [TradeContentExportTrack]
}

private struct TradeContentExportTrack: Codable {
    let track: TradeContentDiscographyTrack
    let craftNumber: Int
}

private struct TradeContentExportArtist: Codable {
    let id: Int
    let artistName: String
    let artistSpotifyId: String
    let provider: String?
    let providerArtistId: String?
    let imageUrl: String?

    init(_ artist: ArtistCrate) {
        id = artist.id
        artistName = artist.artistName
        artistSpotifyId = artist.canonicalArtistId ?? artist.artistSpotifyId
        provider = artist.provider
        providerArtistId = artist.providerArtistId
        imageUrl = artist.imageUrl
    }
}

private enum TradeContentDebugData {
    static let tradeCopy = [
        "I can send these for the cards below. Open to swapping if the cover art lines up.",
        "Would this work for you? I can add coins if the craft numbers are close.",
        "Sending this offer for your rarer drops. Happy to adjust the requested side.",
        "Trying to finish this artist board. These are the drops I can move right now."
    ]
}

private enum TradeContentFeaturedOffer {
    static let olivia = ArtistCrate(
        id: 1_000_001,
        artistName: "Olivia Rodrigo",
        artistSpotifyId: "1McMsnEElThX1knmY4oliG",
        provider: "spotify",
        providerArtistId: "1McMsnEElThX1knmY4oliG",
        canonicalArtistId: "1McMsnEElThX1knmY4oliG",
        mappingStatus: "mapped",
        price: 0,
        dropCount: 0,
        imageUrl: nil
    )

    static let taylor = ArtistCrate(
        id: 1_000_002,
        artistName: "Taylor Swift",
        artistSpotifyId: "06HL4z0CvFAxyc27GXpf02",
        provider: "spotify",
        providerArtistId: "06HL4z0CvFAxyc27GXpf02",
        canonicalArtistId: "06HL4z0CvFAxyc27GXpf02",
        mappingStatus: "mapped",
        price: 0,
        dropCount: 0,
        imageUrl: nil
    )

    static let oliviaTheCureTrackId = "55pBIZO1cqoldeqpp5WR7H"
    static let taylorIKnewItTrackId = "1jN9NsOkcQz2WWOj3kT1FC"
}

private enum TradeContentFeaturedOfferError: LocalizedError {
    case missingTrack

    var errorDescription: String? {
        switch self {
        case .missingTrack:
            return "Could not find both featured offer tracks in spotify_artist_tracks after refresh."
        }
    }
}

private struct FixedTradeOfferCard: View {
    let offer: TradeOffer

    var body: some View {
        let screenHeight = UIScreen.main.bounds.height
        let isCompact = screenHeight < 760
        let cardWidth = min((UIScreen.main.bounds.width - 48) / 2, isCompact ? 132 : 150)

        VStack(alignment: .leading, spacing: isCompact ? 8 : 10) {
            HStack(spacing: 9) {
                CachedAsyncImage(url: URL(string: offer.profiles.avatarUrl ?? "")) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    default:
                        Color.white.opacity(0.12)
                            .overlay(Image(systemName: "person.fill").foregroundColor(.white.opacity(0.55)))
                    }
                }
                .frame(width: isCompact ? 34 : 38, height: isCompact ? 34 : 38)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.profiles.username ?? offer.profiles.fullName ?? "unknown")
                        .font(.monumentExtended(size: isCompact ? 12 : 14))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(fixedOfferTimeAgo(from: offer.createdAt))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.58))
                }

                Spacer()
            }

            if let description = offer.wantsDescription, !description.isEmpty {
                Text(description)
                    .font(.system(size: isCompact ? 12 : 13, weight: .medium))
                    .foregroundColor(.white)
                    .lineSpacing(2)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            fixedOfferSection(
                title: "they're offering",
                items: Array(offer.offeredItems.prefix(4)),
                cardWidth: cardWidth
            )

            HStack {
                Spacer()
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: isCompact ? 15 : 17, weight: .semibold))
                    .foregroundColor(.white.opacity(0.78))
                Spacer()
            }
            .padding(.vertical, isCompact ? 0 : 1)

            fixedOfferSection(
                title: "for your",
                items: Array(offer.requestedItems.prefix(4)),
                cardWidth: cardWidth
            )
        }
        .padding(isCompact ? 10 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.055))
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private func fixedOfferSection(title: String, items: [TradeOfferItem], cardWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.monumentExtended(size: 10))
                .foregroundColor(.white.opacity(0.54))
                .textCase(.uppercase)
                .tracking(0.8)

            HStack(alignment: .top, spacing: 8) {
                ForEach(items) { item in
                    if let drop = item.drop {
                        CardView(
                            card: fixedOfferUserCard(from: drop),
                            cardWidth: cardWidth,
                            cardHeight: cardWidth * 1.5,
                            onPress: {},
                            enableScrollAnimation: false,
                            staticBackgroundColor: drop.albumArtPalettes?.backgroundColor
                        )
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func fixedOfferTimeAgo(from isoDate: String) -> String {
        guard let date = ISO8601DateFormatter().date(from: isoDate) else {
            return "just now"
        }

        let minutes = max(Int(Date().timeIntervalSince(date) / 60), 0)
        if minutes < 1 { return "just now" }
        if minutes < 60 { return "\(minutes)m ago" }
        return "\(minutes / 60)h ago"
    }

    private func fixedOfferUserCard(from drop: DropDetails) -> UserCard {
        UserCard(
            id: drop.id,
            imageUrl: drop.imageUrl ?? "",
            trackName: drop.trackName ?? "Unknown Track",
            artistName: drop.artistName ?? "Unknown Artist",
            rarityTier: drop.rarityTier ?? "common",
            craftNumber: drop.craftNumber ?? drop.id,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: drop.albumArtPalettes,
            droppedAt: nil
        )
    }
}

private struct TradeOfferScreenshotPreview: View {
    let offer: TradeOffer
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            GeometryReader { geometry in
                let horizontalPadding: CGFloat = 20
                let availableWidth = geometry.size.width - (horizontalPadding * 2)
                let cardWidth = min((availableWidth - 24) / 4, geometry.size.height < 720 ? 68 : 78)

                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        Button(action: onDismiss) {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 34, height: 34)
                                .background(Color.white.opacity(0.14))
                                .clipShape(Circle())
                        }
                    }
                    .padding(.horizontal, horizontalPadding)
                    .padding(.top, 8)

                    Spacer(minLength: 8)

                    VStack(alignment: .leading, spacing: geometry.size.height < 720 ? 10 : 14) {
                        screenshotHeader

                        if let description = offer.wantsDescription, !description.isEmpty {
                            Text(description)
                                .font(.system(size: geometry.size.height < 720 ? 13 : 15, weight: .medium))
                                .foregroundColor(.white)
                                .lineLimit(3)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        screenshotSection(
                            title: "they're offering",
                            items: Array(offer.offeredItems.prefix(4)),
                            cardWidth: cardWidth,
                            accent: Color(red: 76/255, green: 175/255, blue: 80/255)
                        )

                        HStack {
                            Spacer()
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.white.opacity(0.78))
                            Spacer()
                        }
                        .padding(.vertical, geometry.size.height < 720 ? 0 : 3)

                        screenshotSection(
                            title: "for your",
                            items: Array(offer.requestedItems.prefix(4)),
                            cardWidth: cardWidth,
                            accent: Color(red: 127/255, green: 108/255, blue: 255/255)
                        )
                    }
                    .padding(16)
                    .frame(width: availableWidth)
                    .background(Color.white.opacity(0.055))
                    .cornerRadius(18)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(Color.white.opacity(0.10), lineWidth: 1)
                    )

                    Spacer(minLength: 18)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
    }

    private var screenshotHeader: some View {
        HStack(spacing: 11) {
            CachedAsyncImage(url: URL(string: offer.profiles.avatarUrl ?? "")) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Color.white.opacity(0.12)
                        .overlay(Image(systemName: "person.fill").foregroundColor(.white.opacity(0.55)))
                }
            }
            .frame(width: 42, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 9))

            VStack(alignment: .leading, spacing: 3) {
                Text(offer.profiles.username ?? offer.profiles.fullName ?? "unknown")
                    .font(.monumentExtended(size: 15))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(screenshotTimeAgo(from: offer.createdAt))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.58))
            }

            Spacer()
        }
    }

    private func screenshotSection(title: String, items: [TradeOfferItem], cardWidth: CGFloat, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.monumentExtended(size: 10))
                .foregroundColor(.white.opacity(0.54))
                .textCase(.uppercase)
                .tracking(0.8)

            HStack(alignment: .top, spacing: 8) {
                ForEach(items) { item in
                    if let drop = item.drop {
                        ScreenshotDropTile(drop: drop, width: cardWidth, accent: accent)
                    }
                }

                if items.isEmpty {
                    Text("No drops selected")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))
                        .frame(height: cardWidth * 1.35)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func screenshotTimeAgo(from isoDate: String) -> String {
        guard let date = ISO8601DateFormatter().date(from: isoDate) else {
            return "just now"
        }

        let minutes = max(Int(Date().timeIntervalSince(date) / 60), 0)
        if minutes < 1 { return "just now" }
        if minutes < 60 { return "\(minutes)m ago" }
        return "\(minutes / 60)h ago"
    }
}

private struct ScreenshotDropTile: View {
    let drop: DropDetails
    let width: CGFloat
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            CachedAsyncImage(url: URL(string: drop.imageUrl ?? "")) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Color.white.opacity(0.10)
                        .overlay(Image(systemName: "music.note").foregroundColor(.white.opacity(0.45)))
                }
            }
            .frame(width: width, height: width)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Text(drop.trackName ?? "Unknown")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)

            Text("#\(drop.craftNumber ?? drop.id)")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(accent)
                .lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
        .padding(6)
        .background((Color(hex: drop.albumArtPalettes?.backgroundColor ?? "") ?? Color.white.opacity(0.08)).opacity(0.78))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(accent.opacity(0.45), lineWidth: 1)
        )
    }
}

private struct DebugPanel<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color.white.opacity(0.58))
                .textCase(.uppercase)
                .tracking(0.6)

            content
        }
        .padding(14)
        .background(Color(red: 18/255, green: 18/255, blue: 20/255))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

private struct DebugTextField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.72))
            TextField(title, text: $text)
                .font(.system(size: 15))
                .foregroundColor(.white)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Color.white.opacity(0.08))
                .cornerRadius(8)
        }
    }
}

private struct DebugTextEditor: View {
    let title: String
    @Binding var text: String
    let height: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.72))
            TextEditor(text: $text)
                .font(.system(size: 15))
                .foregroundColor(.white)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: height)
                .background(Color.white.opacity(0.08))
                .cornerRadius(8)
        }
    }
}

private struct DebugActionButtonStyle: ButtonStyle {
    var isDestructive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white)
            .padding(.vertical, 12)
            .padding(.horizontal, 12)
            .background(
                isDestructive
                ? Color(red: 255/255, green: 88/255, blue: 88/255).opacity(configuration.isPressed ? 0.34 : 0.24)
                : Color(red: 127/255, green: 108/255, blue: 255/255).opacity(configuration.isPressed ? 0.38 : 0.28)
            )
            .cornerRadius(8)
    }
}

private struct DebugIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .background(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(configuration.isPressed ? 0.38 : 0.28))
            .cornerRadius(8)
    }
}

private struct DebugCompactButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(configuration.isPressed ? 0.38 : 0.28))
            .cornerRadius(8)
    }
}

private struct DebugMiniIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .background(Color.white.opacity(configuration.isPressed ? 0.18 : 0.10))
            .cornerRadius(7)
    }
}

private extension JSONEncoder {
    static var debugPretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

#Preview {
    TradeContentDebugView()
}
