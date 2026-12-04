import SwiftUI

/// "In the Wild": listen to music playing nearby, collect Audio Fragments of songs we have cards
/// for, craft them into Bootleg cards and upgrade those to the real thing.
struct ScanView: View {
    @StateObject private var model = ScanViewModel()
    @Environment(\.scenePhase) private var scenePhase

    private let accent = HomeGame.scan.accent

    var body: some View {
        CollectorScreen(title: HomeGame.scan.title, subtitle: "Hear a song out in the world? Catch it.") {
            scansLeftPill

            if model.permission == .denied {
                permissionPanel
            }

            listenSection

            CollectorErrorText(message: model.errorMessage)

            resultSection

            findsSection

            bootlegSection
        }
        .overlay {
            if let reveal = model.reveal {
                ZStack {
                    CollectorRevealView(card: reveal.card, headline: reveal.headline, detail: reveal.detail) {
                        model.reveal = nil
                    }
                    if reveal.isBootleg {
                        BootlegStamp(size: 30)
                            .rotationEffect(.degrees(-14))
                            .offset(x: 50, y: -60)
                            .allowsHitTesting(false)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.reveal?.id)
        .task { await model.load() }
        .onDisappear { model.stopListening() }
        .onChange(of: scenePhase) { phase in
            // The microphone must not stay open in the background.
            if phase != .active { model.stopListening() }
        }
    }

    // MARK: - Scans left

    private var scansLeftPill: some View {
        HStack(spacing: 6) {
            Image(systemName: "mic.fill")
            if let left = model.scansLeft {
                Text("\(left) of \(model.scansPerDay) scans left today")
            } else {
                Text("\(model.scansPerDay) scans a day")
            }
        }
        .font(.system(size: 12, weight: .bold, design: .rounded))
        .foregroundColor(model.outOfScans ? .white.opacity(0.5) : accent)
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .background(Capsule().fill(accent.opacity(0.12)))
    }

    // MARK: - Microphone permission

    private var permissionPanel: some View {
        CollectorPanel {
            VStack(spacing: 10) {
                Image(systemName: "mic.slash.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.white.opacity(0.8))
                Text("Tune64 needs the microphone to hear songs around you. Nothing is recorded or kept.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                CollectorPrimaryButton(title: "Open Settings", systemImage: "gearshape.fill") {
                    model.openSettings()
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Listen button

    private var listenSection: some View {
        VStack(spacing: 14) {
            ListenButton(
                isListening: model.phase == .listening,
                isSubmitting: model.phase == .submitting,
                isDisabled: model.outOfScans || model.permission == .denied,
                accent: accent
            ) {
                if model.phase == .listening {
                    model.stopListening()
                } else {
                    Task { await model.listen() }
                }
            }
            .padding(.top, 6)

            WaveformMeter(recognizer: model.recognizer, accent: accent)
                .frame(height: 44)
                .opacity(model.phase == .listening ? 1 : 0.25)

            Text(listenHint)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.65))
                .multilineTextAlignment(.center)
        }
    }

    private var listenHint: String {
        switch model.phase {
        case .listening: return "Listening… hold your phone near the music."
        case .submitting: return "Got it! Checking our crates…"
        default:
            if model.outOfScans { return "You've used today's scans. More tomorrow." }
            return "Tap to listen for up to 12 seconds."
        }
    }

    // MARK: - Last result

    @ViewBuilder
    private var resultSection: some View {
        switch model.phase {
        case let .result(result):
            ScanResultCard(
                result: result,
                fragmentsToCraft: model.fragmentsToCraft,
                isCrafting: model.craftingTrackId == result.progress?.trackId,
                onCraft: { song in Task { await model.craft(song) } }
            )
        case .noMatch:
            CollectorPanel {
                VStack(spacing: 6) {
                    Text("Couldn't catch that one")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("Get closer to the music and try again. Missed songs don't use a scan.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Your finds

    @ViewBuilder
    private var findsSection: some View {
        if !model.finds.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Your finds", detail: "\(model.fragmentsToCraft) fragments, on different days, craft a card")
                ForEach(model.finds) { song in
                    CollectorPanel(padding: 10) {
                        HStack(spacing: 12) {
                            ScanCoverArt(url: song.coverUrl.flatMap(URL.init(string:)), size: 52)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(song.title)
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(song.artistName)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.white.opacity(0.6))
                                    .lineLimit(1)
                                FragmentPips(have: song.fragments, need: song.fragmentsToCraft, accent: accent)
                            }
                            Spacer(minLength: 4)
                            if song.craftable {
                                SmallActionButton(
                                    title: "Craft",
                                    isLoading: model.craftingTrackId == song.trackId,
                                    isDisabled: model.craftingTrackId != nil
                                ) {
                                    Task { await model.craft(song) }
                                }
                            } else {
                                Text("\(song.fragments) / \(song.fragmentsToCraft)")
                                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                                    .foregroundColor(.white.opacity(0.7))
                            }
                        }
                    }
                }
            }
        } else if model.hasLoaded {
            CollectorPanel {
                Text("Songs you catch show up here. Catch the same song on \(model.fragmentsToCraft) different days to craft its card.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Bootlegs

    @ViewBuilder
    private var bootlegSection: some View {
        if !model.bootlegs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Bootlegs", detail: "Upgrade a Bootleg to the song's real rarity")
                ForEach(model.bootlegs) { bootleg in
                    CollectorPanel(padding: 10) {
                        HStack(spacing: 12) {
                            ScanCoverArt(url: bootleg.coverUrl.flatMap(URL.init(string:)), size: 52)
                                .overlay(alignment: .bottom) {
                                    BootlegStamp(size: 8).offset(y: 4)
                                }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(bootleg.title ?? "Unknown song")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(bootleg.artistName ?? "")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.white.opacity(0.6))
                                    .lineLimit(1)
                                HStack(spacing: 4) {
                                    Text("Becomes")
                                        .foregroundColor(.white.opacity(0.5))
                                    Text(RarityColors.displayName(for: bootleg.upgradeRarity))
                                        .foregroundColor(RarityColors.swiftUIColor(for: bootleg.upgradeRarity))
                                }
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                            }
                            Spacer(minLength: 4)
                            if bootleg.isTradable {
                                SmallActionButton(
                                    title: "Upgrade · \(model.upgradeCost)",
                                    systemImage: "arrow.up.circle.fill",
                                    isLoading: model.upgradingDropId == bootleg.userDropId,
                                    isDisabled: model.upgradingDropId != nil
                                ) {
                                    Task { await model.upgrade(bootleg) }
                                }
                                .accessibilityLabel("Upgrade for \(model.upgradeCost) coins")
                            } else {
                                Text("In a trade")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.5))
                            }
                        }
                    }
                }
            }
        }
    }

    private func sectionTitle(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.monumentExtended(size: 16))
                .foregroundColor(.white)
            Text(detail)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
    }
}

// MARK: - Pieces

/// The big round Listen button, with rings pulsing out of it while the microphone is open.
private struct ListenButton: View {
    let isListening: Bool
    let isSubmitting: Bool
    let isDisabled: Bool
    let accent: Color
    let action: () -> Void

    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            ZStack {
                ForEach(0..<3, id: \.self) { ring in
                    Circle()
                        .stroke(accent.opacity(0.5), lineWidth: 2)
                        .frame(width: 170, height: 170)
                        .scaleEffect(pulse ? 1.6 : 1)
                        .opacity(pulse ? 0 : 0.8)
                        .animation(
                            isListening
                                ? .easeOut(duration: 1.8).repeatForever(autoreverses: false).delay(Double(ring) * 0.6)
                                : .default,
                            value: pulse
                        )
                        .opacity(isListening ? 1 : 0)
                }
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [accent, CollectorStyle.indigo],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 170, height: 170)
                    .shadow(color: accent.opacity(0.55), radius: isListening ? 30 : 16)
                VStack(spacing: 8) {
                    if isSubmitting {
                        ProgressView().tint(.white).scaleEffect(1.4)
                    } else {
                        Image(systemName: isListening ? "stop.fill" : "mic.fill")
                            .font(.system(size: 44, weight: .bold))
                    }
                    Text(isListening ? "STOP" : isSubmitting ? "CHECKING" : "LISTEN")
                        .font(.monumentExtended(size: 14))
                }
                .foregroundColor(.white)
            }
            .frame(width: 260, height: 260)
            .opacity(isDisabled ? 0.4 : 1)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || isSubmitting)
        .accessibilityLabel(isListening ? "Stop listening" : "Listen for a song")
        .onChange(of: isListening) { listening in
            pulse = listening
        }
    }
}

/// Bars that dance with the microphone level while listening.
private struct WaveformMeter: View {
    @ObservedObject var recognizer: SongRecognizer
    let accent: Color

    private let bars = 28

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !recognizer.isListening)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let level = CGFloat(recognizer.level)
            GeometryReader { proxy in
                HStack(alignment: .center, spacing: 3) {
                    ForEach(0..<bars, id: \.self) { index in
                        let wave = 0.5 + 0.5 * sin(time * 7 + Double(index) * 0.55)
                        let height = 4 + (proxy.size.height - 4) * level * CGFloat(0.35 + 0.65 * wave)
                        Capsule()
                            .fill(accent)
                            .frame(width: 4, height: max(4, height))
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .accessibilityHidden(true)
    }
}

/// What the last scan found: the song, and the fragment it earned (or why it earned none).
private struct ScanResultCard: View {
    let result: ScanViewModel.ScanResult
    let fragmentsToCraft: Int
    let isCrafting: Bool
    let onCraft: (ScanSongProgress) -> Void

    private let accent = HomeGame.scan.accent

    var body: some View {
        CollectorPanel {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    ScanCoverArt(
                        url: result.progress?.coverUrl.flatMap(URL.init(string:)) ?? result.song.artworkURL,
                        size: 84
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result.progress?.title ?? result.song.title ?? "Unknown song")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Text(result.progress?.artistName ?? result.song.artist ?? "")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.65))
                            .lineLimit(1)
                        if let progress = result.progress {
                            Text(RarityColors.displayName(for: progress.rarity).uppercased())
                                .font(.system(size: 11, weight: .heavy))
                                .tracking(1.5)
                                .foregroundColor(RarityColors.swiftUIColor(for: progress.rarity))
                        }
                    }
                    Spacer(minLength: 0)
                }

                if let progress = result.progress {
                    VStack(spacing: 6) {
                        Text(headline(progress))
                            .font(.monumentExtended(size: 15))
                            .foregroundColor(.white)
                        FragmentPips(have: progress.fragments, need: progress.fragmentsToCraft, accent: accent, size: 14)
                        if result.alreadyFoundToday && !progress.craftable {
                            Text("You already found this song today. Catch it again tomorrow for another fragment.")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.6))
                                .multilineTextAlignment(.center)
                        }
                    }
                    if progress.craftable {
                        CollectorPrimaryButton(title: "Craft Bootleg", systemImage: "hammer.fill", isLoading: isCrafting) {
                            onCraft(progress)
                        }
                    }
                } else {
                    Text("This song isn't in Tune64's crates yet, so there's no fragment for it. The scan still counted.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                }
            }
        }
    }

    private func headline(_ progress: ScanSongProgress) -> String {
        let count = "Fragment \(min(progress.fragments, progress.fragmentsToCraft)) / \(progress.fragmentsToCraft)"
        return result.fragmentGranted ? "+1 · \(count)" : count
    }
}

/// One dot per fragment needed, filled for those found.
private struct FragmentPips: View {
    let have: Int
    let need: Int
    let accent: Color
    var size: CGFloat = 9

    var body: some View {
        HStack(spacing: size * 0.5) {
            ForEach(0..<max(need, 1), id: \.self) { index in
                Image(systemName: index < have ? "waveform.circle.fill" : "circle.dashed")
                    .font(.system(size: size, weight: .bold))
                    .foregroundColor(index < have ? accent : .white.opacity(0.3))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(min(have, need)) of \(need) fragments")
    }
}

/// Song art from a URL, or a music note while it loads or when there is none.
private struct ScanCoverArt: View {
    let url: URL?
    let size: CGFloat

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                ZStack {
                    Color.white.opacity(0.08)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.35, weight: .semibold))
                        .foregroundColor(.white.opacity(0.4))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.16))
    }
}

/// The rubber-stamp "BOOTLEG" mark.
private struct BootlegStamp: View {
    let size: CGFloat

    var body: some View {
        Text("BOOTLEG")
            .font(.system(size: size, weight: .black, design: .monospaced))
            .tracking(size * 0.12)
            .foregroundColor(Color(red: 1, green: 0.32, blue: 0.32))
            .padding(.horizontal, size * 0.4)
            .padding(.vertical, size * 0.15)
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.2)
                    .stroke(Color(red: 1, green: 0.32, blue: 0.32), lineWidth: max(1, size * 0.1))
            )
            .background(Color.black.opacity(0.55).cornerRadius(size * 0.2))
    }
}

/// A compact capsule button for list rows.
private struct SmallActionButton: View {
    let title: String
    var systemImage: String? = nil
    var isLoading = false
    var isDisabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isLoading {
                    ProgressView().tint(.white).scaleEffect(0.8)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundColor(.white)
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .background(Capsule().fill(CollectorStyle.ctaGradient))
            .opacity(isDisabled && !isLoading ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || isLoading)
    }
}
