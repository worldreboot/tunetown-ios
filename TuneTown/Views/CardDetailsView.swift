import SwiftUI
import Supabase

struct CardDetailsView: View {
    let cardId: Int
    @Environment(\.dismiss) private var dismiss
    
    @State private var cardData: CardData?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var isFocusModalVisible = false
    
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
                ScrollView {
                    VStack(spacing: 24) {
                        // Card Preview
                        Button(action: {
                            isFocusModalVisible = true
                        }) {
                            CardView(
                                card: UserCard(
                                    id: cardData.id,
                                    imageUrl: cardData.imageUrl,
                                    trackName: cardData.trackName,
                                    artistName: cardData.artistName,
                                    rarityTier: cardData.rarityTier,
                                    craftNumber: cardData.craftNumber,
                                    paletteAlbumSpotifyId: cardData.paletteAlbumSpotifyId,
                                    albumArtPalettes: cardData.albumArtPalettes,
                                    droppedAt: nil
                                ),
                                cardWidth: min(UIScreen.main.bounds.width * 0.75, 300),
                                cardHeight: min(UIScreen.main.bounds.width * 0.75 * 1.5, 450),
                                onPress: {}
                            )
                        }
                        .padding(.top, 60)
                        
                        // Rhythm Game Section
                        VStack(spacing: 12) {
                            Text("Earn Rhythm Coins")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(.white)
                            
                            Text("Tap along to this track's beat map to score bonus currency.")
                                .font(.system(size: 13))
                                .foregroundColor(Color(red: 183/255, green: 184/255, blue: 216/255))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                            
                            Button(action: {
                                // TODO: Navigate to rhythm game
                            }) {
                                VStack(spacing: 6) {
                                    Text("Play Rhythm Game")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(.white)
                                    
                                    Text(cardData.spotifyTrackId != nil ? "Use this drop in the new game mode." : "Beat data is syncing for this drop.")
                                        .font(.system(size: 13))
                                        .foregroundColor(Color(red: 215/255, green: 216/255, blue: 255/255))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .padding(.horizontal, 20)
                                .background(
                                    cardData.spotifyTrackId != nil ?
                                    Color(red: 57/255, green: 66/255, blue: 255/255) :
                                    Color(red: 57/255, green: 66/255, blue: 255/255).opacity(0.5)
                                )
                                .cornerRadius(20)
                                .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 5)
                            }
                            .disabled(cardData.spotifyTrackId == nil)
                            .padding(.horizontal, 24)
                            .padding(.top, 18)
                        }
                        .padding(.bottom, 32)
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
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
        .overlay(
            // Back button overlay (positioned absolutely)
            VStack {
                HStack {
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "arrow.back")
                            .foregroundColor(.white)
                            .font(.system(size: 24))
                            .frame(width: 44, height: 44)
                            .background(Color(red: 34/255, green: 36/255, blue: 58/255).opacity(0.85))
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 2)
                    }
                    .padding(.leading, 18)
                    .padding(.top, 38)
                    
                    Spacer()
                }
                Spacer()
            }
            .allowsHitTesting(true)
        )
        .sheet(isPresented: $isFocusModalVisible) {
            FocusModalView(cardData: cardData!)
        }
        .onAppear {
            Task {
                await fetchCardData()
            }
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
                let sourceData: [String: AnyCodable]?
                let paletteAlbumSpotifyId: String?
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
                    case sourceData = "source_data"
                    case paletteAlbumSpotifyId = "palette_album_spotify_id"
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
                    sourceData = try container.decodeIfPresent([String: AnyCodable].self, forKey: .sourceData)
                    paletteAlbumSpotifyId = try container.decodeIfPresent(String.self, forKey: .paletteAlbumSpotifyId)
                    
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
                    source_data,
                    palette_album_spotify_id,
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
            
            let palettes: AlbumArtPalettes?
            if let palettesArray = response.albumArtPalettes, !palettesArray.isEmpty {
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
                    paletteAlbumSpotifyId: response.paletteAlbumSpotifyId,
                    albumArtPalettes: palettes
                )
                self.isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = "Card not found"
                isLoading = false
            }
        }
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
    let paletteAlbumSpotifyId: String?
    let albumArtPalettes: AlbumArtPalettes?
}

private struct FocusModalView: View {
    let cardData: CardData
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture {
                    dismiss()
                }
            
            VStack {
                Spacer()
                
                CardView(
                    card: UserCard(
                        id: cardData.id,
                        imageUrl: cardData.imageUrl,
                        trackName: cardData.trackName,
                        artistName: cardData.artistName,
                        rarityTier: cardData.rarityTier,
                        craftNumber: cardData.craftNumber,
                        paletteAlbumSpotifyId: cardData.paletteAlbumSpotifyId,
                        albumArtPalettes: cardData.albumArtPalettes,
                        droppedAt: nil
                    ),
                    cardWidth: UIScreen.main.bounds.width * 0.85,
                    cardHeight: UIScreen.main.bounds.width * 0.85 * 1.5,
                    onPress: {}
                )
                
                Spacer()
            }
        }
        .presentationBackground(.clear)
    }
}

#Preview {
    NavigationView {
        CardDetailsView(cardId: 1)
    }
}

