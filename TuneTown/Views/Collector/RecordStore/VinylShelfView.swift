import SwiftUI

/// The player's Vinyl Shelf: completed albums as platinum plaques, progress on the rest, the
/// profile skins they've unlocked, and the crate odds boost their sets give.
struct VinylShelfView: View {
    @State private var shelf: VinylShelf?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var savingSkin: String?

    private let plaqueColumns = [GridItem(.adaptive(minimum: 104), spacing: 12)]

    private var completed: [ShelfAlbum] { shelf?.albums.filter(\.isComplete) ?? [] }
    private var inProgress: [ShelfAlbum] { shelf?.albums.filter { !$0.isComplete } ?? [] }

    var body: some View {
        VStack(spacing: 14) {
            CollectorErrorText(message: errorMessage)
            if isLoading && shelf == nil {
                ProgressView().tint(.white).padding(.top, 20)
            } else if let shelf {
                boostPanel(shelf)
                if !completed.isEmpty {
                    plaques
                }
                if !shelf.skins.isEmpty {
                    skinPicker(shelf)
                }
                progressList
            }
        }
        .task { await load() }
    }

    // MARK: Sections

    private func boostPanel(_ shelf: VinylShelf) -> some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("\(shelf.completedCount) album\(shelf.completedCount == 1 ? "" : "s") complete")
                        .font(.monumentExtended(size: 15))
                        .foregroundColor(.white)
                    Spacer()
                }
                if shelf.boosts.isEmpty {
                    Text("Own every song on an album to earn a Platinum Plaque, a profile skin, and +\(Int(shelf.setBoostPercent ?? 5))% rare odds on crates in that artist's genres.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                } else {
                    Text("Your sets boost rare, epic and legendary odds on crates in these genres (up to +\(Int(shelf.maxBoostPercent ?? 20))% each):")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                    ShelfBoostChips(items: shelf.boosts.map { "\($0.genre.capitalized) +\(Int($0.boostPercent))%" })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var plaques: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Platinum plaques")
            LazyVGrid(columns: plaqueColumns, spacing: 14) {
                ForEach(completed) { album in
                    VStack(spacing: 6) {
                        PlatinumPlaqueView(coverUrl: album.coverUrl, size: 104)
                        Text(album.albumTitle ?? "Album")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(album.artistName ?? "")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Platinum plaque: \(album.albumTitle ?? "album") by \(album.artistName ?? "unknown artist")")
                }
            }
        }
    }

    private func skinPicker(_ shelf: VinylShelf) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Profile skin")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    skinOption(key: nil, title: "None", skin: nil, isActive: shelf.activeSkinKey == nil)
                    ForEach(shelf.skins) { skin in
                        skinOption(key: skin.skinKey, title: skin.albumTitle ?? "Album", skin: skin, isActive: shelf.activeSkinKey == skin.skinKey)
                    }
                }
            }
        }
    }

    private func skinOption(key: String?, title: String, skin: ProfileSkin?, isActive: Bool) -> some View {
        Button {
            Task { await setSkin(key) }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    ProfileSkinBackground(skin: skin)
                        .frame(width: 84, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    if savingSkin == (key ?? "none") {
                        ProgressView().tint(.white)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isActive ? CollectorStyle.pink : Color.white.opacity(0.15), lineWidth: isActive ? 3 : 1)
                )
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.8))
                    .lineLimit(1)
                    .frame(width: 84)
            }
        }
        .buttonStyle(.plain)
        .disabled(savingSkin != nil)
        .accessibilityLabel("Skin: \(title)")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    @ViewBuilder
    private var progressList: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("In progress")
            if inProgress.isEmpty {
                Text(completed.isEmpty ? "Collect cards to start filling albums." : "Every album you've started is complete.")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.6))
            } else {
                ForEach(inProgress) { album in
                    HStack(spacing: 12) {
                        BountyArtwork(url: album.coverUrl, size: 48)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(album.albumTitle ?? "Album")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(album.artistName ?? "")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.6))
                                .lineLimit(1)
                            ProgressView(value: album.progress)
                                .tint(CollectorStyle.pink)
                        }
                        Text("\(album.ownedCount)/\(album.trackCount)")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CollectorStyle.panel))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(album.albumTitle ?? "Album"): \(album.ownedCount) of \(album.trackCount) songs")
                }
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .heavy))
            .tracking(1.5)
            .foregroundColor(.white.opacity(0.55))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Actions

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            shelf = try await RecordStoreService.shared.shelf()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func setSkin(_ key: String?) async {
        savingSkin = key ?? "none"
        errorMessage = nil
        do {
            try await RecordStoreService.shared.setSkin(key)
            shelf = try await RecordStoreService.shared.shelf()
        } catch {
            errorMessage = error.localizedDescription
        }
        savingSkin = nil
    }
}

/// Small rounded chips that wrap onto new lines.
private struct ShelfBoostChips: View {
    let items: [String]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { item in
                Text(item)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(CollectorStyle.purple.opacity(0.35)))
            }
        }
    }
}

/// A completed album: its cover on a spinning platinum record, behind a light sweep.
struct PlatinumPlaqueView: View {
    let coverUrl: String?
    var size: CGFloat = 104

    @State private var spin = false
    @State private var sweep = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let platinum = LinearGradient(
        colors: [Color(white: 0.95), Color(white: 0.62), Color(white: 0.88), Color(white: 0.55)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(Self.platinum)
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.black.opacity(0.85))
                .padding(4)
            ZStack {
                Circle()
                    .fill(
                        AngularGradient(
                            colors: [Color(white: 0.85), Color(white: 0.45), Color(white: 0.92), Color(white: 0.5), Color(white: 0.85)],
                            center: .center
                        )
                    )
                ForEach(1..<5) { ring in
                    Circle()
                        .stroke(Color.black.opacity(0.18), lineWidth: 0.8)
                        .padding(CGFloat(ring) * size * 0.04)
                }
                BountyArtwork(url: coverUrl, size: size * 0.32, circle: true)
            }
            .padding(size * 0.12)
            .rotationEffect(.degrees(spin ? 360 : 0))

            // A light sweep across the glass.
            LinearGradient(colors: [.clear, Color.white.opacity(0.45), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: size * 0.35)
                .rotationEffect(.degrees(20))
                .offset(x: sweep ? size : -size)
                .blendMode(.screen)
                .allowsHitTesting(false)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: Color.white.opacity(0.18), radius: 8)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { spin = true }
            withAnimation(.easeInOut(duration: 2.4).delay(0.4).repeatForever(autoreverses: false)) { sweep = true }
        }
        .accessibilityHidden(true)
    }
}

/// The backdrop a profile skin paints: the album's colours with its cover faintly behind.
struct ProfileSkinBackground: View {
    let skin: ProfileSkin?

    var body: some View {
        ZStack {
            if let skin {
                LinearGradient(
                    colors: [
                        Color(hex: skin.backgroundColor ?? "") ?? CollectorStyle.indigo,
                        Color(hex: skin.borderColor ?? "") ?? CollectorStyle.purple
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if let cover = skin.coverUrl, let url = URL(string: cover) {
                    CachedAsyncImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image.resizable().aspectRatio(contentMode: .fill).opacity(0.25)
                        }
                    }
                }
            } else {
                Color.white.opacity(0.06)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The Vinyl Shelf strip on a profile: the skin the player wears behind their platinum plaques.
/// Shows nothing while the feature is off or the player has no plaques yet.
struct VinylShelfStrip: View {
    /// The profile's owner; nil for the signed-in player.
    let userId: String?

    @ObservedObject private var flags = FeatureFlagService.shared
    @State private var shelf: ProfileShelf?

    var body: some View {
        Group {
            if flags.isOn(.bountiesSets), let shelf, shelf.plaqueCount > 0 {
                VStack(alignment: .leading, spacing: 10) {
                    Text("VINYL SHELF · \(shelf.plaqueCount) PLATINUM")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(1.5)
                        .foregroundColor(.white.opacity(0.8))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(shelf.plaques) { plaque in
                                PlatinumPlaqueView(coverUrl: plaque.coverUrl, size: 64)
                            }
                        }
                    }
                }
                .padding(12)
                .background(
                    ProfileSkinBackground(skin: shelf.activeSkin)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Vinyl Shelf: \(shelf.plaqueCount) platinum plaques")
            }
        }
        .task(id: "\(userId ?? "me")-\(flags.isOn(.bountiesSets))") {
            guard flags.isOn(.bountiesSets) else { return }
            shelf = try? await RecordStoreService.shared.profileShelf(userId: userId)
        }
    }
}
