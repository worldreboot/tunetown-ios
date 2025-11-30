import SwiftUI
import Contacts
import Supabase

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
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .empty:
                            ProgressView()
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        case .failure:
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
                                await onDeleteTile(tile.id)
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
        ZStack(alignment: .bottomLeading) {
            if let imageUrl = tile.artistImageUrl, let url = URL(string: imageUrl) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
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
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
            }
        }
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
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .opacity(0.3)
                    }
                }
            }
            
            if let albumImageUrl = tile.albumImageUrl, let url = URL(string: albumImageUrl) {
                AsyncImage(url: url) { phase in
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
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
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

struct FriendsContent: View {
    @State private var searchText = ""
    @State private var contactsPermissionStatus: CNAuthorizationStatus = .notDetermined
    @State private var showShareSheet = false
    @State private var currentUserId: String?
    @State private var qrCodeImage: UIImage?
    
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                // Search Bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                        .padding(.leading, 16)
                    
                    TextField("Find friends", text: $searchText)
                        .foregroundColor(.white)
                        .font(.system(size: 16))
                    
                    if !searchText.isEmpty {
                        Button(action: {
                            searchText = ""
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
                VStack(spacing: 12) {
                    Button(action: {
                        openInstagramInvite()
                    }) {
                        HStack {
                            // Instagram gradient icon
                            ZStack {
                                LinearGradient(
                                    colors: [Color(red: 1.0, green: 0.4, blue: 0.0), Color(red: 0.8, green: 0.2, blue: 0.6)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(.white)
                            }
                            .frame(width: 32, height: 32)
                            .cornerRadius(8)
                            
                            Text("invite friends from Instagram")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                            Spacer()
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
                            // Instagram gradient icon
                            ZStack {
                                LinearGradient(
                                    colors: [Color(red: 1.0, green: 0.4, blue: 0.0), Color(red: 0.8, green: 0.2, blue: 0.6)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(.white)
                            }
                            .frame(width: 32, height: 32)
                            .cornerRadius(8)
                            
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
                }
                
                // Connect Contacts Card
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
        .onAppear {
            checkContactsPermission()
            fetchCurrentUserId()
        }
    }
    
    private func fetchCurrentUserId() {
        Task {
            do {
                guard let user = try? await SupabaseManager.client.auth.session.user else { return }
                await MainActor.run {
                    currentUserId = user.id.uuidString
                    // Load QR code after user ID is available
                    loadQRCodeImage()
                }
            } catch {
                print("Error fetching current user ID: \(error)")
            }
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
                    // Navigate to contacts screen or show contacts
                } else {
                    contactsPermissionStatus = .denied
                }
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
        // Share QR code to Instagram Stories
        // The share sheet will show Instagram Stories as an option if installed
        shareQRCodeToInstagramStories()
    }
    
    private func loadQRCodeImage() {
        Task {
            // TODO: Implement QR code generation
            // For now, this is a placeholder that will be implemented later
            // The QR code should contain the invite link: https://tune64.app/invite?referrerId=\(userId)
            
            guard let userId = currentUserId else {
                // Wait for user ID if not available yet
                return
            }
            
            // Placeholder: Generate or load QR code image
            // This will be implemented later with actual QR code generation
            // For now, create a placeholder image
            await MainActor.run {
                // Create a placeholder image (will be replaced with actual QR code)
                let size = CGSize(width: 1080, height: 1080) // Instagram Stories size
                let renderer = UIGraphicsImageRenderer(size: size)
                let placeholderImage = renderer.image { context in
                    // White background
                    UIColor.white.setFill()
                    context.fill(CGRect(origin: .zero, size: size))
                    
                    // Placeholder text
                    let text = "QR Code\n(Coming Soon)"
                    let attributes: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 48, weight: .bold),
                        .foregroundColor: UIColor.black
                    ]
                    let attributedString = NSAttributedString(string: text, attributes: attributes)
                    let textSize = attributedString.size()
                    let textRect = CGRect(
                        x: (size.width - textSize.width) / 2,
                        y: (size.height - textSize.height) / 2,
                        width: textSize.width,
                        height: textSize.height
                    )
                    attributedString.draw(in: textRect)
                }
                qrCodeImage = placeholderImage
            }
        }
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
        // First, try to open Instagram DMs directly
        // This opens the user's Instagram Direct Message inbox
        if let url = URL(string: "instagram://direct-inbox") {
            if UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                // Note: This opens DMs but doesn't pre-fill the QR code
                // The user can then manually share the QR code from the Stories share
                return
            }
        }
        
        // Fallback: If Instagram app is not installed, use share sheet
        // This allows sharing the QR code, and Instagram will appear as an option
        guard let qrImage = qrCodeImage else {
            // If no QR code yet, load it first
            loadQRCodeImage()
            // Then try again after a short delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                openInstagramDM()
            }
            return
        }
        
        // Use native share sheet with QR code image
        // Users can select Instagram and choose "Send in Direct Message"
        let activityVC = UIActivityViewController(
            activityItems: [qrImage],
            applicationActivities: nil
        )
        
        // Exclude some activities that don't make sense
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

// Continue with modal views in next file...

