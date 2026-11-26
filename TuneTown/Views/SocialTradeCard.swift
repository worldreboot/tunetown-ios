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
    @State private var reportTarget: ModerationTarget?
    @State private var blockTarget: ModerationTarget?
    
    private var moderationTarget: ModerationTarget {
        ModerationTarget(
            contentType: .tradeListing,
            contentId: listing.id,
            userId: listing.listerUserId,
            username: listing.profiles?.username
        )
    }
    
    private var isOwnListing: Bool {
        guard let currentUserId = currentUserId, !currentUserId.isEmpty else { return false }
        // Normalize both IDs by trimming whitespace and converting to lowercase for comparison
        let normalizedListerId = listing.listerUserId.trimmingCharacters(in: .whitespaces).lowercased()
        let normalizedCurrentId = currentUserId.trimmingCharacters(in: .whitespaces).lowercased()
        return normalizedListerId == normalizedCurrentId
    }
    
    private var offeredDrops: [DropDetails] {
        listing.tradeListingItems
            .compactMap { $0.drop }
    }
    
    private var dropsToShow: [DropDetails] {
        Array(offeredDrops.prefix(4))
    }
    
    private var cardSize: CGFloat {
        // Account for:
        // - TradeView container padding: 20 * 2 = 40
        // - SocialTradeCard padding: 12 * 2 = 24 (Reduced from 20)
        // - Grid spacing between cards: 12 (Reduced from 16)
        // Total deduction: 76
        // This ensures cards have enough space and don't overlap
        let screenWidth = UIScreen.main.bounds.width
        let availableWidth = screenWidth - 76
        return availableWidth / 2
    }

    private func userCard(from drop: DropDetails) -> UserCard {
        UserCard(
            id: drop.id,
            imageUrl: drop.imageUrl ?? "",
            trackName: drop.trackName ?? "Unknown Track",
            artistName: drop.artistName ?? "Unknown Artist",
            rarityTier: normalizeRarity(drop.rarityTier),
            craftNumber: drop.craftNumber ?? drop.id,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: drop.albumArtPalettes,
            droppedAt: nil
        )
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // User Header
            HStack {
                Button(action: {
                    onUserPress?()
                }) {
                    HStack(spacing: 12) {
                        CachedAsyncImage(url: URL(string: listing.profiles?.avatarUrl ?? "https://via.placeholder.com/40")) { phase in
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
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(listing.profiles?.username ?? listing.profiles?.fullName ?? "unknown")
                                .font(.monumentExtended(size: 14))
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
                
                // Always show 3-dots button for own listings
                if isOwnListing {
                    Button(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            showDropdown.toggle()
                        }
                    }) {
                        ZStack {
                            Circle()
                                .fill(showDropdown ? Color.white.opacity(0.25) : Color.white.opacity(0.15))
                                .frame(width: 36, height: 36)
                            
                            Image(systemName: "ellipsis")
                                .foregroundColor(.white)
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                } else if let currentUserId, !currentUserId.isEmpty {
                    // Other players' listings: report or block (guideline 1.2)
                    Menu {
                        Button(role: .destructive) {
                            reportTarget = moderationTarget
                        } label: {
                            Label("Report listing", systemImage: "flag")
                        }
                        Button(role: .destructive) {
                            blockTarget = moderationTarget
                        } label: {
                            Label("Block \(moderationTarget.displayName)", systemImage: "nosign")
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.15))
                                .frame(width: 36, height: 36)
                            
                            Image(systemName: "ellipsis")
                                .foregroundColor(.white)
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        )
                    }
                    .accessibilityLabel("More options")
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
                GridItem(.flexible(), spacing: 12),
                GridItem(.flexible(), spacing: 12)
            ], spacing: 12) {
                ForEach(dropsToShow) { drop in
                    CardView(
                        card: userCard(from: drop),
                        cardWidth: cardSize,
                        cardHeight: cardSize * 1.6,
                        onPress: onPress,
                        enableScrollAnimation: true
                    )
                    .id("\(drop.id)-\(cardSize)") // Stable ID to prevent layout animations
                }
            }
            
            // Trade Button - Only show if not user's own listing
            // Show button if: currentUserId is nil/empty OR listing doesn't belong to current user
            if let onTradePress = onTradePress, !isOwnListing {
                Button(action: onTradePress) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 18))
                        Text("Make Offer")
                            .font(.monumentExtended(size: 14))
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
        .padding(12)
        .overlay(
            Group {
                if showDropdown {
                    ZStack(alignment: .topTrailing) {
                        // Background tap to dismiss
                        Color.black.opacity(0.01)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation {
                                    showDropdown = false
                                }
                            }
                        
                        // Dropdown menu
                        VStack(alignment: .leading, spacing: 0) {
                            Button(action: {
                                onRemoveFromMarket?()
                                withAnimation {
                                    showDropdown = false
                                }
                            }) {
                                HStack(spacing: 10) {
                                    Image(systemName: "trash")
                                        .font(.system(size: 14))
                                    Text("Remove from Market")
                                        .font(.system(size: 14))
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        .background(Color(white: 0.2))
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.1), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.4), radius: 12, x: 0, y: 4)
                        .frame(width: 200)
                        .offset(x: -8, y: 48)
                    }
                }
            },
            alignment: .topTrailing
        )
        .zIndex(showDropdown ? 1000 : 1)
        .animation(.none, value: listing)
        .moderationActions(report: $reportTarget, block: $blockTarget)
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
