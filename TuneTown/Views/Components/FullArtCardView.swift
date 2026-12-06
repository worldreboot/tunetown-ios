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

    /// The cover's own colour (the palette stored with the song), so the whole card leans one hue.
    private var tint: CardTint {
        CardTint(hex: card.albumArtPalettes?.backgroundColor) ?? CardTint(red: 0.14, green: 0.14, blue: 0.23)
    }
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

            // Wash the art toward the cover's colour, then shade the lower half with a deep tone of
            // it. The shade is light enough for the art to show behind the text, which has its
            // own black outline to stay readable.
            Rectangle()
                .fill(tint.color)
                .blendMode(.color)
                .opacity(0.34)
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: tint.deep.opacity(0.45), location: 0),
                    .init(color: .clear, location: 0.20),
                    .init(color: .clear, location: 0.40),
                    .init(color: tint.deep.opacity(0.38), location: 0.58),
                    .init(color: tint.deep.opacity(0.58), location: 0.78),
                    .init(color: tint.deep.opacity(0.70), location: 1)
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
            .padding(9.5 * unit)

            // The frame: a border in the cover's own colour, so it belongs to the art, with a
            // dark keyline inside it. (Rarity shows in the tag, the banner and the holo instead.)
            RoundedRectangle(cornerRadius: 13 * unit, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        gradient: Gradient(stops: [
                            .init(color: tint.edge(lightenedBy: 0.28), location: 0),
                            .init(color: tint.edge(), location: 0.35),
                            .init(color: tint.edge(darkenedBy: 0.22), location: 0.70),
                            .init(color: tint.edge(), location: 1)
                        ]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 7 * unit
                )
            RoundedRectangle(cornerRadius: 7.5 * unit, style: .continuous)
                .strokeBorder(Color.black.opacity(0.85), lineWidth: 1.2 * unit)
                .padding(6.4 * unit)
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: 13 * unit, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 8 * unit, y: 4 * unit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.trackName + " by " + card.artistName + ", " + RarityColors.displayName(for: card.rarityTier))
    }

    // MARK: - Pieces

    /// The cover zoomed to fill the whole card (its sides are cropped), so the art runs behind
    /// everything, text included.
    private var art: some View {
        CachedAsyncImage(url: URL(string: card.imageUrl)) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            LinearGradient(
                colors: [tint.color, tint.deep],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipped()
    }

    /// Top line: rarity tag, the song's title, and the card's serial number on the right.
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5 * unit) {
            Text(RarityColors.displayName(for: card.rarityTier).uppercased())
                .font(.cardText(6.5 * unit, .heavy, italic: true))
                .foregroundColor(.black)
                .padding(.horizontal, 4 * unit)
                .padding(.vertical, 1.5 * unit)
                .background(
                    Capsule().fill(LinearGradient(colors: look.tag, startPoint: .leading, endPoint: .trailing))
                )

            Text(card.trackName)
                .font(.cardText(15 * unit, .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .cardInk(unit)

            Spacer(minLength: 2 * unit)

            if let serial = card.craftNumber {
                HStack(alignment: .firstTextBaseline, spacing: 1.5 * unit) {
                    Text("No.")
                        .font(.cardText(7 * unit, .heavy))
                    Text(String(serial))
                        .font(.cardText(17 * unit, .heavy))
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
        VStack(alignment: .leading, spacing: 5 * unit) {
            HStack(spacing: 6 * unit) {
                tag("Artist")
                Text(TextUtilities.getFirstArtistName(card.artistName))
                    .font(.cardText(13 * unit, .bold))
                    .foregroundColor(look.artist)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .cardInk(unit)
            }

            if let album = card.albumName, !album.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6 * unit) {
                    tag("Album")
                    Text(album)
                        .font(.cardText(11 * unit, .semibold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .cardInk(unit)
                    Spacer(minLength: 0)
                }
            }

            // Large cards carry the card's story and a stat row, like the text on a printed card.
            if hasMotion {
                if let serial = card.craftNumber {
                    bodyText(Self.ordinal(serial) + " copy of this song ever pulled. Play it in a rhythm run to earn coins.")
                }
                if let popularity = card.spotifyPopularity {
                    HStack(alignment: .firstTextBaseline, spacing: 3 * unit) {
                        Text("POP")
                            .font(.cardText(6 * unit, .heavy))
                        Text("Popularity")
                            .font(.cardText(12 * unit, .heavy))
                        Spacer(minLength: 0)
                        Text(String(popularity))
                            .font(.cardText(17 * unit, .heavy))
                    }
                    .foregroundColor(.white)
                    .cardInk(unit)
                }
            } else if let popularity = card.spotifyPopularity {
                HStack {
                    Spacer(minLength: 0)
                    Text(String(popularity))
                        .font(.cardText(20 * unit, .heavy))
                        .foregroundColor(.white)
                        .cardInk(unit)
                }
            }

            // The banner: the card's edition, in the rarity's colour.
            HStack(spacing: 6 * unit) {
                Image(systemName: "music.note")
                    .font(.cardText(10 * unit, .heavy))
                Text(RarityColors.displayName(for: card.rarityTier) + " Edition")
                    .font(.cardText(13 * unit, .heavy, italic: true))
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

            if hasMotion {
                bodyText(look.blurb)
            }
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
                .font(.cardText(5.5 * unit, .semibold))
                .foregroundColor(.white.opacity(0.75))
        }
        .padding(.horizontal, 6 * unit)
        .padding(.bottom, 4 * unit)
    }

    private func bodyText(_ text: String) -> some View {
        Text(text)
            .font(.cardText(8.6 * unit, .semibold))
            .foregroundColor(.white)
            .lineSpacing(0.6 * unit)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardInk(unit)
    }

    /// "The 7th", "The 112th", "The 2,048th".
    private static func ordinal(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        formatter.locale = Locale(identifier: "en_US")
        return "The " + (formatter.string(from: NSNumber(value: number)) ?? String(number))
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.cardText(8 * unit, .heavy, italic: true))
            .foregroundColor(.white)
            .padding(.horizontal, 6 * unit)
            .padding(.vertical, 2 * unit)
            .background(
                Capsule()
                    .fill(tint.deep.opacity(0.92))
                    .overlay(Capsule().stroke(Color.white.opacity(0.85), lineWidth: 0.7 * unit))
            )
    }

    private func cell(_ label: String, value: String) -> some View {
        HStack(spacing: 3 * unit) {
            Text(label)
                .font(.cardText(6 * unit, .bold))
                .foregroundColor(.black.opacity(0.6))
            Text(value)
                .font(.cardText(7.5 * unit, .heavy))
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
    let banner: [Color]
    let bannerEdge: Color
    let tag: [Color]
    let artist: Color
    /// One line about the edition, printed under the banner.
    let blurb: String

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
                banner: [rgb(0xFF73CC), rgb(0x998CFF), rgb(0x59E6FF), rgb(0x8CFFA6, 0.85)],
                bannerEdge: .white.opacity(0.9),
                tag: prism,
                artist: .white,
                blurb: "A prismatic master, the rarest pull there is."
            )
        case "rare":
            return FullArtLook(
                banner: [rgb(0xF8DC84), rgb(0xD9A52E), rgb(0xB07E0C, 0.8)],
                bannerEdge: rgb(0xFFF6C8, 0.9),
                tag: [rgb(0xFFF3B0), rgb(0xE9C46A)],
                artist: rgb(0xF2D98C),
                blurb: "A gold pressing. Few crates hold one."
            )
        case "uncommon":
            return FullArtLook(
                banner: [rgb(0xCED3DC, 0.92), rgb(0x8C93A0, 0.6)],
                bannerEdge: .white.opacity(0.75),
                tag: [rgb(0xC9CED6), rgb(0xC9CED6)],
                artist: rgb(0xE6E9EF),
                blurb: "A coloured pressing. Harder to find than the standard."
            )
        default:
            // Common is deliberately the quietest: a dark banner with only a bronze outline.
            return FullArtLook(
                banner: [.black.opacity(0.62), .black.opacity(0.62)],
                bannerEdge: rgb(0xB9783A),
                tag: [rgb(0xB9783A), rgb(0xB9783A)],
                artist: rgb(0xE6A066),
                blurb: "A standard pressing, the kind every crate carries."
            )
        }
    }
}

/// A cover's colour and the deep shade of it used behind text.
private struct CardTint {
    let red: Double
    let green: Double
    let blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// From "#RRGGBB"; nil for anything else.
    init?(hex: String?) {
        guard let hex else { return nil }
        let digits = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    var color: Color { Color(red: red, green: green, blue: blue) }
    /// 42% of the colour over black.
    var deep: Color { Color(red: red * 0.42, green: green * 0.42, blue: blue * 0.42) }

    /// The border's colour: the cover's colour, lifted when it is near black so the border still
    /// shows a hue, then optionally mixed toward white or black for the border's sheen.
    func edge(lightenedBy light: Double = 0, darkenedBy dark: Double = 0) -> Color {
        var parts = [red, green, blue]
        let top = parts.max() ?? 0
        if top < 0.02 {
            parts = [0.30, 0.30, 0.36]
        } else if top < 0.45 {
            parts = parts.map { $0 * 0.45 / top }
        }
        parts = parts.map { ($0 + (1 - $0) * light) * (1 - dark) }
        return Color(red: parts[0], green: parts[1], blue: parts[2])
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

private extension Font {
    /// The card's typeface: Gill Sans, a humanist sans that ships with iOS and is the classic look
    /// of printed trading cards. Falls back to the system font if a face is missing.
    static func cardText(_ size: CGFloat, _ weight: Font.Weight, italic: Bool = false) -> Font {
        let name: String
        switch weight {
        case .heavy, .black, .bold:
            name = italic ? "GillSans-BoldItalic" : "GillSans-Bold"
        case .semibold, .medium:
            name = italic ? "GillSans-SemiBoldItalic" : "GillSans-SemiBold"
        default:
            name = italic ? "GillSans-Italic" : "GillSans"
        }
        return .custom(name, fixedSize: size)
    }
}

private extension View {
    /// A hard black outline around light text, like print outlined in ink, so it reads over any
    /// cover. (SwiftUI has no text stroke; four offset copies of the shadow draw the outline.)
    func cardInk(_ unit: CGFloat) -> some View {
        let edge = 0.75 * unit
        return self
            .shadow(color: .black, radius: 0, x: edge, y: edge)
            .shadow(color: .black, radius: 0, x: -edge, y: -edge)
            .shadow(color: .black, radius: 0, x: edge, y: -edge)
            .shadow(color: .black, radius: 0, x: -edge, y: edge)
            .shadow(color: .black.opacity(0.6), radius: 1.2 * unit, y: 1.2 * unit)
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

    var body: some View {
        let lightX = 0.5 + tilt.x * 0.65
        let lightY = 0.4 - tilt.y * 0.65
        let foil = min(1, strength * tuning.foil)
        let light = min(0.5, 0.2 * strength * tuning.light + 0.04)

        ZStack {
            // Always a little sparkle, even with the phone still.
            Image(uiImage: SparkleTexture.tileA)
                .resizable(resizingMode: .tile)
                .opacity(0.42 * foil)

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

    /// One layer of stars, lit around a point. Each star has its own colour, and the colours
    /// shift as the phone tilts, the way a holo sticker changes with the angle.
    private func starLayer(_ tile: UIImage, x: Double, y: Double) -> some View {
        Image(uiImage: tile)
            .resizable(resizingMode: .tile)
            .hueRotation(.degrees(tilt.x * 110 + tilt.y * 60))
            .mask(
                RadialGradient(
                    gradient: Gradient(stops: [
                        .init(color: .white, location: 0),
                        .init(color: .white.opacity(0.7), location: 0.45),
                        .init(color: .clear, location: 1)
                    ]),
                    center: UnitPoint(x: x, y: y),
                    startRadius: 0,
                    endRadius: size.height * 0.6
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

            // A few large stars of mixed sizes, each its own saturated colour, kept inside the tile so none is
            // cut at its edge. Most have four points; some are eight-pointed bursts.
            for _ in 0..<11 {
                let radius = 3.5 + next() * next() * 13
                let x = radius + next() * (side - radius * 2)
                let y = radius + next() * (side - radius * 2)
                let isBurst = next() < 0.3
                let points = isBurst ? 16 : 8
                let inner: CGFloat = isBurst ? 0.42 : 0.2
                let turn = next() < 0.25 ? CGFloat.pi / 4 : 0
                let path = CGMutablePath()
                for point in 0..<points {
                    let angle = turn + CGFloat(point) * 2 * .pi / CGFloat(points)
                    let reach = point % 2 == 0 ? radius : radius * inner
                    let position = CGPoint(x: x + cos(angle) * reach, y: y + sin(angle) * reach)
                    if point == 0 {
                        path.move(to: position)
                    } else {
                        path.addLine(to: position)
                    }
                }
                path.closeSubpath()
                cg.addPath(path)
                let color = UIColor(hue: next(), saturation: 0.85 + next() * 0.15, brightness: 1, alpha: 0.9 + next() * 0.1)
                cg.setFillColor(color.cgColor)
                cg.fillPath()
                // A white heart makes the star read as light, not paint.
                cg.setFillColor(UIColor.white.withAlphaComponent(0.85).cgColor)
                cg.fillEllipse(in: CGRect(x: x - radius * 0.14, y: y - radius * 0.14, width: radius * 0.28, height: radius * 0.28))
            }

            // Small round glints between them.
            for _ in 0..<16 {
                let radius = 0.4 + next() * 1.1
                let x = radius + next() * (side - radius * 2)
                let y = radius + next() * (side - radius * 2)
                let color = UIColor(hue: next(), saturation: 0.35 + next() * 0.4, brightness: 1, alpha: 0.5 + next() * 0.5)
                cg.setFillColor(color.cgColor)
                cg.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
        }
    }
}
