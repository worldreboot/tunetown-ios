import SwiftUI
import UIKit

/// A trial card style: the cover fills the whole card, with the song's details printed over it
/// in rows, and a sparkle holo that lights up as the phone tilts. One bright colour, taken from
/// the cover, runs through the frame, bars and labels. Shown in the Card Effects test screen
/// next to the classic card; nothing else uses it yet.
struct FullArtCardView: View {
    let card: UserCard
    let cardWidth: CGFloat
    let cardHeight: CGFloat

    @ObservedObject private var trackFacts = TrackFactsStore.shared

    /// Sizes are written for a 270-point-wide card and scale from there.
    private var unit: CGFloat { cardWidth / 270 }
    private var rarity: String { normalizeRarity(card.rarityTier) }
    private var look: FullArtLook { FullArtLook.forRarity(rarity) }
    /// Large cards get the moving holo and every row; small ones only the header and artist.
    private var isLarge: Bool { cardWidth >= 230 }

    /// The cover's own colour (the palette stored with the song).
    private var tint: CardTint {
        CardTint(hex: card.albumArtPalettes?.backgroundColor) ?? CardTint(red: 0.14, green: 0.14, blue: 0.23)
    }
    /// The card's one bright colour: the cover's hue at a vivid, light tone.
    private var accent: Color { tint.accent }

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
            // The cover with a print grade: a little more contrast and colour, blacks pulled down.
            art
                .contrast(1.1)
                .saturation(1.14)
                .brightness(-0.03)

            // Film grain, fixed in place like the grain of card stock.
            Image(uiImage: GrainTexture.tile)
                .resizable(resizingMode: .tile)
                .blendMode(.overlay)
                .opacity(0.28)

            // Wash the art toward the cover's colour, then shade the top and the lower half with
            // a deep tone of it. The shade is light enough for the art to show behind the text,
            // which has its own black outline to stay readable.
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

            // Vignette: the edges fall darker so the middle of the art stands out.
            RadialGradient(
                gradient: Gradient(stops: [
                    .init(color: .clear, location: 0.45),
                    .init(color: .black.opacity(0.42), location: 1)
                ]),
                center: UnitPoint(x: 0.5, y: 0.42),
                startRadius: 0,
                endRadius: cardHeight * 0.62
            )

            if isLarge {
                SparkleHoloOverlay(size: CGSize(width: cardWidth, height: cardHeight), strength: holoStrength)
            } else {
                Image(uiImage: SparkleTexture.tileA)
                    .resizable(resizingMode: .tile)
                    .opacity(0.35 * holoStrength)
                    .blendMode(.plusLighter)
            }

            // The frame: the cover itself carried out to the card's edge, blurred and a little
            // darker so it reads as a border. No outline is drawn between it and the art.
            art
                .saturation(1.25)
                .blur(radius: 2 * unit)
                .overlay(Color.black.opacity(0.22))
                .frame(width: cardWidth, height: cardHeight)
                .clipped()
                .mask(
                    // Full strength at the very edge, fading to nothing a little way in.
                    ZStack {
                        Self.edgeFade(solid: 5 * unit, clear: 30 * unit, length: cardWidth, horizontal: true)
                        Self.edgeFade(solid: 5 * unit, clear: 30 * unit, length: cardHeight, horizontal: false)
                    }
                )

            VStack(alignment: .leading, spacing: 0) {
                header
                if isLarge {
                    albumLine
                        .padding(.top, 5 * unit)
                }
                Spacer(minLength: 0)
                // The edition band (editionSlash) is hidden for now.
                songRow
                if isLarge {
                    if let serial = card.craftNumber {
                        bodyText(Self.ordinal(serial) + " copy of this song ever pulled. Play it in a rhythm run to earn coins.")
                    }
                    // The pressing row and its line (pressingRow, look.blurb) are hidden for now.
                    factsBar
                        .padding(.top, 9 * unit)
                    baseLine
                        .padding(.top, 6 * unit)
                }
            }
            .padding(19 * unit)
            .padding(.bottom, isLarge ? 0 : 3 * unit)
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: 13 * unit, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 8 * unit, y: 4 * unit)
        .task(id: card.spotifyTrackId) { await trackFacts.load(card.spotifyTrackId) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.trackName + " by " + card.artistName + ", " + RarityColors.displayName(for: card.rarityTier))
    }

    /// A gradient that is solid for `solid` points at both ends of one axis and clear from `clear`
    /// points in, for fading the border into the art.
    private static func edgeFade(solid: CGFloat, clear: CGFloat, length: CGFloat, horizontal: Bool) -> LinearGradient {
        let a = solid / length, b = clear / length
        return LinearGradient(
            gradient: Gradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: a),
                .init(color: .clear, location: b),
                .init(color: .clear, location: 1 - b),
                .init(color: .black, location: 1 - a),
                .init(color: .black, location: 1)
            ]),
            startPoint: horizontal ? .leading : .top,
            endPoint: horizontal ? .trailing : .bottom
        )
    }

    /// The genre's glass badge from the bundled pack, picked from the artist's genre tags. When
    /// no tag names a genre in the pack (or the artist has no tags), the plain drawn badge in the
    /// card's colour stands in.
    @ViewBuilder
    private func genreBadge(size: CGFloat) -> some View {
        let tags = trackFacts.genres(for: card.spotifyTrackId)
        if let slug = GenreBadgeCatalog.slug(forTags: tags), let image = GenreBadgeCatalog.image(for: slug) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.6), radius: size * 0.06, x: 0, y: size * 0.06)
        } else {
            GenreBadge(genre: CardGenre(tags: tags), color: accent, size: size * 0.92)
        }
    }

    // MARK: - Art

    /// The cover zoomed to fill the whole card (its sides are cropped), so the art runs behind
    /// everything, text included.
    private var art: some View {
        cover
            .frame(width: cardWidth, height: cardHeight)
            .clipped()
    }

    private var cover: some View {
        CachedAsyncImage(url: URL(string: card.imageUrl)) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            LinearGradient(colors: [tint.color, tint.deep], startPoint: .top, endPoint: .bottom)
        }
    }

    // MARK: - Top

    /// "SONG", the artist, and the song's release date (the year large, with the month and day in
    /// small type above it), in black with a white outline.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4 * unit) {
                Text("SONG")
                    .font(.cardText(9 * unit, .heavy, italic: true))
                    .foregroundColor(.black)
                    .cardInk(unit * 0.6, color: .white)
                Text(TextUtilities.getFirstArtistName(card.artistName))
                    .font(.cardText(19.5 * unit, .heavy))
                    .foregroundColor(.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .cardInk(unit * 0.6, color: .white)
                Spacer(minLength: 0)
            }
            .padding(.leading, 3 * unit)
            .padding(.trailing, 2 * unit)
            .frame(maxHeight: .infinity)

            // The date is looked up from the catalogue, so the plate fills in a moment after the
            // card appears. It keeps its size meanwhile so the header doesn't jump.
            let release = trackFacts.release(for: card.spotifyTrackId)
            VStack(alignment: .trailing, spacing: 1 * unit) {
                Text(release?.day ?? " ")
                    .font(.cardText(6.5 * unit, .heavy))
                    .foregroundColor(.black)
                    .cardInk(unit * 0.5, color: .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(release?.year ?? " ")
                    .font(.cardText(16 * unit, .heavy))
                    .foregroundColor(.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .cardInk(unit * 0.6, color: .white)
            }
            .padding(.leading, 12 * unit)
            .padding(.trailing, 5 * unit)
            .padding(.vertical, 2 * unit)
            .frame(minWidth: 60 * unit, maxHeight: .infinity, alignment: .trailing)
        }
        .frame(height: 29 * unit)
        // No bar or plate behind the header: the text sits straight on the cover.
    }

    /// The artist's profile picture. It is looked up from the catalogue, so the cover stands in
    /// until it arrives, and stays when the artist has no picture.
    @ViewBuilder
    private var artistPicture: some View {
        if let url = trackFacts.artistImage(for: card.spotifyTrackId) {
            CachedAsyncImage(url: url) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                cover
            }
        } else {
            cover
        }
    }

    /// The artist's picture and the album's name on a slanted bar of the accent colour.
    @ViewBuilder
    private var albumLine: some View {
        if let album = card.albumName, !album.isEmpty {
            HStack(alignment: .top, spacing: 4 * unit) {
                artistPicture
                    .frame(width: 24 * unit, height: 24 * unit)
                    .clipShape(RoundedRectangle(cornerRadius: 4 * unit))
                    .overlay(RoundedRectangle(cornerRadius: 4 * unit).strokeBorder(accent, lineWidth: 1.2 * unit))
                    .padding(1 * unit)
                    .background(RoundedRectangle(cornerRadius: 5 * unit).fill(Color.black))

                Text(album.uppercased())
                    .font(.cardText(8.5 * unit, .heavy, italic: true))
                    .foregroundColor(.black)
                    .lineLimit(1)
                    .padding(.leading, 6 * unit)
                    .padding(.trailing, 14 * unit)
                    .frame(height: 13 * unit)
                    .background(Slanted(left: 0, right: 9 * unit).fill(accent))
                    .frame(maxWidth: cardWidth * 0.66, alignment: .leading)

                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Rows

    /// Genre badges (as many as the rarity step), the song's title in bold, and its length as the big number.
    private var songRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5 * unit) {
            // The genre's badge, once per rarity step: one for Common up to four for Epic.
            HStack(spacing: 2.5 * unit) {
                ForEach(1...max(1, look.level), id: \.self) { _ in
                    genreBadge(size: 13 * unit)
                }
            }
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1.5 * unit }

            Text(card.trackName)
                .font(.cardText(20 * unit, .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .cardInkHeavy(unit)
            Spacer(minLength: 0)
            // The length is looked up from the catalogue, so it appears a moment after the card.
            if let length = trackFacts.length(for: card.spotifyTrackId) {
                Text(length)
                    .font(.cardText(17 * unit, .heavy))
                    .foregroundColor(.white)
                    .cardInkHeavy(unit)
            }
        }
        .padding(.horizontal, 4 * unit)
    }

    /// The slash between the two rows, with the edition written on it in the accent colour.
    private var editionSlash: some View {
        ZStack {
            Rectangle()
                .fill(
                    LinearGradient(
                        gradient: Gradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black.opacity(0.8), location: 0.18),
                            .init(color: .black.opacity(0.8), location: 0.82),
                            .init(color: .clear, location: 1)
                        ]),
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .overlay(alignment: .top) { Rectangle().fill(accent).frame(height: 1.2 * unit) }
                .overlay(alignment: .bottom) { Rectangle().fill(accent).frame(height: 1.2 * unit) }
                .frame(height: 10 * unit)
                .padding(.horizontal, -3 * unit)

            Text(RarityColors.displayName(for: card.rarityTier) + " Edition")
                .font(.cardText(11.5 * unit, .heavy, italic: true))
                .foregroundColor(accent)
                .lineLimit(1)
                .cardInk(unit)
        }
        .frame(height: 17 * unit)
        .frame(maxWidth: .infinity)
        .padding(.top, 4 * unit)
        .padding(.bottom, 1 * unit)
    }

    /// A pale "Pressing" pill, the pressing's name in bold, and its step out of four.
    private var pressingRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5 * unit) {
            Text("Pressing")
                .font(.cardText(7.5 * unit, .heavy, italic: true))
                .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.1))
                .padding(.horizontal, 8 * unit)
                .padding(.vertical, 1.5 * unit)
                .background(
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 1, green: 0.96, blue: 0.79), Color(red: 0.95, green: 0.84, blue: 0.48)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(Capsule().strokeBorder(Color.black.opacity(0.7), lineWidth: 0.8 * unit))
                )
            Text(look.pressing)
                .font(.cardText(15 * unit, .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .cardInk(unit)
            Spacer(minLength: 0)
            Text(String(look.level) + "/4")
                .font(.cardText(17 * unit, .heavy))
                .foregroundColor(.white)
                .cardInk(unit)
        }
        .padding(.horizontal, 4 * unit)
    }

    private func bodyText(_ text: String) -> some View {
        Text(text)
            .font(.cardText(8.4 * unit, .semibold, italic: true))
            .foregroundColor(.white)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4 * unit)
            .padding(.top, 5 * unit)
            .cardInk(unit)
    }

    // MARK: - Bottom

    /// The album (or EP, or single) the song came on, on a dark bar: how many tracks, how long it
    /// runs, and the artist's genres, split by brackets in the accent colour. The facts are
    /// looked up from the catalogue, so the bar is empty for a moment after the card appears.
    private var factsBar: some View {
        let pieces = trackFacts.albumFacts(for: card.spotifyTrackId)
        return HStack(spacing: 5 * unit) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { index, piece in
                if index > 0 {
                    Text("(").foregroundColor(accent)
                }
                Text(piece)
            }
            Spacer(minLength: 0)
        }
        .font(.cardText(7.6 * unit, .heavy))
        .foregroundColor(.white)
        .lineLimit(1)
        .padding(.horizontal, 8 * unit)
        .frame(height: 13 * unit)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.82))
                .overlay(Capsule().strokeBorder(accent, lineWidth: 1 * unit))
        )
    }

    /// The wordmark and a strip of sound-wave bars (a pattern made from the song's title).
    /// The app's icon, loaded once (it is a loose file in the bundle, not in the asset catalogue).
    private static let appIcon: UIImage? = UIImage(named: "app-icon-transparent")
        ?? Bundle.main.path(forResource: "app-icon-transparent", ofType: "png").flatMap { UIImage(contentsOfFile: $0) }

    private var baseLine: some View {
        HStack(spacing: 8 * unit) {
            HStack(spacing: 3 * unit) {
                if let icon = Self.appIcon {
                    Image(uiImage: icon)
                        .resizable()
                        .scaledToFit()
                        // The file has a clear margin round the artwork; scale past it.
                        .scaleEffect(1.4)
                        .frame(width: 13 * unit, height: 13 * unit)
                        .shadow(color: .black.opacity(0.9), radius: 1 * unit)
                }
                Text("tune64")
                    .font(.monumentExtended(size: 9 * unit))
                    .foregroundColor(.white)
                    .cardInk(unit)
            }
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 1.6 * unit) {
                ForEach(Array(Self.waveHeights(for: card.trackName).enumerated()), id: \.offset) { _, height in
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 1.8 * unit, height: 13 * unit * height)
                        .shadow(color: .black, radius: 0.5 * unit)
                }
            }
        }
        .frame(height: 15 * unit)
        .padding(.horizontal, 6 * unit)
        .padding(.top, 2 * unit)
    }

    // MARK: - Helpers

    /// "The 7th", "The 112th", "The 2,048th".
    private static func ordinal(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        formatter.locale = Locale(identifier: "en_US")
        return "The " + (formatter.string(from: NSNumber(value: number)) ?? String(number))
    }

    /// "2,048".
    private static func grouped(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        return formatter.string(from: NSNumber(value: number)) ?? String(number)
    }

    /// 22 bar heights between 0.22 and 1, the same every time for the same text.
    private static func waveHeights(for text: String) -> [CGFloat] {
        var seed: UInt32 = 0
        for scalar in text.unicodeScalars {
            seed = seed &* 31 &+ scalar.value
        }
        return (0..<22).map { _ in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return 0.22 + CGFloat((seed >> 8) % 78) / 100
        }
    }
}

/// How each rarity shows on a full-art card: the metal of its pips, its pressing's name and a
/// line about it. The frame and bars take the cover's colour instead, so rarity lives here.
private struct FullArtLook {
    /// 1 (common) to 4 (epic): how many pips are lit.
    let level: Int
    let metal: [Color]
    let pressing: String
    let blurb: String

    private static func rgb(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    static func forRarity(_ rarity: String) -> FullArtLook {
        switch rarity {
        case "epic":
            return FullArtLook(
                level: 4,
                metal: [rgb(0xFF73CC), rgb(0x998CFF), rgb(0x59E6FF), rgb(0x8CFFA6)],
                pressing: "Prismatic Master",
                blurb: "A prismatic master, the rarest pull there is."
            )
        case "rare":
            return FullArtLook(
                level: 3,
                metal: [rgb(0xFFF3B0), rgb(0xF2CB55), rgb(0xD9A52E)],
                pressing: "Gold Pressing",
                blurb: "A gold pressing. Few crates hold one."
            )
        case "uncommon":
            return FullArtLook(
                level: 2,
                metal: [rgb(0xF4F6FA), rgb(0xD5DAE2), rgb(0xA9AFB9)],
                pressing: "Coloured Pressing",
                blurb: "A coloured pressing. Harder to find than the standard."
            )
        default:
            return FullArtLook(
                level: 1,
                metal: [rgb(0xD9A066), rgb(0xC98F55), rgb(0x8A5A2B)],
                pressing: "Standard Pressing",
                blurb: "A standard pressing, the kind every crate carries."
            )
        }
    }
}

/// A cover's colour, the deep shade of it used behind text, and the bright accent made from it.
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

    /// The cover's hue in degrees, or nil when the cover is grey or near black (no real hue).
    private var hue: Double? {
        let top = max(red, green, blue)
        let spread = top - min(red, green, blue)
        guard spread > 0.02 else { return nil }
        var value: Double
        if top == red {
            value = ((green - blue) / spread).truncatingRemainder(dividingBy: 6)
        } else if top == green {
            value = (blue - red) / spread + 2
        } else {
            value = (red - green) / spread + 4
        }
        value *= 60
        return value < 0 ? value + 360 : value
    }

    /// The card's bright colour: the cover's hue at a vivid, light tone (a warm gold when the
    /// cover has no hue of its own).
    var accent: Color {
        Color(hue: (hue ?? 48) / 360, saturation: 0.72, brightness: 0.95)
    }

    /// A darker step of the accent, for the far end of the serial plate.
    var accentDeep: Color {
        Color(hue: (hue ?? 48) / 360, saturation: 0.78, brightness: 0.62)
    }
}

/// A bar whose left and right ends lean the same way (a parallelogram when both are set).
/// The handful of genres a card can carry a badge for. A song takes its artist's genre: the first
/// of the artist's tags that fits one of these, else the plain music badge.
enum CardGenre: CaseIterable {
    case hipHop, metal, altIndie, rnb, electronic, latin, country, rock, pop, other

    init(tags: [String]) {
        for tag in tags {
            let text = tag.lowercased()
            if let match = CardGenre.allCases.first(where: { genre in genre.patterns.contains { text.contains($0) } }) {
                self = match
                return
            }
        }
        self = .other
    }

    /// Lowercase pieces of a genre tag that mark it as this genre (the crate-dig lists, with
    /// metal split out of rock).
    var patterns: [String] {
        switch self {
        case .hipHop: return ["hip hop", "rap", "trap", "drill", "grime"]
        case .metal: return ["metal"]
        case .altIndie: return ["alternative", "indie", "shoegaze", "emo", "lo-fi"]
        case .rnb: return ["r&b", "rnb", "soul", "funk"]
        case .electronic: return ["edm", "house", "techno", "electro", "dubstep", "trance", "drum and bass", "dance"]
        case .latin: return ["latin", "reggaeton", "urbano", "bachata", "salsa", "corrido", "cumbia"]
        case .country: return ["country", "americana", "bluegrass"]
        case .rock: return ["rock", "punk", "grunge"]
        case .pop: return ["pop"]
        case .other: return []
        }
    }

    var symbol: String {
        switch self {
        case .hipHop: return "music.mic"
        case .metal: return "bolt.fill"
        case .altIndie: return "moon.fill"
        case .rnb: return "heart.fill"
        case .electronic: return "waveform"
        case .latin: return "flame.fill"
        case .country: return "sun.max.fill"
        case .rock: return "guitars.fill"
        case .pop: return "star.fill"
        case .other: return "music.note"
        }
    }

    var color: Color {
        switch self {
        case .hipHop: return Color(red: 0.96, green: 0.65, blue: 0.14)
        case .metal: return Color(red: 0.42, green: 0.45, blue: 0.50)
        case .altIndie: return Color(red: 0.49, green: 0.42, blue: 0.94)
        case .rnb: return Color(red: 0.75, green: 0.22, blue: 0.48)
        case .electronic: return Color(red: 0.10, green: 0.76, blue: 0.84)
        case .latin: return Color(red: 1.00, green: 0.48, blue: 0.10)
        case .country: return Color(red: 0.79, green: 0.59, blue: 0.17)
        case .rock: return Color(red: 0.85, green: 0.29, blue: 0.24)
        case .pop: return Color(red: 1.00, green: 0.37, blue: 0.64)
        case .other: return Color(red: 0.54, green: 0.58, blue: 0.65)
        }
    }
}

/// A round, glossy disc with the genre's symbol in white. The card passes its own accent
/// colour (taken from the cover) so the badges match the rest of the card.
private struct GenreBadge: View {
    let genre: CardGenre
    let color: Color
    let size: CGFloat

    var body: some View {
        // Matte and dished: brightest in the middle, darkening evenly to a dark rim, with the
        // symbol in a pale tint of the same colour so it looks embossed.
        Circle()
            .fill(
                RadialGradient(
                    gradient: Gradient(stops: [
                        .init(color: Color.white.opacity(0.18), location: 0),
                        .init(color: .clear, location: 0.45),
                        .init(color: Color.black.opacity(0.7), location: 1)
                    ]),
                    center: .center,
                    startRadius: 0,
                    endRadius: size * 0.5
                )
            )
            .background(Circle().fill(color))
            .overlay(
                Image(systemName: genre.symbol)
                    .resizable()
                    .scaledToFit()
                    .foregroundColor(.white.opacity(0.65))
                    .shadow(color: .black.opacity(0.4), radius: 0, x: 0, y: size * 0.03)
                    .frame(width: size * 0.58, height: size * 0.58)
            )
            .overlay(Circle().stroke(Color(red: 0.04, green: 0.04, blue: 0.04), lineWidth: size * 0.06))
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.6), radius: size * 0.06, x: 0, y: size * 0.06)
    }
}

private struct Slanted: Shape {
    let left: CGFloat
    let right: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + left, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - right, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private extension Font {
    /// The card's typeface: Gill Sans, a humanist sans that ships with iOS and is the classic look
    /// of printed trading cards.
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
    /// A heavy black outline, 2 units out, for the song title. Eight directions at two distances,
    /// so the outline stays solid at this thickness.
    func cardInkHeavy(_ unit: CGFloat) -> some View {
        let far = 2 * unit, near = 1 * unit, diagonal = 1.42 * unit
        return self
            .shadow(color: .black, radius: 0, x: near, y: near)
            .shadow(color: .black, radius: 0, x: -near, y: -near)
            .shadow(color: .black, radius: 0, x: far, y: 0)
            .shadow(color: .black, radius: 0, x: -far, y: 0)
            .shadow(color: .black, radius: 0, x: 0, y: far)
            .shadow(color: .black, radius: 0, x: 0, y: -far)
            .shadow(color: .black, radius: 0, x: diagonal, y: -diagonal)
            .shadow(color: .black, radius: 0, x: -diagonal, y: diagonal)
            .shadow(color: .black.opacity(0.6), radius: 1.5 * unit, y: 1.5 * unit)
    }

    /// A hard black outline around light text, like print outlined in ink, so it reads over any
    /// cover. (SwiftUI has no text stroke; four offset copies of the shadow draw the outline.)
    func cardInk(_ unit: CGFloat, color: Color = .black) -> some View {
        let edge = 0.75 * unit
        return self
            .shadow(color: color, radius: 0, x: edge, y: edge)
            .shadow(color: color, radius: 0, x: -edge, y: -edge)
            .shadow(color: color, radius: 0, x: edge, y: -edge)
            .shadow(color: color, radius: 0, x: -edge, y: edge)
            .shadow(color: color.opacity(0.6), radius: 1.2 * unit, y: color == .black ? 1.2 * unit : 0)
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
/// One tile of fine grey noise for the cover's film grain, made once.
enum GrainTexture {
    static let tile: UIImage = {
        let side = 90
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { context in
            let cg = context.cgContext
            var seed: UInt32 = 7
            let step: CGFloat = 0.5
            for row in 0..<(side * 2) {
                for column in 0..<(side * 2) {
                    seed = seed &* 1_664_525 &+ 1_013_904_223
                    let noise = CGFloat(seed >> 8 & 0xFFFF) / 65_535
                    cg.setFillColor(gray: 0.5 + (noise - 0.5) * 0.59, alpha: 1)
                    cg.fill(CGRect(x: CGFloat(column) * step, y: CGFloat(row) * step, width: step, height: step))
                }
            }
        }
    }()
}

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
