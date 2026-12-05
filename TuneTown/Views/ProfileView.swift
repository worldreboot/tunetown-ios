import SwiftUI
import Supabase
import PhotosUI

enum ProfileTab {
    case space
    case recent
}

struct ProfileView: View {
    var targetUserId: String? = nil
    var onSettingsPress: (() -> Void)? = nil
    
    @Environment(\.dismiss) private var dismiss
    
    @State private var activeTab: ProfileTab = .space
    @State private var profile: ProfileData?
    @State private var loading = true
    @State private var currentUserId: String?
    @State private var showCreateModal = false
    @State private var showTileModal = false
    @State private var showArtistSelection = false
    @State private var showSongSelection = false
    @State private var showAlbumSelection = false
    @State private var showColorPicker = false
    @State private var showAlbumBackgroundColorPicker = false
    @State private var showAlbumIconColorPicker = false
    @State private var showAlbumBackgroundImagePicker = false
    @State private var showProfileBackgroundColorPicker = false
    @State private var showDropdown = false
    @State private var pendingTileType: String? = nil
    @State private var isTransitioningToChildModal = false
    @State private var pendingPicturePicker = false
    
    @State private var selectedTileType: String = ""
    @State private var userArtists: [ArtistOption] = []
    @State private var userSongs: [SongOption] = []
    @State private var userAlbums: [AlbumOption] = []
    @State private var selectedArtist: ArtistOption?
    @State private var selectedSong: SongOption?
    @State private var selectedAlbum: AlbumOption?
    @State private var selectedPicture: UIImage?
    @State private var showPicturePicker = false
    @State private var albumBackgroundImage: SongOption?
    
    @State private var artistTextColor = "#FFFFFF"
    @State private var albumBackgroundColor = "#2A2A2A"
    @State private var albumIconColor = "#7F6CFF"
    @State private var profileBackgroundColor = "#000000"
    
    @State private var spaceTiles: [SpaceTile] = []
    @State private var isSavingTile = false
    @State private var isEditingMode = false
    @State private var isBlocked = false
    @State private var reportTarget: ModerationTarget?
    @State private var blockTarget: ModerationTarget?
    @State private var actionLoading = false
    
    @State private var artistSearchQuery = ""
    @State private var songSearchQuery = ""
    @State private var albumSearchQuery = ""
    
    @State private var draggingTileId: String?
    @State private var dragOffset: CGSize = .zero
    
    // Grid layout constants
    private let numColumns = 2
    private let tileGap: CGFloat = 8
    private let spaceHorizontalPadding: CGFloat = 16
    
    private var spaceTileWidth: CGFloat {
        let screenWidth = UIScreen.main.bounds.width
        let availableWidth = screenWidth - spaceHorizontalPadding
        let totalGapWidth = tileGap * CGFloat(numColumns - 1)
        return floor((availableWidth - totalGapWidth) / CGFloat(numColumns))
    }
    
    private var spaceTileCardHeight: CGFloat {
        spaceTileWidth * 1.5
    }
    
    var body: some View {
        let _ = print("⚪ [DEBUG] ProfileView body computed, showTileModal: \(showTileModal), selectedTileType: '\(selectedTileType)'")
        // Only wrap in NavigationView if this is the main profile view (not pushed via NavigationLink)
        let contentView = ZStack {
            (Color(hex: profileBackgroundColor) ?? Color.black)
                .ignoresSafeArea()
            
            if loading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            } else {
                GeometryReader { geometry in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            // Header
                            ProfileHeader(
                                targetUserId: targetUserId,
                                currentUserId: currentUserId,
                                isBlocked: isBlocked,
                                showDropdown: $showDropdown,
                                onBack: {
                                    // Navigate back if viewing other user's profile
                                    if let targetId = targetUserId, let currentId = currentUserId, targetId != currentId {
                                        dismiss()
                                    }
                                },
                                onSettings: {
                                    onSettingsPress?()
                                },
                                onBlockUser: { userId in
                                    blockTarget = ModerationTarget(
                                        contentType: .profile,
                                        contentId: userId,
                                        userId: userId,
                                        username: profile?.username
                                    )
                                },
                                onUnblockUser: { userId in
                                    Task {
                                        await handleUnblockUser(userId)
                                    }
                                },
                                onReportUser: { userId in
                                    reportTarget = ModerationTarget(
                                        contentType: .profile,
                                        contentId: userId,
                                        userId: userId,
                                        username: profile?.username
                                    )
                                }
                            )
                            .padding(.top, 20)
                            
                            // Profile Picture
                            ProfilePicture(
                                avatarUrl: profile?.avatarUrl,
                                isBlocked: isBlocked && targetUserId != nil && currentUserId != targetUserId
                            )
                            .padding(.top, 20)
                            .padding(.bottom, 20)
                            
                            // Name and Username
                            ProfileName(
                                fullName: profile?.fullName,
                                username: profile?.username
                            )
                            .padding(.bottom, 8)
                            
                            // Bio
                            if let bio = profile?.bio, !bio.isEmpty {
                                Text(bio)
                                    .font(.system(size: 14))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 20)
                                    .padding(.bottom, 30)
                            }
                            
                            JukeboxStationStrip(ownerId: targetUserId ?? currentUserId) // nothing while the jukebox flag is off; your own shows a set-up row while empty
                            VinylShelfStrip(userId: targetUserId)
                            // Navigation Tabs
                            ProfileTabs(activeTab: $activeTab)
                                .padding(.bottom, 20)
                            
                            // Tab Content
                            if activeTab == .space {
                                SpaceContent(
                                    tiles: spaceTiles,
                                    isOwnProfile: targetUserId == nil || currentUserId == targetUserId,
                                    isEmpty: spaceTiles.isEmpty,
                                    isEditingMode: isEditingMode,
                                    spaceTileWidth: spaceTileWidth,
                                    spaceTileCardHeight: spaceTileCardHeight,
                                    tileGap: tileGap,
                                    numColumns: numColumns,
                                    draggingTileId: $draggingTileId,
                                    dragOffset: $dragOffset,
                                    spaceTiles: $spaceTiles,
                                    onDeleteTile: { tileId in
                                        Task {
                                            await handleDeleteTile(tileId)
                                        }
                                    },
                                    onEditTile: { tile in
                                        handleEditTile(tile)
                                    },
                                    onCreatePress: {
                                        showCreateModal = true
                                    },
                                    onTileReorder: { newTiles in
                                        spaceTiles = newTiles
                                    }
                                )
                            } else {
                                // Friends tab
                                FriendsContent()
                            }
                        }
                        .padding(.bottom, {
                            // Tab bar height (60) + safe area + floating button area (if visible) + extra spacing
                            let tabBarHeight: CGFloat = 60
                            let floatingButtonHeight: CGFloat = 120 // Height of floating buttons with padding
                            let editingModeBarHeight: CGFloat = 120 // Height of editing mode bar with padding
                            let extraSpacing: CGFloat = 300 // Very generous spacing to ensure all content is visible
                            
                            // Check if floating buttons are visible
                            let hasFloatingButtons = activeTab == .space && !spaceTiles.isEmpty && (targetUserId == nil || currentUserId == targetUserId)
                            
                            // Calculate base padding
                            var bottomPadding = geometry.safeAreaInsets.bottom + tabBarHeight + extraSpacing
                            
                            // Add floating button height if visible
                            if hasFloatingButtons {
                                if isEditingMode {
                                    bottomPadding += editingModeBarHeight
                                } else {
                                    bottomPadding += floatingButtonHeight
                                }
                            }
                            
                            return bottomPadding
                        }())
                    }
                    .contentShape(Rectangle()) // Ensure the entire content area is scrollable
                }
            }
            
            // Editing Mode Header
            if isEditingMode && (targetUserId == nil || currentUserId == targetUserId) {
                VStack {
                    HStack {
                        Spacer()
                        Text("EDITING MODE")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .background(Color.black)
                            .cornerRadius(20)
                            .overlay(
                                RoundedRectangle(cornerRadius: 20)
                                    .stroke(Color(red: 255/255, green: 107/255, blue: 157/255), lineWidth: 1)
                            )
                        Spacer()
                    }
                    Spacer()
                }
                .padding(.top, 10)
            }
            
            // Floating Action Buttons
            if activeTab == .space && !spaceTiles.isEmpty && (targetUserId == nil || currentUserId == targetUserId) {
                GeometryReader { geometry in
                    VStack {
                        Spacer()
                        if isEditingMode {
                            EditingModeBar(
                                profileBackgroundColor: profileBackgroundColor,
                                onColorPicker: {
                                    showProfileBackgroundColorPicker = true
                                },
                                onAdd: {
                                    showCreateModal = true
                                },
                                onDone: {
                                    Task {
                                        await saveSpaceTilePositions()
                                        await saveProfileBackgroundColor()
                                        isEditingMode = false
                                    }
                                }
                            )
                            .padding(.horizontal, 20)
                            .padding(.bottom, geometry.safeAreaInsets.bottom + 80) // Tab bar height (60) + safe area + padding
                        } else {
                            FloatingActionButtons(
                                onAdd: {
                                    showCreateModal = true
                                },
                                onEdit: {
                                    isEditingMode = true
                                }
                            )
                            .padding(.horizontal, 20)
                            .padding(.bottom, geometry.safeAreaInsets.bottom + 80) // Tab bar height (60) + safe area + padding
                        }
                    }
                }
            } else if activeTab == .space && spaceTiles.isEmpty && (targetUserId == nil || currentUserId == targetUserId) {
                // Welcome card with create button when empty
            }
        }
        .moderationActions(report: $reportTarget, block: $blockTarget) { _ in
            isBlocked = true
            showDropdown = false
        }
        .sheet(isPresented: $showCreateModal, onDismiss: {
            print("🔵 [DEBUG] CreateTileModal dismissed")
            print("🔵 [DEBUG] pendingTileType: \(pendingTileType ?? "nil")")
            // Check for pending selection
            if let tileType = pendingTileType {
                print("🔵 [DEBUG] Found pending tile type: \(tileType)")
                // Clear pending immediately
                pendingTileType = nil
                
                Task { @MainActor in
                    print("🔵 [DEBUG] Task started, waiting 0.3s...")
                    // Wait for dismiss animation
                    try? await Task.sleep(nanoseconds: 300_000_000) // 0.3s
                    
                    print("🔵 [DEBUG] Setting selectedTileType to: \(tileType)")
                    // Update the data AND show the sheet in the same block
                    selectedTileType = tileType
                    print("🔵 [DEBUG] selectedTileType is now: \(selectedTileType)")
                    print("🔵 [DEBUG] Setting showTileModal to true")
                    showTileModal = true
                    print("🔵 [DEBUG] showTileModal is now: \(showTileModal)")
                }
            } else {
                print("🔵 [DEBUG] No pending tile type found")
            }
        }) {
            CreateTileModal(
                onSelectType: { tileType in
                    print("🟢 [DEBUG] CreateTileModal onSelectType called with: \(tileType)")
                    pendingTileType = tileType
                    print("🟢 [DEBUG] pendingTileType set to: \(pendingTileType ?? "nil")")
                    print("🟢 [DEBUG] Setting showCreateModal to false")
                    showCreateModal = false
                }
            )
        }
        .sheet(isPresented: $showTileModal, onDismiss: {
            print("🟡 [DEBUG] TileCreationModal dismissed")
            print("🟡 [DEBUG] isTransitioningToChildModal: \(isTransitioningToChildModal)")
            print("🟡 [DEBUG] pendingPicturePicker: \(pendingPicturePicker)")
            print("🟡 [DEBUG] Other modals state - showCreateModal: \(showCreateModal), showArtistSelection: \(showArtistSelection), showSongSelection: \(showSongSelection), showAlbumSelection: \(showAlbumSelection), showAlbumBackgroundImagePicker: \(showAlbumBackgroundImagePicker), showColorPicker: \(showColorPicker), showAlbumBackgroundColorPicker: \(showAlbumBackgroundColorPicker), showAlbumIconColorPicker: \(showAlbumIconColorPicker)")
            
            // If we're pending the picture picker, show it after a delay
            if pendingPicturePicker {
                pendingPicturePicker = false
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                    print("🟣 [DEBUG] Showing picture picker after TileCreationModal dismissed")
                    showPicturePicker = true
                }
            }
            
            // Reset selectedTileType only when TileCreationModal is dismissed AND we're not transitioning to a child modal
            // Don't clear it if we're transitioning to a child modal (color picker, selection modals, picture picker, etc.)
            if !isTransitioningToChildModal && !showCreateModal && !showArtistSelection && !showSongSelection && !showAlbumSelection && !showAlbumBackgroundImagePicker && !showColorPicker && !showAlbumBackgroundColorPicker && !showAlbumIconColorPicker && !showPicturePicker && !pendingPicturePicker {
                print("🟡 [DEBUG] Clearing selectedTileType - no child modals are showing and not transitioning")
                selectedTileType = ""
            } else {
                print("🟡 [DEBUG] Preserving selectedTileType - transitioning to child modal or child modal is showing")
            }
        }) {
            let _ = print("🟠 [DEBUG] TileCreationModal sheet body closure evaluated")
            let _ = print("🟠 [DEBUG] selectedTileType at sheet construction: '\(selectedTileType)' (isEmpty: \(selectedTileType.isEmpty))")
            let _ = print("🟠 [DEBUG] showTileModal value: \(showTileModal)")
            TileCreationModal(
                tileType: selectedTileType,
                selectedArtist: $selectedArtist,
                selectedSong: $selectedSong,
                selectedAlbum: $selectedAlbum,
                selectedPicture: $selectedPicture,
                albumBackgroundImage: $albumBackgroundImage,
                artistTextColor: $artistTextColor,
                albumBackgroundColor: $albumBackgroundColor,
                albumIconColor: $albumIconColor,
                showPicturePicker: $showPicturePicker,
                onBack: {
                    print("🔵 [DEBUG] TileCreationModal back button pressed")
                    showTileModal = false
                    Task { @MainActor in
                        // Small delay to ensure TileCreationModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        // Go back to CreateTileModal
                        print("🔵 [DEBUG] Reopening CreateTileModal after TileCreationModal back")
                        showCreateModal = true
                    }
                },
                onChooseArtist: {
                    isTransitioningToChildModal = true
                    showTileModal = false
                    Task { @MainActor in
                        // Small delay to ensure TileCreationModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        showArtistSelection = true
                        // Reset flag after a short delay to allow modal to open
                        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
                        isTransitioningToChildModal = false
                    }
                },
                onChooseSong: {
                    isTransitioningToChildModal = true
                    showTileModal = false
                    Task { @MainActor in
                        // Small delay to ensure TileCreationModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        showSongSelection = true
                        // Reset flag after a short delay to allow modal to open
                        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
                        isTransitioningToChildModal = false
                    }
                },
                onChooseAlbum: {
                    isTransitioningToChildModal = true
                    showTileModal = false
                    Task { @MainActor in
                        // Small delay to ensure TileCreationModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        showAlbumSelection = true
                        // Reset flag after a short delay to allow modal to open
                        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
                        isTransitioningToChildModal = false
                    }
                },
                onChoosePicture: {
                    print("🟣 [DEBUG] onChoosePicture called, selectedTileType: '\(selectedTileType)'")
                    isTransitioningToChildModal = true
                    pendingPicturePicker = true
                    showTileModal = false
                    // The picture picker will be shown in the onDismiss handler after the sheet is fully dismissed
                },
                onThemePress: {
                    print("🟣 [DEBUG] onThemePress called, selectedTileType: '\(selectedTileType)'")
                    isTransitioningToChildModal = true
                    showTileModal = false
                    Task { @MainActor in
                        // Small delay to ensure TileCreationModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        if selectedTileType == "Artist" {
                            print("🟣 [DEBUG] Showing color picker for Artist")
                            showColorPicker = true
                        } else if selectedTileType == "Album" {
                            print("🟣 [DEBUG] Showing album background color picker")
                            showAlbumBackgroundColorPicker = true
                        }
                        // Reset flag after a short delay to allow modal to open
                        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
                        isTransitioningToChildModal = false
                    }
                },
                onIconColorPress: {
                    print("🟣 [DEBUG] onIconColorPress called, selectedTileType: '\(selectedTileType)'")
                    isTransitioningToChildModal = true
                    showTileModal = false
                    Task { @MainActor in
                        // Small delay to ensure TileCreationModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        if selectedTileType == "Album" {
                            print("🟣 [DEBUG] Showing album icon color picker")
                            showAlbumIconColorPicker = true
                        }
                        // Reset flag after a short delay to allow modal to open
                        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
                        isTransitioningToChildModal = false
                    }
                },
                onBackgroundImagePress: {
                    isTransitioningToChildModal = true
                    showTileModal = false
                    Task { @MainActor in
                        // Small delay to ensure TileCreationModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        showAlbumBackgroundImagePicker = true
                        // Reset flag after a short delay to allow modal to open
                        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
                        isTransitioningToChildModal = false
                    }
                },
                onSave: {
                    Task {
                        await handleSaveTileToSpace()
                    }
                },
                isSaving: isSavingTile
            )
            .id(selectedTileType) // Force SwiftUI to recreate the view when tile type changes
        }
        .sheet(isPresented: $showArtistSelection) {
            ArtistSelectionModal(
                artists: userArtists,
                searchQuery: $artistSearchQuery,
                selectedArtist: $selectedArtist,
                onBack: {
                    print("🔵 [DEBUG] ArtistSelectionModal back button pressed")
                    print("🔵 [DEBUG] selectedTileType when back pressed: '\(selectedTileType)' (isEmpty: \(selectedTileType.isEmpty))")
                    showArtistSelection = false
                    Task { @MainActor in
                        // Small delay to ensure ArtistSelectionModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        if !selectedTileType.isEmpty {
                            print("🔵 [DEBUG] Reopening TileCreationModal after ArtistSelectionModal back, selectedTileType: '\(selectedTileType)'")
                            showTileModal = true
                        } else {
                            print("🔵 [DEBUG] Cannot reopen TileCreationModal - selectedTileType is empty")
                        }
                    }
                },
                onSelect: { artist in
                    selectedArtist = artist
                    showArtistSelection = false
                    Task { @MainActor in
                        // Small delay to ensure ArtistSelectionModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        showTileModal = true
                    }
                }
            )
            .task {
                // Fetch data when the sheet actually opens
                if userArtists.isEmpty {
                    await fetchUserArtists()
                }
            }
        }
        .sheet(isPresented: $showSongSelection) {
            SongSelectionModal(
                songs: userSongs,
                searchQuery: $songSearchQuery,
                selectedSong: $selectedSong,
                cardWidth: spaceTileWidth,
                cardHeight: spaceTileCardHeight,
                onBack: {
                    print("🔵 [DEBUG] SongSelectionModal back button pressed")
                    print("🔵 [DEBUG] selectedTileType when back pressed: '\(selectedTileType)' (isEmpty: \(selectedTileType.isEmpty))")
                    showSongSelection = false
                    Task { @MainActor in
                        // Small delay to ensure SongSelectionModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        if !selectedTileType.isEmpty {
                            print("🔵 [DEBUG] Reopening TileCreationModal after SongSelectionModal back, selectedTileType: '\(selectedTileType)'")
                            showTileModal = true
                        } else {
                            print("🔵 [DEBUG] Cannot reopen TileCreationModal - selectedTileType is empty")
                        }
                    }
                },
                onSelect: { song in
                    selectedSong = song
                    showSongSelection = false
                    Task { @MainActor in
                        // Small delay to ensure SongSelectionModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        showTileModal = true
                    }
                }
            )
            .task {
                // Fetch data when the sheet actually opens
                if userSongs.isEmpty {
                    await fetchUserSongs()
                }
            }
        }
        .sheet(isPresented: $showAlbumSelection) {
            AlbumSelectionModal(
                albums: userAlbums,
                searchQuery: $albumSearchQuery,
                selectedAlbum: $selectedAlbum,
                onBack: {
                    print("🔵 [DEBUG] AlbumSelectionModal back button pressed")
                    print("🔵 [DEBUG] selectedTileType when back pressed: '\(selectedTileType)' (isEmpty: \(selectedTileType.isEmpty))")
                    showAlbumSelection = false
                    Task { @MainActor in
                        // Small delay to ensure AlbumSelectionModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        if !selectedTileType.isEmpty {
                            print("🔵 [DEBUG] Reopening TileCreationModal after AlbumSelectionModal back, selectedTileType: '\(selectedTileType)'")
                            showTileModal = true
                        } else {
                            print("🔵 [DEBUG] Cannot reopen TileCreationModal - selectedTileType is empty")
                        }
                    }
                },
                onSelect: { album in
                    selectedAlbum = album
                    showAlbumSelection = false
                    Task { @MainActor in
                        // Small delay to ensure AlbumSelectionModal is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        showTileModal = true
                    }
                }
            )
            .task {
                // Fetch data when the sheet actually opens
                if userAlbums.isEmpty {
                    await fetchUserAlbums()
                }
            }
        }
        .sheet(isPresented: $showColorPicker) {
            ColorPickerModal(
                title: "Choose Text Color",
                selectedColor: $artistTextColor,
                colors: [
                    "#FFFFFF", "#000000", "#FF0000", "#00FF00", "#0000FF",
                    "#FFFF00", "#FF00FF", "#00FFFF", "#FFA500", "#800080"
                ],
                onDismiss: {
                    print("🟣 [DEBUG] ColorPickerModal dismissed (color selected)")
                    showColorPicker = false
                    // Reopen TileCreationModal after color is selected
                    if !selectedTileType.isEmpty {
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                            print("🟣 [DEBUG] Reopening TileCreationModal after color picker")
                            showTileModal = true
                        }
                    }
                },
                onBack: {
                    print("🟣 [DEBUG] ColorPickerModal back button pressed")
                    print("🟣 [DEBUG] selectedTileType when back pressed: '\(selectedTileType)' (isEmpty: \(selectedTileType.isEmpty))")
                    showColorPicker = false
                    // Always reopen TileCreationModal when back is pressed (if we have a tile type)
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        if !selectedTileType.isEmpty {
                            print("🟣 [DEBUG] Reopening TileCreationModal after back button, selectedTileType: '\(selectedTileType)'")
                            showTileModal = true
                        } else {
                            print("🟣 [DEBUG] Cannot reopen TileCreationModal - selectedTileType is empty")
                        }
                    }
                }
            )
        }
        .sheet(isPresented: $showAlbumBackgroundColorPicker) {
            ColorPickerModal(
                title: "Choose Background Color",
                selectedColor: $albumBackgroundColor,
                colors: [
                    "#2A2A2A", "#000000", "#1A1A1A", "#3A3A3A", "#4A4A4A",
                    "#FF6B6B", "#4ECDC4", "#45B7D1", "#96CEB4", "#FFEAA7",
                    "#DDA0DD", "#98D8C8", "#F7DC6F", "#BB8FCE", "#85C1E9",
                    "#F8C471", "#82E0AA", "#F1948A", "#D7BDE2", "#A9DFBF",
                    "#1E3A8A", "#7C3AED", "#DC2626", "#059669", "#D97706"
                ],
                onDismiss: {
                    print("🟣 [DEBUG] AlbumBackgroundColorPickerModal dismissed (color selected)")
                    showAlbumBackgroundColorPicker = false
                    // Reopen TileCreationModal after color is selected
                    if !selectedTileType.isEmpty {
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                            print("🟣 [DEBUG] Reopening TileCreationModal after album background color picker")
                            showTileModal = true
                        }
                    }
                },
                onBack: {
                    print("🟣 [DEBUG] AlbumBackgroundColorPickerModal back button pressed")
                    print("🟣 [DEBUG] selectedTileType when back pressed: '\(selectedTileType)' (isEmpty: \(selectedTileType.isEmpty))")
                    showAlbumBackgroundColorPicker = false
                    // Always reopen TileCreationModal when back is pressed (if we have a tile type)
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        if !selectedTileType.isEmpty {
                            print("🟣 [DEBUG] Reopening TileCreationModal after back button, selectedTileType: '\(selectedTileType)'")
                            showTileModal = true
                        } else {
                            print("🟣 [DEBUG] Cannot reopen TileCreationModal - selectedTileType is empty")
                        }
                    }
                }
            )
        }
        .sheet(isPresented: $showAlbumIconColorPicker) {
            ColorPickerModal(
                title: "Choose Icon Color",
                selectedColor: $albumIconColor,
                colors: [
                    "#7F6CFF", "#FFFFFF", "#000000", "#FF6B6B", "#4ECDC4", "#45B7D1",
                    "#96CEB4", "#FFEAA7", "#DDA0DD", "#98D8C8", "#F7DC6F", "#BB8FCE",
                    "#85C1E9", "#F8C471", "#82E0AA", "#F1948A", "#D7BDE2", "#A9DFBF",
                    "#1E3A8A", "#7C3AED", "#DC2626", "#059669", "#D97706", "#F59E0B"
                ],
                onDismiss: {
                    print("🟣 [DEBUG] AlbumIconColorPickerModal dismissed (color selected)")
                    showAlbumIconColorPicker = false
                    // Reopen TileCreationModal after color is selected
                    if !selectedTileType.isEmpty {
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                            print("🟣 [DEBUG] Reopening TileCreationModal after album icon color picker")
                            showTileModal = true
                        }
                    }
                },
                onBack: {
                    print("🟣 [DEBUG] AlbumIconColorPickerModal back button pressed")
                    print("🟣 [DEBUG] selectedTileType when back pressed: '\(selectedTileType)' (isEmpty: \(selectedTileType.isEmpty))")
                    showAlbumIconColorPicker = false
                    // Always reopen TileCreationModal when back is pressed (if we have a tile type)
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        if !selectedTileType.isEmpty {
                            print("🟣 [DEBUG] Reopening TileCreationModal after back button, selectedTileType: '\(selectedTileType)'")
                            showTileModal = true
                        } else {
                            print("🟣 [DEBUG] Cannot reopen TileCreationModal - selectedTileType is empty")
                        }
                    }
                }
            )
        }
        .sheet(isPresented: $showProfileBackgroundColorPicker) {
            ProfileBackgroundColorPickerModal(
                selectedColor: $profileBackgroundColor,
                onDismiss: {
                    showProfileBackgroundColorPicker = false
                }
            )
        }
        .sheet(isPresented: $showAlbumBackgroundImagePicker) {
            SongSelectionModal(
                songs: userSongs,
                searchQuery: $songSearchQuery,
                selectedSong: Binding(
                    get: { albumBackgroundImage },
                    set: { newSong in
                        albumBackgroundImage = newSong
                    }
                ),
                cardWidth: spaceTileWidth,
                cardHeight: spaceTileCardHeight,
                onBack: {
                    print("🔵 [DEBUG] AlbumBackgroundImagePicker back button pressed")
                    print("🔵 [DEBUG] selectedTileType when back pressed: '\(selectedTileType)' (isEmpty: \(selectedTileType.isEmpty))")
                    showAlbumBackgroundImagePicker = false
                    Task { @MainActor in
                        // Small delay to ensure AlbumBackgroundImagePicker is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        if !selectedTileType.isEmpty {
                            print("🔵 [DEBUG] Reopening TileCreationModal after AlbumBackgroundImagePicker back, selectedTileType: '\(selectedTileType)'")
                            showTileModal = true
                        } else {
                            print("🔵 [DEBUG] Cannot reopen TileCreationModal - selectedTileType is empty")
                        }
                    }
                },
                onSelect: { song in
                    albumBackgroundImage = song
                    showAlbumBackgroundImagePicker = false
                    Task { @MainActor in
                        // Small delay to ensure AlbumBackgroundImagePicker is fully dismissed
                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                        showTileModal = true
                    }
                },
                title: "Choose Background Image"
            )
            .task {
                // Reuse existing song data if available, otherwise fetch
                if userSongs.isEmpty {
                    await fetchUserSongs()
                }
            }
        }
        .photosPicker(
            isPresented: $showPicturePicker,
            selection: Binding(
                get: { nil as PhotosPickerItem? },
                set: { newItem in
                    Task {
                        if let newItem = newItem {
                            if let data = try? await newItem.loadTransferable(type: Data.self),
                               let image = UIImage(data: data) {
                                await MainActor.run {
                                    print("🟣 [DEBUG] Picture selected, reopening TileCreationModal")
                                    selectedPicture = image
                                    showPicturePicker = false
                                    // Reopen TileCreationModal after picture is selected
                                    if !selectedTileType.isEmpty {
                                        Task { @MainActor in
                                            try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                                            print("🟣 [DEBUG] Reopening TileCreationModal after picture selection")
                                            showTileModal = true
                                        }
                                    }
                                }
                            }
                        } else {
                            // User cancelled - reopen TileCreationModal
                            print("🟣 [DEBUG] Picture picker cancelled, reopening TileCreationModal")
                            await MainActor.run {
                                showPicturePicker = false
                                if !selectedTileType.isEmpty {
                                    Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 300_000_000) // 0.3 seconds
                                        print("🟣 [DEBUG] Reopening TileCreationModal after picture picker cancelled")
                                        showTileModal = true
                                    }
                                }
                            }
                        }
                    }
                }
            ),
            matching: .images,
            photoLibrary: .shared()
        )
        .onAppear {
            Task {
                await fetchCurrentUserId()
                await fetchProfile()
                await fetchSpaceTiles()
                
                if let targetUserId = targetUserId, let currentUserId = currentUserId, targetUserId != currentUserId {
                    await checkBlockStatus()
                }
            }
        }
        .navigationBarHidden(true) // Hide the default navigation bar since we have custom header
        .navigationBarBackButtonHidden(true) // Hide the default back button when pushed via NavigationLink
        
        // Conditionally wrap in NavigationView only if this is the main profile view (not pushed)
        Group {
            if targetUserId == nil {
                NavigationView {
                    contentView
                }
            } else {
                contentView
            }
        }
    }
    
    // MARK: - Data Fetching
    
    private func fetchCurrentUserId() async {
        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else { return }
            await MainActor.run {
                currentUserId = user.id.uuidString
            }
        } catch {
            print("Error fetching current user ID: \(error)")
        }
    }
    
    private func fetchProfile() async {
        do {
            let userIdToFetch = targetUserId ?? currentUserId
            
            guard let userIdToFetch = userIdToFetch else {
                await MainActor.run {
                    loading = false
                }
                return
            }
            
            let profileResponse: ProfileData = try await SupabaseManager.client
                .from("profiles")
                .select("id, username, full_name, avatar_url, bio, profile_background_color")
                .eq("id", value: userIdToFetch)
                .single()
                .execute()
                .value
            
            await MainActor.run {
                profile = profileResponse
                if let bgColor = profileResponse.profileBackgroundColor {
                    profileBackgroundColor = bgColor
                }
                loading = false
            }
        } catch {
            print("Error fetching profile: \(error)")
            await MainActor.run {
                loading = false
            }
        }
    }
    
    private func fetchSpaceTiles() async {
        do {
            let userIdToFetch = targetUserId ?? currentUserId
            
            guard let userIdToFetch = userIdToFetch else { return }
            
            // Fetch tiles with ordering - note: Swift Supabase client may need different syntax
            let tilesResponse: [SpaceTile] = try await SupabaseManager.client
                .from("user_space_tiles")
                .select("*")
                .eq("user_id", value: userIdToFetch)
                .order("position_order")
                .order("created_at", ascending: false)
                .execute()
                .value
            
            await MainActor.run {
                spaceTiles = tilesResponse
            }
        } catch {
            print("Error fetching space tiles: \(error)")
        }
    }
    
    private func fetchUserArtists() async {
        do {
            guard let userId = currentUserId else { return }
            
            // Fetch user drops with artist data - filtering manually after fetch
            struct DropArtistData: Codable {
                let artistName: String?
                let artistSpotifyId: String?
                
                enum CodingKeys: String, CodingKey {
                    case artistName = "artist_name"
                    case artistSpotifyId = "artist_spotify_id"
                }
            }
            
            let dropsResponse: [DropArtistData] = try await SupabaseManager.client
                .from("user_drops")
                .select("artist_name, artist_spotify_id")
                .eq("user_id", value: userId)
                .execute()
                .value
            
            // Get unique artists - filter out nulls
            var uniqueArtistsMap: [String: String] = [:]
            for drop in dropsResponse {
                if let artistId = drop.artistSpotifyId,
                   let artistName = drop.artistName,
                   !artistId.isEmpty,
                   !artistName.isEmpty {
                    uniqueArtistsMap[artistId] = artistName
                }
            }
            
            // Fetch artist images from backend artists table
            let artistIds = Array(uniqueArtistsMap.keys)
            var artistImageMap: [String: String?] = [:]
            
            if !artistIds.isEmpty {
                struct ArtistImageResponse: Codable {
                    let spotifyArtistId: String
                    let imageUrl: String?
                    
                    enum CodingKeys: String, CodingKey {
                        case spotifyArtistId = "spotify_artist_id"
                        case imageUrl = "image_url"
                    }
                }
                
                let artistsResponse: [ArtistImageResponse] = try await SupabaseManager.client
                    .from("artists")
                    .select("spotify_artist_id, image_url")
                    .in("spotify_artist_id", values: artistIds)
                    .execute()
                    .value
                
                for artist in artistsResponse {
                    artistImageMap[artist.spotifyArtistId] = artist.imageUrl
                }
            }
            
            // Build ArtistOption array with images from backend
            var artists: [ArtistOption] = []
            for (spotifyId, artistName) in uniqueArtistsMap {
                let imageUrl = artistImageMap[spotifyId] ?? nil
                
                artists.append(ArtistOption(
                    artistName: artistName,
                    artistSpotifyId: spotifyId,
                    imageUrl: imageUrl
                ))
            }
            
            await MainActor.run {
                userArtists = artists
            }
        } catch {
            print("Error fetching user artists: \(error)")
        }
    }
    
    private func fetchUserSongs() async {
        do {
            guard let userId = currentUserId else { return }
            
            // Fetch user drops - filter nulls after fetch
            struct SongResponse: Codable {
                let trackName: String?
                let artistName: String?
                let imageUrl: String?
                let spotifyTrackId: String?
                let rarityTier: String?
                let craftNumber: Int?
                let paletteAlbumSpotifyId: String?
                let backgroundColor: String?
                let borderColor: String?
                let albumArtPalettes: [AlbumArtPalettes]?
                
                enum CodingKeys: String, CodingKey {
                    case trackName = "track_name"
                    case artistName = "artist_name"
                    case imageUrl = "image_url"
                    case spotifyTrackId = "spotify_track_id"
                    case rarityTier = "rarity_tier"
                    case craftNumber = "craft_number"
                    case paletteAlbumSpotifyId = "palette_album_spotify_id"
                    case backgroundColor = "background_color"
                    case borderColor = "border_color"
                    case albumArtPalettes = "album_art_palettes"
                }
                
                init(from decoder: Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    
                    trackName = try container.decodeIfPresent(String.self, forKey: .trackName)
                    artistName = try container.decodeIfPresent(String.self, forKey: .artistName)
                    imageUrl = try container.decodeIfPresent(String.self, forKey: .imageUrl)
                    spotifyTrackId = try container.decodeIfPresent(String.self, forKey: .spotifyTrackId)
                    rarityTier = try container.decodeIfPresent(String.self, forKey: .rarityTier)
                    craftNumber = try container.decodeIfPresent(Int.self, forKey: .craftNumber)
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
            
            let response: [SongResponse] = try await SupabaseManager.client
                .from("user_drops")
                .select("""
                    track_name,
                    artist_name,
                    image_url,
                    spotify_track_id,
                    rarity_tier,
                    craft_number,
                    palette_album_spotify_id,
                    background_color,
                    border_color,
                    album_art_palettes (
                        background_color,
                        border_color
                    )
                """)
                .eq("user_id", value: userId)
                .execute()
                .value
            
            // Process response and create SongOption objects
            // Filter out nulls and process nested album_art_palettes
            var songs: [SongOption] = []
            var seenTrackIds: Set<String> = []
            
            for item in response {
                guard let trackId = item.spotifyTrackId,
                      let trackName = item.trackName,
                      !trackId.isEmpty,
                      !trackName.isEmpty,
                      !seenTrackIds.contains(trackId) else { continue }
                seenTrackIds.insert(trackId)
                
                // Prioritize direct columns, fallback to relation
                let palette: AlbumArtPalettes?
                if let bgColor = item.backgroundColor, let borderCol = item.borderColor {
                    // Use direct columns if available
                    palette = AlbumArtPalettes(
                        backgroundColor: bgColor,
                        borderColor: borderCol
                    )
                } else {
                    // Fallback to relation
                    palette = item.albumArtPalettes?.first
                }
                
                songs.append(SongOption(
                    trackName: trackName,
                    artistName: item.artistName ?? "",
                    imageUrl: item.imageUrl,
                    spotifyTrackId: trackId,
                    rarityTier: item.rarityTier ?? "common",
                    craftNumber: item.craftNumber,
                    albumArtPalettes: palette
                ))
            }
            
            await MainActor.run {
                userSongs = songs
            }
        } catch {
            print("Error fetching user songs: \(error)")
        }
    }
    
    private func fetchUserAlbums() async {
        do {
            guard let userId = currentUserId else { return }
            
            // Fetch albums - filter nulls after fetch
            struct AlbumResponse: Codable {
                let albumName: String?
                let artistName: String?
                let imageUrl: String?
                let paletteAlbumSpotifyId: String?
                
                enum CodingKeys: String, CodingKey {
                    case albumName = "album_name"
                    case artistName = "artist_name"
                    case imageUrl = "image_url"
                    case paletteAlbumSpotifyId = "palette_album_spotify_id"
                }
            }
            
            let response: [AlbumResponse] = try await SupabaseManager.client
                .from("user_drops")
                .select("album_name, artist_name, image_url, palette_album_spotify_id")
                .eq("user_id", value: userId)
                .execute()
                .value
            
            var albums: [AlbumOption] = []
            var seenAlbumKeys: Set<String> = []
            
            for item in response {
                guard let albumName = item.albumName,
                      !albumName.isEmpty else { continue }
                
                // Use palette_album_spotify_id if available, otherwise use composite key (album_name + artist_name)
                let albumId: String
                let albumKey: String
                
                if let paletteId = item.paletteAlbumSpotifyId, !paletteId.isEmpty {
                    albumId = paletteId
                    albumKey = paletteId
                } else {
                    // Use composite key when palette_album_spotify_id is null
                    let artistName = item.artistName ?? ""
                    albumId = "\(albumName)|\(artistName)" // Composite key
                    albumKey = albumId
                }
                
                // Skip if we've already seen this album
                guard !seenAlbumKeys.contains(albumKey) else { continue }
                seenAlbumKeys.insert(albumKey)
                
                albums.append(AlbumOption(
                    albumName: albumName,
                    artistName: item.artistName ?? "",
                    imageUrl: item.imageUrl,
                    paletteAlbumSpotifyId: albumId
                ))
            }
            
            await MainActor.run {
                userAlbums = albums
                print("✅ [DEBUG] Fetched \(albums.count) albums for user")
            }
        } catch {
            print("❌ [ERROR] Error fetching user albums: \(error)")
            await MainActor.run {
                userAlbums = []
            }
        }
    }
    
    private func checkBlockStatus() async {
        guard let blockerId = currentUserId,
              let blockedId = targetUserId,
              blockerId != blockedId else { return }
        
        do {
            struct BlockResponse: Codable {
                let id: Int
            }
            
            let response: [BlockResponse] = try await SupabaseManager.client
                .from("user_blocks")
                .select("*")
                .eq("blocker_user_id", value: blockerId)
                .eq("blocked_user_id", value: blockedId)
                .execute()
                .value
            
            await MainActor.run {
                isBlocked = !response.isEmpty
            }
        } catch {
            print("Error checking block status: \(error)")
        }
    }
    
    // MARK: - Actions
    
    private func handleDeleteTile(_ tileId: String) async {
        do {
            try await SupabaseManager.client
                .from("user_space_tiles")
                .delete()
                .eq("id", value: tileId)
                .execute()
            
            await fetchSpaceTiles()
        } catch {
            print("Error deleting tile: \(error)")
        }
    }
    
    private func handleEditTile(_ tile: SpaceTile) {
        editingTileId = tile.id
        selectedTileType = tile.tileType.capitalized
        
        if tile.tileType == "artist" {
            selectedArtist = ArtistOption(
                artistName: tile.artistName ?? "",
                artistSpotifyId: tile.artistSpotifyId ?? "",
                imageUrl: tile.artistImageUrl
            )
            artistTextColor = tile.textColor ?? "#FFFFFF"
        } else if tile.tileType == "song" {
            // Create SongOption from tile
            if let songName = tile.songName,
               let songSpotifyId = tile.songSpotifyId {
                selectedSong = SongOption(
                    trackName: songName,
                    artistName: tile.artistName ?? "",
                    imageUrl: tile.songImageUrl,
                    spotifyTrackId: songSpotifyId,
                    rarityTier: tile.rarityTier ?? "common",
                    craftNumber: tile.craftNumber,
                    albumArtPalettes: tile.backgroundColor != nil || tile.borderColor != nil ? AlbumArtPalettes(
                        backgroundColor: tile.backgroundColor,
                        borderColor: tile.borderColor
                    ) : nil
                )
            }
        } else if tile.tileType == "album" {
            // Create AlbumOption from tile
            if let albumName = tile.albumName,
               let albumSpotifyId = tile.albumSpotifyId {
                selectedAlbum = AlbumOption(
                    albumName: albumName,
                    artistName: tile.artistName ?? "",
                    imageUrl: tile.albumImageUrl,
                    paletteAlbumSpotifyId: albumSpotifyId
                )
                albumBackgroundColor = tile.backgroundColor ?? "#2A2A2A"
                albumIconColor = tile.iconColor ?? "#7F6CFF"
                
                // Set background image if exists
                if let bgImageUrl = tile.backgroundImageUrl {
                    albumBackgroundImage = SongOption(
                        trackName: "Background Image",
                        artistName: "",
                        imageUrl: bgImageUrl,
                        spotifyTrackId: "",
                        rarityTier: "common",
                        craftNumber: nil,
                        albumArtPalettes: nil
                    )
                }
            }
        } else if tile.tileType == "picture" {
            // Handle picture edit - load image from URL if possible
            // Note: For editing, we'd need to download the image
            // For now, just reset so user can choose a new one
            selectedPicture = nil
        }
        
        showTileModal = true
    }
    
    @State private var editingTileId: String?
    
    private func handleSaveTileToSpace() async {
        await MainActor.run {
            isSavingTile = true
        }
        
        do {
            guard let userId = currentUserId else { return }
            
            var tileData: [String: AnyCodable] = [
                "user_id": AnyCodable(userId),
                "tile_type": AnyCodable(selectedTileType.lowercased())
            ]
            
            // Add type-specific data
            if selectedTileType == "Artist", let artist = selectedArtist {
                tileData["artist_name"] = AnyCodable(artist.artistName)
                tileData["artist_spotify_id"] = AnyCodable(artist.artistSpotifyId)
                if let imageUrl = artist.imageUrl {
                    tileData["artist_image_url"] = AnyCodable(imageUrl)
                }
                tileData["text_color"] = AnyCodable(artistTextColor)
            } else if selectedTileType == "Song", let song = selectedSong {
                tileData["song_name"] = AnyCodable(song.trackName)
                tileData["artist_name"] = AnyCodable(song.artistName)
                tileData["song_spotify_id"] = AnyCodable(song.spotifyTrackId)
                if let imageUrl = song.imageUrl {
                    tileData["song_image_url"] = AnyCodable(imageUrl)
                }
                tileData["rarity_tier"] = AnyCodable(song.rarityTier)
                if let craftNumber = song.craftNumber {
                    tileData["craft_number"] = AnyCodable(craftNumber)
                }
                if let bgColor = song.albumArtPalettes?.backgroundColor {
                    tileData["background_color"] = AnyCodable(bgColor)
                }
                if let borderColor = song.albumArtPalettes?.borderColor {
                    tileData["border_color"] = AnyCodable(borderColor)
                }
            } else if selectedTileType == "Album", let album = selectedAlbum {
                tileData["album_name"] = AnyCodable(album.albumName)
                tileData["artist_name"] = AnyCodable(album.artistName)
                tileData["album_spotify_id"] = AnyCodable(album.paletteAlbumSpotifyId)
                if let imageUrl = album.imageUrl {
                    tileData["album_image_url"] = AnyCodable(imageUrl)
                }
                tileData["background_color"] = AnyCodable(albumBackgroundColor)
                tileData["icon_color"] = AnyCodable(albumIconColor)
                if let bgImageUrl = albumBackgroundImage?.imageUrl {
                    tileData["background_image_url"] = AnyCodable(bgImageUrl)
                }
            } else if selectedTileType == "Picture", let picture = selectedPicture {
                // Upload picture to Supabase storage first
                guard let imageData = picture.jpegData(compressionQuality: 0.8) else {
                    print("Error: Could not convert image to JPEG data")
                    await MainActor.run {
                        isSavingTile = false
                    }
                    return
                }
                
                // Get the authenticated user's ID from the session to ensure it matches auth.uid()
                guard let session = try? await SupabaseManager.client.auth.session else {
                    print("🔴 [DEBUG] Error: User not authenticated")
                    await MainActor.run {
                        isSavingTile = false
                    }
                    return
                }
                
                // Convert UUID to lowercase to match PostgreSQL's UUID::text conversion
                // PostgreSQL converts UUIDs to lowercase when casting to text, which the RLS policy uses
                let authenticatedUserId = session.user.id.uuidString.lowercased()
                let fileExt = "jpg"
                let fileName = "\(Date().timeIntervalSince1970)_\(UUID().uuidString).\(fileExt)"
                let filePath = "\(authenticatedUserId)/\(fileName)"
                
                print("🟢 [DEBUG] Uploading picture - authenticatedUserId: \(authenticatedUserId)")
                print("🟢 [DEBUG] Uploading picture - filePath: \(filePath)")
                
                // Upload to Supabase storage
                do {
                    try await SupabaseManager.client.storage
                        .from("images")
                        .upload(path: filePath, file: imageData, options: FileOptions(contentType: "image/jpeg", upsert: false))
                    
                    // Get public URL from Supabase storage (this is the URL others can access)
                    let publicUrl = try SupabaseManager.client.storage
                        .from("images")
                        .getPublicURL(path: filePath)
                    
                    print("🟢 [DEBUG] Picture uploaded successfully")
                    print("🟢 [DEBUG] Public URL: \(publicUrl.absoluteString)")
                    print("🟢 [DEBUG] Saving public URL to database (not local URI)")
                    
                    // Save the Supabase public URL to the database so others can see the image
                    tileData["picture_url"] = AnyCodable(publicUrl.absoluteString)
                    tileData["picture_name"] = AnyCodable("Custom Picture")
                } catch {
                    print("Error uploading picture: \(error)")
                    await MainActor.run {
                        isSavingTile = false
                    }
                    return
                }
            }
            
            // If editing, update existing tile instead of creating new one
            if let tileId = editingTileId {
                try await SupabaseManager.client
                    .from("user_space_tiles")
                    .update(tileData)
                    .eq("id", value: tileId)
                    .execute()
            } else {
                // Create new tile
                tileData["created_at"] = AnyCodable(ISO8601DateFormatter().string(from: Date()))
                
                try await SupabaseManager.client
                    .from("user_space_tiles")
                    .insert(tileData)
                    .execute()
            }
            
            await fetchSpaceTiles()
            
            await MainActor.run {
                showTileModal = false
                showCreateModal = false
                isSavingTile = false
                editingTileId = nil
                // Reset selections
                selectedTileType = ""
                selectedArtist = nil
                selectedSong = nil
                selectedAlbum = nil
                selectedPicture = nil
                albumBackgroundImage = nil
            }
        } catch {
            print("Error saving tile: \(error)")
            await MainActor.run {
                isSavingTile = false
            }
        }
    }
    
    private func saveSpaceTilePositions() async {
        // Update position_order for each tile based on current order
        for (index, tile) in spaceTiles.enumerated() {
            do {
                try await SupabaseManager.client
                    .from("user_space_tiles")
                    .update(["position_order": index])
                    .eq("id", value: tile.id)
                    .execute()
            } catch {
                print("Error updating tile position: \(error)")
            }
        }
    }
    
    private func saveProfileBackgroundColor() async {
        guard let userId = currentUserId else { return }
        
        do {
            try await SupabaseManager.client
                .from("profiles")
                .update(["profile_background_color": profileBackgroundColor])
                .eq("id", value: userId)
                .execute()
        } catch {
            print("Error saving background color: \(error)")
        }
    }
    
    private func handleBlockUser(_ userId: String) async {
        guard let blockerId = currentUserId else { return }
        
        await MainActor.run {
            actionLoading = true
        }
        
        do {
            _ = blockerId
            try await ModerationService.shared.block(userId, username: profile?.username)
            
            await MainActor.run {
                isBlocked = true
                actionLoading = false
                showDropdown = false
            }
            
            // Show success alert
            await MainActor.run {
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let rootViewController = windowScene.windows.first?.rootViewController {
                    let alert = UIAlertController(
                        title: "User Blocked",
                        message: "This user has been blocked successfully. You will no longer see their content.",
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    rootViewController.present(alert, animated: true)
                }
            }
        } catch {
            print("Error blocking user: \(error)")
            await MainActor.run {
                actionLoading = false
                
                // Show error alert
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let rootViewController = windowScene.windows.first?.rootViewController {
                    let alert = UIAlertController(
                        title: "Error",
                        message: "Failed to block user. Please try again.",
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    rootViewController.present(alert, animated: true)
                }
            }
        }
    }
    
    private func handleUnblockUser(_ userId: String) async {
        guard let blockerId = currentUserId else { return }
        
        await MainActor.run {
            actionLoading = true
        }
        
        do {
            _ = blockerId
            try await ModerationService.shared.unblock(userId)
            
            await MainActor.run {
                isBlocked = false
                actionLoading = false
                showDropdown = false
            }
        } catch {
            print("Error unblocking user: \(error)")
            await MainActor.run {
                actionLoading = false
            }
        }
    }
    
}

// MARK: - Supporting Views

// Continue in next message due to length...
