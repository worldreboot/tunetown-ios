import SwiftUI

struct SocialTradeCard: View {
    let listing: TradeListingBundle
    let onPress: () -> Void
    let onTradePress: (() -> Void)?
    let onUserPress: (() -> Void)?
    let onRemoveFromMarket: (() -> Void)?
    let isLiked: Bool
    let likesCount: Int
    let commentsCount: Int
    let isVisible: Bool
    let currentUserId: String?
    
    @State private var showDropdown = false
    
    private var isOwnListing: Bool {
        guard let currentUserId = currentUserId else { return false }
        return listing.listerUserId == currentUserId
    }
    
    private var offeredDrops: [DropDetails] {
        listing.tradeListingItems
            .compactMap { $0.drop }
    }
    
    private var dropsToShow: [DropDetails] {
        Array(offeredDrops.prefix(4))
    }
    
    private var cardSize: CGFloat {
        (UIScreen.main.bounds.width - 60) / 2
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // User Header
            HStack {
                Button(action: {
                    onUserPress?()
                }) {
                    HStack(spacing: 12) {
                        AsyncImage(url: URL(string: listing.profiles?.avatarUrl ?? "https://via.placeholder.com/40")) { phase in
                            switch phase {
                            case .empty:
                                ProgressView()
                                    .frame(width: 40, height: 40)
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
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(listing.profiles?.username ?? listing.profiles?.fullName ?? "unknown")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                            
                            if let createdAt = listing.createdAt {
                                Text(getTimeAgo(createdAt))
                                    .font(.system(size: 12))
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
                
                Spacer()
                
                if isOwnListing {
                    Button(action: {
                        showDropdown.toggle()
                    }) {
                        Image(systemName: "ellipsis")
                            .foregroundColor(.white)
                            .font(.system(size: 20))
                    }
                }
            }
            
            // Trade Description
            if let wantsDescription = listing.wantsDescription, !wantsDescription.isEmpty {
                Text(wantsDescription)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.8))
                    .lineLimit(3)
            }
            
            // Cards Grid
            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ], spacing: 8) {
                ForEach(dropsToShow) { drop in
                    let colors = getCardColorsFromPalettes(drop.albumArtPalettes)
                    let bgColor = colors.backgroundColor ?? "#1a1a1a"
                    let borderColor = colors.borderColor ?? "#333"
                    
                    CardView(
                        card: UserCard(
                            id: drop.id,
                            imageUrl: drop.imageUrl ?? "",
                            trackName: drop.trackName ?? "Unknown Track",
                            artistName: drop.artistName ?? "Unknown Artist",
                            rarityTier: normalizeRarity(drop.rarityTier),
                            craftNumber: drop.craftNumber ?? drop.id,
                            paletteAlbumSpotifyId: nil,
                            albumArtPalettes: drop.albumArtPalettes,
                            droppedAt: nil
                        ),
                        cardWidth: cardSize,
                        cardHeight: cardSize * 1.5,
                        onPress: onPress
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(hex: bgColor) ?? Color(red: 26/255, green: 26/255, blue: 30/255))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .stroke(Color(hex: borderColor) ?? Color.gray, lineWidth: 2)
                            )
                    )
                }
            }
            
            // Trade Button - Only show if not user's own listing
            if !isOwnListing, let onTradePress = onTradePress {
                Button(action: onTradePress) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 18))
                        Text("Make Offer")
                            .font(.custom("MonumentExtended-Regular", size: 14))
                            .fontWeight(.bold)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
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
                    .cornerRadius(22)
                }
            }
        }
        .padding(20)
        .background(Color(white: 0.1))
        .cornerRadius(20)
        .overlay(
            Group {
                if showDropdown {
                    VStack(alignment: .trailing, spacing: 0) {
                        Button(action: {
                            onRemoveFromMarket?()
                            showDropdown = false
                        }) {
                            HStack {
                                Image(systemName: "trash")
                                Text("Remove from Market")
                            }
                            .font(.system(size: 14))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color(white: 0.2))
                        }
                    }
                    .background(Color(white: 0.15))
                    .cornerRadius(12)
                    .offset(x: -20, y: 40)
                }
            },
            alignment: .topTrailing
        )
    }
}

#Preview {
    SocialTradeCard(
        listing: TradeListingBundle(
            id: "1",
            listerUserId: "user1",
            wantsDescription: "Looking for rare tracks",
            createdAt: Date().ISO8601Format(),
            isActive: true,
            updatedAt: nil,
            profiles: ProfileStub(username: "testuser", avatarUrl: nil, fullName: "Test User"),
            tradeListingItems: []
        ),
        onPress: {},
        onTradePress: nil,
        onUserPress: nil,
        onRemoveFromMarket: nil,
        isLiked: false,
        likesCount: 0,
        commentsCount: 0,
        isVisible: true,
        currentUserId: nil
    )
    .padding()
    .background(Color.black)
}

