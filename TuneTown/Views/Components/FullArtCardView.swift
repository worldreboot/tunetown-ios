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
    private var accent: Color { RarityColors.swiftUIColor(for: card.rarityTier) }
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
                    .init(color: .clear, location: 0.42),
                    .init(color: .black.opacity(0.62), location: 1)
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
                footer
            }
            .padding(7 * unit)

            // The frame: a rarity-coloured rim with a hairline inside it.
            RoundedRectangle(cornerRadius: 13 * unit, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [accent, .white.opacity(0.95), accent, accent.opacity(0.7)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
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

    private var art: some View {
        CachedAsyncImage(url: URL(string: card.imageUrl)) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            LinearGradient(
                colors: [accent.opacity(0.55), Color(red: 0.06, green: 0.06, blue: 0.12)],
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
                .font(.system(size: 6.5 * unit, weight: .heavy))
                .italic()
                .foregroundColor(.black)
                .padding(.horizontal, 4 * unit)
                .padding(.vertical, 1.5 * unit)
                .background(Capsule().fill(accent))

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
                    .foregroundColor(accent)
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
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(0.95), accent.opacity(0.55)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .overlay(BannerShape(slant: 9 * unit).stroke(Color.white.opacity(0.7), lineWidth: 0.8 * unit))
            )
        }
        .padding(.horizontal, 6 * unit)
        .padding(.bottom, 7 * unit)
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
                .font(.system(size: 5 * unit, weight: .semibold))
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
                .font(.system(size: 5.5 * unit, weight: .bold))
                .foregroundColor(.black.opacity(0.6))
            Text(value)
                .font(.system(size: 6.5 * unit, weight: .heavy))
                .foregroundColor(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2.5 * unit)
        .background(RoundedRectangle(cornerRadius: 3 * unit).fill(Color.white.opacity(0.82)))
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
