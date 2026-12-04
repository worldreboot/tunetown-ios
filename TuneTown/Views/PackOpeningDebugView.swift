import SwiftUI
import Supabase

struct PackOpeningDebugView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = CrateDetailsViewModel()
    @State private var searchQuery = ""
    @State private var searchResults: [ArtistCrate] = []
    @State private var currentArtist: DebugPackArtist?
    @State private var currentPackId = UUID()
    @State private var showPicker = true
    @State private var isSearching = false
    @State private var isPreparingPack = false
    @State private var statusMessage: String?
    @State private var searchTask: Task<Void, Never>?
    private let packSize = 10

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch viewModel.state {
            case .packReveal:
                CrateRevealView(
                    viewModel: viewModel,
                    crateImageUrl: currentArtist?.imageUrl,
                    crateArtistName: currentArtist?.name ?? "Test Crate",
                    onClose: { dismiss() }
                )
                .id(currentPackId)

            case .grid:
                GridView(viewModel: viewModel)

            case .spinning:
                ReelView(viewModel: viewModel)

            case .cardRing:
                CardRingPickerView(viewModel: viewModel, artistName: currentArtist?.name ?? "Test Pack")

            case .result:
                ResultView(
                    viewModel: viewModel,
                    onDismiss: { showPicker = true },
                    parentDismiss: { showPicker = true }
                )

            case .error(let message):
                ErrorView(message: message, onDismiss: { showPicker = true })

            case .loading:
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(.white)
                    Text(isPreparingPack ? "Preparing test pack..." : "Choose an artist")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.72))
                }
            }

            if showPicker {
                artistSearchPanel
            }
        }
        .onAppear {
            if currentArtist == nil {
                viewModel.state = .loading
                showPicker = true
            }
        }
        .onDisappear {
            searchTask?.cancel()
        }
    }

    private var artistSearchPanel: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Open Test Pack")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)

                    Spacer()

                    Button(action: { showPicker = false }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Circle())
                    }
                }

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.white.opacity(0.55))

                    TextField("Search Deezer artists...", text: $searchQuery)
                        .textInputAutocapitalization(.words)
                        .disableAutocorrection(true)
                        .foregroundColor(.white)
                        .onChange(of: searchQuery) { newValue in
                            scheduleSearch(newValue)
                        }

                    if isSearching {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    } else if !searchQuery.isEmpty {
                        Button(action: {
                            searchQuery = ""
                            searchResults = []
                            statusMessage = nil
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.white.opacity(0.5))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(Color.white.opacity(0.08))
                .cornerRadius(8)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                }

                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(searchResults) { crate in
                            Button(action: {
                                Task {
                                    await openPack(for: crate)
                                }
                            }) {
                                artistResultRow(crate)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .disabled(isPreparingPack)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 360)
            }
            .padding(16)
            .background(Color(red: 18/255, green: 18/255, blue: 20/255))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
            )
            .padding(.horizontal, 18)
        }
    }

    private func artistResultRow(_ crate: ArtistCrate) -> some View {
        HStack(spacing: 12) {
            CachedAsyncImage(url: URL(string: crate.imageUrl ?? "")) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                default:
                    Color.white.opacity(0.12)
                        .overlay(
                            Image(systemName: "music.note")
                                .foregroundColor(.white.opacity(0.55))
                        )
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text(crate.artistName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(resultSubtitle(for: crate))
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.52))
                    .lineLimit(1)
            }

            Spacer()

            if isPreparingPack && currentArtist?.id == crate.artistSpotifyId {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
            } else {
                Image(systemName: "shippingbox")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color(hex: "#7F6CFF") ?? .purple)
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.06))
        .cornerRadius(8)
    }

    private func resultSubtitle(for crate: ArtistCrate) -> String {
        let provider = (crate.provider ?? "deezer").capitalized
        if crate.dropCount > 0 {
            return "\(provider) - \(crate.dropCount) cached tracks"
        }
        return "\(provider) - tap to populate"
    }

    private func scheduleSearch(_ query: String) {
        searchTask?.cancel()
        statusMessage = nil

        guard query.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 else {
            searchResults = []
            isSearching = false
            return
        }

        searchTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            await searchArtists(query)
        }
    }

    @MainActor
    private func searchArtists(_ query: String) async {
        isSearching = true
        defer { isSearching = false }

        do {
            searchResults = try await ArtistSearchService.shared.searchArtists(query: query)
            if searchResults.isEmpty {
                statusMessage = "No artists found for \"\(query)\"."
            }
        } catch {
            searchResults = []
            statusMessage = "Search failed: \(error.localizedDescription)"
        }
    }

    @MainActor
    private func openPack(for crate: ArtistCrate) async {
        isPreparingPack = true
        statusMessage = "Populating \(crate.artistName) if needed..."
        currentArtist = DebugPackArtist(crate: crate)

        do {
            _ = try? await CrateService.shared.getOrCreateArtistCrate(
                artistSpotifyId: crate.artistSpotifyId,
                artistName: crate.artistName,
                price: crate.price,
                dropCount: max(crate.dropCount, packSize),
                artistImageUrl: crate.imageUrl
            )

            try? await CrateService.shared.syncDiscography(
                artistName: crate.artistName,
                artistSpotifyId: spotifyId(for: crate),
                artistDeezerId: deezerId(for: crate),
                forceRefresh: false
            )

            let tracks = try await DebugPackTrackStore.fetchTracks(for: crate)
            guard tracks.count >= packSize else {
                statusMessage = "Backend is still syncing \(crate.artistName). Need \(packSize) tracks; found \(tracks.count). Wait a moment and tap the artist again."
                isPreparingPack = false
                return
            }

            let drops = PackOpeningDebugData.makeDrops(
                artistName: crate.artistName,
                tracks: tracks.shuffled().prefix(packSize).map { $0 }
            )

            currentPackId = UUID()
            showPicker = false
            statusMessage = nil
            viewModel.loadDebugPack(
                artistName: crate.artistName,
                artistSpotifyId: spotifyId(for: crate),
                drops: drops
            )
        } catch {
            statusMessage = "Could not prepare pack: \(error.localizedDescription)"
        }

        isPreparingPack = false
    }

    private func spotifyId(for crate: ArtistCrate) -> String? {
        if crate.provider == "spotify" {
            return crate.providerArtistId ?? crate.artistSpotifyId
        }
        if crate.artistSpotifyId.hasPrefix("deezer_") || Int(crate.artistSpotifyId) != nil {
            return nil
        }
        return crate.artistSpotifyId
    }

    private func deezerId(for crate: ArtistCrate) -> String? {
        if crate.provider == "deezer" {
            return crate.providerArtistId ?? crate.artistSpotifyId.replacingOccurrences(of: "deezer_", with: "")
        }
        if crate.artistSpotifyId.hasPrefix("deezer_") || Int(crate.artistSpotifyId) != nil {
            return crate.artistSpotifyId.replacingOccurrences(of: "deezer_", with: "")
        }
        return nil
    }
}

private struct DebugPackArtist {
    let id: String
    let name: String
    let imageUrl: String?

    init(crate: ArtistCrate) {
        id = crate.artistSpotifyId
        name = crate.artistName
        imageUrl = crate.imageUrl
    }
}

private struct DebugPackTrack {
    let id: String
    let title: String
    let artistName: String
    let imageUrl: String?
    let rarity: String
    let backgroundColor: String?
    let borderColor: String?
}

private enum DebugPackTrackStore {
    private struct SpotifyTrack: Decodable {
        let trackId: String
        let title: String?
        let coverUrl: String?
        let rarity: String?
        let rarityScore: Double?
        let backgroundColor: String?
        let borderColor: String?

        enum CodingKeys: String, CodingKey {
            case trackId = "track_id"
            case title
            case coverUrl = "cover_url"
            case rarity
            case rarityScore = "rarity_score"
            case backgroundColor = "background_color"
            case borderColor = "border_color"
        }
    }

    static func fetchTracks(for crate: ArtistCrate) async throws -> [DebugPackTrack] {
        guard let spotifyId = try await resolvedSpotifyId(for: crate) else {
            return []
        }

        let tracks: [SpotifyTrack] = try await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("track_id, title, cover_url, rarity, rarity_score, background_color, border_color")
            .eq("artist_spotify_id", value: spotifyId)
            .order("rarity_score", ascending: false)
            .limit(24)
            .execute()
            .value

        return tracks.map { track in
            DebugPackTrack(
                id: track.trackId,
                title: track.title ?? "Unknown Track",
                artistName: crate.artistName,
                imageUrl: track.coverUrl,
                rarity: track.rarity ?? rarity(score: track.rarityScore),
                backgroundColor: track.backgroundColor,
                borderColor: track.borderColor
            )
        }
    }

    private struct MappingRow: Decodable {
        let spotifyArtistId: String?
        let mappingStatus: String?

        enum CodingKeys: String, CodingKey {
            case spotifyArtistId = "spotify_artist_id"
            case mappingStatus = "mapping_status"
        }
    }

    private static func resolvedSpotifyId(for crate: ArtistCrate) async throws -> String? {
        if let canonical = crate.canonicalArtistId, !canonical.isEmpty, !canonical.hasPrefix("deezer_") {
            return canonical
        }

        if crate.provider == "spotify" {
            return crate.providerArtistId ?? crate.artistSpotifyId
        }

        if crate.artistSpotifyId.hasPrefix("deezer_") || Int(crate.artistSpotifyId) != nil {
            guard let deezerId = deezerId(for: crate).flatMap(Int.init) else {
                return nil
            }

            let rows: [MappingRow] = try await SupabaseManager.client
                .from("deezer_spotify_artist_mapping")
                .select("spotify_artist_id, mapping_status")
                .eq("deezer_artist_id", value: deezerId)
                .limit(1)
                .execute()
                .value

            guard let mapping = rows.first,
                  mapping.mappingStatus == "mapped",
                  let spotifyId = mapping.spotifyArtistId,
                  !spotifyId.hasPrefix("deezer_") else {
                return nil
            }

            return spotifyId
        }

        return crate.artistSpotifyId
    }

    private static func deezerId(for crate: ArtistCrate) -> String? {
        if crate.provider == "deezer" {
            return crate.providerArtistId ?? crate.artistSpotifyId.replacingOccurrences(of: "deezer_", with: "")
        }
        if crate.artistSpotifyId.hasPrefix("deezer_") || Int(crate.artistSpotifyId) != nil {
            return crate.artistSpotifyId.replacingOccurrences(of: "deezer_", with: "")
        }
        return nil
    }

    private static func rarity(score: Double?) -> String {
        guard let score else { return "common" }
        if score <= 10 { return "legendary" }
        if score <= 25 { return "epic" }
        if score <= 50 { return "rare" }
        return "common"
    }

}

private enum PackOpeningDebugData {
    static func makeDrops(artistName: String, tracks: [DebugPackTrack]) -> [CrateDropUI] {
        let winnerIndex = Int.random(in: 0..<tracks.count)

        return tracks.enumerated().map { index, track in
            let isWinner = index == winnerIndex
            let rarity = normalizeRarity(track.rarity)

            return CrateDropUI(
                id: "\(track.id)-\(UUID().uuidString.prefix(6))",
                trackName: track.title,
                artistName: track.artistName.isEmpty ? artistName : track.artistName,
                imageUrl: track.imageUrl,
                rarityTier: rarity,
                backgroundColor: track.backgroundColor ?? backgroundColor(for: rarity),
                borderColor: track.borderColor ?? borderColor(for: rarity),
                isWinner: isWinner,
                craftNumber: isWinner ? Int.random(in: 1...88) : nil
            )
        }
    }

    private static func backgroundColor(for rarity: String) -> String {
        switch normalizeRarity(rarity) {
        case "legendary", "epic": return "#19110C"
        case "rare": return "#171326"
        case "uncommon": return "#102821"
        default: return "#242424"
        }
    }

    private static func borderColor(for rarity: String) -> String {
        switch normalizeRarity(rarity) {
        case "legendary", "epic": return "#FFD700"
        case "rare": return "#7F6CFF"
        case "uncommon": return "#1DB954"
        default: return "#A8A8A8"
        }
    }
}

#Preview {
    PackOpeningDebugView()
}
