import SwiftUI
import UIKit

/// A trial card style: the cover fills the whole card, with the song's details in panels over it
/// and a sparkle holo that lights up as the phone tilts. Shown in the Card Effects test screen
/// next to the classic card; nothing else uses it yet.
struct FullArtCardView: View {
    let card: UserCard
    let cardWidth: CGFloat
    let cardHeight: CGFloat

    /// Sizes are written for a 270-point-wide card and scale from there.
    private var unit: CGFloat { cardWidth / 270 }
    private var rarity: String { normalizeRarity(card.rarityTier) }
    private var look: FullArtLook { FullArtLook.forRarity(rarity) }
    /// Large cards get the moving holo; small ones a still, fainter sparkle.
    private var hasMotion: Bool { cardWidth >= 230 }

    private var holoStrength: Double {
        switch rarity {
        case "epic": return 1.0
        case "rare": return 0.8
        case "uncommon": return 0.5
        default: return 0.25
        }
    }

    var body: some View {
        ZStack {
            art

            // Darken the lower part so the panels' text reads on any cover.
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .black.opacity(0.35), location: 0),
                    .init(color: .clear, location: 0.22),
                    .init(color: .clear, location: 0.40),
                    .init(color: .black.opacity(0.55), location: 0.62),
                    .init(color: .black.opacity(0.82), location: 0.78),
                    .init(color: .black.opacity(0.9), location: 1)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )

            if hasMotion {
                SparkleHoloOverlay(size: CGSize(width: cardWidth, height: cardHeight), strength: holoStrength)
            } else {
                Image(uiImage: SparkleTexture.tileA)
                    .resizable(resizingMode: .tile)
                    .opacity(0.35 * holoStrength)
                    .blendMode(.plusLighter)
            }

            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
                detailPanels
                // The fine print is unreadable at grid size, so small cards leave it off.
                if hasMotion {
                    footer
                }
            }
            .padding(7 * unit)

            // The frame: a rim in the rarity's material with a hairline inside it.
            RoundedRectangle(cornerRadius: 13 * unit, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: look.rim, startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 4.5 * unit
                )
            RoundedRectangle(cornerRadius: 9 * unit, style: .continuous)
                .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.6 * unit)
                .padding(5.5 * unit)
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: 13 * unit, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 8 * unit, y: 4 * unit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.trackName + " by " + card.artistName + ", " + RarityColors.displayName(for: card.rarityTier))
    }

    // MARK: - Pieces

    /// The whole square cover across the top, uncropped, and the same cover mirrored below it to
    /// fill the rest of the card (the shade over it turns that into a dark base for the panels).
    private var art: some View {
        VStack(spacing: 0) {
            cover
            cover
                .scaleEffect(x: 1, y: -1)
        }
        .frame(width: cardWidth, height: cardHeight, alignment: .top)
        .clipped()
    }

    private var cover: some View {
        CachedAsyncImage(url: URL(string: card.imageUrl)) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            LinearGradient(
                colors: [look.artist.opacity(0.5), Color(red: 0.06, green: 0.06, blue: 0.12)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: cardWidth, height: cardWidth)
        .clipped()
    }

    /// Top line: rarity tag, the song's title, and the card's serial number on the right.
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5 * unit) {
            Text(RarityColors.displayName(for: card.rarityTier).uppercased())
                .font(.system(size: 6.5 * unit, weight: .heavy))
                .italic()
                .foregroundColor(.black)
                .padding(.horizontal, 4 * unit)
                .padding(.vertical, 1.5 * unit)
                .background(
                    Capsule().fill(LinearGradient(colors: look.tag, startPoint: .leading, endPoint: .trailing))
                )

            Text(card.trackName)
                .font(.system(size: 15 * unit, weight: .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .cardInk(unit)

            Spacer(minLength: 2 * unit)

            if let serial = card.craftNumber {
                HStack(alignment: .firstTextBaseline, spacing: 1.5 * unit) {
                    Text("No.")
                        .font(.system(size: 7 * unit, weight: .heavy))
                    Text(String(serial))
                        .font(.system(size: 17 * unit, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .foregroundColor(.white)
                .cardInk(unit)
            }
        }
        .padding(.horizontal, 6 * unit)
        .padding(.top, 5 * unit)
    }

    /// The lower half: who it's by, what it's from, and the rarity banner.
    private var detailPanels: some View {
        VStack(alignment: .leading, spacing: 6 * unit) {
            HStack(spacing: 6 * unit) {
                tag("Artist")
                Text(TextUtilities.getFirstArtistName(card.artistName))
                    .font(.system(size: 13 * unit, weight: .bold))
                    .foregroundColor(look.artist)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .cardInk(unit)
            }

            if let album = card.albumName, !album.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6 * unit) {
                    tag("Album")
                    Text(album)
                        .font(.system(size: 11 * unit, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .cardInk(unit)
                    Spacer(minLength: 0)
                    if let popularity = card.spotifyPopularity {
                        Text(String(popularity))
                            .font(.system(size: 20 * unit, weight: .heavy))
                            .foregroundColor(.white)
                            .cardInk(unit)
                    }
                }
            }

            // The banner: the card's edition, in the rarity's colour.
            HStack(spacing: 6 * unit) {
                Image(systemName: "music.note")
                    .font(.system(size: 10 * unit, weight: .heavy))
                Text(RarityColors.displayName(for: card.rarityTier) + " Edition")
                    .font(.system(size: 13 * unit, weight: .heavy))
                    .italic()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text("tune64")
                    .font(.monumentExtended(size: 9 * unit))
                    .lineLimit(1)
            }
            .foregroundColor(.white)
            .cardInk(unit)
            .padding(.horizontal, 12 * unit)
            .frame(height: 24 * unit)
            .background(
                BannerShape(slant: 9 * unit)
                    .fill(LinearGradient(colors: look.banner, startPoint: .leading, endPoint: .trailing))
                    .overlay(BannerShape(slant: 9 * unit).stroke(look.bannerEdge, lineWidth: 0.8 * unit))
            )
        }
        .padding(.horizontal, 6 * unit)
        .padding(.bottom, (hasMotion ? 7 : 9) * unit)
    }

    /// Bottom strip: small pale cells, like the fine print on a printed card.
    private var footer: some View {
        VStack(spacing: 3 * unit) {
            HStack(spacing: 4 * unit) {
                cell("serial", value: card.craftNumber.map { "#" + String($0) } ?? "—")
                cell("rarity", value: RarityColors.displayName(for: card.rarityTier))
                cell("plays as", value: "rhythm")
            }
            Text("tune64 collectible song card")
                .font(.system(size: 5.5 * unit, weight: .semibold))
                .foregroundColor(.white.opacity(0.75))
        }
        .padding(.horizontal, 6 * unit)
        .padding(.bottom, 4 * unit)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 8 * unit, weight: .heavy))
            .italic()
            .foregroundColor(.white)
            .padding(.horizontal, 6 * unit)
            .padding(.vertical, 2 * unit)
            .background(
                Capsule()
                    .fill(Color.black.opacity(0.85))
                    .overlay(Capsule().stroke(Color.white.opacity(0.8), lineWidth: 0.7 * unit))
            )
    }

    private func cell(_ label: String, value: String) -> some View {
        HStack(spacing: 3 * unit) {
            Text(label)
                .font(.system(size: 6 * unit, weight: .bold))
                .foregroundColor(.black.opacity(0.6))
            Text(value)
                .font(.system(size: 7.5 * unit, weight: .heavy))
                .foregroundColor(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2.5 * unit)
        .background(RoundedRectangle(cornerRadius: 3 * unit).fill(Color.white.opacity(0.82)))
    }
}

/// How each rarity is dressed on a full-art card. The tiers step up in material: dull bronze,
/// satin silver, bright gold, then prismatic. (The app's plain rarity colours don't work here:
/// Epic's is white, which made the top tier the plainest card.)
private struct FullArtLook {
    let rim: [Color]
    let banner: [Color]
    let bannerEdge: Color
    let tag: [Color]
    let artist: Color

    private static func rgb(_ hex: UInt32, _ opacity: Double = 1) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    private static let prism: [Color] = [
        rgb(0xFF73CC), rgb(0x998CFF), rgb(0x59E6FF), rgb(0x8CFFA6), rgb(0xFFEB73), rgb(0xFF73CC)
    ]

    static func forRarity(_ rarity: String) -> FullArtLook {
        switch rarity {
        case "epic":
            return FullArtLook(
                rim: prism,
                banner: [rgb(0xFF73CC), rgb(0x998CFF), rgb(0x59E6FF), rgb(0x8CFFA6, 0.85)],
                bannerEdge: .white.opacity(0.9),
                tag: prism,
                artist: .white
            )
        case "rare":
            return FullArtLook(
                rim: [rgb(0xB8860B), rgb(0xFFF3B0), rgb(0xE9C46A), rgb(0xA8770A)],
                banner: [rgb(0xF8DC84), rgb(0xD9A52E), rgb(0xB07E0C, 0.8)],
                bannerEdge: rgb(0xFFF6C8, 0.9),
                tag: [rgb(0xFFF3B0), rgb(0xE9C46A)],
                artist: rgb(0xF2D98C)
            )
        case "uncommon":
            return FullArtLook(
                rim: [rgb(0x8D939D), rgb(0xF4F6FA), rgb(0xA9AFB9), rgb(0x767C86)],
                banner: [rgb(0xCED3DC, 0.92), rgb(0x8C93A0, 0.6)],
                bannerEdge: .white.opacity(0.75),
                tag: [rgb(0xC9CED6), rgb(0xC9CED6)],
                artist: rgb(0xE6E9EF)
            )
        default:
            // Common is deliberately the quietest: a dark banner with only a bronze outline.
            return FullArtLook(
                rim: [rgb(0x7A4F26), rgb(0xC98F55), rgb(0x8A5A2B), rgb(0x5E3C1C)],
                banner: [.black.opacity(0.62), .black.opacity(0.62)],
                bannerEdge: rgb(0xB9783A),
                tag: [rgb(0xB9783A), rgb(0xB9783A)],
                artist: rgb(0xE6A066)
            )
        }
    }
}

/// A bar with slanted ends, for the edition banner.
private struct BannerShape: Shape {
    let slant: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + slant, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - slant, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private extension View {
    /// A dark edge around light text so it reads over any cover, like print outlined in ink.
    func cardInk(_ unit: CGFloat) -> some View {
        self
            .shadow(color: .black.opacity(0.95), radius: 0.6 * unit)
            .shadow(color: .black.opacity(0.8), radius: 1.6 * unit, y: 0.8 * unit)
    }
}

/// The holo on a full-art card: scattered stars and glints that light up where the light falls.
/// Two star layers are lit from opposite sides, so different stars catch as the phone tilts.
struct SparkleHoloOverlay: View {
    let size: CGSize
    /// 0 to 1: how bright the holo is for this rarity.
    let strength: Double

    @ObservedObject private var tilt = CardTilt.shared
    @ObservedObject private var tuning = CardFoilTuning.shared
    @State private var isWatching = false

    private let rainbow: [Color] = [
        Color(red: 1.0, green: 0.45, blue: 0.80),
        Color(red: 0.60, green: 0.55, blue: 1.0),
        Color(red: 0.35, green: 0.90, blue: 1.0),
        Color(red: 0.55, green: 1.0, blue: 0.65),
        Color(red: 1.0, green: 0.92, blue: 0.45),
        Color(red: 1.0, green: 0.45, blue: 0.80)
    ]

    var body: some View {
        let lightX = 0.5 + tilt.x * 0.65
        let lightY = 0.4 - tilt.y * 0.65
        let foil = min(1, strength * tuning.foil)
        let light = min(0.5, 0.2 * strength * tuning.light + 0.04)

        ZStack {
            // Always a little sparkle, even with the phone still.
            Image(uiImage: SparkleTexture.tileA)
                .resizable(resizingMode: .tile)
                .opacity(0.22 * foil)

            starLayer(SparkleTexture.tileA, x: lightX, y: lightY)
                .opacity(foil)
            starLayer(SparkleTexture.tileB, x: 1 - lightX, y: 1 - lightY)
                .opacity(foil * 0.85)

            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .clear, location: 0.32),
                    .init(color: .white.opacity(light), location: 0.50),
                    .init(color: .clear, location: 0.68)
                ]),
                startPoint: UnitPoint(x: lightX - 0.75, y: lightY - 0.55),
                endPoint: UnitPoint(x: lightX + 0.75, y: lightY + 0.55)
            )
        }
        .blendMode(.plusLighter)
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { setWatching(true) }
        .onDisappear { setWatching(false) }
    }

    private func starLayer(_ tile: UIImage, x: Double, y: Double) -> some View {
        LinearGradient(
            colors: rainbow,
            startPoint: UnitPoint(x: -0.3 + tilt.x * 0.6, y: 0),
            endPoint: UnitPoint(x: 1.3 + tilt.x * 0.6, y: 1)
        )
        .mask(Image(uiImage: tile).resizable(resizingMode: .tile))
        .mask(
            RadialGradient(
                gradient: Gradient(stops: [
                    .init(color: .white, location: 0),
                    .init(color: .white.opacity(0.6), location: 0.4),
                    .init(color: .clear, location: 1)
                ]),
                center: UnitPoint(x: x, y: y),
                startRadius: 0,
                endRadius: size.height * 0.55
            )
        )
    }

    private func setWatching(_ watching: Bool) {
        guard watching != isWatching else { return }
        isWatching = watching
        if watching {
            tilt.begin()
        } else {
            tilt.end()
        }
    }
}

/// Star-and-glint tiles for the sparkle holo, drawn once. Two different scatters, so the two
/// layers of the holo don't line up.
enum SparkleTexture {
    static let tileA = make(seed: 0x1234_ABCD)
    static let tileB = make(seed: 0x0BAD_5EED)

    private static func make(seed start: UInt32) -> UIImage {
        let side: CGFloat = 120
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { context in
            let cg = context.cgContext
            var seed = start
            func next() -> CGFloat {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                return CGFloat(seed >> 8) / CGFloat(1 << 24)
            }

            // Four-pointed stars of mixed sizes, kept inside the tile so none is cut at its edge.
            for _ in 0..<15 {
                let radius = 2.5 + next() * next() * 8
                let x = radius + next() * (side - radius * 2)
                let y = radius + next() * (side - radius * 2)
                let path = CGMutablePath()
                for point in 0..<8 {
                    let angle = CGFloat(point) * .pi / 4
                    let reach = point % 2 == 0 ? radius : radius * 0.2
                    let position = CGPoint(x: x + cos(angle) * reach, y: y + sin(angle) * reach)
                    if point == 0 {
                        path.move(to: position)
                    } else {
                        path.addLine(to: position)
                    }
                }
                path.closeSubpath()
                cg.addPath(path)
                cg.setFillColor(UIColor.white.withAlphaComponent(0.6 + next() * 0.4).cgColor)
                cg.fillPath()
            }

            // Small round glints between them.
            for _ in 0..<34 {
                let radius = 0.4 + next() * 1.1
                let x = radius + next() * (side - radius * 2)
                let y = radius + next() * (side - radius * 2)
                cg.setFillColor(UIColor.white.withAlphaComponent(0.4 + next() * 0.6).cgColor)
                cg.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
        }
    }
}
