import SwiftUI

/// A plain, worn cardboard record sleeve with a number stencilled on it and the record peeking out
/// of the top. Facts the player peeked at are stuck on as stickers. Every sleeve looks alike apart
/// from its number and a slightly different shade of card, so the art gives nothing away.
struct CrateDigSleeveView: View {
    let number: Int
    var stickers: [DigPeek] = []
    var size: CGFloat = 220
    var isCentred = false

    var body: some View {
        ZStack {
            CrateDigVinylDisc()
                .frame(width: size * 0.9, height: size * 0.9)
                .offset(x: size * 0.1, y: -size * 0.16)
            sleeve
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    // Built in small pieces: one long modifier chain is too much for the type checker.
    private var sleeve: some View {
        let corner: CGFloat = size * 0.03
        let edge: Color = isCentred ? Color.white.opacity(0.55) : Color.black.opacity(0.35)
        let edgeWidth: CGFloat = isCentred ? 2 : 1
        return ZStack {
            sleeveCard
            ringWear
            sideLabel
            numberLabel
            stickerStack
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .overlay(RoundedRectangle(cornerRadius: corner).stroke(edge, lineWidth: edgeWidth))
        .shadow(color: Color.black.opacity(0.55), radius: size * 0.04, x: 0, y: size * 0.03)
    }

    private var sleeveCard: some View {
        let gradient = LinearGradient(
            colors: [cardTone, cardTone.opacity(0.78)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        return Rectangle().fill(gradient)
    }

    /// Ring wear from the record inside.
    private var ringWear: some View {
        ZStack {
            Circle()
                .stroke(Color.black.opacity(0.14), lineWidth: size * 0.035)
                .padding(size * 0.08)
            Circle()
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
                .padding(size * 0.2)
        }
    }

    private var sideLabel: some View {
        Text("SIDE A")
            .font(.system(size: size * 0.05, weight: .heavy, design: .monospaced))
            .foregroundColor(Color.black.opacity(0.35))
            .padding(size * 0.06)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var numberLabel: some View {
        VStack(spacing: 0) {
            Text("NO.")
                .font(.system(size: size * 0.06, weight: .heavy, design: .rounded))
                .foregroundColor(Color.black.opacity(0.45))
            Text("\(number)")
                .font(.monumentExtended(size: size * 0.26))
                .foregroundColor(Color.black.opacity(0.62))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        }
    }

    private var stickerStack: some View {
        VStack(alignment: .leading, spacing: size * 0.015) {
            ForEach(Array(stickers.enumerated()), id: \.offset) { offset, peek in
                Text(peek.stickerText)
                    .font(.system(size: size * 0.058, weight: .heavy, design: .rounded))
                    .foregroundColor(.black.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, size * 0.035)
                    .padding(.vertical, size * 0.018)
                    .background(
                        RoundedRectangle(cornerRadius: size * 0.02)
                            .fill(stickerColor(peek.attribute).opacity(peek.isUnknown ? 0.55 : 1))
                    )
                    .rotationEffect(.degrees(offset % 2 == 0 ? -4 : 3))
            }
        }
        .frame(maxWidth: size * 0.7, alignment: .leading)
        .padding(size * 0.05)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }

    /// A worn cardboard shade, a little different per sleeve.
    private var cardTone: Color {
        let shift = Double((number * 37) % 11) / 100
        return Color(hue: 0.08 + shift * 0.4, saturation: 0.28 + shift, brightness: 0.62 + shift)
    }

    private func stickerColor(_ attribute: String) -> Color {
        switch attribute {
        case "year": return CollectorStyle.gold
        case "bpm": return Color(red: 0.45, green: 0.9, blue: 1.0)
        default: return CollectorStyle.pink
        }
    }

    private var accessibilityText: String {
        var parts = ["Sleeve \(number)"]
        parts.append(contentsOf: stickers.map(\.stickerText))
        return parts.joined(separator: ", ")
    }
}

/// A black record with grooves and a label.
struct CrateDigVinylDisc: View {
    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(Color(white: 0.06))
                ForEach(1..<7) { ring in
                    Circle()
                        .stroke(Color.white.opacity(0.06), lineWidth: 1)
                        .padding(d * 0.04 * CGFloat(ring))
                }
                Circle()
                    .fill(LinearGradient(colors: [CollectorStyle.pink, CollectorStyle.purple], startPoint: .top, endPoint: .bottom))
                    .frame(width: d * 0.32, height: d * 0.32)
                Circle()
                    .fill(Color.black)
                    .frame(width: d * 0.04, height: d * 0.04)
            }
            .frame(width: d, height: d)
        }
    }
}
