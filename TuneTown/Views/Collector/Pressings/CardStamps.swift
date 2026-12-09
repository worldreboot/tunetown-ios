import SwiftUI

/// The Pressings stamps a card can carry in `user_drops.source_data`: a First Pressing number
/// ("#42 / 1000") from a Release Radar event, and a variant recording (live, acoustic, demo,
/// instrumental) whose audio the card plays. Every field is optional: older cards have none.
///
/// Decodes from snake_case keys (table reads, `source_data` itself) and from camelCase keys (edge
/// function answers, which `EdgeFunctionClient` converts), and tolerates numbers sent as strings.
struct CardStamps: Codable, Hashable {
    var firstPressing: Int?
    var firstPressingSize: Int?
    var variant: String?
    var variantLabel: String?
    var variantTrackId: String?

    init(
        firstPressing: Int? = nil,
        firstPressingSize: Int? = nil,
        variant: String? = nil,
        variantLabel: String? = nil,
        variantTrackId: String? = nil
    ) {
        self.firstPressing = firstPressing
        self.firstPressingSize = firstPressingSize
        self.variant = variant
        self.variantLabel = variantLabel
        self.variantTrackId = variantTrackId
    }

    /// From a decoded `source_data` object (CardDetailsView reads it whole).
    init(sourceData: [String: AnyCodable]?) {
        func int(_ key: String) -> Int? {
            switch sourceData?[key]?.value {
            case let value as Int: return value
            case let value as Double: return Int(value)
            case let value as String: return Int(value)
            default: return nil
            }
        }
        func string(_ key: String) -> String? {
            guard let value = sourceData?[key]?.value as? String, !value.isEmpty else { return nil }
            return value
        }
        self.init(
            firstPressing: int("first_pressing"),
            firstPressingSize: int("first_pressing_size"),
            variant: string("variant"),
            variantLabel: string("variant_label"),
            variantTrackId: string("variant_track_id")
        )
    }

    var isEmpty: Bool {
        firstPressing == nil && variant == nil
    }

    /// Nil when the card carries no stamp, so cards without one store nothing.
    var nonEmpty: CardStamps? { isEmpty ? nil : self }

    /// "FIRST PRESSING #42/1000"
    var pressingText: String? {
        guard let firstPressing else { return nil }
        if let firstPressingSize { return "FIRST PRESSING #\(firstPressing)/\(firstPressingSize)" }
        return "FIRST PRESSING #\(firstPressing)"
    }

    /// The ribbon word: LIVE, ACOUSTIC, DEMO, INSTRUMENTAL.
    var variantRibbon: String? {
        guard let variant, !variant.isEmpty else { return nil }
        return variant.uppercased()
    }

    var variantColor: Color {
        switch variant {
        case "live": return Color(red: 1.0, green: 0.36, blue: 0.36)
        case "acoustic": return Color(red: 0.89, green: 0.66, blue: 0.36)
        case "demo": return Color(red: 0.55, green: 0.80, blue: 1.0)
        case "instrumental": return Color(red: 0.65, green: 0.55, blue: 1.0)
        default: return .white
        }
    }

    // MARK: - Codable

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        func int(_ names: String...) -> Int? {
            for name in names {
                let key = Key(name)
                if let value = try? container.decodeIfPresent(Int.self, forKey: key) { return value }
                if let value = try? container.decodeIfPresent(Double.self, forKey: key) { return Int(value) }
                if let value = try? container.decodeIfPresent(String.self, forKey: key), let number = Int(value) { return number }
            }
            return nil
        }
        func string(_ names: String...) -> String? {
            for name in names {
                if let value = try? container.decodeIfPresent(String.self, forKey: Key(name)), !value.isEmpty {
                    return value
                }
            }
            return nil
        }
        self.init(
            firstPressing: int("first_pressing", "firstPressing"),
            firstPressingSize: int("first_pressing_size", "firstPressingSize"),
            variant: string("variant"),
            variantLabel: string("variant_label", "variantLabel"),
            variantTrackId: string("variant_track_id", "variantTrackId")
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encodeIfPresent(firstPressing, forKey: Key("first_pressing"))
        try container.encodeIfPresent(firstPressingSize, forKey: Key("first_pressing_size"))
        try container.encodeIfPresent(variant, forKey: Key("variant"))
        try container.encodeIfPresent(variantLabel, forKey: Key("variant_label"))
        try container.encodeIfPresent(variantTrackId, forKey: Key("variant_track_id"))
    }
}

/// The variant ribbon (top left of the cover) and the First Pressing stamp (bottom of the cover)
/// drawn over a card. Sized from the card's width so it reads on grid thumbnails and big cards.
struct CardStampOverlay: View {
    let stamps: CardStamps
    let cardWidth: CGFloat
    let cardHeight: CGFloat

    private var scale: CGFloat { max(0.45, min(cardWidth / 300, 1.4)) }

    // The body is split into small pieces with explicit CGFloat values: written as one
    // expression, Xcode's type checker gives up on it ("unable to type-check this expression
    // in reasonable time").
    var body: some View {
        ZStack(alignment: .topLeading) {
            if let ribbon = stamps.variantRibbon {
                ribbonView(ribbon)
            }
            if let firstPressing = stamps.firstPressing {
                pressingStamp(firstPressing)
            }
        }
        .frame(width: cardWidth, height: cardHeight, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func ribbonView(_ ribbon: String) -> some View {
        let s: CGFloat = scale
        let label: String = stamps.variantLabel ?? ribbon.capitalized
        return Text(ribbon)
            .font(.system(size: 13 * s, weight: .black, design: .rounded))
            .tracking(1.2 * s)
            .foregroundColor(.black)
            .lineLimit(1)
            .padding(.horizontal, 9 * s)
            .padding(.vertical, 4 * s)
            .background(Capsule().fill(stamps.variantColor))
            .overlay(Capsule().stroke(Color.black.opacity(0.35), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 3 * s, y: 1)
            .padding(.leading, 14 * s)
            .padding(.top, 14 * s)
            .accessibilityLabel(label)
    }

    private func pressingNumber(_ firstPressing: Int) -> String {
        if let size = stamps.firstPressingSize { return "#\(firstPressing)/\(size)" }
        return "#\(firstPressing)"
    }

    private func pressingStamp(_ firstPressing: Int) -> some View {
        let s: CGFloat = scale
        let corner: CGFloat = 6 * s
        let dashed = StrokeStyle(lineWidth: 1.5 * s, dash: [4 * s, 2 * s])
        let label: String = stamps.pressingText ?? "First pressing"
        let stamp = VStack(spacing: 1 * s) {
            Text("FIRST PRESSING")
                .font(.system(size: 8.5 * s, weight: .heavy, design: .rounded))
                .tracking(1 * s)
            Text(pressingNumber(firstPressing))
                .font(.system(size: 15 * s, weight: .black, design: .rounded))
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .foregroundColor(CollectorStyle.gold)
        .padding(.horizontal, 8 * s)
        .padding(.vertical, 5 * s)
        .background(RoundedRectangle(cornerRadius: corner).fill(Color.black.opacity(0.72)))
        .overlay(RoundedRectangle(cornerRadius: corner).stroke(CollectorStyle.gold, style: dashed))

        return stamp
            .rotationEffect(.degrees(-8))
            .padding(.trailing, 12 * s)
            .padding(.bottom, 2 * s)
            .frame(width: cardWidth, height: cardHeight * 0.6, alignment: .bottomTrailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
    }
}

/// Under the big card in CardDetailsView: the variant's full name ("Live at Madison Square
/// Garden") and the pressing number spelled out.
struct CardStampDetails: View {
    let stamps: CardStamps

    var body: some View {
        VStack(spacing: 8) {
            if let ribbon = stamps.variantRibbon {
                HStack(spacing: 8) {
                    Text(ribbon)
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1)
                        .foregroundColor(.black)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(stamps.variantColor))
                    Text(stamps.variantLabel ?? ribbon.capitalized)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                }
                .accessibilityElement(children: .combine)
                Text("Plays this recording")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
            }
            if let pressing = stamps.pressingText {
                Text(pressing)
                    .font(.monumentExtended(size: 13))
                    .foregroundColor(CollectorStyle.gold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(CollectorStyle.gold.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 2]))
                    )
            }
        }
        .padding(.horizontal, 24)
    }
}
