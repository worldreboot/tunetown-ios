import SwiftUI
import Supabase
import AVFoundation

struct CardDetailsView: View {
    let cardId: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hideTabBar) private var hideTabBar

    @State private var cardData: CardData?
    @State private var isLoading = true
    @State private var isGeneratingDesign = false
    @State private var errorMessage: String?
    @State private var audioPlayer: AVPlayer? // Audio player for background preview playback
    @State private var showJewelCase = false // Prototype: show the drop as a 3D jewel case

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
            } else if let errorMessage = errorMessage {
                VStack(spacing: 16) {
                    Text(errorMessage)
                        .font(.system(size: 16))
                        .foregroundColor(.red)
                    Button("Go Back") {
                        dismiss()
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Color.gray.opacity(0.3))
                    .foregroundColor(.white)
                    .cornerRadius(8)
                }
            } else if let cardData = cardData {
                // Expanded card view - centered on screen
                let card = UserCard(
                    id: cardData.id,
                    imageUrl: cardData.imageUrl,
                    trackName: cardData.trackName,
                    artistName: cardData.artistName,
                    albumName: cardData.albumName,
                    rarityTier: cardData.rarityTier,
                    craftNumber: cardData.craftNumber,
                    spotifyPopularity: cardData.spotifyPopularity,
                    spotifyTrackId: cardData.spotifyTrackId,
                    artistSpotifyId: cardData.artistSpotifyId,
                    paletteAlbumSpotifyId: cardData.paletteAlbumSpotifyId,
                    albumArtPalettes: cardData.albumArtPalettes,
                    generatedCardDesign: cardData.generatedCardDesign,
                    albumCardTemplate: cardData.albumCardTemplate,
                    droppedAt: nil
                )
                VStack {
                    Spacer()

                    if showJewelCase {
                        JewelCaseView(card: card)
                            .frame(height: min(UIScreen.main.bounds.width * 1.05, 460))
                            .padding(.horizontal, 8)
                        Text(card.trackName)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 24)
                        Text(card.artistName)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white.opacity(0.6))
                            .lineLimit(1)
                            .padding(.horizontal, 24)
                    } else {
                        CardView(
                            card: card,
                            cardWidth: min(UIScreen.main.bounds.width * 0.75, 300),
                            cardHeight: min(UIScreen.main.bounds.width * 0.75 * 1.6, 480),
                            onPress: {}
                        )
                    }

                    if isGeneratingDesign {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                            .padding(.top, 12)
                    }

                    Spacer()
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true) // Hide default back button
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: {
                    dismiss()
                }) {
                    Image(systemName: "arrow.left")
                        .foregroundColor(.white)
                        .font(.system(size: 20))
                }
            }
            // Prototype toggle between the card and the 3D jewel case.
            ToolbarItem(placement: .navigationBarTrailing) {
                if cardData != nil {
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            showJewelCase.toggle()
                        }
                    }) {
                        Image(systemName: showJewelCase ? "rectangle.portrait" : "opticaldisc")
                            .foregroundColor(.white)
                            .font(.system(size: 20))
                    }
                }
            }
        }
        .onAppear {
            // Hide tab bar when this view appears
            hideTabBar?(true)
            Task {
                await fetchCardData()
            }
        }
        .onDisappear {
            // Show tab bar when this view disappears
            hideTabBar?(false)
            // Stop audio playback when leaving
            stopAudio()
        }
    }

    private func fetchCardData() async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }

        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else {
                await MainActor.run {
                    errorMessage = "User not authenticated"
                    isLoading = false
                }
                return
            }

            struct CardResponse: Codable {
                let id: Int
                let imageUrl: String
                let trackName: String
                let artistName: String
                let albumName: String?
                let rarityTier: String
                let craftNumber: Int?
                let spotifyPopularity: Int?
                let spotifyTrackId: String?
                let artistSpotifyId: String?
                let sourceData: [String: AnyCodable]?
                let paletteAlbumSpotifyId: String?
                let backgroundColor: String?
                let borderColor: String?
                let albumArtPalettes: [AlbumArtPalettes]?
                let generatedCardDesigns: [GeneratedCardDesign]?

                enum CodingKeys: String, CodingKey {
                    case id
                    case imageUrl = "image_url"
                    case trackName = "track_name"
                    case artistName = "artist_name"
                    case albumName = "album_name"
                    case rarityTier = "rarity_tier"
                    case craftNumber = "craft_number"
                    case spotifyPopularity = "spotify_popularity"
                    case spotifyTrackId = "spotify_track_id"
                    case artistSpotifyId = "artist_spotify_id"
                    case sourceData = "source_data"
                    case paletteAlbumSpotifyId = "palette_album_spotify_id"
                    case backgroundColor = "background_color"
                    case borderColor = "border_color"
                    case albumArtPalettes = "album_art_palettes"
                    case generatedCardDesigns = "generated_card_designs"
                }

                init(from decoder: Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)

                    id = try container.decode(Int.self, forKey: .id)
                    imageUrl = try container.decode(String.self, forKey: .imageUrl)
                    trackName = try container.decode(String.self, forKey: .trackName)
                    artistName = try container.decode(String.self, forKey: .artistName)
                    albumName = try container.decodeIfPresent(String.self, forKey: .albumName)
                    rarityTier = try container.decode(String.self, forKey: .rarityTier)
                    craftNumber = try container.decodeIfPresent(Int.self, forKey: .craftNumber)
                    spotifyPopularity = try container.decodeIfPresent(Int.self, forKey: .spotifyPopularity)
                    spotifyTrackId = try container.decodeIfPresent(String.self, forKey: .spotifyTrackId)
                    artistSpotifyId = try container.decodeIfPresent(String.self, forKey: .artistSpotifyId)
                    sourceData = try container.decodeIfPresent([String: AnyCodable].self, forKey: .sourceData)
                    paletteAlbumSpotifyId = try container.decodeIfPresent(String.self, forKey: .paletteAlbumSpotifyId)
                    backgroundColor = try container.decodeIfPresent(String.self, forKey: .backgroundColor)
                    borderColor = try container.decodeIfPresent(String.self, forKey: .borderColor)
                    generatedCardDesigns = try container.decodeIfPresent([GeneratedCardDesign].self, forKey: .generatedCardDesigns)

                    // Handle album_art_palettes which can be an array, a single object, or null
                    if container.contains(.albumArtPalettes) {
                        if let palettesArray = try? container.decode([AlbumArtPalettes].self, forKey: .albumArtPalettes) {
                            // It's an array
                            albumArtPalettes = palettesArray
                        } else if let singlePalette = try? container.decode(AlbumArtPalettes.self, forKey: .albumArtPalettes) {
                            // It's a single object - wrap it in an array
                            albumArtPalettes = [singlePalette]
                        } else {
                            // It's null or couldn't decode
                            albumArtPalettes = nil
                        }
                    } else {
                        albumArtPalettes = nil
                    }
                }
            }

            let response: CardResponse = try await SupabaseManager.client
                .from("user_drops")
                .select("""
                    id,
                    image_url,
                    track_name,
                    artist_name,
                    album_name,
                    rarity_tier,
                    craft_number,
                    spotify_popularity,
                    spotify_track_id,
                    artist_spotify_id,
                    source_data,
                    palette_album_spotify_id,
                    background_color,
                    border_color,
                    album_art_palettes (
                        background_color,
                        border_color
                    ),
                    generated_card_designs (
                        id,
                        user_drop_id,
                        user_id,
                        status,
                        generated_image_url,
                        storage_path,
                        template_id,
                        model,
                        prompt_version,
                        error_message,
                        created_at,
                        updated_at,
                        completed_at
                    )
                """)
                .eq("id", value: cardId)
                .eq("user_id", value: user.id)
                .single()
                .execute()
                .value

            // Prioritize direct columns, fallback to relation
            let palettes: AlbumArtPalettes?
            if let bgColor = response.backgroundColor, let borderCol = response.borderColor {
                // Use direct columns if available
                palettes = AlbumArtPalettes(
                    backgroundColor: bgColor,
                    borderColor: borderCol
                )
            } else if let palettesArray = response.albumArtPalettes, !palettesArray.isEmpty {
                // Fallback to relation
                palettes = palettesArray.first
            } else {
                palettes = nil
            }

            await MainActor.run {
                self.cardData = CardData(
                    id: response.id,
                    imageUrl: response.imageUrl,
                    trackName: response.trackName,
                    artistName: response.artistName,
                    albumName: response.albumName,
                    rarityTier: normalizeRarity(response.rarityTier),
                    craftNumber: response.craftNumber,
                    spotifyPopularity: response.spotifyPopularity,
                    spotifyTrackId: response.spotifyTrackId,
                    artistSpotifyId: response.artistSpotifyId,
                    paletteAlbumSpotifyId: response.paletteAlbumSpotifyId,
                    albumArtPalettes: palettes,
                    generatedCardDesign: response.generatedCardDesigns?.first(where: { $0.isCompleted }),
                    albumCardTemplate: nil
                )
                self.isLoading = false
            }

            if let albumKey = response.paletteAlbumSpotifyId,
               let albumTemplate = try? await GeneratedCardDesignService.shared.fetchCompletedAlbumTemplate(albumKey: albumKey) {
                await applyAlbumTemplate(albumTemplate, for: response.id)
            } else if response.paletteAlbumSpotifyId != nil {
                await generateAlbumTemplateIfNeeded(for: response.id)
            } else if response.generatedCardDesigns?.first(where: { $0.isCompleted }) == nil {
                await generateDesignIfNeeded(for: response.id)
            }

            // Start playing preview when card data is loaded and has track ID
            if let trackId = response.spotifyTrackId {
                await loadAndPlayPreview(trackId: trackId)
            }
        } catch {
            await MainActor.run {
                errorMessage = "Card not found"
                isLoading = false
            }
        }
    }

    private func generateDesignIfNeeded(for cardId: Int) async {
        await MainActor.run {
            isGeneratingDesign = true
        }
        defer {
            Task { @MainActor in
                isGeneratingDesign = false
            }
        }

        do {
            guard let design = try await GeneratedCardDesignService.shared.generateDesign(userDropId: cardId) else {
                return
            }

            if design.isCompleted {
                await applyGeneratedDesign(design, for: cardId)
                return
            }

            guard design.isProcessing else {
                print("Card design generation failed: \(design.errorMessage ?? "unknown error")")
                return
            }

            await pollGeneratedDesign(designId: design.id, for: cardId)
        } catch {
            print("Failed to generate card design: \(error)")
        }
    }

    private func generateAlbumTemplateIfNeeded(for cardId: Int) async {
        await MainActor.run {
            isGeneratingDesign = true
        }
        defer {
            Task { @MainActor in
                isGeneratingDesign = false
            }
        }

        do {
            guard let template = try await GeneratedCardDesignService.shared.generateAlbumTemplate(userDropId: cardId) else {
                return
            }

            if template.isCompleted {
                await applyAlbumTemplate(template, for: cardId)
                return
            }

            guard template.isProcessing else {
                print("Album card template generation failed: \(template.errorMessage ?? "unknown error")")
                return
            }

            await pollAlbumTemplate(templateId: template.id, for: cardId)
        } catch {
            print("Failed to generate album card template: \(error)")
        }
    }

    private func pollAlbumTemplate(templateId: String, for cardId: Int) async {
        let maxAttempts = 60
        let intervalNanoseconds: UInt64 = 3_000_000_000

        for _ in 0..<maxAttempts {
            do {
                try await Task.sleep(nanoseconds: intervalNanoseconds)
                guard let template = try await GeneratedCardDesignService.shared.fetchAlbumTemplate(id: templateId) else {
                    continue
                }

                if template.isCompleted {
                    await applyAlbumTemplate(template, for: cardId)
                    return
                }

                if !template.isProcessing {
                    print("Album card template generation failed: \(template.errorMessage ?? "unknown error")")
                    return
                }
            } catch is CancellationError {
                return
            } catch {
                print("Failed to poll album card template: \(error)")
            }
        }
    }

    private func pollGeneratedDesign(designId: String, for cardId: Int) async {
        let maxAttempts = 60
        let intervalNanoseconds: UInt64 = 3_000_000_000

        for _ in 0..<maxAttempts {
            do {
                try await Task.sleep(nanoseconds: intervalNanoseconds)
                guard let design = try await GeneratedCardDesignService.shared.fetchDesign(id: designId) else {
                    continue
                }

                if design.isCompleted {
                    await applyGeneratedDesign(design, for: cardId)
                    return
                }

                if !design.isProcessing {
                    print("Card design generation failed: \(design.errorMessage ?? "unknown error")")
                    return
                }
            } catch is CancellationError {
                return
            } catch {
                print("Failed to poll generated card design: \(error)")
            }
        }
    }

    @MainActor
    private func applyGeneratedDesign(_ design: GeneratedCardDesign, for cardId: Int) {
        guard let currentCardData = self.cardData, currentCardData.id == cardId else { return }
        self.cardData = CardData(
            id: currentCardData.id,
            imageUrl: currentCardData.imageUrl,
            trackName: currentCardData.trackName,
            artistName: currentCardData.artistName,
            albumName: currentCardData.albumName,
            rarityTier: currentCardData.rarityTier,
            craftNumber: currentCardData.craftNumber,
            spotifyPopularity: currentCardData.spotifyPopularity,
            spotifyTrackId: currentCardData.spotifyTrackId,
            artistSpotifyId: currentCardData.artistSpotifyId,
            paletteAlbumSpotifyId: currentCardData.paletteAlbumSpotifyId,
            albumArtPalettes: currentCardData.albumArtPalettes,
            generatedCardDesign: design,
            albumCardTemplate: currentCardData.albumCardTemplate
        )
    }

    @MainActor
    private func applyAlbumTemplate(_ template: AlbumCardTemplate, for cardId: Int) {
        guard let currentCardData = self.cardData, currentCardData.id == cardId else { return }
        self.cardData = CardData(
            id: currentCardData.id,
            imageUrl: currentCardData.imageUrl,
            trackName: currentCardData.trackName,
            artistName: currentCardData.artistName,
            albumName: currentCardData.albumName,
            rarityTier: currentCardData.rarityTier,
            craftNumber: currentCardData.craftNumber,
            spotifyPopularity: currentCardData.spotifyPopularity,
            spotifyTrackId: currentCardData.spotifyTrackId,
            artistSpotifyId: currentCardData.artistSpotifyId,
            paletteAlbumSpotifyId: currentCardData.paletteAlbumSpotifyId,
            albumArtPalettes: currentCardData.albumArtPalettes,
            generatedCardDesign: currentCardData.generatedCardDesign,
            albumCardTemplate: template
        )
    }

    // MARK: - Audio Playback
    private func loadAndPlayPreview(trackId: String) async {
        print("🎵 [CardDetailsView] Loading preview for trackId: \(trackId)")
        do {
            let previewUrl = try await RhythmGameService.shared.fetchDeezerPreviewUrl(trackId: trackId)
            await MainActor.run {
                if let url = URL(string: previewUrl) {
                    print("✅ [CardDetailsView] Preview URL loaded, setting up audio: \(previewUrl)")
                    setupAudio(url: url)
                    startAudio()
                } else {
                    print("❌ [CardDetailsView] Invalid preview URL format: \(previewUrl)")
                }
            }
        } catch {
            print("❌ [CardDetailsView] Failed to load preview URL: \(error)")
            // Don't show error to user - background audio is optional
        }
    }

    private func setupAudio(url: URL) {
        print("🎵 [CardDetailsView] Setting up audio playback from URL: \(url)")

        // Clean up previous player if any
        audioPlayer?.pause()
        audioPlayer = nil

        // Create new player
        let player = AVPlayer(url: url)
        player.volume = 1.0

        // Configure audio session for playback
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("❌ [CardDetailsView] Failed to configure audio session: \(error)")
        }

        audioPlayer = player
        print("✅ [CardDetailsView] Audio player created")
    }

    private func startAudio() {
        guard let player = audioPlayer else {
            print("⚠️ [CardDetailsView] Cannot start audio - player is nil")
            return
        }
        print("🎵 [CardDetailsView] Starting audio playback")
        player.seek(to: .zero) // Reset to beginning
        player.play()
    }

    private func stopAudio() {
        audioPlayer?.pause()
        audioPlayer = nil
        print("🛑 [CardDetailsView] Audio playback stopped")
    }
}

private struct CardData {
    let id: Int
    let imageUrl: String
    let trackName: String
    let artistName: String
    let albumName: String?
    let rarityTier: String
    let craftNumber: Int?
    let spotifyPopularity: Int?
    let spotifyTrackId: String?
    let artistSpotifyId: String?
    let paletteAlbumSpotifyId: String?
    let albumArtPalettes: AlbumArtPalettes?
    let generatedCardDesign: GeneratedCardDesign?
    let albumCardTemplate: AlbumCardTemplate?
}

#Preview {
    NavigationView {
        CardDetailsView(cardId: 1)
    }
}
