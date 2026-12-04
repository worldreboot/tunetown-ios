import SwiftUI
import UIKit

struct NewUserOnboardingView: View {
    let onContinue: () -> Void

    @State private var selectedPage = 0
    @State private var hasAppeared = false

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            artwork: .exampleDrops,
            assetName: "app-icon-transparent",
            fallbackIconName: "music.note.list",
            accentColor: Color(red: 255/255, green: 109/255, blue: 199/255),
            title: "Collect your songs",
            body: "Open drops and turn tracks from your favorite artists into collectible cards."
        ),
        OnboardingPage(
            artwork: .playCoins,
            assetName: "currency-icon",
            fallbackIconName: "waveform",
            accentColor: Color(red: 127/255, green: 108/255, blue: 255/255),
            title: "Play to earn crates",
            body: "Play your songs in the rhythm game. Every run fills your artist goal until you earn their next crate."
        ),
        OnboardingPage(
            artwork: .trade,
            assetName: "crate-icon",
            fallbackIconName: "shippingbox.fill",
            accentColor: Color(red: 70/255, green: 210/255, blue: 160/255),
            title: "Trade and show off",
            body: "Open crates, trade with friends, climb leaderboards, and build a profile around your collection."
        )
    ]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            GeometryReader { geometry in
                let metrics = OnboardingLayoutMetrics(
                    screenHeight: geometry.size.height,
                    bottomSafeAreaInset: geometry.safeAreaInsets.bottom
                )

                VStack(spacing: 0) {
                    header(metrics)

                    onboardingPage(pages[selectedPage], metrics: metrics)
                        .id(selectedPage)
                        .frame(maxHeight: .infinity)

                    footer(metrics)
                }
            }
        }
        .onAppear {
            debugOnboarding("NewUserOnboardingView appeared")
            hasAppeared = true
        }
        .onChange(of: selectedPage) { newValue in
            debugOnboarding("selectedPage changed to \(newValue)")
        }
    }

    private func header(_ metrics: OnboardingLayoutMetrics) -> some View {
        HStack(spacing: 12) {
            onboardingAsset(
                assetName: "app-icon-transparent",
                fallbackIconName: "music.note.circle.fill"
            )
            .frame(width: metrics.logoSize, height: metrics.logoSize)

            Text("tune64")
                .font(.monumentExtended(size: metrics.brandFontSize))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, metrics.headerTopPadding)
        .padding(.bottom, metrics.headerBottomPadding)
    }

    private func onboardingPage(_ page: OnboardingPage, metrics: OnboardingLayoutMetrics) -> some View {
        VStack(spacing: metrics.pageSpacing) {
            Spacer(minLength: metrics.pageSpacerMinLength)

            artwork(for: page)
                .scaleEffect(metrics.artworkScale)
                .frame(height: artworkBaseHeight(for: page.artwork) * metrics.artworkScale)
                .onAppear {
                    debugOnboarding("artwork appeared for \(page.title)")
                }

            VStack(spacing: metrics.textSpacing) {
                Text(page.title)
                    .font(.system(size: metrics.titleFontSize, weight: .bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)

                Text(page.body)
                    .font(.system(size: metrics.bodyFontSize, weight: .regular))
                    .foregroundColor(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .lineSpacing(metrics.bodyLineSpacing)
                    .padding(.horizontal, 28)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: metrics.pageSpacerMinLength)
        }
        .padding(.horizontal, 20)
    }

    private func artworkBaseHeight(for artwork: OnboardingArtwork) -> CGFloat {
        switch artwork {
        case .exampleDrops:
            return 272
        case .playCoins:
            return 240
        case .trade:
            return 270
        case .crate:
            return 240
        }
    }

    @ViewBuilder
    private func artwork(for page: OnboardingPage) -> some View {
        switch page.artwork {
        case .exampleDrops:
            exampleDropsArtwork(accentColor: page.accentColor)
        case .playCoins:
            playCoinsArtwork(page)
        case .trade:
            tradeArtwork(accentColor: page.accentColor)
        case .crate:
            framedAssetArtwork(page, assetSize: 142)
        }
    }

    private func exampleDropsArtwork(accentColor: Color) -> some View {
        ZStack {
            ForEach(Array(exampleDrops.prefix(2).enumerated()), id: \.offset) { index, drop in
                LightweightCratePreview(drop: drop)
                .frame(width: 112, height: 154)
                .scaleEffect(1.08)
                .rotationEffect(.degrees(index == 0 ? -9 : 9))
                .offset(x: index == 0 ? -54 : 54, y: -26)
                .opacity(0.92)
                .allowsHitTesting(false)
                .zIndex(Double(index))
            }

            ForEach(Array(exampleCards.enumerated()), id: \.offset) { index, card in
                CardFaceView(
                    card: card,
                    cardWidth: 124,
                    cardHeight: 186,
                    borderWidth: 9
                )
                    .frame(width: 144, height: 210)
                    .rotationEffect(.degrees(exampleDropRotation(for: index)))
                    .offset(x: exampleDropOffset(for: index).x, y: exampleDropOffset(for: index).y)
                    .zIndex(Double(index + 10))
            }
        }
        .frame(height: 272)
    }

    private func tradeArtwork(accentColor: Color) -> some View {
        ZStack {
            TradeUserBadge(
                name: "Ava",
                color: Color(red: 255/255, green: 109/255, blue: 199/255),
                avatarOnRight: false
            )
            .offset(x: -86, y: -86)

            TradeUserBadge(
                name: "Kai",
                color: Color(red: 127/255, green: 108/255, blue: 255/255),
                avatarOnRight: true
            )
            .offset(x: 86, y: -86)

            CardFaceView(
                card: exampleCards[0],
                cardWidth: 108,
                cardHeight: 162,
                borderWidth: 8
            )
            .frame(width: 126, height: 184)
            .rotationEffect(.degrees(-8))
            .offset(x: -74, y: 28)
            .zIndex(2)

            CardFaceView(
                card: exampleCards[2],
                cardWidth: 108,
                cardHeight: 162,
                borderWidth: 8
            )
            .frame(width: 126, height: 184)
            .rotationEffect(.degrees(8))
            .offset(x: 74, y: 28)
            .zIndex(2)

            VStack(spacing: 8) {
                Image(systemName: "arrow.right")
                    .font(.system(size: 18, weight: .heavy))

                Image(systemName: "arrow.left")
                    .font(.system(size: 18, weight: .heavy))
            }
            .foregroundColor(.black)
            .padding(12)
            .background(
                Circle()
                    .fill(accentColor)
                    .overlay(Circle().stroke(Color.white.opacity(0.55), lineWidth: 1))
            )
            .shadow(color: Color.black.opacity(0.35), radius: 12, x: 0, y: 6)
            .zIndex(4)
        }
        .frame(height: 270)
    }

    private func playCoinsArtwork(_ page: OnboardingPage) -> some View {
        ZStack {
            Circle()
                .fill(page.accentColor.opacity(0.16))
                .frame(width: 230, height: 230)
                .blur(radius: 2)

            RhythmGamePreview(accentColor: page.accentColor)
                .frame(width: 188, height: 204)
                .shadow(color: page.accentColor.opacity(0.28), radius: 28, x: 0, y: 14)

            onboardingAsset(
                assetName: "app-icon-transparent",
                fallbackIconName: "music.note.circle.fill"
            )
            .frame(width: 66, height: 66)
            .offset(x: -62, y: -74)
            .shadow(color: page.accentColor.opacity(0.45), radius: 18, x: 0, y: 8)

            HStack(spacing: 6) {
                onboardingAsset(
                    assetName: "currency-icon",
                    fallbackIconName: "circle.fill"
                )
                .frame(width: 46, height: 46)

                Text("+100")
                    .font(.monumentExtended(size: 18))
                    .foregroundColor(.white)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(
                Capsule()
                    .fill(Color.black.opacity(0.72))
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.18), lineWidth: 1)
                    )
            )
            .offset(x: 36, y: 58)
            .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 8)
        }
        .frame(height: 240)
    }

    private func framedAssetArtwork(_ page: OnboardingPage, assetSize: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(page.accentColor.opacity(0.16))
                .frame(width: 220, height: 220)
                .blur(radius: 2)

            RoundedRectangle(cornerRadius: 28)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 28)
                        .stroke(page.accentColor.opacity(0.45), lineWidth: 1.5)
                )
                .frame(width: 172, height: 172)
                .shadow(color: page.accentColor.opacity(0.25), radius: 28, x: 0, y: 14)

            onboardingAsset(
                assetName: page.assetName,
                fallbackIconName: page.fallbackIconName
            )
            .frame(width: assetSize, height: assetSize)
            .shadow(color: page.accentColor.opacity(0.5), radius: 18, x: 0, y: 8)
        }
        .frame(height: 240)
    }

    private func exampleDropRotation(for index: Int) -> Double {
        [-12, 0, 12][index]
    }

    private func exampleDropOffset(for index: Int) -> CGPoint {
        [
            CGPoint(x: -92, y: 16),
            CGPoint(x: 0, y: -16),
            CGPoint(x: 92, y: 16)
        ][index]
    }

    private func onboardingAsset(assetName: String, fallbackIconName: String) -> some View {
        Group {
            if let uiImage = UIImage(named: assetName) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: fallbackIconName)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(.white)
            }
        }
    }

    private func footer(_ metrics: OnboardingLayoutMetrics) -> some View {
        VStack(spacing: metrics.footerSpacing) {
            HStack(spacing: 8) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == selectedPage ? Color.white : Color.white.opacity(0.28))
                        .frame(width: index == selectedPage ? 24 : 8, height: 8)
                        .animation(.easeInOut(duration: 0.2), value: selectedPage)
                }
            }

            Button(action: handlePrimaryAction) {
                HStack(spacing: 10) {
                    Text(selectedPage == pages.count - 1 ? "Choose Username" : "Next")
                        .font(.system(size: 18, weight: .semibold))

                    Image(systemName: selectedPage == pages.count - 1 ? "arrow.right.circle.fill" : "arrow.right")
                        .font(.system(size: 19, weight: .semibold))
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, metrics.buttonVerticalPadding)
                .background(
                    Color.white
                )
                .cornerRadius(24)
                .shadow(color: Color.white.opacity(0.18), radius: 18, x: 0, y: 8)
            }
            .padding(.horizontal, 24)
        }
        .padding(.bottom, metrics.footerBottomPadding)
    }

    private func handlePrimaryAction() {
        debugOnboarding("primary button tapped selectedPage=\(selectedPage)")
        if selectedPage < pages.count - 1 {
            selectedPage += 1
        } else {
            onContinue()
        }
    }

    private func debugOnboarding(_ message: String) {
        print("🧭 [NewUserOnboardingView] \(message) | selectedPage=\(selectedPage) hasAppeared=\(hasAppeared)")
    }
}

private struct OnboardingPage {
    let artwork: OnboardingArtwork
    let assetName: String
    let fallbackIconName: String
    let accentColor: Color
    let title: String
    let body: String
}

private struct OnboardingLayoutMetrics {
    let screenHeight: CGFloat
    let bottomSafeAreaInset: CGFloat

    private var isVeryCompact: Bool { screenHeight < 700 }
    private var isCompact: Bool { screenHeight < 780 }

    var logoSize: CGFloat { isVeryCompact ? 36 : 42 }
    var brandFontSize: CGFloat { isVeryCompact ? 26 : 30 }
    var headerTopPadding: CGFloat { isVeryCompact ? 22 : (isCompact ? 34 : 56) }
    var headerBottomPadding: CGFloat { isCompact ? 10 : 20 }

    var pageSpacing: CGFloat { isVeryCompact ? 14 : (isCompact ? 18 : 28) }
    var pageSpacerMinLength: CGFloat { isVeryCompact ? 4 : 12 }
    var artworkScale: CGFloat { isVeryCompact ? 0.78 : (isCompact ? 0.88 : 1.0) }

    var textSpacing: CGFloat { isCompact ? 10 : 14 }
    var titleFontSize: CGFloat { isVeryCompact ? 27 : (isCompact ? 30 : 32) }
    var bodyFontSize: CGFloat { isVeryCompact ? 15 : 17 }
    var bodyLineSpacing: CGFloat { isVeryCompact ? 1.5 : 3 }

    var footerSpacing: CGFloat { isCompact ? 14 : 22 }
    var buttonVerticalPadding: CGFloat { isVeryCompact ? 14 : 18 }
    var footerBottomPadding: CGFloat {
        max(bottomSafeAreaInset + 14, isCompact ? 20 : 38)
    }
}

private enum OnboardingArtwork {
    case exampleDrops
    case playCoins
    case trade
    case crate
}

private struct ExampleDrop {
    let title: String
    let artist: String
    let album: String
    let rarity: String
    let coverUrl: String
    let backgroundColor: String
    let borderColor: String
}

private let exampleDrops: [ExampleDrop] = [
    ExampleDrop(
        title: "Blinding Lights",
        artist: "The Weeknd",
        album: "After Hours",
        rarity: "legendary",
        coverUrl: "https://i.scdn.co/image/ab67616d0000b2738863bc11d2aa12b54f5aeb36",
        backgroundColor: "#201d12",
        borderColor: "#1a170e"
    ),
    ExampleDrop(
        title: "Timeless",
        artist: "The Weeknd",
        album: "Timeless",
        rarity: "legendary",
        coverUrl: "https://i.scdn.co/image/ab67616d0000b273982320da137d0de34410df61",
        backgroundColor: "#1f130a",
        borderColor: "#190f08"
    ),
    ExampleDrop(
        title: "K.",
        artist: "Cigarettes After Sex",
        album: "Cigarettes After Sex",
        rarity: "rare",
        coverUrl: "https://i.scdn.co/image/ab67616d0000b273dfed999f959177dfc4f33cdc",
        backgroundColor: "#141414",
        borderColor: "#101010"
    )
]

private var exampleCards: [UserCard] {
    exampleDrops.enumerated().map { index, drop in
        UserCard(
            id: -100 - index,
            imageUrl: drop.coverUrl,
            trackName: drop.title,
            artistName: drop.artist,
            albumName: drop.album,
            rarityTier: drop.rarity,
            craftNumber: index + 1,
            spotifyPopularity: [95, 92, 83][index],
            spotifyTrackId: nil,
            artistSpotifyId: nil,
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: AlbumArtPalettes(
                backgroundColor: drop.backgroundColor,
                borderColor: drop.borderColor
            ),
            droppedAt: nil
        )
    }
}

private struct TradeUserBadge: View {
    let name: String
    let color: Color
    let avatarOnRight: Bool

    var body: some View {
        HStack(spacing: 7) {
            if avatarOnRight {
                Text(name)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
            }

            Image(systemName: "person.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.black)
                .frame(width: 30, height: 30)
                .background(Circle().fill(color))
                .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 1))

            if !avatarOnRight {
                Text(name)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.68))
                .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
        )
    }
}

/// A flat drawing of the wooden record crate (no 3D view, so onboarding stays light): the drop's
/// cover on a sleeve sticking out of the top, and a "tune64" stencil on the front.
private struct LightweightCratePreview: View {
    let drop: ExampleDrop

    private let woodLight = Color(red: 0.80, green: 0.56, blue: 0.32)
    private let woodDark = Color(red: 0.55, green: 0.35, blue: 0.19)
    private let ink = Color(red: 0.16, green: 0.09, blue: 0.04)

    private var borderColor: Color {
        Color(hex: drop.borderColor) ?? Color.white.opacity(0.24)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Sleeves standing in the crate: two plain ones behind the drop's cover.
            ZStack(alignment: .bottom) {
                sleeve(Color(red: 0.19, green: 0.13, blue: 0.36))
                    .rotationEffect(.degrees(-7))
                    .offset(x: -10, y: -4)
                sleeve(Color(red: 0.25, green: 0.08, blue: 0.09))
                    .rotationEffect(.degrees(6))
                    .offset(x: 10, y: -8)
                CachedAsyncImage(url: URL(string: drop.coverUrl), transaction: Transaction(animation: nil)) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    default:
                        Color(red: 0.11, green: 0.11, blue: 0.12)
                    }
                }
                .frame(width: 82, height: 82)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.white.opacity(0.2), lineWidth: 1))
                .shadow(color: borderColor.opacity(0.35), radius: 10, x: 0, y: 0)
            }
            .padding(.bottom, 40)

            crateFront
                .frame(width: 112, height: 84)
        }
        .frame(width: 112, height: 154, alignment: .bottom)
    }

    private func sleeve(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(color)
            .frame(width: 80, height: 80)
            .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 2).padding(8))
    }

    private var crateFront: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [woodLight, woodDark], startPoint: .top, endPoint: .bottom))

            // Plank seams.
            VStack(spacing: 0) {
                ForEach(0..<3) { index in
                    Rectangle()
                        .fill(Color.clear)
                        .overlay(alignment: .top) {
                            if index > 0 {
                                Rectangle().fill(ink.opacity(0.55)).frame(height: 1.5)
                            }
                        }
                }
            }

            VStack(spacing: 4) {
                Text("TUNE64")
                    .font(.monumentExtended(size: 11))
                    .tracking(1.5)
                    .foregroundColor(ink.opacity(0.85))
                    .lineLimit(1)

                Text(drop.artist.uppercased())
                    .font(.system(size: 8, weight: .heavy))
                    .tracking(0.8)
                    .foregroundColor(ink.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color(red: 0.94, green: 0.89, blue: 0.78))
                    .rotationEffect(.degrees(-2))
            }
            .padding(.horizontal, 10)

            // Worn edges and steel corners.
            RoundedRectangle(cornerRadius: 6)
                .stroke(ink.opacity(0.45), lineWidth: 2)
            VStack {
                HStack { corner; Spacer(); corner }
                Spacer()
                HStack { corner; Spacer(); corner }
            }
            .padding(2)
        }
        .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 6)
    }

    private var corner: some View {
        RoundedRectangle(cornerRadius: 1.5)
            .fill(Color(red: 0.26, green: 0.25, blue: 0.26))
            .frame(width: 10, height: 10)
    }
}

private struct RhythmGamePreview: View {
    let accentColor: Color

    private let laneCount = 4
    private let tapNotes: [(lane: Int, progress: CGFloat)] = [
        (0, 0.25),
        (2, 0.38),
        (1, 0.54),
        (3, 0.70)
    ]

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let hitY = size.height * 0.78
            let topY = size.height * 0.12
            let bottomWidth = size.width * 0.92
            let topWidth = size.width * 0.18
            let centerX = size.width / 2

            ZStack {
                RoundedRectangle(cornerRadius: 24)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 7/255, green: 7/255, blue: 16/255),
                                Color(red: 15/255, green: 15/255, blue: 30/255),
                                accentColor.opacity(0.22)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    )
                    .shadow(color: accentColor.opacity(0.18), radius: 16, x: 0, y: 10)

                ForEach(0..<laneCount, id: \.self) { lane in
                    lanePath(
                        lane: lane,
                        size: size,
                        topY: topY,
                        hitY: hitY,
                        topWidth: topWidth,
                        bottomWidth: bottomWidth
                    )
                    .fill(
                        LinearGradient(
                            colors: [
                                lane % 2 == 0 ? Color.white.opacity(0.12) : Color.white.opacity(0.08),
                                Color.white.opacity(0.02)
                            ],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                }

                ForEach(1..<laneCount, id: \.self) { divider in
                    dividerPath(
                        divider: divider,
                        size: size,
                        topY: topY,
                        hitY: hitY,
                        topWidth: topWidth,
                        bottomWidth: bottomWidth
                    )
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.40),
                                Color.white.opacity(0.08)
                            ],
                            startPoint: .bottom,
                            endPoint: .top
                        ),
                        lineWidth: 1
                    )
                }

                stageEdgePath(
                    side: -1,
                    size: size,
                    topY: topY,
                    hitY: hitY,
                    topWidth: topWidth,
                    bottomWidth: bottomWidth
                )
                .stroke(Color.white.opacity(0.72), lineWidth: 1.2)
                .shadow(color: accentColor.opacity(0.55), radius: 8)

                stageEdgePath(
                    side: 1,
                    size: size,
                    topY: topY,
                    hitY: hitY,
                    topWidth: topWidth,
                    bottomWidth: bottomWidth
                )
                .stroke(Color.white.opacity(0.72), lineWidth: 1.2)
                .shadow(color: accentColor.opacity(0.55), radius: 8)

                holdNoteBody(
                    lane: 2,
                    startProgress: 0.58,
                    endProgress: 0.84,
                    size: size,
                    topY: topY,
                    hitY: hitY,
                    topWidth: topWidth,
                    bottomWidth: bottomWidth
                )

                ForEach(Array(tapNotes.enumerated()), id: \.offset) { _, note in
                    noteCapsule(
                        lane: note.lane,
                        progress: note.progress,
                        style: .tap,
                        size: size,
                        topY: topY,
                        hitY: hitY,
                        topWidth: topWidth,
                        bottomWidth: bottomWidth
                    )
                }

                noteCapsule(
                    lane: 2,
                    progress: 0.58,
                    style: .holdHead,
                    size: size,
                    topY: topY,
                    hitY: hitY,
                    topWidth: topWidth,
                    bottomWidth: bottomWidth
                )

                noteCapsule(
                    lane: 2,
                    progress: 0.84,
                    style: .holdTail,
                    size: size,
                    topY: topY,
                    hitY: hitY,
                    topWidth: topWidth,
                    bottomWidth: bottomWidth
                )

                RoundedRectangle(cornerRadius: 4)
                    .fill(accentColor.opacity(0.26))
                    .frame(width: bottomWidth, height: 17)
                    .position(x: centerX, y: hitY)

                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.white.opacity(0.94))
                    .frame(width: bottomWidth, height: 3)
                    .position(x: centerX, y: hitY)
                    .shadow(color: accentColor.opacity(0.75), radius: 8)

                ForEach(0..<laneCount, id: \.self) { lane in
                    let receptor = projectedRect(
                        lane: lane,
                        progress: 1,
                        size: size,
                        topY: topY,
                        hitY: hitY,
                        topWidth: topWidth,
                        bottomWidth: bottomWidth
                    )
                    Capsule()
                        .fill(Color.white.opacity(lane == 1 ? 0.34 : 0.16))
                        .frame(width: receptor.width * 0.74, height: 8)
                        .position(x: receptor.midX, y: hitY)
                }

                VStack {
                    HStack {
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("SCORE")
                                .font(.system(size: 7, weight: .black, design: .rounded))
                                .foregroundColor(.white.opacity(0.55))
                            Text("12400")
                                .font(.system(size: 14, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .monospacedDigit()
                            Text("98.6%")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .foregroundColor(Color(red: 1, green: 0.90, blue: 0.45))
                                .monospacedDigit()
                        }
                    }
                    Spacer()
                }
                .padding(.top, 14)
                .padding(.trailing, 14)

                VStack(spacing: 1) {
                    Text("COMBO")
                        .font(.system(size: 8, weight: .black, design: .rounded))
                        .foregroundColor(.white.opacity(0.82))
                    Text("24")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .monospacedDigit()
                        .shadow(color: .black.opacity(0.4), radius: 8, y: 5)
                }
                .offset(y: -38)

                Text("PERFECT")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundColor(Color(red: 1, green: 0.82, blue: 0.28))
                    .shadow(color: .black.opacity(0.45), radius: 9, y: 5)
                    .position(x: centerX, y: hitY - 44)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
        }
    }

    private enum PreviewNoteStyle {
        case tap
        case holdHead
        case holdTail
    }

    private func lanePath(
        lane: Int,
        size: CGSize,
        topY: CGFloat,
        hitY: CGFloat,
        topWidth: CGFloat,
        bottomWidth: CGFloat
    ) -> Path {
        let topLaneWidth = topWidth / CGFloat(laneCount)
        let bottomLaneWidth = bottomWidth / CGFloat(laneCount)
        let topLeft = size.width / 2 - topWidth / 2 + CGFloat(lane) * topLaneWidth
        let bottomLeft = size.width / 2 - bottomWidth / 2 + CGFloat(lane) * bottomLaneWidth

        return Path { path in
            path.move(to: CGPoint(x: bottomLeft, y: hitY))
            path.addLine(to: CGPoint(x: bottomLeft + bottomLaneWidth, y: hitY))
            path.addLine(to: CGPoint(x: topLeft + topLaneWidth, y: topY))
            path.addLine(to: CGPoint(x: topLeft, y: topY))
            path.closeSubpath()
        }
    }

    private func dividerPath(
        divider: Int,
        size: CGSize,
        topY: CGFloat,
        hitY: CGFloat,
        topWidth: CGFloat,
        bottomWidth: CGFloat
    ) -> Path {
        let topX = size.width / 2 - topWidth / 2 + CGFloat(divider) * topWidth / CGFloat(laneCount)
        let bottomX = size.width / 2 - bottomWidth / 2 + CGFloat(divider) * bottomWidth / CGFloat(laneCount)

        return Path { path in
            path.move(to: CGPoint(x: bottomX, y: hitY))
            path.addLine(to: CGPoint(x: topX, y: topY))
        }
    }

    private func stageEdgePath(
        side: CGFloat,
        size: CGSize,
        topY: CGFloat,
        hitY: CGFloat,
        topWidth: CGFloat,
        bottomWidth: CGFloat
    ) -> Path {
        let topX = size.width / 2 + side * topWidth / 2
        let bottomX = size.width / 2 + side * bottomWidth / 2

        return Path { path in
            path.move(to: CGPoint(x: bottomX, y: hitY))
            path.addLine(to: CGPoint(x: topX, y: topY))
        }
    }

    private func projectedRect(
        lane: Int,
        progress: CGFloat,
        size: CGSize,
        topY: CGFloat,
        hitY: CGFloat,
        topWidth: CGFloat,
        bottomWidth: CGFloat
    ) -> CGRect {
        let clampedProgress = min(1, max(0, progress))
        let width = topWidth + (bottomWidth - topWidth) * clampedProgress
        let laneWidth = width / CGFloat(laneCount)
        let x = size.width / 2 - width / 2 + CGFloat(lane) * laneWidth
        let y = topY + (hitY - topY) * clampedProgress
        return CGRect(x: x, y: y, width: laneWidth, height: 1)
    }

    private func noteCapsule(
        lane: Int,
        progress: CGFloat,
        style: PreviewNoteStyle,
        size: CGSize,
        topY: CGFloat,
        hitY: CGFloat,
        topWidth: CGFloat,
        bottomWidth: CGFloat
    ) -> some View {
        let rect = projectedRect(
            lane: lane,
            progress: progress,
            size: size,
            topY: topY,
            hitY: hitY,
            topWidth: topWidth,
            bottomWidth: bottomWidth
        )
        let scale = 0.55 + progress * 0.55
        let noteWidth = rect.width * 0.84
        let noteHeight = 10 * scale
        let colors = noteColors(style)

        return Capsule()
            .fill(colors.border)
            .frame(width: noteWidth, height: noteHeight)
            .overlay(
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [colors.top, colors.bottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .padding(1.5)
            )
            .overlay(
                Capsule()
                    .fill(Color.white.opacity(0.82))
                    .frame(width: noteWidth * 0.56, height: noteHeight * 0.25)
            )
            .shadow(color: colors.bottom.opacity(0.45), radius: 7, x: 0, y: 3)
            .position(x: rect.midX, y: rect.minY)
    }

    private func holdNoteBody(
        lane: Int,
        startProgress: CGFloat,
        endProgress: CGFloat,
        size: CGSize,
        topY: CGFloat,
        hitY: CGFloat,
        topWidth: CGFloat,
        bottomWidth: CGFloat
    ) -> some View {
        let startRect = projectedRect(
            lane: lane,
            progress: startProgress,
            size: size,
            topY: topY,
            hitY: hitY,
            topWidth: topWidth,
            bottomWidth: bottomWidth
        )
        let endRect = projectedRect(
            lane: lane,
            progress: endProgress,
            size: size,
            topY: topY,
            hitY: hitY,
            topWidth: topWidth,
            bottomWidth: bottomWidth
        )

        return Path { path in
            path.move(to: CGPoint(x: startRect.midX - startRect.width * 0.25, y: startRect.minY))
            path.addLine(to: CGPoint(x: startRect.midX + startRect.width * 0.25, y: startRect.minY))
            path.addLine(to: CGPoint(x: endRect.midX + endRect.width * 0.25, y: endRect.minY))
            path.addLine(to: CGPoint(x: endRect.midX - endRect.width * 0.25, y: endRect.minY))
            path.closeSubpath()
        }
        .fill(
            LinearGradient(
                colors: [
                    Color(red: 0.30, green: 0.88, blue: 0.55).opacity(0.32),
                    Color(red: 0.45, green: 1.00, blue: 0.66).opacity(0.52)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .shadow(color: Color(red: 0.30, green: 1.0, blue: 0.55).opacity(0.25), radius: 8)
    }

    private func noteColors(_ style: PreviewNoteStyle) -> (top: Color, bottom: Color, border: Color) {
        switch style {
        case .tap:
            return (
                Color(red: 0.45, green: 0.85, blue: 1.0),
                Color(red: 0.10, green: 0.55, blue: 0.95),
                Color(red: 0.04, green: 0.26, blue: 0.55)
            )
        case .holdHead, .holdTail:
            return (
                Color(red: 0.55, green: 1.0, blue: 0.72),
                Color(red: 0.12, green: 0.78, blue: 0.42),
                Color(red: 0.03, green: 0.42, blue: 0.22)
            )
        }
    }
}

#Preview {
    NewUserOnboardingView(onContinue: {})
}
