import SwiftUI

struct CreateTradeModal: View {
    @Binding var isPresented: Bool
    @Binding var composeText: String
    @Binding var selectedInventory: [SelectedTradeCard]
    let currentProfile: ProfileStub?
    let onPublish: () async -> Void
    @Binding var isPublishing: Bool
    let onOpenInventorySelector: () -> Void
    let maxTradeItems: Int
    
    private let selectedCardWidth = (UIScreen.main.bounds.width - 82) / 2 - 4
    private let selectedCardHeight: CGFloat
    
    init(
        isPresented: Binding<Bool>,
        composeText: Binding<String>,
        selectedInventory: Binding<[SelectedTradeCard]>,
        currentProfile: ProfileStub?,
        onPublish: @escaping () async -> Void,
        isPublishing: Binding<Bool>,
        onOpenInventorySelector: @escaping () -> Void,
        maxTradeItems: Int
    ) {
        self._isPresented = isPresented
        self._composeText = composeText
        self._selectedInventory = selectedInventory
        self.currentProfile = currentProfile
        self.onPublish = onPublish
        self._isPublishing = isPublishing
        self.onOpenInventorySelector = onOpenInventorySelector
        self.maxTradeItems = maxTradeItems
        self.selectedCardHeight = selectedCardWidth * 1.5
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 16) {
                        // User Header
                        HStack(spacing: 16) {
                            AsyncImage(url: URL(string: currentProfile?.avatarUrl ?? "https://via.placeholder.com/48")) { phase in
                                switch phase {
                                case .empty:
                                    ProgressView()
                                case .success(let image):
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                case .failure:
                                    Image(systemName: "person.circle.fill")
                                        .foregroundColor(.gray)
                                @unknown default:
                                    EmptyView()
                                }
                            }
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            
                            Text(currentProfile?.username ?? currentProfile?.fullName ?? "orb_explorer_809")
                                .font(.monumentExtended(size: 16))
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        
                        // Selected Items Grid
                        VStack(alignment: .leading, spacing: 12) {
                            LazyVGrid(columns: [
                                GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)
                            ], spacing: 8) {
                                ForEach(selectedInventory) { item in
                                    selectedCardView(item: item)
                                }
                                
                                if selectedInventory.count < maxTradeItems {
                                    addCardPlaceholder
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        
                        // Description Input
                        VStack(alignment: .leading, spacing: 8) {
                            ZStack(alignment: .topLeading) {
                                TextEditor(text: $composeText)
                                    .font(.system(size: 16))
                                    .foregroundColor(.white)
                                    .frame(minHeight: 180)
                                    .padding(16)
                                    .background(Color.white.opacity(0.05))
                                    .cornerRadius(12)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.white.opacity(0.05), lineWidth: 1)
                                    )
                                
                                if composeText.isEmpty {
                                    Text("what are you looking for?")
                                        .font(.system(size: 16))
                                        .foregroundColor(.gray)
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 24)
                                        .allowsHitTesting(false)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    .padding(.bottom, 40)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            isPresented = false
                        }
                    }) {
                        Image(systemName: "xmark")
                            .foregroundColor(.white)
                            .font(.system(size: 22))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .transaction { $0.animation = nil }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            Task {
                                await onPublish()
                            }
                        }
                    }) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [
                                            Color(red: 1.0, green: 0.43, blue: 0.78),
                                            Color(red: 127/255, green: 108/255, blue: 255/255),
                                            Color(red: 79/255, green: 70/255, blue: 229/255)
                                        ]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(height: 36)
                            
                            Text(isPublishing ? "Posting…" : "Post Trade")
                                .font(.monumentExtended(size: 12))
                                .foregroundColor(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                    .disabled(isPublishing || selectedInventory.isEmpty)
                    .opacity((isPublishing || selectedInventory.isEmpty) ? 0.3 : 1.0)
                    .animation(nil, value: isPublishing)
                    .animation(nil, value: selectedInventory.isEmpty)
                    .transaction { $0.animation = nil }
                }
            }
        }
    }
    
    private func selectedCardView(item: SelectedTradeCard) -> some View {
        ZStack(alignment: .topLeading) {
            let colors = getCardColorsFromPalettes(item.albumArtPalettes)
            let bgColor = colors.backgroundColor ?? "#1A1B2E"
            let borderColor = colors.borderColor ?? "#7F6CFF"
            
            CardView(
                card: UserCard(
                    id: item.id,
                    imageUrl: item.imageUrl ?? "",
                    trackName: item.title,
                    artistName: item.artist,
                    rarityTier: item.rarity,
                    craftNumber: item.craftNumber,
                    paletteAlbumSpotifyId: nil,
                    albumArtPalettes: item.albumArtPalettes,
                    droppedAt: nil
                ),
                cardWidth: selectedCardWidth,
                cardHeight: selectedCardHeight,
                onPress: {}
            )
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(hex: bgColor) ?? Color(red: 26/255, green: 27/255, blue: 46/255))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(hex: borderColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255), lineWidth: 2)
                    )
            )
            
            // Remove button
            Button(action: {
                selectedInventory.removeAll { $0.id == item.id && $0.type == item.type }
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .frame(width: 24, height: 24)
                    .background(Color.black.opacity(0.7))
                    .clipShape(Circle())
            }
            .padding(8)
        }
    }
    
    private var addCardPlaceholder: some View {
        Button(action: onOpenInventorySelector) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(style: StrokeStyle(lineWidth: 4, dash: [8]))
                    .foregroundColor(.white.opacity(0.3))
                    .frame(width: selectedCardWidth, height: selectedCardHeight)
                
                VStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.white)
                    Text("add song")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .textCase(.uppercase)
                        .tracking(1)
                }
            }
        }
    }
}

#Preview {
    CreateTradeModal(
        isPresented: .constant(true),
        composeText: .constant(""),
        selectedInventory: .constant([]),
        currentProfile: ProfileStub(username: "testuser", avatarUrl: nil, fullName: "Test User"),
        onPublish: {},
        isPublishing: .constant(false),
        onOpenInventorySelector: {},
        maxTradeItems: 4
    )
}

