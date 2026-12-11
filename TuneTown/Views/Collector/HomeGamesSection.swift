import SwiftUI

/// The collector-loop screens reachable from Home. Each one shows only while its feature flag is
/// on. Every case's screen lives in its own folder under Views/Collector, so each feature's work
/// stays in its own files.
enum HomeGame: String, CaseIterable, Identifiable {
    case soundcheck
    case crateDig
    case radio
    case scan
    case capture
    case mixtapes
    case pressings
    case liveMeta
    case recordStore
    case jukebox

    var id: String { rawValue }

    var feature: CollectorFeature {
        switch self {
        case .soundcheck: return .soundcheck
        case .crateDig: return .crateDig
        case .radio: return .radio
        case .scan: return .scan
        case .capture: return .capture
        case .mixtapes: return .mixtapes
        case .pressings: return .pressings
        case .liveMeta: return .liveMeta
        case .recordStore: return .bountiesSets
        case .jukebox: return .jukebox
        }
    }

    var title: String {
        switch self {
        case .soundcheck: return "Soundcheck"
        case .crateDig: return "Crate Digging"
        case .radio: return "Radio"
        case .scan: return "In the Wild"
        case .capture: return "Capture"
        case .mixtapes: return "Mixtapes"
        case .pressings: return "Release Radar"
        case .liveMeta: return "Chart Movers"
        case .recordStore: return "Record Store"
        case .jukebox: return "Jukebox"
        }
    }

    var tagline: String {
        switch self {
        case .soundcheck: return "Name today's song from a 1-second clip"
        case .crateDig: return "Dig through 20 mystery sleeves"
        case .radio: return "Tune in and record a faint signal"
        case .scan: return "Catch songs playing around you"
        case .capture: return "Win a rare song in a rhythm fight"
        case .mixtapes: return "Build a 5-song mixtape and battle"
        case .pressings: return "Numbered first pressings of new releases"
        case .liveMeta: return "Songs going viral right now"
        case .recordStore: return "Bounties and album sets"
        case .jukebox: return "Your station and royalties"
        }
    }

    var systemImage: String {
        switch self {
        case .soundcheck: return "waveform"
        case .crateDig: return "opticaldisc"
        case .radio: return "radio"
        case .scan: return "mic.fill"
        case .capture: return "bolt.fill"
        case .mixtapes: return "music.note.list"
        case .pressings: return "seal.fill"
        case .liveMeta: return "chart.line.uptrend.xyaxis"
        case .recordStore: return "storefront.fill"
        case .jukebox: return "hifispeaker.fill"
        }
    }

    var accent: Color {
        switch self {
        case .soundcheck: return Color(red: 0.12, green: 0.75, blue: 0.55)
        case .crateDig: return Color(red: 0.85, green: 0.55, blue: 0.25)
        case .radio: return Color(red: 0.95, green: 0.35, blue: 0.30)
        case .scan: return Color(red: 0.20, green: 0.60, blue: 1.00)
        case .capture: return Color(red: 1.00, green: 0.84, blue: 0.00)
        case .mixtapes: return CollectorStyle.pink
        case .pressings: return Color(red: 0.75, green: 0.75, blue: 0.80)
        case .liveMeta: return Color(red: 0.40, green: 0.90, blue: 0.40)
        case .recordStore: return CollectorStyle.purple
        case .jukebox: return Color(red: 0.95, green: 0.50, blue: 0.95)
        }
    }

    /// The screen this tile opens.
    @MainActor @ViewBuilder
    var rootView: some View {
        switch self {
        case .soundcheck: SoundcheckRootView()
        case .crateDig: CrateDigRootView()
        case .radio: RadioRootView()
        case .scan: ScanRootView()
        case .capture: CaptureRootView()
        case .mixtapes: MixtapesRootView()
        case .pressings: PressingsRootView()
        case .liveMeta: LiveMetaRootView()
        case .recordStore: RecordStoreRootView()
        case .jukebox: JukeboxRootView()
        }
    }
}

/// The "Play" grid on Home: a tile for each collector feature that is switched on.
struct HomeGamesSection: View {
    @ObservedObject var flags: FeatureFlagService
    let onSelect: (HomeGame) -> Void

    /// Features with no tile on Home, whatever their flags say. Soundcheck's flag now means "name
    /// the song of every crate drop", which happens inside the crate flow (DropGuessView). Crate
    /// digging's peeks are part of opening a crate too, and radio, capture and the jukebox are left
    /// off Home so it isn't crowded with modes the main flow already covers. Mixtapes is hidden for
    /// now too. Their screens and flags are untouched; remove a case here to bring its tile back.
    private static let hiddenFromHome: Set<HomeGame> = [.soundcheck, .crateDig, .radio, .capture, .jukebox, .mixtapes]

    private var visible: [HomeGame] {
        HomeGame.allCases.filter { !Self.hiddenFromHome.contains($0) && flags.isOn($0.feature) }
    }

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        if !visible.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("PLAY")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.horizontal, 4)
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(visible) { game in
                        Button { onSelect(game) } label: { tile(game) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(game.title)
                            .accessibilityHint(game.tagline)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func tile(_ game: HomeGame) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: game.systemImage)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 38, height: 38)
                .background(
                    LinearGradient(colors: [game.accent, game.accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .clipShape(Circle())
            Text(game.title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(game.tagline)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(CollectorStyle.panel)
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(game.accent.opacity(0.35), lineWidth: 1))
        )
    }
}

/// Wraps a collector screen in its own navigation stack with a Close button, as Home's other
/// full-screen covers do.
struct HomeGameCover: View {
    let game: HomeGame
    let onClose: () -> Void

    var body: some View {
        NavigationView {
            game.rootView
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Close", action: onClose)
                            .foregroundColor(.white)
                    }
                }
        }
        .navigationViewStyle(.stack)
    }
}
