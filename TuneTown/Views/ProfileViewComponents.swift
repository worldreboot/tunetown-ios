import SwiftUI
import Contacts
import Supabase
import MessageUI
import Combine

// MARK: - Profile Header

struct ProfileHeader: View {
    let targetUserId: String?
    let currentUserId: String?
    let isBlocked: Bool
    @Binding var showDropdown: Bool
    let onBack: () -> Void
    let onSettings: () -> Void
    let onBlockUser: (String) -> Void
    let onUnblockUser: (String) -> Void
    
    var body: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: targetUserId != nil && currentUserId != targetUserId ? "arrow.left" : "square.and.arrow.up")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
                    .frame(width: 60, height: 60)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(18)
            }
            
            Spacer()
            
            if targetUserId != nil && currentUserId != targetUserId {
                ZStack(alignment: .topTrailing) {
                    Button(action: {
                        withAnimation {
                            showDropdown.toggle()
                        }
                    }) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 28))
                            .foregroundColor(.white)
                            .frame(width: 60, height: 60)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(18)
                    }
                    
                    if showDropdown {
                        VStack(alignment: .trailing, spacing: 0) {
                            Button(action: {
                                if isBlocked {
                                    onUnblockUser(targetUserId!)
                                } else {
                                    onBlockUser(targetUserId!)
                                }
                            }) {
                                HStack {
                                    Image(systemName: isBlocked ? "checkmark.circle" : "ban")
                                        .foregroundColor(isBlocked ? .green : .red)
                                    Text(isBlocked ? "Unblock User" : "Block User")
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 12)
                            }
                        }
                        .background(Color(red: 1.0, green: 0, blue: 0)) // Debug color
                        .cornerRadius(12)
                        .padding(.top, 70)
                    }
                }
            } else {
                Button(action: onSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 28))
                        .foregroundColor(.white)
                        .frame(width: 60, height: 60)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(18)
                }
            }
        }
        .padding(.horizontal, 30)
        .padding(.top, 20)
        .padding(.bottom, 20)
    }
}

// MARK: - Profile Picture

struct ProfilePicture: View {
    let avatarUrl: String?
    let isBlocked: Bool
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let avatarUrl = avatarUrl, let url = URL(string: avatarUrl) {
                    CachedAsyncImage(url: url) { phase in
                        switch phase {
                        case .empty:
                            ProgressView()
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        case .failure:
                            DefaultAvatar()
                        @unknown default:
                            DefaultAvatar()
                        }
                    }
                } else {
                    DefaultAvatar()
                }
            }
            .frame(width: 120, height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color(white: 0.3), lineWidth: 2)
            )
            
            if isBlocked {
                HStack(spacing: 4) {
                    Image(systemName: "ban")
                        .font(.system(size: 20))
                        .foregroundColor(.red)
                    Text("Blocked")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.red)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.black, lineWidth: 2)
                )
                .offset(x: -10, y: -10)
            }
        }
    }
}

struct DefaultAvatar: View {
    var body: some View {
        ZStack {
            Color.white.opacity(0.05)
            Image(systemName: "person")
                .font(.system(size: 60))
                .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
        }
    }
}

// MARK: - Profile Name

struct ProfileName: View {
    let fullName: String?
    let username: String?
    
    private func getNameFontSize(_ name: String) -> CGFloat {
        let length = name.count
        if length > 18 { return 18 }
        if length > 14 { return 22 }
        if length > 10 { return 26 }
        return 28
    }
    
    var body: some View {
        VStack(spacing: 4) {
            if let fullName = fullName ?? username {
                Text(fullName)
                    .font(.monumentExtended(size: getNameFontSize(fullName)))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                Text("Anonymous")
                    .font(.monumentExtended(size: 28))
                    .foregroundColor(.white)
            }
            
            if let username = username, fullName != nil {
                Text("@\(username)")
                    .font(.system(size: 16))
                    .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
            }
        }
    }
}

// MARK: - Profile Tabs

struct ProfileTabs: View {
    @Binding var activeTab: ProfileTab
    
    var body: some View {
        HStack(spacing: 4) {
            TabButton(
                title: "Space",
                isActive: activeTab == .space,
                action: {
                    withAnimation {
                        activeTab = .space
                    }
                }
            )
            TabButton(
                title: "Friends",
                isActive: activeTab == .recent,
                action: {
                    withAnimation {
                        activeTab = .recent
                    }
                }
            )
        }
        .padding(4)
        .background(Color.white.opacity(0.05))
        .cornerRadius(25)
        .frame(width: 220)
    }
}

struct TabButton: View {
    let title: String
    let isActive: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: isActive ? .semibold : .medium))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
                .background(
                    isActive ? Color.black : Color.clear
                )
                .cornerRadius(21)
                .overlay(
                    RoundedRectangle(cornerRadius: 21)
                        .stroke(isActive ? Color.white.opacity(0.2) : Color.clear, lineWidth: 1)
                )
        }
    }
}

// MARK: - Space Content

struct SpaceContent: View {
    let tiles: [SpaceTile]
    let isOwnProfile: Bool
    let isEmpty: Bool
    let isEditingMode: Bool
    let spaceTileWidth: CGFloat
    let spaceTileCardHeight: CGFloat
    let tileGap: CGFloat
    let numColumns: Int
    @Binding var draggingTileId: String?
    @Binding var dragOffset: CGSize
    @Binding var spaceTiles: [SpaceTile]
    
    let onDeleteTile: (String) -> Void
    let onEditTile: (SpaceTile) -> Void
    let onCreatePress: () -> Void
    let onTileReorder: ([SpaceTile]) -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            if isEmpty && isOwnProfile {
                WelcomeCard(onCreatePress: onCreatePress)
                    .padding(.horizontal, 30)
                    .padding(.top, 20)
            } else if isEmpty && !isOwnProfile {
                EmptySpaceCard()
                    .padding(.horizontal, 30)
                    .padding(.top, 20)
            } else {
                SpaceTilesGrid(
                    tiles: tiles,
                    isOwnProfile: isOwnProfile,
                    isEditingMode: isEditingMode,
                    spaceTileWidth: spaceTileWidth,
                    spaceTileCardHeight: spaceTileCardHeight,
                    tileGap: tileGap,
                    numColumns: numColumns,
                    draggingTileId: $draggingTileId,
                    dragOffset: $dragOffset,
                    spaceTiles: $spaceTiles,
                    onDeleteTile: onDeleteTile,
                    onEditTile: onEditTile,
                    onTileReorder: onTileReorder
                )
                .padding(.horizontal, 8)
                .padding(.top, 32)
                .padding(.bottom, 50) // Add bottom padding to ensure all tiles are visible
            }
        }
    }
}

struct WelcomeCard: View {
    let onCreatePress: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Text("Welcome\nto your space")
                    .font(.monumentExtended(size: 20))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Text("A place to flex your music and taste")
                    .font(.system(size: 16))
                    .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .background(Color(red: 35/255, green: 36/255, blue: 58/255).opacity(0.85))
            .cornerRadius(20)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color(red: 127/255, green: 108/255, blue: 255/255), lineWidth: 2)
            )
            .shadow(color: Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.8), radius: 20)
            
            Button(action: onCreatePress) {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.system(size: 24))
                        .foregroundColor(.white)
                    Text("Create your space\ntile by tile")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
                .frame(maxWidth: 200)
                .background(Color(red: 35/255, green: 36/255, blue: 58/255).opacity(0.85))
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color(red: 127/255, green: 108/255, blue: 255/255), lineWidth: 2)
                )
                .shadow(color: Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.6), radius: 15)
            }
        }
    }
}

struct EmptySpaceCard: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("This user hasn't\nflexed their taste and music")
                .font(.monumentExtended(size: 20))
                .foregroundColor(Color(red: 170/255, green: 170/255, blue: 170/255))
                .multilineTextAlignment(.center)
            Text("Their space is empty.")
                .font(.system(size: 16))
                .foregroundColor(Color(red: 136/255, green: 136/255, blue: 136/255))
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color(red: 35/255, green: 36/255, blue: 58/255).opacity(0.85))
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color(white: 0.4), lineWidth: 2)
        )
        .shadow(color: Color(white: 0.3).opacity(0.3), radius: 20)
    }
}

// MARK: - Space Tiles Grid

struct SpaceTilesGrid: View {
    let tiles: [SpaceTile]
    let isOwnProfile: Bool
    let isEditingMode: Bool
    let spaceTileWidth: CGFloat
    let spaceTileCardHeight: CGFloat
    let tileGap: CGFloat
    let numColumns: Int
    @Binding var draggingTileId: String?
    @Binding var dragOffset: CGSize
    @Binding var spaceTiles: [SpaceTile]
    
    let onDeleteTile: (String) -> Void
    let onEditTile: (SpaceTile) -> Void
    let onTileReorder: ([SpaceTile]) -> Void
    
    private func layout(availableWidth: CGFloat, tileWidth: CGFloat, tileHeight: CGFloat) -> [String: (x: CGFloat, y: CGFloat)] {
        var positions: [String: (x: CGFloat, y: CGFloat)] = [:]
        var columnHeights: [CGFloat] = Array(repeating: 0, count: numColumns)
        
        for tile in tiles {
            let shortestColumn = columnHeights.enumerated().min(by: { $0.element < $1.element })?.offset ?? 0
            let currentTileHeight = tile.tileType == "song" ? tileHeight : tileWidth
            
            let x = CGFloat(shortestColumn) * (tileWidth + tileGap)
            let y = columnHeights[shortestColumn]
            
            positions[tile.id] = (x: x, y: y)
            columnHeights[shortestColumn] += currentTileHeight + tileGap
        }
        
        return positions
    }
    
    var body: some View {
        // Calculate expected width: screen width - horizontal padding (8*2 = 16)
        // Matches the .padding(.horizontal, 8) applied in SpaceContent
        // This ensures consistent width regardless of editing mode or other layout changes
        let expectedWidth = UIScreen.main.bounds.width - 16
        let totalGapWidth = tileGap * CGFloat(numColumns - 1)
        let calculatedTileWidth = floor((expectedWidth - totalGapWidth) / CGFloat(numColumns))
        let calculatedTileHeight = calculatedTileWidth * 1.5 // For song tiles
        
        let positions = layout(availableWidth: expectedWidth, tileWidth: calculatedTileWidth, tileHeight: calculatedTileHeight)
        let containerHeight = calculateContainerHeight(availableWidth: expectedWidth, tileWidth: calculatedTileWidth, tileHeight: calculatedTileHeight)
        
        GeometryReader { geometry in
            
            ZStack(alignment: .topLeading) {
                ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                    let position = positions[tile.id] ?? (x: 0, y: 0)
                    let isDragging = draggingTileId == tile.id
                    
                    SpaceTileView(
                        tile: tile,
                        width: calculatedTileWidth,
                        height: tile.tileType == "song" ? calculatedTileHeight : calculatedTileWidth,
                        isEditingMode: isEditingMode && isOwnProfile,
                        isDragging: isDragging,
                        onDelete: {
                            Task {
                                onDeleteTile(tile.id)
                            }
                        },
                        onEdit: {
                            onEditTile(tile)
                        }
                    )
                    // Apply position. 
                    // IMPORTANT: If dragging, we add the offset. If NOT dragging, we let SwiftUI animate to the position.
                    .position(
                        x: position.x + calculatedTileWidth / 2,
                        y: position.y + (tile.tileType == "song" ? calculatedTileHeight : calculatedTileWidth) / 2
                    )
                    .offset(isDragging ? dragOffset : .zero)
                    // High zIndex ensures dragged item is always on top
                    .zIndex(isDragging ? 100 : 1)
                    // Visual feedback for lifting
                    .scaleEffect(isDragging ? 1.05 : 1.0)
                    .shadow(color: isDragging ? .black.opacity(0.5) : .clear, radius: 10, x: 0, y: 10)
                    .gesture(
                        isEditingMode && isOwnProfile ?
                        LongPressGesture(minimumDuration: 0.3)
                            .sequenced(before: DragGesture(coordinateSpace: .local))
                            .onChanged { value in
                                switch value {
                                case .first(true):
                                    // Haptic feedback for long press activation
                                    let generator = UIImpactFeedbackGenerator(style: .medium)
                                    generator.impactOccurred()
                                case .second(true, let drag):
                                    if let drag = drag {
                                        if draggingTileId == nil {
                                            draggingTileId = tile.id
                                            // Haptic feedback for pick up
                                            let generator = UIImpactFeedbackGenerator(style: .heavy)
                                            generator.impactOccurred()
                                        }
                                        if draggingTileId == tile.id {
                                            // Update offset immediately for responsiveness
                                            dragOffset = drag.translation
                                        }
                                    }
                                default:
                                    break
                                }
                            }
                            .onEnded { value in
                                switch value {
                                case .second(true, let drag):
                                    if let drag = drag, draggingTileId == tile.id {
                                        let currentPosition = positions[tile.id] ?? (x: 0, y: 0)
                                        let newX = currentPosition.x + drag.translation.width
                                        let newY = currentPosition.y + drag.translation.height
                                        
                                        let tileWidth = calculatedTileWidth + tileGap
                                        let targetColumn = Int(round(newX / tileWidth))
                                        let clampedColumn = max(0, min(numColumns - 1, targetColumn))
                                        
                                        var bestIndex = index
                                        var minDistance: CGFloat = .infinity
                                        
                                        // Find best neighbor in the target column
                                        for (otherIndex, otherTile) in tiles.enumerated() {
                                            if otherTile.id == tile.id { continue }
                                            
                                            let otherPosition = positions[otherTile.id] ?? (x: 0, y: 0)
                                            let otherColumn = Int(round(otherPosition.x / tileWidth))
                                            
                                            if otherColumn == clampedColumn {
                                                let distance = abs(newY - otherPosition.y)
                                                if distance < minDistance {
                                                    minDistance = distance
                                                    bestIndex = newY < otherPosition.y ? otherIndex : otherIndex + 1
                                                }
                                            }
                                        }
                                        
                                        // Handle empty column or appending to end of column
                                        if bestIndex == index {
                                            var columnTiles: [(Int, SpaceTile)] = []
                                            for (idx, t) in tiles.enumerated() {
                                                if t.id == tile.id { continue }
                                                let pos = positions[t.id] ?? (x: 0, y: 0)
                                                let col = Int(round(pos.x / tileWidth))
                                                if col == clampedColumn {
                                                    columnTiles.append((idx, t))
                                                }
                                            }
                                            
                                            if let lastInColumn = columnTiles.max(by: {
                                                let pos1 = positions[$0.1.id] ?? (x: 0, y: 0)
                                                let pos2 = positions[$1.1.id] ?? (x: 0, y: 0)
                                                return pos1.y < pos2.y
                                            }) {
                                                // If dropped below the last item, append after it
                                                if newY > (positions[lastInColumn.1.id] ?? (x: 0, y: 0)).y {
                                                    bestIndex = lastInColumn.0 + 1
                                                } else {
                                                    // This case covers dropping at the very top of a column
                                                    // if the loop above didn't catch it for some reason
                                                    if let firstInColumn = columnTiles.min(by: {
                                                        let pos1 = positions[$0.1.id] ?? (x: 0, y: 0)
                                                        let pos2 = positions[$1.1.id] ?? (x: 0, y: 0)
                                                        return pos1.y < pos2.y
                                                    }) {
                                                        bestIndex = firstInColumn.0
                                                    }
                                                }
                                            } else {
                                                // Column is empty (except potentially for the dragging tile itself), 
                                                // or we are the only tile. 
                                                // Best effort: Put it at the end of the array to let masonry logic handle it
                                                bestIndex = tiles.count
                                            }
                                        }
                                        
                                        bestIndex = max(0, min(tiles.count, bestIndex))
                                        
                                        if bestIndex != index {
                                            var newTiles = tiles
                                            let removedTile = newTiles.remove(at: index)
                                            let adjustedIndex = bestIndex > index ? bestIndex - 1 : bestIndex
                                            newTiles.insert(removedTile, at: adjustedIndex)
                                            
                                            // FIX: Wrap state update in animation for smooth reordering
                                            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                                                spaceTiles = newTiles
                                            }
                                            onTileReorder(newTiles)
                                        }
                                    }
                                default:
                                    break
                                }
                                
                                // Reset drag state
                                draggingTileId = nil
                                dragOffset = .zero
                            } : nil
                    )
                }
            }
            .frame(width: expectedWidth, height: containerHeight)
        }
        .frame(width: expectedWidth, height: containerHeight)
    }
    
    private func calculateContainerHeight(availableWidth: CGFloat, tileWidth: CGFloat, tileHeight: CGFloat) -> CGFloat {
        var columnHeights: [CGFloat] = Array(repeating: 0, count: numColumns)
        
        for tile in tiles {
            let shortestColumn = columnHeights.enumerated().min(by: { $0.element < $1.element })?.offset ?? 0
            let currentTileHeight = tile.tileType == "song" ? tileHeight : tileWidth
            columnHeights[shortestColumn] += currentTileHeight + tileGap
        }
        
        return columnHeights.max() ?? 0
    }
}

// MARK: - Space Tile View

struct SpaceTileView: View {
    let tile: SpaceTile
    let width: CGFloat
    let height: CGFloat
    let isEditingMode: Bool
    let isDragging: Bool
    let onDelete: () -> Void
    let onEdit: () -> Void
    
    @State private var wobbleAngle: Double = 0
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            Group {
                switch tile.tileType {
                case "artist":
                    ArtistTileView(tile: tile, textColor: tile.textColor ?? "#FFFFFF")
                case "song":
                    SongTileView(tile: tile)
                case "album":
                    AlbumTileView(tile: tile)
                case "picture":
                    PictureTileView(tile: tile)
                default:
                    EmptyView()
                }
            }
            .frame(width: width, height: height)
            .cornerRadius(12)
            // Apply rotation based on state
            .rotationEffect(.degrees((isEditingMode && !isDragging) ? wobbleAngle : 0))
            
            if isEditingMode {
                HStack {
                    Button(action: onDelete) {
                        Image(systemName: "minus")
                            .font(.system(size: 16))
                            .foregroundColor(.white)
                            .frame(width: 24, height: 24)
                            .background(Color.black.opacity(0.6))
                            .clipShape(Circle())
                    }
                    Spacer()
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 16))
                            .foregroundColor(.white)
                            .frame(width: 24, height: 24)
                            .background(Color.black.opacity(0.6))
                            .clipShape(Circle())
                    }
                }
                .padding(8)
            }
        }
        .frame(width: width, height: height)
        // 1. Force view recreation when mode changes.
        .id(isEditingMode)
        // 2. Use .task to handle the start timing safely
        .task(id: isEditingMode) {
            if isEditingMode && !isDragging {
                // Wait 0.05s to allow layout transition to settle
                try? await Task.sleep(nanoseconds: 50_000_000)
                startWobbleAnimation()
            }
        }
        // 3. Handle dragging logic (pause wobble while dragging)
        .onChange(of: isDragging) { dragging in
            if dragging {
                stopWobbleAnimation()
            } else if isEditingMode {
                // Re-trigger wobble if dropped while still in edit mode
                Task {
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    startWobbleAnimation()
                }
            }
        }
    }
    
    private func startWobbleAnimation() {
        // Random delay adds organic feel so tiles don't move in robot-sync
        let randomDelay = Double.random(in: 0...0.15)
        wobbleAngle = 0
        
        withAnimation(
            Animation.easeInOut(duration: 0.12)
                .repeatForever(autoreverses: true)
                .delay(randomDelay)
        ) {
            wobbleAngle = 2.5
        }
    }
    
    private func stopWobbleAnimation() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            wobbleAngle = 0
        }
    }
}

struct ArtistTileView: View {
    let tile: SpaceTile
    let textColor: String
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                if let imageUrl = tile.artistImageUrl, let url = URL(string: imageUrl) {
                    CachedAsyncImage(url: url) { phase in
                        switch phase {
                        case .empty:
                            ProgressView()
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: geometry.size.width, height: geometry.size.height)
                                .clipped()
                        case .failure:
                            Color(red: 42/255, green: 42/255, blue: 42/255)
                        @unknown default:
                            Color(red: 42/255, green: 42/255, blue: 42/255)
                        }
                    }
                } else {
                    Color(red: 42/255, green: 42/255, blue: 42/255)
                }
                
                if let artistName = tile.artistName {
                    Text(artistName)
                        .font(.monumentExtended(size: 12))
                        .foregroundColor(Color(hex: textColor) ?? .white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: geometry.size.width - 24, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 12)
                }
            }
        }
        .clipped()
    }
}

struct SongTileView: View {
    let tile: SpaceTile
    
    var body: some View {
        // Use CardView if available, otherwise create a simple version
        if let imageUrl = tile.songImageUrl,
           let trackName = tile.songName,
           let artistName = tile.artistName {
            // Note: UserCard expects Int id, but we have String from SpaceTile
            // For preview purposes, using hash value
            CardView(
                card: UserCard(
                    id: tile.id.hashValue,
                    imageUrl: imageUrl,
                    trackName: trackName,
                    artistName: artistName,
                    rarityTier: tile.rarityTier ?? "common",
                    craftNumber: tile.craftNumber ?? 0,
                    paletteAlbumSpotifyId: nil,
                    albumArtPalettes: tile.backgroundColor != nil ? AlbumArtPalettes(
                        backgroundColor: tile.backgroundColor,
                        borderColor: tile.borderColor
                    ) : nil,
                    droppedAt: nil
                ),
                cardWidth: UIScreen.main.bounds.width * 0.45,
                cardHeight: (UIScreen.main.bounds.width * 0.45) * 1.5,
                onPress: {}
            )
        } else {
            Color(red: 17/255, green: 17/255, blue: 17/255)
        }
    }
}

struct AlbumTileView: View {
    let tile: SpaceTile
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Rectangle()
                .fill(Color(hex: tile.backgroundColor ?? "#2A2A2A") ?? Color(red: 42/255, green: 42/255, blue: 42/255))
            
            if let bgImageUrl = tile.backgroundImageUrl, let url = URL(string: bgImageUrl) {
                CachedAsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .opacity(0.3)
                    }
                }
            }
            
            if let albumImageUrl = tile.albumImageUrl, let url = URL(string: albumImageUrl) {
                CachedAsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .frame(width: 80, height: 80)
                            .cornerRadius(8)
                            .padding(8)
                    }
                }
            }
            
            Image(systemName: "disc")
                .font(.system(size: 24))
                .foregroundColor(Color(hex: tile.iconColor ?? "#7F6CFF") ?? Color(red: 127/255, green: 108/255, blue: 255/255))
                .padding(8)
            
            VStack(alignment: .leading, spacing: 2) {
                if let albumName = tile.albumName {
                    Text(albumName)
                        .font(.monumentExtended(size: 13))
                        .foregroundColor(Color(hex: tile.iconColor ?? "#7F6CFF") ?? Color(red: 127/255, green: 108/255, blue: 255/255))
                        .lineLimit(1)
                }
                if let artistName = tile.artistName {
                    Text(artistName)
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: tile.iconColor ?? "#7F6CFF") ?? Color(red: 127/255, green: 108/255, blue: 255/255))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

struct PictureTileView: View {
    let tile: SpaceTile
    
    var body: some View {
        Group {
            if let pictureUrl = tile.pictureUrl, let url = URL(string: pictureUrl) {
                CachedAsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        PicturePlaceholder()
                    @unknown default:
                        PicturePlaceholder()
                    }
                }
            } else {
                PicturePlaceholder()
            }
        }
    }
}

struct PicturePlaceholder: View {
    var body: some View {
        ZStack {
            Color(red: 42/255, green: 42/255, blue: 42/255)
            VStack {
                Image(systemName: "photo")
                    .font(.system(size: 40))
                    .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                Text("No Image")
                    .font(.system(size: 12))
                    .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
            }
        }
    }
}

// MARK: - Friends Content

// MARK: - Contact Model
struct ContactItem: Identifiable {
    let id: String
    let name: String
    let phoneNumbers: [String]
    let emailAddresses: [String]
    
    var displayName: String {
        name.isEmpty ? (phoneNumbers.first ?? emailAddresses.first ?? "Unknown") : name
    }
}

struct InviteProUnlockBanner: View {
    var onTap: (() -> Void)?
    var referredProfiles: [ReferralInvitePreview] = []

    @State private var shimmerOffset: CGFloat = -400
    @State private var bannerWidth: CGFloat = 0
    @State private var shimmerAnimationTask: Task<Void, Never>?

    init(referredProfiles: [ReferralInvitePreview] = [], onTap: (() -> Void)? = nil) {
        self.referredProfiles = Array(referredProfiles.prefix(3))
        self.onTap = onTap
    }

    var body: some View {
        if let onTap {
            Button(action: onTap) {
                bannerBody
            }
            .buttonStyle(PlainButtonStyle())
        } else {
            bannerBody
        }
    }

    private var bannerBody: some View {
        GeometryReader { geometry in
            HStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 24))
                    .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))

                VStack(alignment: .leading, spacing: 8) {
                    Text("Invite friends to Tune64 and get a free month of Pro for each one who joins!")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)

                    referralPreviewSlots
                }

                Spacer()

                if onTap != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.55))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2),
                        Color(red: 40/255, green: 199/255, blue: 250/255).opacity(0.2)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color(red: 127/255, green: 108/255, blue: 255/255),
                                Color(red: 40/255, green: 199/255, blue: 250/255)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
            )
            .overlay(
                LinearGradient(
                    gradient: Gradient(stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .white.opacity(0.3), location: 0.3),
                        .init(color: .white.opacity(0.6), location: 0.5),
                        .init(color: .white.opacity(0.3), location: 0.7),
                        .init(color: .clear, location: 1.0)
                    ]),
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: geometry.size.width * 0.6)
                .offset(x: shimmerOffset)
                .blendMode(.overlay)
            )
            .cornerRadius(12)
            .onAppear {
                bannerWidth = geometry.size.width
                startShimmerAnimation(width: geometry.size.width)
            }
            .onDisappear {
                stopShimmerAnimation()
            }
            .onChange(of: geometry.size.width) { newWidth in
                if newWidth > 0 && bannerWidth != newWidth {
                    bannerWidth = newWidth
                    stopShimmerAnimation()
                    startShimmerAnimation(width: newWidth)
                }
            }
        }
        .frame(height: 84)
    }

    private var referralPreviewSlots: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                referralPreviewSlot(for: index)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func referralPreviewSlot(for index: Int) -> some View {
        if index < referredProfiles.count {
            let profile = referredProfiles[index]

            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.16))

                if let avatarUrl = profile.avatarUrl, let url = URL(string: avatarUrl) {
                    CachedAsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                        } else {
                            referralInitial(profile.displayInitial)
                        }
                    }
                } else {
                    referralInitial(profile.displayInitial)
                }
            }
            .frame(width: 28, height: 28)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.black.opacity(0.45), lineWidth: 1.5)
            )
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.08))

                Image(systemName: "person.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.35))
            }
            .frame(width: 28, height: 28)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(
                        Color.white.opacity(0.18),
                        style: StrokeStyle(lineWidth: 1.2, dash: [3, 3])
                    )
            )
        }
    }

    private func referralInitial(_ initial: String) -> some View {
        Text(initial)
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(.white)
    }

    private func startShimmerAnimation(width: CGFloat) {
        stopShimmerAnimation()

        let startPosition = -width * 0.6 - 200
        let endPosition = width + width * 0.6 + 200

        shimmerOffset = startPosition
        shimmerAnimationTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)

            while !Task.isCancelled {
                withAnimation(.easeInOut(duration: 5.0)) {
                    shimmerOffset = endPosition
                }

                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard !Task.isCancelled else { break }

                shimmerOffset = startPosition
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    private func stopShimmerAnimation() {
        shimmerAnimationTask?.cancel()
        shimmerAnimationTask = nil
    }
}

struct InviteShareOptionsModal: View {
    let onShareInvite: () -> Void
    let onInstagramStory: () -> Void
    let onInstagramDM: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 14) {
                    InviteProUnlockBanner()
                        .padding(.top, 12)

                    inviteOptionButton(
                        icon: Image(systemName: "square.and.arrow.up"),
                        title: "share your invite",
                        background: AnyView(Color.white.opacity(0.1)),
                        action: onShareInvite
                    )

                    inviteOptionButton(
                        icon: Image("instagram-icon")
                            .renderingMode(.template),
                        title: "invite friends from Instagram",
                        background: AnyView(instagramGradient),
                        action: onInstagramStory
                    )

                    inviteOptionButton(
                        icon: Image("instagram-icon")
                            .renderingMode(.template),
                        title: "invite on Instagram DM",
                        background: AnyView(instagramGradient),
                        action: onInstagramDM
                    )

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .navigationTitle("Invite Friends")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close", action: onDismiss)
                        .foregroundColor(.white)
                }
            }
        }
    }

    private var instagramGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 1.0, green: 0.4, blue: 0.0),
                Color(red: 0.8, green: 0.2, blue: 0.6)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func inviteOptionButton(
        icon: Image,
        title: String,
        background: AnyView,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                icon
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
                    .foregroundColor(.white)

                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(background)
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct FriendsContent: View {
    @State private var searchText = ""
    @State private var contactsPermissionStatus: CNAuthorizationStatus = .notDetermined
    @State private var showShareSheet = false
    @State private var currentUserId: String?
    @State private var qrCodeImage: UIImage?
    @State private var userProfileData: (username: String?, fullName: String?, avatarUrl: String?) = (nil, nil, nil)
    
    // Friends data
    @State private var searchResults: [UserSearchResult] = []
    @State private var isSearching = false
    @State private var outgoingRequests: [FriendshipItem] = []
    @State private var incomingRequests: [FriendshipItem] = []
    @State private var friends: [FriendshipItem] = []
    @State private var isLoadingFriends = true
    @State private var activeSection: FriendsSection = .friends
    
    // Contacts data
    @State private var contacts: [ContactItem] = []
    @State private var isLoadingContacts = false
    @State private var showContactsSheet = false
    @State private var showInviteShareOptions = false
    @State private var referralInvitePreviews: [ReferralInvitePreview] = []
    
    enum FriendsSection {
        case friends, outgoing, incoming
    }
    
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                // Search Bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                        .padding(.leading, 16)
                    
                    TextField("Search by username", text: $searchText)
                        .foregroundColor(.white)
                        .font(.system(size: 16))
                        .onChange(of: searchText) { newValue in
                            if !newValue.isEmpty {
                                searchUsers(query: newValue)
                            } else {
                                searchResults = []
                            }
                        }
                    
                    if !searchText.isEmpty {
                        Button(action: {
                            searchText = ""
                            searchResults = []
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                        }
                        .padding(.trailing, 16)
                    }
                }
                .frame(height: 44)
                .background(Color.white.opacity(0.1))
                .cornerRadius(12)
                .padding(.horizontal, 20)
                .padding(.top, 20)
                
                // Invite Buttons (only show when not searching)
                if searchText.isEmpty {
                    VStack(spacing: 12) {
                        // Pro Unlock Banner
                        InviteProUnlockBanner(referredProfiles: referralInvitePreviews) {
                            showInviteShareOptions = true
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 4)
                        
                        // Share Invite Button
                        Button(action: {
                            shareInvite()
                        }) {
                            HStack {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 20))
                                    .foregroundColor(.white)
                                Text("share your invite")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.6))
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 16)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(12)
                        }
                        .padding(.horizontal, 20)
                        
                        // Instagram Invite Buttons
                        Button(action: {
                            openInstagramStory()
                        }) {
                            HStack {
                                // Instagram icon
                                Image("instagram-icon")
                                    .renderingMode(.template)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 32, height: 32)
                                    .foregroundColor(.white)
                                
                                Text("invite friends from Instagram")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.6))
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 16)
                            .background(
                                LinearGradient(
                                    colors: [Color(red: 1.0, green: 0.4, blue: 0.0), Color(red: 0.8, green: 0.2, blue: 0.6)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .cornerRadius(12)
                        }
                        .padding(.horizontal, 20)
                        
                        Button(action: {
                            openInstagramDM()
                        }) {
                            HStack {
                                // Instagram icon
                                Image("instagram-icon")
                                    .renderingMode(.template)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 32, height: 32)
                                    .foregroundColor(.white)
                                
                                Text("invite on Instagram DM")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.6))
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 16)
                            .background(
                                LinearGradient(
                                    colors: [Color(red: 1.0, green: 0.4, blue: 0.0), Color(red: 0.8, green: 0.2, blue: 0.6)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .cornerRadius(12)
                        }
                        .padding(.horizontal, 20)
                        
                        // Invite from Contacts Button (only show if permission is authorized)
                        if contactsPermissionStatus == .authorized {
                            Button(action: {
                                showContactsSheet = true
                            }) {
                                HStack {
                                    Image(systemName: "person.badge.plus")
                                        .font(.system(size: 20))
                                        .foregroundColor(.white)
                                    Text("invite from contacts")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.6))
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 16)
                                .background(
                                    LinearGradient(
                                        colors: [Color(red: 127/255, green: 108/255, blue: 255/255), Color(red: 40/255, green: 199/255, blue: 250/255)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(12)
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                }
                
                // Search Results
                if !searchText.isEmpty {
                    if isSearching {
                        HStack {
                            Spacer()
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                            Spacer()
                        }
                        .padding(.vertical, 20)
                    } else if searchResults.isEmpty {
                        Text("No users found")
                            .font(.system(size: 14))
                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                            .padding(.vertical, 20)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Search Results")
                                .font(.monumentExtended(size: 16))
                                .foregroundColor(.white)
                                .padding(.horizontal, 20)
                            
                            ForEach(searchResults) { result in
                                UserSearchResultRow(
                                    user: result,
                                    currentUserId: currentUserId,
                                    onAddFriend: {
                                        sendFriendRequest(to: result.id)
                                    }
                                )
                            }
                        }
                        .padding(.bottom, 20)
                    }
                } else {
                    // Friends Sections
                    if isLoadingFriends {
                        HStack {
                            Spacer()
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                            Spacer()
                        }
                        .padding(.vertical, 40)
                    } else {
                        // Section Tabs
                        HStack(spacing: 4) {
                            SectionTab(
                                title: "Friends",
                                count: friends.count,
                                isActive: activeSection == .friends,
                                action: { activeSection = .friends }
                            )
                            SectionTab(
                                title: "Outgoing",
                                count: outgoingRequests.count,
                                isActive: activeSection == .outgoing,
                                action: { activeSection = .outgoing }
                            )
                            SectionTab(
                                title: "Incoming",
                                count: incomingRequests.count,
                                isActive: activeSection == .incoming,
                                action: { activeSection = .incoming }
                            )
                        }
                        .padding(4)
                        .background(Color.white.opacity(0.05))
                        .cornerRadius(25)
                        .padding(.horizontal, 20)
                        
                        // Section Content
                        VStack(spacing: 12) {
                            if activeSection == .friends {
                                if friends.isEmpty {
                                    EmptyStateView(
                                        icon: "person.2.fill",
                                        title: "No friends yet",
                                        message: "Search for users above to add friends"
                                    )
                                } else {
                                    ForEach(friends) { friend in
                                        FriendRow(
                                            friendship: friend,
                                            currentUserId: currentUserId,
                                            onRemove: {
                                                removeFriend(friendId: friend.otherUserId)
                                            }
                                        )
                                    }
                                }
                            } else if activeSection == .outgoing {
                                if outgoingRequests.isEmpty {
                                    EmptyStateView(
                                        icon: "arrow.up.circle",
                                        title: "No outgoing requests",
                                        message: "Friend requests you send will appear here"
                                    )
                                } else {
                                    ForEach(outgoingRequests) { request in
                                        FriendRequestRow(
                                            friendship: request,
                                            currentUserId: currentUserId,
                                            isIncoming: false,
                                            onAccept: nil,
                                            onDecline: nil,
                                            onCancel: {
                                                cancelFriendRequest(friendId: request.otherUserId)
                                            }
                                        )
                                    }
                                }
                            } else if activeSection == .incoming {
                                if incomingRequests.isEmpty {
                                    EmptyStateView(
                                        icon: "arrow.down.circle",
                                        title: "No incoming requests",
                                        message: "Friend requests you receive will appear here"
                                    )
                                } else {
                                    ForEach(incomingRequests) { request in
                                        FriendRequestRow(
                                            friendship: request,
                                            currentUserId: currentUserId,
                                            isIncoming: true,
                                            onAccept: {
                                                respondToFriendRequest(friendId: request.otherUserId, accept: true)
                                            },
                                            onDecline: {
                                                respondToFriendRequest(friendId: request.otherUserId, accept: false)
                                            },
                                            onCancel: nil
                                        )
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                    }
                }
                
                // Connect Contacts Card - Show only if permission not granted
                if contactsPermissionStatus != .authorized {
                    VStack(spacing: 16) {
                        // Icon with gradient
                        ZStack {
                            LinearGradient(
                                colors: [Color(red: 127/255, green: 108/255, blue: 255/255), Color(red: 40/255, green: 199/255, blue: 250/255)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            Image(systemName: "person.badge.plus")
                                .font(.system(size: 32))
                                .foregroundColor(.white)
                        }
                        .frame(width: 64, height: 64)
                        .cornerRadius(32)
                        
                        VStack(spacing: 8) {
                            HStack(spacing: 4) {
                                Text("Find your friends faster")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.white)
                                Text("⚡")
                                    .font(.system(size: 18))
                            }
                            
                            Text("Connect contacts to see who's already on Tune64")
                                .font(.system(size: 14))
                                .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)
                        }
                        
                        Button(action: {
                            requestContactsPermission()
                        }) {
                            HStack {
                                Text("ENABLE CONTACTS")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.6))
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                            .cornerRadius(10)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .background(Color(red: 35/255, green: 36/255, blue: 58/255).opacity(0.85))
                    .cornerRadius(20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )
                    .padding(.horizontal, 20)
                    .padding(.bottom, 40)
                }
            }
        }
        .sheet(isPresented: $showInviteShareOptions) {
            InviteShareOptionsModal(
                onShareInvite: {
                    shareInvite()
                },
                onInstagramStory: {
                    openInstagramStory()
                },
                onInstagramDM: {
                    openInstagramDM()
                },
                onDismiss: {
                    showInviteShareOptions = false
                }
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            checkContactsPermission()
            // Fetch contacts if permission already granted
            if contactsPermissionStatus == .authorized {
                fetchContacts()
            }
            // Fetch user ID first, then friendships
            Task {
                await fetchCurrentUserIdAndFriendships()
            }
        }
        .onChange(of: contactsPermissionStatus) { newStatus in
            if newStatus == .authorized {
                fetchContacts()
            }
        }
        .refreshable {
            if let currentUserId {
                await fetchReferralInvitePreviews(for: currentUserId)
            }
            await fetchFriendships()
            if contactsPermissionStatus == .authorized {
                fetchContacts()
            }
        }
        .sheet(isPresented: $showContactsSheet) {
            ContactsSheetView(
                contacts: contacts,
                isLoadingContacts: isLoadingContacts,
                currentUserId: currentUserId,
                onInvite: { contact in
                    inviteContact(contact)
                }
            )
        }
    }
    
    // MARK: - Data Fetching
    
    private func fetchCurrentUserId() {
        Task {
            guard let user = try? await SupabaseManager.client.auth.session.user else { return }
            await MainActor.run {
                currentUserId = user.id.uuidString
                // Load QR code after user ID is available
                loadQRCodeImage()
            }
        }
    }
    
    private func fetchCurrentUserIdAndFriendships() async {
        // First, get the current user ID
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            await MainActor.run {
                isLoadingFriends = false
            }
            return
        }
        
        await MainActor.run {
            currentUserId = user.id.uuidString
            // Load QR code after user ID is available
            loadQRCodeImage()
        }
        
        // Then fetch friendships (this will use the currentUserId we just set)
        await fetchReferralInvitePreviews(for: user.id.uuidString)
        await fetchFriendships()
    }
    
    private func fetchReferralInvitePreviews(for userId: String) async {
        do {
            let previews = try await InviteTrackingService.shared.getReferredUserPreviews(for: userId)
            await MainActor.run {
                referralInvitePreviews = previews
            }
        } catch {
            print("⚠️ [FriendsContent] Failed to load referral previews: \(error)")
        }
    }

    private func checkContactsPermission() {
        contactsPermissionStatus = CNContactStore.authorizationStatus(for: .contacts)
    }
    
    private func requestContactsPermission() {
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { granted, error in
            DispatchQueue.main.async {
                if granted {
                    contactsPermissionStatus = .authorized
                    // Fetch contacts after permission is granted
                    fetchContacts()
                } else {
                    contactsPermissionStatus = .denied
                }
            }
        }
    }
    
    private func fetchContacts() {
        guard contactsPermissionStatus == .authorized else { return }
        
        // Update loading state on main thread
        DispatchQueue.main.async {
            self.isLoadingContacts = true
        }
        
        // Perform contact enumeration on background thread
        DispatchQueue.global(qos: .userInitiated).async {
            let store = CNContactStore()
            
            // Keys to fetch from contacts
            let keysToFetch: [CNKeyDescriptor] = [
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor,
                CNContactEmailAddressesKey as CNKeyDescriptor
            ]
            
            // Create fetch request
            let request = CNContactFetchRequest(keysToFetch: keysToFetch)
            request.sortOrder = .givenName
            
            var fetchedContacts: [ContactItem] = []
            
            do {
                try store.enumerateContacts(with: request) { contact, stop in
                    // Get name
                    let name = "\(contact.givenName) \(contact.familyName)".trimmingCharacters(in: .whitespaces)
                    
                    // Skip if no name and no phone/email
                    guard !name.isEmpty || !contact.phoneNumbers.isEmpty || !contact.emailAddresses.isEmpty else {
                        return
                    }
                    
                    // Extract phone numbers
                    let phoneNumbers = contact.phoneNumbers.compactMap { phoneNumber -> String? in
                        phoneNumber.value.stringValue
                    }
                    
                    // Extract email addresses
                    let emailAddresses = contact.emailAddresses.compactMap { email -> String? in
                        email.value as String
                    }
                    
                    // Only add if has at least phone or email
                    if !phoneNumbers.isEmpty || !emailAddresses.isEmpty {
                        let contactItem = ContactItem(
                            id: contact.identifier,
                            name: name.isEmpty ? (phoneNumbers.first ?? emailAddresses.first ?? "") : name,
                            phoneNumbers: phoneNumbers,
                            emailAddresses: emailAddresses
                        )
                        fetchedContacts.append(contactItem)
                    }
                }
                
                // Sort contacts by name (still on background thread)
                fetchedContacts.sort { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
                
                // Update UI on main thread
                DispatchQueue.main.async {
                    self.contacts = fetchedContacts
                    self.isLoadingContacts = false
                }
            } catch {
                print("Error fetching contacts: \(error)")
                // Update UI on main thread even on error
                DispatchQueue.main.async {
                    self.isLoadingContacts = false
                }
            }
        }
    }
    
    
    private func inviteContact(_ contact: ContactItem) {
        guard let userId = currentUserId else { return }
        
        // Generate invite link
        AppsFlyerService.shared.generateInviteLinkWithHelper(referrerUserId: userId) { url in
            let inviteLink: String
            
            if let url = url {
                inviteLink = url.absoluteString
            } else {
                inviteLink = AppsFlyerService.shared.generateInviteLink(referrerUserId: userId)
            }
            
            let message = "Checkout my music taste on Tune64 \(inviteLink)"
            
            DispatchQueue.main.async {
                // Always copy the invite link to clipboard as backup
                UIPasteboard.general.string = inviteLink
                
                // Find the topmost presented view controller (which should be the sheet)
                guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                      let rootViewController = windowScene.windows.first?.rootViewController else {
                    return
                }
                
                // Get the topmost presented view controller
                var topViewController = rootViewController
                while let presented = topViewController.presentedViewController {
                    topViewController = presented
                }
                
                // Prefer SMS if phone number is available
                if let phoneNumber = contact.phoneNumbers.first {
                    // Clean phone number
                    let cleanPhone = phoneNumber.replacingOccurrences(of: " ", with: "")
                        .replacingOccurrences(of: "-", with: "")
                        .replacingOccurrences(of: "(", with: "")
                        .replacingOccurrences(of: ")", with: "")
                    
                    // Use MFMessageComposeViewController to pre-fill message body
                    if MFMessageComposeViewController.canSendText() {
                        let messageComposer = MFMessageComposeViewController()
                        messageComposer.messageComposeDelegate = MessageComposeDelegate.shared
                        messageComposer.recipients = [cleanPhone]
                        messageComposer.body = message
                        
                        // Store userId for logging after send
                        MessageComposeDelegate.shared.userId = userId
                        
                        // Present from the topmost view controller (the sheet)
                        topViewController.present(messageComposer, animated: true)
                        AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "sms")
                        return
                    } else {
                        // Fallback to URL scheme if Messages not available
                        if let smsURL = URL(string: "sms://\(cleanPhone)") {
                            UIPasteboard.general.string = message
                            UIApplication.shared.open(smsURL)
                            AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "sms")
                            return
                        }
                    }
                }
                
                // Try email if no phone number or SMS failed
                if let email = contact.emailAddresses.first {
                    // Use MFMailComposeViewController to pre-fill email body
                    if MFMailComposeViewController.canSendMail() {
                        let mailComposer = MFMailComposeViewController()
                        mailComposer.mailComposeDelegate = MailComposeDelegate.shared
                        mailComposer.setToRecipients([email])
                        mailComposer.setSubject("Checkout my music taste on Tune64")
                        mailComposer.setMessageBody(message, isHTML: false)
                        
                        // Store userId for logging after send
                        MailComposeDelegate.shared.userId = userId
                        
                        // Present from the topmost view controller (the sheet)
                        topViewController.present(mailComposer, animated: true)
                        AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "email")
                        return
                    } else {
                        // Fallback to mailto: URL scheme
                        if let emailURL = URL(string: "mailto:\(email)?subject=Checkout my music taste on Tune64&body=\(message.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") {
                            UIApplication.shared.open(emailURL)
                            AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "email")
                            return
                        }
                    }
                }
                
                // Fallback to share sheet if compose views not available
                let activityVC = UIActivityViewController(
                    activityItems: [message],
                    applicationActivities: nil
                )
                
                activityVC.completionWithItemsHandler = { activityType, completed, returnedItems, error in
                    if completed {
                        let method = activityType?.rawValue ?? "unknown"
                        AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: method)
                    }
                }
                
                if let popover = activityVC.popoverPresentationController {
                    popover.sourceView = topViewController.view
                    popover.sourceRect = CGRect(x: topViewController.view.bounds.midX, y: topViewController.view.bounds.midY, width: 0, height: 0)
                    popover.permittedArrowDirections = []
                }
                topViewController.present(activityVC, animated: true)
            }
        }
    }
    
    private func shareInvite() {
        guard let userId = currentUserId else {
            // Show error if user ID not available
            return
        }
        
        // ✅ RECOMMENDED: Try AppsFlyerShareInviteHelper first (if OneLink template is configured)
        // Falls back to manual URL generation if helper fails
        AppsFlyerService.shared.generateInviteLinkWithHelper(referrerUserId: userId) { url in
            let inviteLink: String
            
            if let url = url {
                // Use OneLink URL from helper
                inviteLink = url.absoluteString
            } else {
                // Fallback to manual URL generation (works without OneLink template)
                inviteLink = AppsFlyerService.shared.generateInviteLink(referrerUserId: userId)
            }
            
            // Log invite share event
            AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "share_sheet")
            
            DispatchQueue.main.async {
                let activityVC = UIActivityViewController(
                    activityItems: [inviteLink],
                    applicationActivities: nil
                )
                
                // Handle completion to track which method was used
                activityVC.completionWithItemsHandler = { activityType, completed, returnedItems, error in
                    if completed {
                        let method = activityType?.rawValue ?? "unknown"
                        AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: method)
                    }
                }
                
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let rootViewController = windowScene.windows.first?.rootViewController {
                    // For iPad
                    if let popover = activityVC.popoverPresentationController {
                        popover.sourceView = rootViewController.view
                        popover.sourceRect = CGRect(x: rootViewController.view.bounds.midX, y: rootViewController.view.bounds.midY, width: 0, height: 0)
                        popover.permittedArrowDirections = []
                    }
                    rootViewController.present(activityVC, animated: true)
                }
            }
        }
    }
    
    private func openInstagramInvite() {
        guard let userId = currentUserId else {
            // Show error if user ID not available
            return
        }
        
        // Generate invite link
        AppsFlyerService.shared.generateInviteLinkWithHelper(referrerUserId: userId) { url in
            let inviteLink: String
            
            if let url = url {
                // Use OneLink URL from helper
                inviteLink = url.absoluteString
            } else {
                // Fallback to manual URL generation (works without OneLink template)
                inviteLink = AppsFlyerService.shared.generateInviteLink(referrerUserId: userId)
            }
            
            DispatchQueue.main.async {
                // Format message without URL - the URL will be passed separately so Instagram can make it clickable
                let message = "Checkout my music taste on Tune64"
                
                // First, try Instagram's share sheet URL scheme (more direct)
                // This opens Instagram's interface directly if available
                // Include the link in the text for URL scheme (Instagram will parse it)
                let messageWithLink = "\(message) \(inviteLink)"
                if let encodedMessage = messageWithLink.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                   let instagramURL = URL(string: "instagram://sharesheet?text=\(encodedMessage)"),
                   UIApplication.shared.canOpenURL(instagramURL) {
                    
                    // Copy to clipboard as backup (Instagram might read from clipboard)
                    UIPasteboard.general.string = messageWithLink
                    
                    // Try to open Instagram's share sheet directly
                    UIApplication.shared.open(instagramURL, options: [:]) { success in
                        if success {
                            AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "instagram")
                        } else {
                            // If URL scheme fails, fall back to native share sheet
                            self.showNativeShareSheet(message: message, inviteLink: inviteLink, userId: userId)
                        }
                    }
                } else {
                    // Instagram not installed or URL scheme not available - use native share sheet
                    self.showNativeShareSheet(message: message, inviteLink: inviteLink, userId: userId)
                }
            }
        }
    }
    
    private func loadQRCodeImage() {
        Task {
            guard let userId = currentUserId else {
                // Wait for user ID if not available yet
                return
            }
            
            // Generate invite link
            let inviteLink = await withCheckedContinuation { continuation in
                AppsFlyerService.shared.generateInviteLinkWithHelper(referrerUserId: userId) { url in
                    let link: String
                    if let url = url {
                        link = url.absoluteString
                    } else {
                        link = AppsFlyerService.shared.generateInviteLink(referrerUserId: userId)
                    }
                    continuation.resume(returning: link)
                }
            }
            
            // Fetch user profile data first
            var profileUsername: String?
            var profileFullName: String?
            var profileAvatarUrl: String?
            
            do {
                struct ProfileResponse: Codable {
                    let username: String?
                    let fullName: String?
                    let avatarUrl: String?
                    
                    enum CodingKeys: String, CodingKey {
                        case username
                        case fullName = "full_name"
                        case avatarUrl = "avatar_url"
                    }
                }
                
                let profile: ProfileResponse = try await SupabaseManager.client
                    .from("profiles")
                    .select("username, full_name, avatar_url")
                    .eq("id", value: userId)
                    .single()
                    .execute()
                    .value
                
                profileUsername = profile.username
                profileFullName = profile.fullName
                profileAvatarUrl = profile.avatarUrl
                
                await MainActor.run {
                    userProfileData = (profile.username, profile.fullName, profile.avatarUrl)
                }
            } catch {
                print("⚠️ Error fetching profile for QR code: \(error)")
            }
            
            // Create shareable image with QR code and profile info
            let shareableImage = await createShareableStoryImage(
                inviteLink: inviteLink,
                username: profileUsername,
                fullName: profileFullName,
                avatarUrl: profileAvatarUrl
            )
            
            await MainActor.run {
                self.qrCodeImage = shareableImage
            }
        }
    }
    
    private func createShareableStoryImage(inviteLink: String, username: String?, fullName: String?, avatarUrl: String?) async -> UIImage? {
        // 1. Create background image (Instagram Stories size: 1080x1080)
        let size = CGSize(width: 1080, height: 1080)
        let topPadding: CGFloat = 60
        let bottomPadding: CGFloat = 60
        
        // 2. Generate QR code from invite link
        guard let qrCodeImage = inviteLink.generateQRCode(scale: 20.0) else {
            print("⚠️ Failed to generate QR code")
            return nil
        }
        
        // 3. Begin Image Context to composite background + QR code
        let renderer = UIGraphicsImageRenderer(size: size)
        
        // Load avatar image asynchronously
        var avatarImage: UIImage? = nil
        if let avatarUrlString = avatarUrl, let avatarURL = URL(string: avatarUrlString) {
            do {
                let (data, _) = try await URLSession.shared.data(from: avatarURL)
                avatarImage = UIImage(data: data)
            } catch {
                print("⚠️ Error loading avatar image: \(error)")
            }
        }
        
        // Load app icon from TuneTown/app-icon-transparent.png
        var appIconImage: UIImage? = nil
        if let iconURL = Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png"),
           let iconData = try? Data(contentsOf: iconURL) {
            appIconImage = UIImage(data: iconData)
        } else if let iconAsset = UIImage(named: "app-icon-transparent") {
            // Fallback to UIImage(named:) if in Assets catalog
            appIconImage = iconAsset
        }
        
        let combinedImage = renderer.image { context in
            // A. Draw black background (fill entire story composer dimension)
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            
            // B. Draw profile section with top padding
            let topSectionHeight: CGFloat = 180
            let iconSize: CGFloat = 120 // Bigger icon
            let iconY: CGFloat = topPadding + 20 // Position with top padding
            // Calculate center position, then offset left by half the combined width (icon + text + spacing)
            let tune64Text = "Tune64"
            let monumentFontLogo = UIFont(name: "MonumentExtended-Regular", size: 48) ?? UIFont.systemFont(ofSize: 48, weight: .bold)
            let logoAttributes: [NSAttributedString.Key: Any] = [
                .font: monumentFontLogo,
                .foregroundColor: UIColor.white
            ]
            let logoString = NSAttributedString(string: tune64Text, attributes: logoAttributes)
            let logoSize = logoString.size()
            let spacing: CGFloat = 20
            let combinedWidth = iconSize + spacing + logoSize.width
            let iconX = (size.width - combinedWidth) / 2
            let iconRect = CGRect(x: iconX, y: iconY, width: iconSize, height: iconSize)
            
            if let appIcon = appIconImage {
                appIcon.draw(in: iconRect)
            }
            
            // "Tune64" text to the right of the icon, vertically centered
            let logoRect = CGRect(
                x: iconRect.maxX + spacing,
                y: iconY + (iconSize - logoSize.height) / 2,
                width: logoSize.width,
                height: logoSize.height
            )
            logoString.draw(in: logoRect)
            
            // Profile section Y position (below icon + text)
            let profileSectionY: CGFloat = iconY + iconSize + 40 // Position below app icon + "Tune64" text with spacing
            
            // Profile picture (rounded square)
            let profilePicSize: CGFloat = 120
            let profilePicX = (size.width - profilePicSize) / 2
            let profilePicRect = CGRect(x: profilePicX, y: profileSectionY, width: profilePicSize, height: profilePicSize)
            let cornerRadius: CGFloat = 24 // Rounded corners
            
            if let avatarImg = avatarImage {
                // Draw avatar with rounded square clipping
                context.cgContext.saveGState()
                let path = UIBezierPath(roundedRect: profilePicRect, cornerRadius: cornerRadius)
                context.cgContext.addPath(path.cgPath)
                context.cgContext.clip()
                avatarImg.draw(in: profilePicRect)
                context.cgContext.restoreGState()
                
                // Draw white border around profile picture
                context.cgContext.setStrokeColor(UIColor.white.cgColor)
                context.cgContext.setLineWidth(4.0)
                let borderPath = UIBezierPath(roundedRect: profilePicRect, cornerRadius: cornerRadius)
                context.cgContext.addPath(borderPath.cgPath)
                context.cgContext.strokePath()
            } else {
                // Draw placeholder rounded square
                context.cgContext.setFillColor(UIColor.white.withAlphaComponent(0.2).cgColor)
                let placeholderPath = UIBezierPath(roundedRect: profilePicRect, cornerRadius: cornerRadius)
                context.cgContext.addPath(placeholderPath.cgPath)
                context.cgContext.fillPath()
                context.cgContext.setStrokeColor(UIColor.white.cgColor)
                context.cgContext.setLineWidth(4.0)
                context.cgContext.addPath(placeholderPath.cgPath)
                context.cgContext.strokePath()
            }
            
            // Display name or username (using Monument font)
            let displayText = fullName ?? username ?? ""
            if !displayText.isEmpty {
                let monumentFont = UIFont(name: "MonumentExtended-Regular", size: 42) ?? UIFont.systemFont(ofSize: 42, weight: .bold)
                let nameAttributes: [NSAttributedString.Key: Any] = [
                    .font: monumentFont,
                    .foregroundColor: UIColor.white
                ]
                let nameString = NSAttributedString(string: displayText, attributes: nameAttributes)
                let nameSize = nameString.size()
                let nameRect = CGRect(
                    x: (size.width - nameSize.width) / 2,
                    y: profilePicRect.maxY + 20,
                    width: nameSize.width,
                    height: nameSize.height
                )
                nameString.draw(in: nameRect)
            }
            
            // Username (if we have both full name and username) - using Monument font
            if let username = username, fullName != nil {
                let usernameText = "@\(username)"
                let monumentFontSmall = UIFont(name: "MonumentExtended-Regular", size: 30) ?? UIFont.systemFont(ofSize: 30, weight: .medium)
                let usernameAttributes: [NSAttributedString.Key: Any] = [
                    .font: monumentFontSmall,
                    .foregroundColor: UIColor.white.withAlphaComponent(0.85)
                ]
                let usernameString = NSAttributedString(string: usernameText, attributes: usernameAttributes)
                let usernameSize = usernameString.size()
                let usernameRect = CGRect(
                    x: (size.width - usernameSize.width) / 2,
                    y: profilePicRect.maxY + (fullName != nil ? 75 : 20),
                    width: usernameSize.width,
                    height: usernameSize.height
                )
                usernameString.draw(in: usernameRect)
            }
            
            // D. Define QR code size and position (centered, below profile section with spacing)
            // Calculate available space for QR code and text
            let maxQRBottom = size.height - bottomPadding
            let availableHeightForQR = maxQRBottom - (profileSectionY + topSectionHeight + 60)
            
            // Adjust QR size if needed to fit with padding
            let qrSize = CGSize(width: 500, height: min(500, availableHeightForQR - 100)) // Leave room for text below
            let xPosition = (size.width - qrSize.width) / 2 // Centered horizontally
            let spacingAboveQR: CGFloat = 70 // Extra spacing between profile section and QR code
            let yPosition = profileSectionY + topSectionHeight + spacingAboveQR // Below profile section
            let qrRect = CGRect(x: xPosition, y: yPosition, width: qrSize.width, height: qrSize.height)
            
            // C. Draw QR code with white color (transparent background from extension)
            // Since the QR code is transparent (alpha mask), we need to tint it white
            context.cgContext.saveGState()
            // Fill the QR area with white first
            context.cgContext.setFillColor(UIColor.white.cgColor)
            context.cgContext.fill(qrRect)
            // Use destinationIn blend mode: QR code acts as mask, keeping white only where QR is opaque
            context.cgContext.setBlendMode(.destinationIn)
            // Draw the QR code (transparent background, opaque QR pattern)
            if let cgImage = qrCodeImage.cgImage {
                context.cgContext.draw(cgImage, in: qrRect)
            }
            context.cgContext.restoreGState()
            
            // D. Optional: Add app name/text below QR code
            let appName = "Checkout my music taste on Tune64"
            let monumentFontText = UIFont(name: "MonumentExtended-Regular", size: 34) ?? UIFont.systemFont(ofSize: 34, weight: .bold)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: monumentFontText,
                .foregroundColor: UIColor.white
            ]
            let attributedString = NSAttributedString(string: appName, attributes: attributes)
            let textSize = attributedString.size()
            // E. Position text below QR code with bottom padding
            let spacingBelowQR: CGFloat = 40 // Extra spacing between QR code and text
            let textBottomY = yPosition + qrSize.height + spacingBelowQR
            // Ensure text doesn't go below bottom padding
            let textY = min(textBottomY, size.height - bottomPadding - textSize.height - 10)
            let textRect = CGRect(
                x: (size.width - textSize.width) / 2,
                y: textY,
                width: textSize.width,
                height: textSize.height
            )
            attributedString.draw(in: textRect)
        }
        
        return combinedImage
    }
    
    private func shareQRCodeToInstagramStories() {
        guard let qrImage = qrCodeImage else {
            // If still no image, try loading again
            loadQRCodeImage()
            return
        }
        
        // Option 1: Instagram Stories URL scheme (requires image to be accessible via URL)
        // Format: instagram-stories://share?media=IMAGE_URL&appId=APP_ID
        // This would require:
        // 1. Uploading the QR code image to a publicly accessible URL
        // 2. Facebook App ID registration
        // Example:
        // if let imageUrl = uploadedQRCodeURL,
        //    let appId = "YOUR_FACEBOOK_APP_ID",
        //    let url = URL(string: "instagram-stories://share?media=\(imageUrl)&appId=\(appId)"),
        //    UIApplication.shared.canOpenURL(url) {
        //     UIApplication.shared.open(url)
        //     return
        // }
        
        // Option 2: Native share sheet (current implementation)
        // This works with local images and shows Instagram Stories as an option
        // if the user has Instagram installed
        let activityVC = UIActivityViewController(
            activityItems: [qrImage],
            applicationActivities: nil
        )
        
        // Exclude some activities that don't make sense
        activityVC.excludedActivityTypes = [
            .assignToContact,
            .addToReadingList,
            .openInIBooks
        ]
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootViewController = windowScene.windows.first?.rootViewController {
            // For iPad
            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = rootViewController.view
                popover.sourceRect = CGRect(x: rootViewController.view.bounds.midX, y: rootViewController.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
            rootViewController.present(activityVC, animated: true)
        }
    }
    
    private func openInstagramDM() {
        // Try to open Instagram's share sheet directly, then fall back to native share sheet
        // This gives users the most direct path to Instagram's Direct UI with "Send" buttons
        
        guard let userId = currentUserId else { return }
        
        AppsFlyerService.shared.generateInviteLinkWithHelper(referrerUserId: userId) { url in
            let inviteLink: String
            
            if let url = url {
                inviteLink = url.absoluteString
            } else {
                inviteLink = AppsFlyerService.shared.generateInviteLink(referrerUserId: userId)
            }
            
            DispatchQueue.main.async {
                // Format message without URL - the URL will be passed separately so Instagram can make it clickable
                let message = "Checkout my music taste on Tune64"
                
                // First, try Instagram's share sheet URL scheme (more direct)
                // This opens Instagram's interface directly if available
                // Include the link in the text for URL scheme (Instagram will parse it)
                let messageWithLink = "\(message) \(inviteLink)"
                if let encodedMessage = messageWithLink.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                   let instagramURL = URL(string: "instagram://sharesheet?text=\(encodedMessage)"),
                   UIApplication.shared.canOpenURL(instagramURL) {
                    
                    // Copy to clipboard as backup (Instagram might read from clipboard)
                    UIPasteboard.general.string = messageWithLink
                    
                    // Try to open Instagram's share sheet directly
                    UIApplication.shared.open(instagramURL, options: [:]) { success in
                        if success {
                            AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "instagram_dm")
                        } else {
                            // If URL scheme fails, fall back to native share sheet
                            self.showNativeShareSheet(message: message, inviteLink: inviteLink, userId: userId)
                        }
                    }
                } else {
                    // Instagram not installed or URL scheme not available - use native share sheet
                    self.showNativeShareSheet(message: message, inviteLink: inviteLink, userId: userId)
                }
            }
        }
    }
    
    private func showNativeShareSheet(message: String, inviteLink: String, userId: String) {
        // Fallback to native OS Share Sheet
        // When user selects Instagram, it opens the Direct sheet with "Send" buttons
        // IMPORTANT: Pass URL as separate item AND ensure it's in proper format for Instagram to recognize as clickable
        guard let url = URL(string: inviteLink) else {
            // If URL is invalid, just share the message
            let activityVC = UIActivityViewController(activityItems: [message], applicationActivities: nil)
            presentShareSheet(activityVC: activityVC, userId: userId)
            return
        }
        
        // Share both message text and URL separately
        // Instagram will recognize the URL object and make it clickable
        // The message text provides context, and the URL is passed as a URL object for Instagram to parse
        let items: [Any] = [message, url]
        
        let activityVC = UIActivityViewController(
            activityItems: items,
            applicationActivities: nil
        )
        
        // Exclude activities to make Instagram more prominent
        activityVC.excludedActivityTypes = [
            .assignToContact,
            .addToReadingList,
            .openInIBooks,
            .print,
            .saveToCameraRoll,
            .postToFacebook,
            .postToTwitter,
            .postToWeibo,
            .postToFlickr,
            .postToVimeo,
            .postToTencentWeibo
        ]
        
        presentShareSheet(activityVC: activityVC, userId: userId)
    }
    
    private func presentShareSheet(activityVC: UIActivityViewController, userId: String) {
        // Exclude activities to make Instagram more prominent
        activityVC.excludedActivityTypes = [
            .assignToContact,
            .addToReadingList,
            .openInIBooks,
            .print,
            .saveToCameraRoll,
            .postToFacebook,
            .postToTwitter,
            .postToWeibo,
            .postToFlickr,
            .postToVimeo,
            .postToTencentWeibo
        ]
        
        activityVC.completionWithItemsHandler = { activityType, completed, returnedItems, error in
            if completed {
                let method = activityType?.rawValue ?? "unknown"
                AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "instagram_dm_\(method)")
            }
        }
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootViewController = windowScene.windows.first?.rootViewController {
            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = rootViewController.view
                popover.sourceRect = CGRect(x: rootViewController.view.bounds.midX, y: rootViewController.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
            rootViewController.present(activityVC, animated: true)
        }
    }
    
    private func openInstagramStory() {
        // Use Meta's "Sharing to Stories" proprietary protocol
        // Render your view to an image, put it in pasteboard with specific keys, then launch instagram-stories://share
        
        // Get Facebook App ID from Info.plist (REQUIRED for Instagram to accept the share)
        guard let facebookAppID = Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String,
              facebookAppID != "YOUR_FACEBOOK_APP_ID" else {
            print("⚠️ [Instagram Stories] FacebookAppID not configured in Info.plist. Please add your Facebook App ID.")
            // Fall back to share sheet if Facebook App ID is not configured
            guard let qrImage = qrCodeImage else {
                loadQRCodeImage()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    openInstagramStory()
                }
                return
            }
            let activityVC = UIActivityViewController(activityItems: [qrImage], applicationActivities: nil)
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let rootViewController = windowScene.windows.first?.rootViewController {
                rootViewController.present(activityVC, animated: true)
            }
            return
        }
        
        // Include bundle ID in URL for source_application parameter
        let bundleID = Bundle.main.bundleIdentifier ?? "com.liglius.tunetown"
        guard let instagramURL = URL(string: "instagram-stories://share?source_application=\(bundleID)") else { return }
        
        guard UIApplication.shared.canOpenURL(instagramURL) else {
            // Instagram not installed - fall back to share sheet
            guard let qrImage = qrCodeImage else {
                loadQRCodeImage()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    openInstagramStory()
                }
                return
            }
            
            let activityVC = UIActivityViewController(
                activityItems: [qrImage],
                applicationActivities: nil
            )
            
            activityVC.excludedActivityTypes = [
                .assignToContact,
                .addToReadingList,
                .openInIBooks,
                .postToFacebook,
                .postToTwitter,
                .postToWeibo,
                .print,
                .saveToCameraRoll
            ]
            
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let rootViewController = windowScene.windows.first?.rootViewController {
                if let popover = activityVC.popoverPresentationController {
                    popover.sourceView = rootViewController.view
                    popover.sourceRect = CGRect(x: rootViewController.view.bounds.midX, y: rootViewController.view.bounds.midY, width: 0, height: 0)
                    popover.permittedArrowDirections = []
                }
                rootViewController.present(activityVC, animated: true)
            }
            return
        }
        
        // If we have a QR code image, share it as a sticker
        if let qrImage = qrCodeImage {
            // 1. Convert image to PNG Data (supports transparency)
            guard let stickerData = qrImage.pngData() else { return }
            
            // 2. Define pasteboard items with Instagram's specific keys
            // IMPORTANT: Must include appID key or Instagram will reject the share
            let pasteboardItems: [String: Any] = [
                // The floating sticker (the card/image you want to show)
                "com.instagram.sharedSticker.stickerImage": stickerData,
                
                // REQUIRED: Facebook App ID (Instagram uses this to verify permission)
                "com.instagram.sharedSticker.appID": facebookAppID,
                
                // Optional: Gradient background colors (hex strings)
                // "com.instagram.sharedSticker.backgroundTopColor": "#FF6600",
                // "com.instagram.sharedSticker.backgroundBottomColor": "#CC3399"
            ]
            
            // 3. Set options and expiration time (5 minutes)
            let pasteboardOptions: [UIPasteboard.OptionsKey: Any] = [
                .expirationDate: Date().addingTimeInterval(60 * 5)
            ]
            
            // 4. Copy to pasteboard
            UIPasteboard.general.setItems([pasteboardItems], options: pasteboardOptions)
            
            // 5. Open Instagram Story composer
            UIApplication.shared.open(instagramURL, options: [:]) { success in
                if success {
                    // Log invite share event if we have a user ID
                    if let userId = currentUserId {
                        AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "instagram_stories")
                    }
                }
            }
        } else {
            // If no QR code image, try loading it first
            loadQRCodeImage()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                openInstagramStory()
            }
        }
    }
    
    // MARK: - Friends Functions
    
    private func searchUsers(query: String) {
        guard !query.isEmpty, let currentUserId = currentUserId else { return }
        
        Task {
            await MainActor.run {
                isSearching = true
            }
            
            do {
                struct UserSearchResponse: Codable {
                    let id: String
                    let username: String?
                    let fullName: String?
                    let avatarUrl: String?
                    
                    enum CodingKeys: String, CodingKey {
                        case id
                        case username
                        case fullName = "full_name"
                        case avatarUrl = "avatar_url"
                    }
                }
                
                let results: [UserSearchResponse] = try await SupabaseManager.client
                    .from("profiles")
                    .select("id, username, full_name, avatar_url")
                    .ilike("username", pattern: "%\(query)%")
                    .neq("id", value: currentUserId)
                    .limit(20)
                    .execute()
                    .value
                
                await MainActor.run {
                    searchResults = results.map { result in
                        UserSearchResult(
                            id: result.id,
                            username: result.username,
                            fullName: result.fullName,
                            avatarUrl: result.avatarUrl
                        )
                    }
                    isSearching = false
                }
            } catch {
                print("Error searching users: \(error)")
                await MainActor.run {
                    isSearching = false
                }
            }
        }
    }
    
    private func fetchFriendships() async {
        guard let currentUserId = currentUserId else {
            await MainActor.run {
                isLoadingFriends = false
            }
            return
        }
        
        await MainActor.run {
            isLoadingFriends = true
        }
        
        do {
            struct FriendshipResponse: Codable {
                let id: Int64
                let userIdOne: String
                let userIdTwo: String
                let actionUserId: String
                let status: String
                let createdAt: String?
                let updatedAt: String?
                
                enum CodingKeys: String, CodingKey {
                    case id
                    case userIdOne = "user_id_one"
                    case userIdTwo = "user_id_two"
                    case actionUserId = "action_user_id"
                    case status
                    case createdAt = "created_at"
                    case updatedAt = "updated_at"
                }
            }
            
            // Fetch all friendships where current user is involved
            let friendships: [FriendshipResponse] = try await SupabaseManager.client
                .from("user_friendships")
                .select("id, user_id_one, user_id_two, action_user_id, status, created_at, updated_at")
                .or("user_id_one.eq.\(currentUserId),user_id_two.eq.\(currentUserId)")
                .order("updated_at", ascending: false)
                .execute()
                .value
            
            var friendsList: [FriendshipItem] = []
            var outgoingList: [FriendshipItem] = []
            var incomingList: [FriendshipItem] = []
            
            // Normalize currentUserId for case-insensitive comparison
            let normalizedCurrentUserId = currentUserId.trimmingCharacters(in: .whitespaces).lowercased()
            
            // First pass: collect all other user IDs using case-insensitive comparison
            var otherUserIdsSet = Set<String>()
            for friendship in friendships {
                let normalizedUserIdOne = friendship.userIdOne.trimmingCharacters(in: .whitespaces).lowercased()
                let normalizedUserIdTwo = friendship.userIdTwo.trimmingCharacters(in: .whitespaces).lowercased()
                
                if normalizedUserIdOne == normalizedCurrentUserId {
                    otherUserIdsSet.insert(friendship.userIdTwo) // Use original case from DB
                } else if normalizedUserIdTwo == normalizedCurrentUserId {
                    otherUserIdsSet.insert(friendship.userIdOne) // Use original case from DB
                }
            }
            
            struct ProfileResponse: Codable {
                let id: String
                let username: String?
                let fullName: String?
                let avatarUrl: String?
                
                enum CodingKeys: String, CodingKey {
                    case id
                    case username
                    case fullName = "full_name"
                    case avatarUrl = "avatar_url"
                }
            }
            
            // Create a case-insensitive profile map (use lowercase keys for lookup)
            var profilesMap: [String: ProfileStub] = [:]
            var profilesMapByOriginalId: [String: ProfileStub] = [:] // Map original ID to profile
            
            if !otherUserIdsSet.isEmpty {
                let profiles: [ProfileResponse] = try await SupabaseManager.client
                    .from("profiles")
                    .select("id, username, full_name, avatar_url")
                    .in("id", values: Array(otherUserIdsSet))
                    .execute()
                    .value
                
                print("📥 Fetched \(profiles.count) profiles for \(otherUserIdsSet.count) user IDs")
                
                for profile in profiles {
                    let profileStub = ProfileStub(
                        username: profile.username,
                        avatarUrl: profile.avatarUrl,
                        fullName: profile.fullName
                    )
                    // Store with both lowercase key (for case-insensitive lookup) and original key
                    profilesMap[profile.id.lowercased()] = profileStub
                    profilesMapByOriginalId[profile.id] = profileStub
                }
            }
            
            for friendship in friendships {
                // Determine the other user (the one who is NOT the current user)
                // Use case-insensitive comparison for UUIDs
                let normalizedUserIdOne = friendship.userIdOne.trimmingCharacters(in: .whitespaces).lowercased()
                let normalizedUserIdTwo = friendship.userIdTwo.trimmingCharacters(in: .whitespaces).lowercased()
                
                let otherUserId: String
                if normalizedUserIdOne == normalizedCurrentUserId {
                    otherUserId = friendship.userIdTwo
                } else if normalizedUserIdTwo == normalizedCurrentUserId {
                    otherUserId = friendship.userIdOne
                } else {
                    // This shouldn't happen, but handle it gracefully
                    print("⚠️ Friendship doesn't involve current user: user_one=\(friendship.userIdOne), user_two=\(friendship.userIdTwo), current=\(currentUserId)")
                    continue
                }
                
                // Look up profile using case-insensitive key
                let otherUser = profilesMapByOriginalId[otherUserId] ?? profilesMap[otherUserId.lowercased()] ?? ProfileStub(username: nil, avatarUrl: nil, fullName: nil)
                
                if otherUser.username == nil && otherUser.avatarUrl == nil && otherUser.fullName == nil {
                    print("⚠️ Profile not found for otherUserId: \(otherUserId) (normalized: \(otherUserId.lowercased()))")
                    print("   Available profile IDs: \(profilesMapByOriginalId.keys.joined(separator: ", "))")
                }
                
                let item = FriendshipItem(
                    id: friendship.id,
                    otherUserId: otherUserId,
                    status: friendship.status,
                    actionUserId: friendship.actionUserId,
                    createdAt: friendship.createdAt,
                    updatedAt: friendship.updatedAt,
                    otherUser: otherUser
                )
                
                if friendship.status == "accepted" {
                    friendsList.append(item)
                } else if friendship.status == "pending" {
                    // Outgoing: current user is the one who sent the request (action_user_id)
                    // Incoming: current user is NOT the action_user_id (someone sent them a request)
                    // Compare UUIDs directly (they should be in standard format, but normalize just in case)
                    let normalizedActionUserId = friendship.actionUserId.trimmingCharacters(in: .whitespaces).lowercased()
                    let normalizedCurrentUserId = currentUserId.trimmingCharacters(in: .whitespaces).lowercased()
                    let isOutgoing = normalizedActionUserId == normalizedCurrentUserId
                    
                    print("🔍 Processing pending friendship:")
                    print("   friendship.id: \(friendship.id)")
                    print("   otherUserId: \(otherUserId)")
                    print("   actionUserId: \(friendship.actionUserId) (normalized: \(normalizedActionUserId))")
                    print("   currentUserId: \(currentUserId) (normalized: \(normalizedCurrentUserId))")
                    print("   isOutgoing: \(isOutgoing)")
                    
                    if isOutgoing {
                        outgoingList.append(item)
                        print("   ✅ Added to outgoingList (count: \(outgoingList.count))")
                    } else {
                        incomingList.append(item)
                        print("   ✅ Added to incomingList (count: \(incomingList.count))")
                    }
                }
            }
            
            await MainActor.run {
                print("📊 Final friendship counts:")
                print("   Friends: \(friendsList.count)")
                print("   Outgoing: \(outgoingList.count)")
                print("   Incoming: \(incomingList.count)")
                
                self.friends = friendsList
                self.outgoingRequests = outgoingList
                self.incomingRequests = incomingList
                self.isLoadingFriends = false
                
                print("✅ Updated UI state - outgoingRequests now has \(self.outgoingRequests.count) items")
            }
        } catch {
            print("Error fetching friendships: \(error)")
            await MainActor.run {
                isLoadingFriends = false
            }
        }
    }
    
    private func sendFriendRequest(to friendId: String) {
        Task {
            do {
                let result: Bool = try await SupabaseManager.client
                    .rpc("send_friend_request", params: ["friend_id_in": AnyCodable(friendId)])
                    .execute()
                    .value
                
                if result {
                    await fetchFriendships()
                    await MainActor.run {
                        searchResults.removeAll { $0.id == friendId }
                        // Automatically switch to Outgoing tab to show the sent request
                        activeSection = .outgoing
                        // Clear search text to show the outgoing requests
                        searchText = ""
                    }
                }
            } catch {
                print("Error sending friend request: \(error)")
                
                // Check database state to determine what actually happened
                // This helps us provide better feedback even when the error message is generic
                var userFriendlyMessage = "Failed to send friend request. Please try again."
                
                // Always refresh friendships first to get the latest state
                await fetchFriendships()
                
                // Then check database state to determine what actually happened
                do {
                    guard let currentUserId = currentUserId else {
                        print("⚠️ No currentUserId available for error check")
                        return
                    }
                    
                    print("🔍 Checking friendship state for currentUserId: \(currentUserId), friendId: \(friendId)")
                    
                    // Check if a friendship already exists between these users
                    struct FriendshipCheck: Codable {
                        let id: Int64
                        let user_id_one: String
                        let user_id_two: String
                        let action_user_id: String
                        let status: String
                    }
                    
                    let existingFriendships: [FriendshipCheck] = try await SupabaseManager.client
                        .from("user_friendships")
                        .select("id, user_id_one, user_id_two, action_user_id, status")
                        .or("user_id_one.eq.\(currentUserId),user_id_two.eq.\(currentUserId)")
                        .execute()
                        .value
                    
                    print("🔍 Found \(existingFriendships.count) existing friendships")
                    
                    // Find the friendship with the target user
                    // Normalize UUIDs for comparison (case-insensitive)
                    let normalizedCurrentUserId = currentUserId.lowercased()
                    let normalizedFriendId = friendId.lowercased()
                    
                    if let existingFriendship = existingFriendships.first(where: { friendship in
                        let normalizedUserIdOne = friendship.user_id_one.lowercased()
                        let normalizedUserIdTwo = friendship.user_id_two.lowercased()
                        
                        // Check if this friendship involves the current user
                        let involvesCurrentUser = normalizedUserIdOne == normalizedCurrentUserId || normalizedUserIdTwo == normalizedCurrentUserId
                        
                        if !involvesCurrentUser {
                            return false
                        }
                        
                        // Get the other user ID (the one that's not the current user)
                        let otherUserId = normalizedUserIdOne == normalizedCurrentUserId ? normalizedUserIdTwo : normalizedUserIdOne
                        let matches = otherUserId == normalizedFriendId
                        
                        if matches {
                            print("✅ Found existing friendship: status=\(friendship.status), action_user_id=\(friendship.action_user_id)")
                            print("   currentUserId: \(currentUserId) (normalized: \(normalizedCurrentUserId))")
                            print("   friendId: \(friendId) (normalized: \(normalizedFriendId))")
                            print("   friendship user_one: \(friendship.user_id_one), user_two: \(friendship.user_id_two)")
                        } else {
                            print("   No match: otherUserId=\(otherUserId), target=\(normalizedFriendId)")
                        }
                        return matches
                    }) {
                        // Determine the appropriate message based on the existing friendship state
                        if existingFriendship.status == "accepted" {
                            userFriendlyMessage = "You are already friends with this user."
                        } else if existingFriendship.status == "pending" {
                            if existingFriendship.action_user_id.lowercased() == currentUserId.lowercased() {
                                userFriendlyMessage = "You already sent a friend request to this user."
                            } else {
                                userFriendlyMessage = "This user already sent you a friend request. Check your incoming requests."
                            }
                        } else if existingFriendship.status == "declined" {
                            userFriendlyMessage = "You previously declined a request from this user. Remove the friendship first to send a new request."
                        } else {
                            userFriendlyMessage = "A friendship relationship already exists with this user."
                        }
                        print("✅ Determined error message: \(userFriendlyMessage)")
                    } else {
                        print("⚠️ No existing friendship found with target user")
                        // No existing friendship found - try to parse the error message as fallback
                        let errorString = String(describing: error)
                        let errorMessage = error.localizedDescription
                        let fullErrorDescription = "\(errorString) \(errorMessage)".lowercased()
                        
                        if fullErrorDescription.contains("cannot send friend request to yourself") {
                            userFriendlyMessage = "You cannot send a friend request to yourself."
                        } else if fullErrorDescription.contains("target user profile not found") ||
                                  fullErrorDescription.contains("user profile not found") {
                            userFriendlyMessage = "User not found."
                        }
                    }
                } catch {
                    // If checking database fails, use generic message
                    print("❌ Error checking friendship state: \(error)")
                }
                
                await MainActor.run {
                    // Refresh friendships to show current state
                    Task {
                        await fetchFriendships()
                    }
                    print("User-friendly error: \(userFriendlyMessage)")
                    // Note: In a production app, you'd want to show an alert/toast here
                }
            }
        }
    }
    
    private func respondToFriendRequest(friendId: String, accept: Bool) {
        Task {
            do {
                let status = accept ? "accepted" : "declined"
                print("📤 Responding to friend request from \(friendId) with status: \(status)")
                
                let result: Bool = try await SupabaseManager.client
                    .rpc("respond_friend_request", params: [
                        "requester_id_in": AnyCodable(friendId),
                        "response_status": AnyCodable(status)
                    ])
                    .execute()
                    .value
                
                print("✅ Response result: \(result)")
                
                // Always refresh to show current state, even if result is false
                await fetchFriendships()
                
                if !result {
                    print("⚠️ respond_friend_request returned false")
                }
            } catch {
                print("❌ Error responding to friend request: \(error)")
                // Refresh anyway to show current state
                await fetchFriendships()
            }
        }
    }
    
    private func cancelFriendRequest(friendId: String) {
        Task {
            do {
                // Use remove_friend to cancel an outgoing request (deletes the friendship regardless of status)
                let result: Bool = try await SupabaseManager.client
                    .rpc("remove_friend", params: ["friend_id_in": AnyCodable(friendId)])
                    .execute()
                    .value
                
                if result {
                    await fetchFriendships()
                } else {
                    print("⚠️ Failed to cancel friend request - no friendship found")
                }
            } catch {
                print("Error canceling friend request: \(error)")
                // Refresh anyway to show current state
                await fetchFriendships()
            }
        }
    }
    
    private func removeFriend(friendId: String) {
        Task {
            do {
                let result: Bool = try await SupabaseManager.client
                    .rpc("remove_friend", params: ["friend_id_in": AnyCodable(friendId)])
                    .execute()
                    .value
                
                if result {
                    await fetchFriendships()
                }
            } catch {
                print("Error removing friend: \(error)")
            }
        }
    }
    
}

// MARK: - Friends Models

struct UserSearchResult: Identifiable {
    let id: String
    let username: String?
    let fullName: String?
    let avatarUrl: String?
}

struct FriendshipItem: Identifiable {
    let id: Int64
    let otherUserId: String
    let status: String
    let actionUserId: String
    let createdAt: String?
    let updatedAt: String?
    let otherUser: ProfileStub
}

// MARK: - Friends UI Components

struct SectionTab: View {
    let title: String
    let count: Int
    let isActive: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: isActive ? .semibold : .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                
                if count > 0 {
                    Text("\(count)")
                        .font(.monumentExtended(size: 12))
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                        .cornerRadius(10)
                        .frame(minWidth: 20, minHeight: 20)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background(isActive ? Color.black : Color.clear)
            .cornerRadius(21)
            .overlay(
                RoundedRectangle(cornerRadius: 21)
                    .stroke(isActive ? Color.white.opacity(0.2) : Color.clear, lineWidth: 1)
            )
        }
    }
}

// MARK: - Contacts Sheet View
struct ContactsSheetView: View {
    let contacts: [ContactItem]
    let isLoadingContacts: Bool
    let currentUserId: String?
    let onInvite: (ContactItem) -> Void
    
    @Environment(\.dismiss) var dismiss
    @State private var contactsSearchText = ""
    
    var filteredContacts: [ContactItem] {
        if contactsSearchText.isEmpty {
            return contacts
        }
        let searchLower = contactsSearchText.lowercased()
        return contacts.filter { contact in
            contact.displayName.lowercased().contains(searchLower) ||
            contact.phoneNumbers.joined().contains(searchLower) ||
            contact.emailAddresses.joined(separator: " ").lowercased().contains(searchLower)
        }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background
                Color.black.ignoresSafeArea()
                
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        // Search Bar for Contacts
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                .padding(.leading, 16)
                            
                            TextField("Search contacts", text: $contactsSearchText)
                                .foregroundColor(.white)
                                .font(.system(size: 16))
                            
                            if !contactsSearchText.isEmpty {
                                Button(action: {
                                    contactsSearchText = ""
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                }
                                .padding(.trailing, 16)
                            }
                        }
                        .frame(height: 44)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(12)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        
                        // Contacts Count
                        HStack {
                            Text("\(filteredContacts.count) contact\(filteredContacts.count == 1 ? "" : "s")")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        
                        // Contacts List
                        if isLoadingContacts {
                            HStack {
                                Spacer()
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                                Spacer()
                            }
                            .padding(.vertical, 40)
                        } else if filteredContacts.isEmpty {
                            VStack(spacing: 12) {
                                Image(systemName: contactsSearchText.isEmpty ? "person.crop.circle.badge.questionmark" : "magnifyingglass")
                                    .font(.system(size: 48))
                                    .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                Text(contactsSearchText.isEmpty ? "No contacts found" : "No matching contacts")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(contactsSearchText.isEmpty ? "Your contacts will appear here" : "Try a different search term")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                            }
                            .padding(.vertical, 60)
                        } else {
                            ForEach(filteredContacts) { contact in
                                ContactRow(
                                    contact: contact,
                                    onInvite: {
                                        // Call the invite handler which will set up the compose views
                                        onInvite(contact)
                                    }
                                )
                            }
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle("Invite from Contacts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
        }
    }
}

// MARK: - Contacts List View (for inline use, keeping for backwards compatibility)
struct ContactsListView: View {
    let contacts: [ContactItem]
    let isLoadingContacts: Bool
    let currentUserId: String?
    let onInvite: (ContactItem) -> Void
    
    @State private var contactsSearchText = ""
    
    var filteredContacts: [ContactItem] {
        if contactsSearchText.isEmpty {
            return contacts
        }
        let searchLower = contactsSearchText.lowercased()
        return contacts.filter { contact in
            contact.displayName.lowercased().contains(searchLower) ||
            contact.phoneNumbers.joined().contains(searchLower) ||
            contact.emailAddresses.joined(separator: " ").lowercased().contains(searchLower)
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Section Header
            HStack {
                Text("CONTACTS")
                    .font(.monumentExtended(size: 16))
                    .foregroundColor(.white)
                Spacer()
                Text("\(contacts.count)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
            }
            .padding(.horizontal, 20)
            
            // Search Bar for Contacts
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                    .padding(.leading, 16)
                
                TextField("Search contacts", text: $contactsSearchText)
                    .foregroundColor(.white)
                    .font(.system(size: 16))
                
                if !contactsSearchText.isEmpty {
                    Button(action: {
                        contactsSearchText = ""
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                    }
                    .padding(.trailing, 16)
                }
            }
            .frame(height: 44)
            .background(Color.white.opacity(0.1))
            .cornerRadius(12)
            .padding(.horizontal, 20)
            
            // Contacts List
            if isLoadingContacts {
                HStack {
                    Spacer()
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                    Spacer()
                }
                .padding(.vertical, 40)
            } else if filteredContacts.isEmpty {
                EmptyStateView(
                    icon: "person.crop.circle.badge.questionmark",
                    title: contactsSearchText.isEmpty ? "No contacts found" : "No matching contacts",
                    message: contactsSearchText.isEmpty ? "Your contacts will appear here" : "Try a different search term"
                )
                .padding(.vertical, 40)
            } else {
                ForEach(filteredContacts) { contact in
                    ContactRow(
                        contact: contact,
                        onInvite: {
                            onInvite(contact)
                        }
                    )
                }
            }
        }
    }
}

// MARK: - Contact Row
struct ContactRow: View {
    let contact: ContactItem
    let onInvite: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            // Contact Avatar (Initials)
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 127/255, green: 108/255, blue: 255/255), Color(red: 40/255, green: 199/255, blue: 250/255)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 48, height: 48)
                
                Text(getInitials(for: contact.displayName))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(contact.displayName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                
                // Show phone or email
                if let phone = contact.phoneNumbers.first {
                    Text(phone)
                        .font(.system(size: 14))
                        .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                } else if let email = contact.emailAddresses.first {
                    Text(email)
                        .font(.system(size: 14))
                        .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                }
            }
            
            Spacer()
            
            Button(action: onInvite) {
                Text("Invite")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(
                        LinearGradient(
                            colors: [
                                Color(red: 1.0, green: 0.43, blue: 0.78),
                                Color(red: 127/255, green: 108/255, blue: 255/255)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .cornerRadius(12)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.05))
        .cornerRadius(12)
        .padding(.horizontal, 20)
    }
    
    private func getInitials(for name: String) -> String {
        let components = name.components(separatedBy: " ").filter { !$0.isEmpty }
        if components.count >= 2 {
            return String(components[0].prefix(1) + components[components.count - 1].prefix(1)).uppercased()
        } else if let first = components.first {
            return String(first.prefix(2)).uppercased()
        }
        return "??"
    }
}

// MARK: - Message Compose Delegate
class MessageComposeDelegate: NSObject, MFMessageComposeViewControllerDelegate {
    static let shared = MessageComposeDelegate()
    var userId: String?
    
    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
        controller.dismiss(animated: true)
        
        if result == .sent, let userId = userId {
            // Log successful send
            AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "sms")
        }
        
        userId = nil
    }
}

// MARK: - Mail Compose Delegate
class MailComposeDelegate: NSObject, MFMailComposeViewControllerDelegate {
    static let shared = MailComposeDelegate()
    var userId: String?
    
    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
        controller.dismiss(animated: true)
        
        if result == .sent, let userId = userId {
            // Log successful send
            AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "email")
        }
        
        userId = nil
    }
}

struct UserSearchResultRow: View {
    let user: UserSearchResult
    let currentUserId: String?
    let onAddFriend: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            CachedAsyncImage(url: URL(string: user.avatarUrl ?? "")) { phase in
                switch phase {
                case .empty:
                    ProgressView()
                        .frame(width: 48, height: 48)
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                case .failure:
                    Image(systemName: "person.circle.fill")
                        .foregroundColor(.gray)
                @unknown default:
                    Image(systemName: "person.circle.fill")
                        .foregroundColor(.gray)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            
            VStack(alignment: .leading, spacing: 4) {
                Text(user.fullName ?? user.username ?? "Unknown")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                
                if let username = user.username, user.fullName != nil {
                    Text("@\(username)")
                        .font(.system(size: 14))
                        .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                }
            }
            
            Spacer()
            
            Button(action: onAddFriend) {
                Text("Add")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(
                        LinearGradient(
                            colors: [
                                Color(red: 1.0, green: 0.43, blue: 0.78),
                                Color(red: 127/255, green: 108/255, blue: 255/255)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .cornerRadius(12)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.05))
        .cornerRadius(12)
        .padding(.horizontal, 20)
    }
}

struct FriendRow: View {
    let friendship: FriendshipItem
    let currentUserId: String?
    let onRemove: () -> Void
    
    var body: some View {
        NavigationLink(destination: ProfileView(targetUserId: friendship.otherUserId)) {
            HStack(spacing: 12) {
                CachedAsyncImage(url: URL(string: friendship.otherUser.avatarUrl ?? "")) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                            .frame(width: 48, height: 48)
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        Image(systemName: "person.circle.fill")
                            .foregroundColor(.gray)
                    @unknown default:
                        Image(systemName: "person.circle.fill")
                            .foregroundColor(.gray)
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(friendship.otherUser.fullName ?? friendship.otherUser.username ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                    
                    if let username = friendship.otherUser.username, friendship.otherUser.fullName != nil {
                        Text("@\(username)")
                            .font(.system(size: 14))
                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                    }
                }
                
                Spacer()
                
                Button(action: {
                    // Stop propagation to prevent navigation when removing
                    onRemove()
                }) {
                    Image(systemName: "person.badge.minus")
                        .font(.system(size: 18))
                        .foregroundColor(Color(red: 255/255, green: 68/255, blue: 68/255))
                        .padding(10)
                        .background(Color(red: 255/255, green: 68/255, blue: 68/255).opacity(0.1))
                        .clipShape(Circle())
                }
                .buttonStyle(PlainButtonStyle()) // Prevent button from interfering with NavigationLink
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.05))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle()) // Make the entire row tappable without button styling
    }
}

struct FriendRequestRow: View {
    let friendship: FriendshipItem
    let currentUserId: String?
    let isIncoming: Bool
    let onAccept: (() -> Void)?
    let onDecline: (() -> Void)?
    let onCancel: (() -> Void)?
    
    var body: some View {
        NavigationLink(destination: ProfileView(targetUserId: friendship.otherUserId)) {
            HStack(spacing: 12) {
                CachedAsyncImage(url: URL(string: friendship.otherUser.avatarUrl ?? "")) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                            .frame(width: 48, height: 48)
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        Image(systemName: "person.circle.fill")
                            .foregroundColor(.gray)
                    @unknown default:
                        Image(systemName: "person.circle.fill")
                            .foregroundColor(.gray)
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(friendship.otherUser.fullName ?? friendship.otherUser.username ?? "Unknown")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                    
                    if let username = friendship.otherUser.username, friendship.otherUser.fullName != nil {
                        Text("@\(username)")
                            .font(.system(size: 14))
                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                    }
                }
                
                Spacer()
                
                if isIncoming, let onAccept = onAccept, let onDecline = onDecline {
                    HStack(spacing: 8) {
                        Button(action: {
                            // Stop propagation to prevent navigation when declining
                            onDecline()
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(Color(red: 255/255, green: 68/255, blue: 68/255))
                                .frame(width: 36, height: 36)
                                .background(Color(red: 255/255, green: 68/255, blue: 68/255).opacity(0.1))
                                .clipShape(Circle())
                        }
                        .buttonStyle(PlainButtonStyle()) // Prevent button from interfering with NavigationLink
                        
                        Button(action: {
                            // Stop propagation to prevent navigation when accepting
                            onAccept()
                        }) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 36, height: 36)
                                .background(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 76/255, green: 175/255, blue: 80/255),
                                            Color(red: 69/255, green: 160/255, blue: 73/255)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .clipShape(Circle())
                        }
                        .buttonStyle(PlainButtonStyle()) // Prevent button from interfering with NavigationLink
                    }
                } else if let onCancel = onCancel {
                    Button(action: {
                        // Stop propagation to prevent navigation when canceling
                        onCancel()
                    }) {
                        Text("Cancel")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color(red: 255/255, green: 165/255, blue: 0/255))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color(red: 255/255, green: 165/255, blue: 0/255).opacity(0.1))
                            .cornerRadius(12)
                    }
                    .buttonStyle(PlainButtonStyle()) // Prevent button from interfering with NavigationLink
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.05))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle()) // Make the entire row tappable without button styling
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundColor(Color(red: 68/255, green: 68/255, blue: 68/255))
                .padding(.top, 40)
            
            Text(title)
                .font(.monumentExtended(size: 18))
                .foregroundColor(Color(red: 102/255, green: 102/255, blue: 102/255))
            
            Text(message)
                .font(.system(size: 14))
                .foregroundColor(Color(red: 68/255, green: 68/255, blue: 68/255))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Floating Action Buttons

struct FloatingActionButtons: View {
    let onAdd: () -> Void
    let onEdit: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Button(action: onAdd) {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 20))
                    Text("Add")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                .cornerRadius(10)
                .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
            }
            
            Button(action: onEdit) {
                HStack(spacing: 6) {
                    Image(systemName: "pencil")
                        .font(.system(size: 20))
                    Text("Edit")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                .cornerRadius(10)
                .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
            }
        }
    }
}

// MARK: - Editing Mode Bar

struct EditingModeBar: View {
    let profileBackgroundColor: String
    let onColorPicker: () -> Void
    let onAdd: () -> Void
    let onDone: () -> Void
    
    var body: some View {
        HStack(spacing: 20) {
            Button(action: onColorPicker) {
                Circle()
                    .fill(Color(hex: profileBackgroundColor) ?? .black)
                    .frame(width: 40, height: 40)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.3), lineWidth: 2)
                    )
            }
            
            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 24))
                    .foregroundColor(.black)
                    .frame(width: 60, height: 60)
                    .background(Color.white)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
            }
            
            Button(action: onDone) {
                Text("Done")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color.black)
                    .cornerRadius(20)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color(red: 229/255, green: 229/255, blue: 229/255))
        .cornerRadius(20)
    }
}

// MARK: - QR Code Generation Extension

import CoreImage

extension String {
    /// Generate a crisp, transparent QR code image from a string
    /// - Parameter scale: Scale factor for the QR code (higher = better quality, default: 10.0)
    /// - Returns: UIImage with transparent background, or nil if generation fails
    func generateQRCode(scale: CGFloat = 10.0) -> UIImage? {
        // 1. Convert string to data
        guard let data = self.data(using: .ascii) else { return nil }
        
        // 2. Create the CoreImage filter
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        
        // "H" = High error correction. Allows the code to be readable even if slightly obstructed
        // or if you want to overlay a small logo in the middle later.
        filter.setValue("H", forKey: "inputCorrectionLevel")
        
        guard let qrImage = filter.outputImage else { return nil }
        
        // 3. SCALE IT UP
        // CoreImage generates a 1x1 point image. If you just display it, it blurs.
        // We must apply a transform to scale it up cleanly (nearest neighbor).
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let scaledImage = qrImage.transformed(by: transform)
        
        // 4. Make Background Transparent
        // This filter turns White to Transparent and Black to Opaque.
        // Use this to overlay the QR code on a colorful background.
        guard let maskFilter = CIFilter(name: "CIMaskToAlpha") else { return nil }
        maskFilter.setValue(scaledImage, forKey: kCIInputImageKey)
        
        guard let transparentImage = maskFilter.outputImage else { return nil }
        
        // 5. Convert to UIImage
        let context = CIContext()
        if let cgImage = context.createCGImage(transparentImage, from: transparentImage.extent) {
            return UIImage(cgImage: cgImage)
        }
        
        return nil
    }
}


// Continue with modal views in next file...
