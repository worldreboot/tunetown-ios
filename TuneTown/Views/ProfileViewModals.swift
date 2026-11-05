import SwiftUI
import PhotosUI

// MARK: - Create Tile Modal

struct CreateTileModal: View {
    let onSelectType: (String) -> Void
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(red: 16/255, green: 18/255, blue: 26/255)
                    .ignoresSafeArea()
                
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        SectionHeader(title: "MUSIC")
                        
                        VStack(spacing: 0) {
                            CreateTileRow(
                                icon: "person",
                                title: "Artist",
                                subtitle: "Add an artist tile",
                                color: Color(red: 127/255, green: 108/255, blue: 255/255),
                                action: { onSelectType("Artist") }
                            )
                            Divider().background(Color(red: 47/255, green: 50/255, blue: 72/255))
                            
                            CreateTileRow(
                                icon: "music.note",
                                title: "Song",
                                subtitle: "Add a song tile",
                                color: Color(red: 127/255, green: 108/255, blue: 255/255),
                                action: { onSelectType("Song") }
                            )
                            Divider().background(Color(red: 47/255, green: 50/255, blue: 72/255))
                            
                            CreateTileRow(
                                icon: "disc",
                                title: "Album",
                                subtitle: "Add an album tile",
                                color: Color(red: 127/255, green: 108/255, blue: 255/255),
                                action: { onSelectType("Album") }
                            )
                        }
                        .background(Color(red: 30/255, green: 33/255, blue: 51/255))
                        .cornerRadius(18)
                        
                        SectionHeader(title: "OTHER")
                        
                        VStack(spacing: 0) {
                            CreateTileRow(
                                icon: "photo",
                                title: "Picture",
                                subtitle: "Add a picture tile",
                                color: Color(red: 127/255, green: 108/255, blue: 255/255),
                                action: { onSelectType("Picture") }
                            )
                        }
                        .background(Color(red: 30/255, green: 33/255, blue: 51/255))
                        .cornerRadius(18)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 40)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Create Tile")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct SectionHeader: View {
    let title: String
    
    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold, design: .default))
            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
            .kerning(1.1)
    }
}

struct CreateTileRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(color)
                    .frame(width: 44, height: 44)
                    .background(Color(red: 41/255, green: 44/255, blue: 67/255))
                    .cornerRadius(12)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 20))
                    .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - Tile Creation Modal

struct TileCreationModal: View {
    let tileType: String
    @Binding var selectedArtist: ArtistOption?
    @Binding var selectedSong: SongOption?
    @Binding var selectedAlbum: AlbumOption?
    @Binding var selectedPicture: UIImage?
    @Binding var albumBackgroundImage: SongOption?
    @Binding var artistTextColor: String
    @Binding var albumBackgroundColor: String
    @Binding var albumIconColor: String
    @Binding var showPicturePicker: Bool
    
    let onBack: () -> Void
    let onChooseArtist: () -> Void
    let onChooseSong: () -> Void
    let onChooseAlbum: () -> Void
    let onChoosePicture: () -> Void
    let onThemePress: () -> Void
    let onIconColorPress: () -> Void
    let onBackgroundImagePress: () -> Void
    let onSave: () -> Void
    let isSaving: Bool
    
    init(
        tileType: String,
        selectedArtist: Binding<ArtistOption?>,
        selectedSong: Binding<SongOption?>,
        selectedAlbum: Binding<AlbumOption?>,
        selectedPicture: Binding<UIImage?>,
        albumBackgroundImage: Binding<SongOption?>,
        artistTextColor: Binding<String>,
        albumBackgroundColor: Binding<String>,
        albumIconColor: Binding<String>,
        showPicturePicker: Binding<Bool>,
        onBack: @escaping () -> Void,
        onChooseArtist: @escaping () -> Void,
        onChooseSong: @escaping () -> Void,
        onChooseAlbum: @escaping () -> Void,
        onChoosePicture: @escaping () -> Void,
        onThemePress: @escaping () -> Void,
        onIconColorPress: @escaping () -> Void,
        onBackgroundImagePress: @escaping () -> Void,
        onSave: @escaping () -> Void,
        isSaving: Bool
    ) {
        print("🔴 [DEBUG] TileCreationModal init called with tileType: '\(tileType)' (isEmpty: \(tileType.isEmpty), count: \(tileType.count))")
        self.tileType = tileType
        self._selectedArtist = selectedArtist
        self._selectedSong = selectedSong
        self._selectedAlbum = selectedAlbum
        self._selectedPicture = selectedPicture
        self._albumBackgroundImage = albumBackgroundImage
        self._artistTextColor = artistTextColor
        self._albumBackgroundColor = albumBackgroundColor
        self._albumIconColor = albumIconColor
        self._showPicturePicker = showPicturePicker
        self.onBack = onBack
        self.onChooseArtist = onChooseArtist
        self.onChooseSong = onChooseSong
        self.onChooseAlbum = onChooseAlbum
        self.onChoosePicture = onChoosePicture
        self.onThemePress = onThemePress
        self.onIconColorPress = onIconColorPress
        self.onBackgroundImagePress = onBackgroundImagePress
        self.onSave = onSave
        self.isSaving = isSaving
    }
    
    var body: some View {
        let _ = print("🔴 [DEBUG] TileCreationModal body computed with tileType: '\(tileType)' (isEmpty: \(tileType.isEmpty))")
        let _ = print("🔴 [DEBUG] tileType == 'Artist': \(tileType == "Artist")")
        let _ = print("🔴 [DEBUG] tileType == 'Song': \(tileType == "Song")")
        let _ = print("🔴 [DEBUG] tileType == 'Album': \(tileType == "Album")")
        let _ = print("🔴 [DEBUG] tileType == 'Picture': \(tileType == "Picture")")
        
        return NavigationView {
            ZStack {
                Color(red: 16/255, green: 18/255, blue: 26/255)
                    .ignoresSafeArea()
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 40) {
                        // Preview
                        TilePreview(
                            tileType: tileType,
                            selectedArtist: selectedArtist,
                            selectedSong: selectedSong,
                            selectedAlbum: selectedAlbum,
                            selectedPicture: selectedPicture,
                            albumBackgroundImage: albumBackgroundImage,
                            artistTextColor: artistTextColor,
                            albumBackgroundColor: albumBackgroundColor,
                            albumIconColor: albumIconColor
                        )
                        .padding(.top, 40)
                        
                        // Options
                        VStack(spacing: 12) {
                            if tileType == "Artist" {
                                TileOptionRow(
                                    title: selectedArtist?.artistName ?? "Choose an artist",
                                    icon: selectedArtist?.imageUrl != nil ? .image : .person,
                                    imageUrl: selectedArtist?.imageUrl,
                                    action: onChooseArtist
                                )
                                
                                TileOptionRow(
                                    title: "Theme",
                                    icon: .color,
                                    color: Color(hex: artistTextColor),
                                    action: onThemePress
                                )
                            } else if tileType == "Song" {
                                TileOptionRow(
                                    title: selectedSong?.trackName ?? "Choose a song",
                                    icon: selectedSong?.imageUrl != nil ? .image : .musicNote,
                                    imageUrl: selectedSong?.imageUrl,
                                    action: onChooseSong
                                )
                            } else if tileType == "Album" {
                                TileOptionRow(
                                    title: selectedAlbum?.albumName ?? "Choose an album",
                                    icon: selectedAlbum?.imageUrl != nil ? .image : .disc,
                                    imageUrl: selectedAlbum?.imageUrl,
                                    action: onChooseAlbum
                                )
                                
                                TileOptionRow(
                                    title: "Background color",
                                    icon: .color,
                                    color: Color(hex: albumBackgroundColor),
                                    action: onThemePress
                                )
                                
                                TileOptionRow(
                                    title: "Icon color",
                                    icon: .color,
                                    color: Color(hex: albumIconColor),
                                    action: onIconColorPress
                                )
                                
                                TileOptionRow(
                                    title: albumBackgroundImage?.trackName ?? "Background image",
                                    icon: albumBackgroundImage?.imageUrl != nil ? .image : .photo,
                                    imageUrl: albumBackgroundImage?.imageUrl,
                                    action: onBackgroundImagePress
                                )
                            } else if tileType == "Picture" {
                                Button(action: {
                                    onChoosePicture()
                                }) {
                                    TileOptionRowContent(
                                        title: selectedPicture != nil ? "Picture selected" : "Choose a picture",
                                        icon: selectedPicture != nil ? .image : .photo,
                                        localImage: selectedPicture
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.bottom, 100)
                }
                
                VStack {
                    Spacer()
                    Button(action: onSave) {
                        HStack {
                            if isSaving {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Text("Add to space")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(isSaving ? Color.gray : Color(red: 127/255, green: 108/255, blue: 255/255))
                        .cornerRadius(12)
                    }
                    .disabled(isSaving)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 40)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onBack) {
                        Image(systemName: "arrow.left")
                            .foregroundColor(.white)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("\(tileType) tile")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
        }
        .presentationDetents([.large])
    }
}

struct TilePreview: View {
    let tileType: String
    let selectedArtist: ArtistOption?
    let selectedSong: SongOption?
    let selectedAlbum: AlbumOption?
    let selectedPicture: UIImage?
    let albumBackgroundImage: SongOption?
    let artistTextColor: String
    let albumBackgroundColor: String
    let albumIconColor: String
    
    private var isSquare: Bool {
        tileType == "Artist" || tileType == "Album" || tileType == "Picture"
    }
    
    var body: some View {
        Group {
            if tileType == "Artist" {
                ArtistPreview(
                    artist: selectedArtist,
                    textColor: artistTextColor
                )
            } else if tileType == "Album" {
                AlbumPreview(
                    album: selectedAlbum,
                    backgroundImage: albumBackgroundImage,
                    backgroundColor: albumBackgroundColor,
                    iconColor: albumIconColor
                )
            } else if tileType == "Song" {
                SongPreview(song: selectedSong)
            } else if tileType == "Picture" {
                PicturePreview(picture: selectedPicture)
            } else {
                Rectangle()
                    .fill(Color(red: 17/255, green: 17/255, blue: 17/255))
                    .frame(width: 180, height: isSquare ? 180 : 240)
                    .cornerRadius(12)
            }
        }
        .frame(width: 180, height: isSquare ? 180 : 240)
        .cornerRadius(12)
        .shadow(color: Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.6), radius: 12)
    }
}

struct ArtistPreview: View {
    let artist: ArtistOption?
    let textColor: String
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let artist = artist, let imageUrl = artist.imageUrl, let url = URL(string: imageUrl) {
                CachedAsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        Color(red: 42/255, green: 42/255, blue: 42/255)
                    }
                }
            } else {
                Color(red: 42/255, green: 42/255, blue: 42/255)
            }
            
            if let artist = artist {
                Text(artist.artistName)
                    .font(.monumentExtended(size: 14))
                    .foregroundColor(Color(hex: textColor) ?? .white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
            }
        }
    }
}

struct AlbumPreview: View {
    let album: AlbumOption?
    let backgroundImage: SongOption?
    let backgroundColor: String
    let iconColor: String
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Rectangle()
                .fill(Color(hex: backgroundColor) ?? Color(red: 42/255, green: 42/255, blue: 42/255))
            
            if let bgImage = backgroundImage, let url = URL(string: bgImage.imageUrl ?? "") {
                CachedAsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .opacity(0.3)
                    }
                }
            }
            
            if let album = album, let url = URL(string: album.imageUrl ?? "") {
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
                .foregroundColor(Color(hex: iconColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255))
                .padding(8)
            
            if let album = album {
                VStack(alignment: .leading, spacing: 2) {
                    Text(album.albumName)
                        .font(.monumentExtended(size: 13))
                        .foregroundColor(Color(hex: iconColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255))
                        .lineLimit(1)
                    Text(album.artistName)
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: iconColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255))
                        .lineLimit(1)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }
}

struct SongPreview: View {
    let song: SongOption?
    
    var body: some View {
        if let song = song {
            CardView(
                card: UserCard(
                    id: Int.random(in: 1...Int.max),
                    imageUrl: song.imageUrl ?? "",
                    trackName: song.trackName,
                    artistName: song.artistName,
                    rarityTier: song.rarityTier,
                    craftNumber: song.craftNumber ?? 0,
                    paletteAlbumSpotifyId: nil,
                    albumArtPalettes: song.albumArtPalettes,
                    droppedAt: nil
                ),
                cardWidth: 160,
                cardHeight: 240,
                onPress: {}
            )
        } else {
            Rectangle()
                .fill(Color(red: 17/255, green: 17/255, blue: 17/255))
        }
    }
}

struct PicturePreview: View {
    let picture: UIImage?
    
    var body: some View {
        if let picture = picture {
            Image(uiImage: picture)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                Color(red: 42/255, green: 42/255, blue: 42/255)
                VStack {
                    Image(systemName: "photo")
                        .font(.system(size: 40))
                        .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                    Text("No Picture Selected")
                        .font(.system(size: 12))
                        .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                }
            }
        }
    }
}

enum TileOptionIcon {
    case person
    case musicNote
    case disc
    case photo
    case image
    case color
}

struct TileOptionRow: View {
    let title: String
    let icon: TileOptionIcon
    var imageUrl: String? = nil
    var localImage: UIImage? = nil
    var color: Color? = nil
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            TileOptionRowContent(
                title: title,
                icon: icon,
                imageUrl: imageUrl,
                localImage: localImage,
                color: color
            )
        }
    }
}

struct TileOptionRowContent: View {
    let title: String
    let icon: TileOptionIcon
    var imageUrl: String? = nil
    var localImage: UIImage? = nil
    var color: Color? = nil
    
    var body: some View {
        HStack(spacing: 16) {
            Group {
                if let imageUrl = imageUrl, let url = URL(string: imageUrl) {
                    CachedAsyncImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            IconView(icon: icon, color: color)
                        }
                    }
                    .frame(width: 40, height: 40)
                    .cornerRadius(8)
                    .clipped()
                } else if let localImage = localImage {
                    Image(uiImage: localImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 40, height: 40)
                        .cornerRadius(8)
                        .clipped()
                } else {
                    IconView(icon: icon, color: color)
                }
            }
            .frame(width: 40, height: 40)
            .background(Color(red: 47/255, green: 50/255, blue: 72/255))
            .cornerRadius(8)
            
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white)
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.system(size: 20))
                .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 20)
        .background(Color(red: 30/255, green: 33/255, blue: 51/255))
        .cornerRadius(12)
    }
}

struct IconView: View {
    let icon: TileOptionIcon
    let color: Color?
    
    var body: some View {
        Group {
            switch icon {
            case .person:
                Image(systemName: "person")
            case .musicNote:
                Image(systemName: "music.note")
            case .disc:
                Image(systemName: "disc")
            case .photo:
                Image(systemName: "photo")
            case .image:
                Image(systemName: "photo.fill")
            case .color:
                Circle()
                    .fill(color ?? Color(red: 127/255, green: 108/255, blue: 255/255))
            }
        }
        .foregroundColor(icon == .color ? .clear : Color(red: 127/255, green: 108/255, blue: 255/255))
        .font(.system(size: 20))
    }
}

// MARK: - Selection Modals

struct ArtistSelectionModal: View {
    let artists: [ArtistOption]
    @Binding var searchQuery: String
    @Binding var selectedArtist: ArtistOption?
    let onBack: () -> Void
    let onSelect: (ArtistOption) -> Void
    
    private var filteredArtists: [ArtistOption] {
        if searchQuery.isEmpty {
            return artists
        }
        return artists.filter { $0.artistName.lowercased().contains(searchQuery.lowercased()) }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(red: 16/255, green: 18/255, blue: 26/255)
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Search
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                        TextField("Search for an artist", text: $searchQuery)
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 15)
                    .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                    .cornerRadius(25)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                    
                    // List
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("ARTISTS")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .kerning(1)
                            
                            if filteredArtists.isEmpty {
                                VStack(spacing: 16) {
                                    if artists.isEmpty && searchQuery.isEmpty {
                                        // Show loading indicator when data is being fetched
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                            .scaleEffect(1.5)
                                    } else {
                                        Image(systemName: "music.note")
                                            .font(.system(size: 48))
                                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                        Text(searchQuery.isEmpty ? "No artists in your inventory yet" : "No artists found matching your search")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(.white)
                                            .multilineTextAlignment(.center)
                                        Text(searchQuery.isEmpty ? "Start collecting drops to see artists here" : "Try a different search term")
                                            .font(.system(size: 14))
                                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                            .multilineTextAlignment(.center)
                                    }
                                }
                                .padding(.vertical, 40)
                                .frame(maxWidth: .infinity)
                            } else {
                                ForEach(filteredArtists) { artist in
                                    Button(action: {
                                        onSelect(artist)
                                    }) {
                                        HStack(spacing: 16) {
                                            Group {
                                                if let imageUrl = artist.imageUrl, let url = URL(string: imageUrl) {
                                                    CachedAsyncImage(url: url) { phase in
                                                        if case .success(let image) = phase {
                                                            image
                                                                .resizable()
                                                                .aspectRatio(contentMode: .fill)
                                                        } else {
                                                            Image(systemName: "person")
                                                                .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                                        }
                                                    }
                                                    .frame(width: 80, height: 80)
                                                    .cornerRadius(16)
                                                    .clipped()
                                                } else {
                                                    Image(systemName: "person")
                                                        .font(.system(size: 24))
                                                        .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                                        .frame(width: 80, height: 80)
                                                        .background(Color(red: 47/255, green: 50/255, blue: 72/255))
                                                        .cornerRadius(16)
                                                }
                                            }
                                            
                                            Text(artist.artistName)
                                                .font(.system(size: 16, weight: .medium))
                                                .foregroundColor(.white)
                                            
                                            Spacer()
                                        }
                                        .padding(.vertical, 12)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 40)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onBack) {
                        Image(systemName: "arrow.left")
                            .foregroundColor(.white)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("Choose Artist")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
        }
        .navigationViewStyle(.stack)
        .presentationDetents([.large])
    }
}

struct SongSelectionModal: View {
    let songs: [SongOption]
    @Binding var searchQuery: String
    @Binding var selectedSong: SongOption?
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let onBack: () -> Void
    let onSelect: (SongOption) -> Void
    var title: String = "Choose Song"
    
    private var filteredSongs: [SongOption] {
        if searchQuery.isEmpty {
            return songs
        }
        return songs.filter {
            $0.trackName.lowercased().contains(searchQuery.lowercased()) ||
            $0.artistName.lowercased().contains(searchQuery.lowercased())
        }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(red: 16/255, green: 18/255, blue: 26/255)
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Search
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                        TextField("Search for a song", text: $searchQuery)
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 15)
                    .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                    .cornerRadius(25)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                    
                    // Grid
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("SONGS")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .kerning(1)
                                .padding(.horizontal, 8)
                            
                            if filteredSongs.isEmpty {
                                VStack(spacing: 16) {
                                    if songs.isEmpty && searchQuery.isEmpty {
                                        // Show loading indicator when data is being fetched
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                            .scaleEffect(1.5)
                                    } else {
                                        Image(systemName: "music.note")
                                            .font(.system(size: 48))
                                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                        Text(searchQuery.isEmpty ? "No songs in your inventory yet" : "No songs found matching your search")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(.white)
                                            .multilineTextAlignment(.center)
                                        Text(searchQuery.isEmpty ? "Start collecting drops to see songs here" : "Try a different search term")
                                            .font(.system(size: 14))
                                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                            .multilineTextAlignment(.center)
                                    }
                                }
                                .padding(.vertical, 40)
                                .frame(maxWidth: .infinity)
                            } else {
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                                    ForEach(filteredSongs) { song in
                                        CardView(
                                            card: UserCard(
                                                id: abs(song.id.hashValue),
                                                imageUrl: song.imageUrl ?? "",
                                                trackName: song.trackName,
                                                artistName: song.artistName,
                                                rarityTier: song.rarityTier,
                                                craftNumber: song.craftNumber ?? 0,
                                                paletteAlbumSpotifyId: nil,
                                                albumArtPalettes: song.albumArtPalettes,
                                                droppedAt: nil
                                            ),
                                            cardWidth: cardWidth,
                                            cardHeight: cardHeight,
                                            onPress: {
                                                onSelect(song)
                                            }
                                        )
                                    }
                                }
                                .padding(.horizontal, 12)
                            }
                        }
                        .padding(.bottom, 40)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onBack) {
                        Image(systemName: "arrow.left")
                            .foregroundColor(.white)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
        }
        .navigationViewStyle(.stack)
        .presentationDetents([.large])
    }
}

struct AlbumSelectionModal: View {
    let albums: [AlbumOption]
    @Binding var searchQuery: String
    @Binding var selectedAlbum: AlbumOption?
    let onBack: () -> Void
    let onSelect: (AlbumOption) -> Void
    
    private var filteredAlbums: [AlbumOption] {
        if searchQuery.isEmpty {
            return albums
        }
        return albums.filter {
            $0.albumName.lowercased().contains(searchQuery.lowercased()) ||
            $0.artistName.lowercased().contains(searchQuery.lowercased())
        }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(red: 16/255, green: 18/255, blue: 26/255)
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Search
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                        TextField("Search for an album", text: $searchQuery)
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 15)
                    .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                    .cornerRadius(25)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                    
                    // List
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("ALBUMS")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .kerning(1)
                            
                            if filteredAlbums.isEmpty {
                                VStack(spacing: 16) {
                                    if albums.isEmpty && searchQuery.isEmpty {
                                        // Show loading indicator when data is being fetched
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                            .scaleEffect(1.5)
                                    } else {
                                        Image(systemName: "disc")
                                            .font(.system(size: 48))
                                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                        Text(searchQuery.isEmpty ? "No albums in your inventory yet" : "No albums found matching your search")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(.white)
                                            .multilineTextAlignment(.center)
                                        Text(searchQuery.isEmpty ? "Start collecting drops to see albums here" : "Try a different search term")
                                            .font(.system(size: 14))
                                            .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                            .multilineTextAlignment(.center)
                                    }
                                }
                                .padding(.vertical, 40)
                                .frame(maxWidth: .infinity)
                            } else {
                                ForEach(filteredAlbums) { album in
                                    Button(action: {
                                        onSelect(album)
                                    }) {
                                        HStack(spacing: 16) {
                                            Group {
                                                if let imageUrl = album.imageUrl, let url = URL(string: imageUrl) {
                                                    CachedAsyncImage(url: url) { phase in
                                                        if case .success(let image) = phase {
                                                            image
                                                                .resizable()
                                                                .aspectRatio(contentMode: .fill)
                                                        } else {
                                                            Image(systemName: "disc")
                                                                .font(.system(size: 32))
                                                                .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                                        }
                                                    }
                                                    .frame(width: 80, height: 80)
                                                    .cornerRadius(16)
                                                    .clipped()
                                                } else {
                                                    Image(systemName: "disc")
                                                        .font(.system(size: 32))
                                                        .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                                        .frame(width: 80, height: 80)
                                                        .background(Color(red: 47/255, green: 50/255, blue: 72/255))
                                                        .cornerRadius(16)
                                                }
                                            }
                                            
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(album.albumName)
                                                    .font(.system(size: 16, weight: .medium))
                                                    .foregroundColor(.white)
                                                Text(album.artistName)
                                                    .font(.system(size: 14))
                                                    .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
                                            }
                                            
                                            Spacer()
                                        }
                                        .padding(.vertical, 12)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 40)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onBack) {
                        Image(systemName: "arrow.left")
                            .foregroundColor(.white)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("Choose Album")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
        }
        .navigationViewStyle(.stack)
        .presentationDetents([.large])
    }
}

// MARK: - Color Picker Modals

struct ColorPickerModal: View {
    let title: String
    @Binding var selectedColor: String
    let colors: [String]
    let onDismiss: () -> Void
    let onBack: (() -> Void)?
    
    @State private var showNativeColorPicker = false
    @State private var currentUIColor = UIColor.black
    
    private let defaultColors: [String] = [
        "#FFFFFF", "#000000", "#FF6B6B", "#4ECDC4", "#45B7D1", "#96CEB4",
        "#FFEAA7", "#DDA0DD", "#98D8C8", "#F7DC6F", "#BB8FCE", "#85C1E9",
        "#F8C471", "#82E0AA", "#F1948A", "#85C1E9", "#D7BDE2", "#A9DFBF"
    ]
    
    private var displayColors: [String] {
        colors.isEmpty ? defaultColors : colors
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(red: 16/255, green: 18/255, blue: 26/255)
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 30) {
                            // Color preview
                            Circle()
                                .fill(Color(hex: selectedColor) ?? .black)
                                .frame(width: 80, height: 80)
                                .shadow(color: Color(hex: selectedColor)?.opacity(0.5) ?? .black.opacity(0.5), radius: 15)
                                .padding(.top, 20)
                            
                            // Native color picker button
                            Button(action: {
                                showNativeColorPicker = true
                            }) {
                                HStack {
                                    Image(systemName: "paintpalette")
                                        .font(.system(size: 20))
                                    Text("Open Color Picker")
                                        .font(.system(size: 18, weight: .semibold))
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                                .cornerRadius(12)
                            }
                            .padding(.horizontal, 20)
                            
                            // Quick color swatches
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Quick Colors")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 20)
                                
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                                    ForEach(displayColors, id: \.self) { color in
                                        Button(action: {
                                            selectedColor = color
                                            onDismiss()
                                        }) {
                                            Circle()
                                                .fill(Color(hex: color) ?? .gray)
                                                .frame(width: 60, height: 60)
                                                .overlay(
                                                    Circle()
                                                        .stroke(selectedColor == color ? Color(red: 127/255, green: 108/255, blue: 255/255) : Color.clear, lineWidth: 3)
                                                )
                                                .overlay(
                                                    Group {
                                                        if selectedColor == color {
                                                            Image(systemName: "checkmark")
                                                                .foregroundColor(color == "#FFFFFF" ? .black : .white)
                                                        }
                                                    }
                                                )
                                        }
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                            .padding(.top, 20)
                            .padding(.bottom, 20)
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        if let onBack = onBack {
                            onBack()
                        } else {
                            onDismiss()
                        }
                    }) {
                        Image(systemName: "arrow.left")
                            .foregroundColor(.white)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
            .sheet(isPresented: $showNativeColorPicker) {
                ColorPickerViewController(selectedColor: $currentUIColor, onColorChange: { color in
                    let hex = colorToHex(color)
                    selectedColor = hex
                })
            }
            .onAppear {
                if let color = Color(hex: selectedColor) {
                    currentUIColor = UIColor(color)
                }
            }
            .onChange(of: selectedColor) { newColor in
                if let color = Color(hex: newColor) {
                    currentUIColor = UIColor(color)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
    
    private func colorToHex(_ color: UIColor) -> String {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        
        let rgb: Int = (Int)(red * 255) << 16 | (Int)(green * 255) << 8 | (Int)(blue * 255) << 0
        
        return String(format: "#%06x", rgb)
    }
}

struct ProfileBackgroundColorPickerModal: View {
    @Binding var selectedColor: String
    let onDismiss: () -> Void
    
    @State private var showColorPicker = false
    @State private var currentUIColor = UIColor.black
    @State private var hexInput: String = ""
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(red: 16/255, green: 18/255, blue: 26/255)
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 30) {
                            // Color preview
                            Circle()
                                .fill(Color(hex: selectedColor) ?? .black)
                                .frame(width: 120, height: 120)
                                .shadow(color: Color(hex: selectedColor)?.opacity(0.5) ?? .black.opacity(0.5), radius: 20)
                                .overlay(
                                    Text(selectedColor.uppercased())
                                        .font(.system(size: 18, weight: .semibold, design: .monospaced))
                                        .foregroundColor(.white)
                                        .padding(.top, 140)
                                )
                            
                            // Color picker button
                            Button(action: {
                                showColorPicker = true
                            }) {
                                HStack {
                                    Image(systemName: "paintpalette")
                                        .font(.system(size: 20))
                                    Text("Open Color Picker")
                                        .font(.system(size: 18, weight: .semibold))
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                                .cornerRadius(12)
                            }
                            .padding(.horizontal, 20)
                        
                            // Hex input
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Hex Code")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white)
                                
                                TextField("#000000", text: Binding(
                                    get: { hexInput.isEmpty ? selectedColor.uppercased() : hexInput.uppercased() },
                                    set: { newValue in
                                        hexInput = newValue
                                        // Validate and update color
                                        let cleaned = newValue.replacingOccurrences(of: "#", with: "").uppercased()
                                        let hexChars = CharacterSet(charactersIn: "0123456789ABCDEF")
                                        if cleaned.count == 6 && cleaned.unicodeScalars.allSatisfy({ hexChars.contains($0) }) {
                                            let hex = "#\(cleaned.lowercased())"
                                            selectedColor = hex
                                            if let color = Color(hex: hex) {
                                                currentUIColor = UIColor(color)
                                            }
                                        }
                                    }
                                ))
                                .foregroundColor(.white)
                                .padding(.horizontal, 15)
                                .padding(.vertical, 12)
                                .background(Color.white.opacity(0.1))
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.3), lineWidth: 1)
                                )
                                .autocapitalization(.allCharacters)
                                .disableAutocorrection(true)
                                .font(.system(.body, design: .monospaced))
                                .keyboardType(.asciiCapable)
                                .onAppear {
                                    hexInput = selectedColor.replacingOccurrences(of: "#", with: "").uppercased()
                                }
                            }
                            .padding(.horizontal, 20)
                        
                            // Quick color swatches
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Quick Colors")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 20)
                                
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                                    ForEach(quickColors, id: \.self) { color in
                                        Button(action: {
                                            selectedColor = color
                                            hexInput = color.replacingOccurrences(of: "#", with: "").uppercased()
                                            if let uiColor = Color(hex: color) {
                                                currentUIColor = UIColor(uiColor)
                                            }
                                        }) {
                                            Circle()
                                                .fill(Color(hex: color) ?? .gray)
                                                .frame(width: 50, height: 50)
                                                .overlay(
                                                    Circle()
                                                        .stroke(selectedColor.lowercased() == color.lowercased() ? Color(red: 127/255, green: 108/255, blue: 255/255) : Color.clear, lineWidth: 3)
                                                )
                                                .overlay(
                                                    Group {
                                                        if selectedColor.lowercased() == color.lowercased() {
                                                            Image(systemName: "checkmark")
                                                                .foregroundColor(.white)
                                                                .font(.system(size: 14, weight: .bold))
                                                        }
                                                    }
                                                )
                                        }
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                            .padding(.top, 20)
                            .padding(.bottom, 20)
                        }
                        .padding(.top, 40)
                    }
                    
                    // Done button - sticky at bottom
                    VStack(spacing: 0) {
                        Divider()
                            .background(Color.white.opacity(0.1))
                        
                        Button(action: onDismiss) {
                            Text("Done")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                                .cornerRadius(25)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                        .padding(.bottom, 20)
                        .background(Color(red: 16/255, green: 18/255, blue: 26/255))
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onDismiss) {
                        Image(systemName: "arrow.left")
                            .foregroundColor(.white)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("Choose Background Color")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
            .sheet(isPresented: $showColorPicker) {
                ColorPickerViewController(selectedColor: $currentUIColor, onColorChange: { color in
                    let hex = colorToHex(color)
                    selectedColor = hex
                    hexInput = hex.replacingOccurrences(of: "#", with: "").uppercased()
                })
            }
            .onAppear {
                if let color = Color(hex: selectedColor) {
                    currentUIColor = UIColor(color)
                    hexInput = selectedColor.replacingOccurrences(of: "#", with: "").uppercased()
                }
            }
            .onChange(of: selectedColor) { newColor in
                if let color = Color(hex: newColor) {
                    currentUIColor = UIColor(color)
                }
            }
        }
        .presentationDetents([.large])
    }
    
    private let quickColors = [
        "#000000", "#FFFFFF", "#FF6B6B", "#4ECDC4", "#45B7D1", "#96CEB4",
        "#FFEAA7", "#DDA0DD", "#98D8C8", "#F7DC6F", "#BB8FCE", "#85C1E9",
        "#F8C471", "#82E0AA", "#F1948A", "#D7BDE2", "#A9DFBF", "#1E3A8A",
        "#7C3AED", "#DC2626", "#059669", "#D97706", "#F59E0B", "#7F6CFF"
    ]
    
    private func colorToHex(_ color: UIColor) -> String {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        
        let rgb: Int = (Int)(red * 255) << 16 | (Int)(green * 255) << 8 | (Int)(blue * 255) << 0
        
        return String(format: "#%06x", rgb)
    }
}

// MARK: - Color Picker View Controller Wrapper

struct ColorPickerViewController: UIViewControllerRepresentable {
    @Binding var selectedColor: UIColor
    let onColorChange: (UIColor) -> Void
    
    func makeUIViewController(context: Context) -> UINavigationController {
        let picker = UIColorPickerViewController()
        picker.selectedColor = selectedColor
        picker.delegate = context.coordinator
        picker.supportsAlpha = false
        
        // Add a Done button to the navigation bar
        let doneButton = UIBarButtonItem(barButtonSystemItem: .done, target: context.coordinator, action: #selector(Coordinator.doneButtonTapped))
        picker.navigationItem.rightBarButtonItem = doneButton
        
        let navigationController = UINavigationController(rootViewController: picker)
        context.coordinator.navigationController = navigationController
        return navigationController
    }
    
    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {
        if let picker = uiViewController.viewControllers.first as? UIColorPickerViewController {
            picker.selectedColor = selectedColor
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        var parent: ColorPickerViewController
        weak var navigationController: UINavigationController?
        
        init(_ parent: ColorPickerViewController) {
            self.parent = parent
        }
        
        @objc func doneButtonTapped() {
            // Update the color before dismissing
            if let picker = navigationController?.viewControllers.first as? UIColorPickerViewController {
                parent.selectedColor = picker.selectedColor
                parent.onColorChange(picker.selectedColor)
            }
            // Dismiss the color picker
            navigationController?.dismiss(animated: true)
        }
        
        func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
            parent.selectedColor = viewController.selectedColor
            parent.onColorChange(viewController.selectedColor)
            // Dismiss the color picker
            viewController.dismiss(animated: true)
        }
        
        func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
            if !continuously {
                parent.selectedColor = color
                parent.onColorChange(color)
            }
        }
    }
}

