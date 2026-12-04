import SwiftUI
import Supabase
import AVFoundation

struct CardDetailsView: View {
    let cardId: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hideTabBar) private var hideTabBar

    @State private var cardData: CardData?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var audioPlayer: AVPlayer? // Audio player for background preview playback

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
                VStack {
                    Spacer()

                    CardView(
                        card: UserCard(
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
                            droppedAt: nil,
                            stamps: cardData.stamps
                        ),
                        cardWidth: min(UIScreen.main.bounds.width * 0.75, 300),
                        cardHeight: min(UIScreen.main.bounds.width * 0.75 * 1.6, 480),
                        onPress: {}
                    )

                    if let stamps = cardData.stamps {
                        CardStampDetails(stamps: stamps)
                            .padding(.top, 18)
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
                    )
                """)
                .eq("id", value: cardId)
                .eq("user_id", value: user.id)
                .single()
                .execute()
                .value

            let stamps = CardStamps(sourceData: response.sourceData).nonEmpty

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
                    stamps: stamps
                )
                self.isLoading = false
            }

            // Start playing preview when card data is loaded and has track ID. A variant card (a
            // live or acoustic recording) plays that recording instead of the studio track.
            if let trackId = stamps?.variantTrackId ?? response.spotifyTrackId {
                await loadAndPlayPreview(trackId: trackId)
            }
        } catch {
            await MainActor.run {
                errorMessage = "Card not found"
                isLoading = false
            }
        }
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
    let stamps: CardStamps?
}

#Preview {
    NavigationView {
        CardDetailsView(cardId: 1)
    }
}
