import SwiftUI

enum MixtapeStyle {
    static let smooth = Color(red: 0.25, green: 0.85, blue: 0.45)
    static let rough = Color(red: 1.0, green: 0.62, blue: 0.25)
    static let unknown = Color.white.opacity(0.3)

    static func moodColor(_ mood: String?) -> Color {
        switch mood?.lowercased() {
        case "hype": return Color(red: 1.0, green: 0.35, blue: 0.35)
        case "chill": return Color(red: 0.35, green: 0.75, blue: 1.0)
        case "dark": return Color(red: 0.6, green: 0.45, blue: 0.95)
        case "happy": return Color(red: 1.0, green: 0.82, blue: 0.25)
        case "romantic": return CollectorStyle.pink
        case "melancholy": return Color(red: 0.55, green: 0.65, blue: 0.85)
        default: return .white.opacity(0.6)
        }
    }

    static func medal(_ rank: Int) -> Color {
        switch rank {
        case 1: return CollectorStyle.gold
        case 2: return Color(red: 0.8, green: 0.82, blue: 0.88)
        case 3: return Color(red: 0.85, green: 0.55, blue: 0.3)
        default: return .white.opacity(0.6)
        }
    }
}

/// A small rounded label: a stat or a theme rule.
struct MixtapeChip: View {
    let text: String
    var color: Color = .white.opacity(0.75)

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundColor(color)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

/// A card's stats as chips: BPM, Energy, Mood, Era, Pop.
struct TrackStatChips: View {
    let bpm: Int?
    let energy: Int?
    let mood: String?
    let era: String?
    let popularity: Int?
    /// Live Meta: boosted energy/popularity get a ▲ and a Viral chip; Legacy gets its own chip.
    let viral: Bool
    let legacy: Bool

    init(stats: TrackStats?) {
        bpm = stats?.bpm
        energy = stats?.energy
        mood = stats?.mood
        era = stats?.era
        popularity = stats?.popularity
        viral = stats?.viral ?? false
        legacy = stats?.legacy ?? false
    }

    init(card: MixtapeCard) {
        bpm = card.bpm
        energy = card.energy
        mood = card.mood
        era = card.era
        popularity = card.popularity
        viral = card.viral ?? false
        legacy = card.legacy ?? false
    }

    var body: some View {
        FlowChips(items: items)
            .accessibilityElement(children: .combine)
    }

    private var items: [(String, Color)] {
        var out: [(String, Color)] = []
        let up = viral ? " ▲" : ""
        if viral { out.append(("Viral", LiveMetaStyle.viral)) }
        out.append((bpm.map { "\($0) BPM" } ?? "? BPM", .white.opacity(0.8)))
        if let energy { out.append(("Energy \(energy)\(up)", viral ? LiveMetaStyle.viral : Color(red: 1.0, green: 0.55, blue: 0.3))) }
        if let mood { out.append((mood.capitalized, MixtapeStyle.moodColor(mood))) }
        if let era { out.append((era, Color(red: 0.6, green: 0.8, blue: 1.0))) }
        if let popularity { out.append(("Pop \(popularity)\(up)", viral ? LiveMetaStyle.viral : CollectorStyle.purple)) }
        if legacy { out.append(("Legacy", LiveMetaStyle.legacy)) }
        return out
    }
}

/// Chips that wrap onto a second line when they don't fit.
struct FlowChips: View {
    let items: [(String, Color)]

    var body: some View {
        let rows = items.count > 3 ? [Array(items.prefix(3)), Array(items.dropFirst(3))] : [items]
        VStack(alignment: .leading, spacing: 4) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(rows[row].indices, id: \.self) { index in
                        MixtapeChip(text: rows[row][index].0, color: rows[row][index].1)
                    }
                }
            }
        }
    }
}

/// Album art in a rounded square.
struct MixtapeCover: View {
    let url: String?
    var size: CGFloat = 44
    var rarity: String? = nil

    var body: some View {
        CachedAsyncImage(url: url.flatMap(URL.init(string:))) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08))
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.35, weight: .bold))
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(rarity.map { RarityColors.swiftUIColor(for: $0) } ?? Color.white.opacity(0.15), lineWidth: rarity == nil ? 1 : 2)
        )
    }
}

/// The meter between two slots: green when the songs flow smoothly into each other.
struct TransitionMeter: View {
    let state: SlotTransition

    var body: some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(color)
                .frame(width: 4, height: 18)
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(color)
            Spacer()
        }
        .padding(.leading, 24)
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch state {
        case .smooth: return MixtapeStyle.smooth
        case .rough: return MixtapeStyle.rough
        case .empty, .unknown: return MixtapeStyle.unknown
        }
    }

    private var icon: String {
        switch state {
        case .smooth: return "waveform.path"
        case .rough: return "exclamationmark.triangle.fill"
        case .empty: return "arrow.down"
        case .unknown: return "questionmark"
        }
    }

    private var label: String {
        switch state {
        case let .smooth(detail): return "Smooth transition · \(detail)"
        case let .rough(detail): return "Rough cut · \(detail)"
        case .empty: return "Transition"
        case .unknown: return "No BPM yet"
        }
    }
}

/// Counts down to `date` every second.
struct MixtapeCountdown: View {
    let label: String
    let date: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 6) {
                Image(systemName: "clock")
                Text("\(label) \(MixtapeDates.countdown(to: date, now: context.date))")
                    .monospacedDigit()
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundColor(.white.opacity(0.8))
        }
    }
}
