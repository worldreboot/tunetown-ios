import AVFoundation
import SwiftUI

/// After the artist pick: a short practice round on the real rhythm game.
///
/// It is the same renderer, input and judging as a real run (`PortraitRhythmGameView` and
/// `MetalRhythmSession`), with a chart and a beat made on the device, so it works before sign-in
/// and with no network. Nothing is submitted and no coins are paid.
struct OnboardingRhythmDemoView: View {
    let onContinue: () -> Void
    let onBack: () -> Void
    /// The artist whose pack the example coins go toward: the one the player just picked.
    var sampleArtist: ArtistCrate? = nil

    @StateObject private var owner = DemoSessionOwner()
    private var session: MetalRhythmSession { owner.session }

    @State private var rendererReady = false
    @State private var audioPrepared = false
    @State private var isCountingDown = false
    @State private var isRunning = false
    @State private var showCaption = true
    /// How playing earns coins, shown before the first round. The round waits for it.
    @State private var showIntro = true
    @State private var summary: RhythmRunSummary?
    /// The game's own reward popup, with example coins, before the result panel.
    @State private var showReward = false
    @State private var failure: String?
    @State private var countdownTask: Task<Void, Never>?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if failure == nil {
                PortraitRhythmGameView(
                    session: session,
                    title: "Practice round",
                    artist: "tune64",
                    bpm: PracticeTrack.bpm,
                    color: "#7F6CFF",
                    onRendererReady: { ready in
                        rendererReady = ready
                        if ready { maybeStartCountdown() }
                    },
                    onRendererFailure: { message in failure = message },
                    onRunCompleted: { finished in
                        isRunning = false
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                            summary = finished
                            showReward = true
                        }
                    }
                )
                .ignoresSafeArea()

                PortraitRhythmGameplayHUD(session: session)
                    .opacity(summary == nil ? 1 : 0)
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.46))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Back")

                    Spacer()

                    Button("Skip", action: onContinue)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(Color.black.opacity(0.46))
                        .clipShape(Capsule())
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .opacity(summary == nil ? 1 : 0)

                if showCaption, !showIntro, summary == nil, failure == nil {
                    TutorialCaption(
                        step: "Play your cards to earn coins",
                        text: "Tap each lane as its note reaches the line. Hold the long ones."
                    )
                    .padding(.top, 70)
                    .transition(.opacity)
                }

                Spacer()
            }

            if showIntro, failure == nil {
                introPanel
                    .transition(.opacity)
            } else if let summary, showReward {
                // What a real run ends with: the coins earned and the bar toward the next pack.
                let coins = exampleCoins(for: summary)
                CoinRewardPopupView(
                    coinsAwarded: coins,
                    previousBalance: 0,
                    newBalance: coins,
                    goal: exampleGoal(earned: coins),
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.25)) { showReward = false }
                    }
                )
                .transition(.scale.combined(with: .opacity))
            } else if let summary {
                resultPanel(summary)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if let failure {
                failurePanel(failure)
            }
        }
        .onAppear { AppDelegate.setOrientationLock(.portrait) }
        .task { await prepare() }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                if isRunning { _ = session.resume() } else { maybeStartCountdown() }
            } else {
                pauseForBackground()
            }
        }
        .onDisappear {
            countdownTask?.cancel()
            countdownTask = nil
            session.stop()
        }
    }

    // MARK: - Panels

    private var introPanel: some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()

            VStack(spacing: 0) {
                Text("Play your cards\nto earn coins")
                    .font(.monumentExtended(size: 24))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 26)

                VStack(alignment: .leading, spacing: 20) {
                    introRow(icon: "music.note", title: "Every card is a song",
                             text: "Pick a card and you play along to its song.")
                    introRow(icon: "hand.tap.fill", title: "Tap in time",
                             text: "Tap each lane as its note reaches the line. Hold the long ones.")
                    introRow(icon: "dollarsign.circle.fill", title: "Hits pay coins",
                             text: "The more notes you hit, the more coins the run pays.")
                    introRow(icon: "shippingbox.fill", title: "Coins get you packs",
                             text: "Coins fill a bar toward \(goalArtistPhrase) pack, and buy packs in the shop.")
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 30)

                OnboardingPrimaryButton(title: "TRY A PRACTICE ROUND", action: startFromIntro)
                    .padding(.horizontal, 24)
            }
        }
    }

    /// "your next Drake" when an artist is picked, "your artist's next" otherwise.
    private var goalArtistPhrase: String {
        guard let name = sampleArtist?.artistName, !name.isEmpty else { return "your artist's next" }
        return "your next \(name)"
    }

    private func introRow(icon: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(OnboardingStyle.accentLight)
                .frame(width: 40, height: 40)
                .background(Color.white.opacity(0.08))
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                Text(text)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func startFromIntro() {
        withAnimation(.easeOut(duration: 0.25)) { showIntro = false }
        maybeStartCountdown()
    }

    private func resultPanel(_ summary: RhythmRunSummary) -> some View {
        let hits = summary.perfect + summary.great + summary.good
        let total = hits + summary.miss
        return ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()

            VStack(spacing: 14) {
                Text(hits * 2 >= total ? "Nice!" : "That's the idea")
                    .font(.monumentExtended(size: 26))
                    .foregroundColor(.white)
                Text("\(hits) of \(total) notes hit")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(OnboardingStyle.accentLight)
                Text("That was practice, so those coins were an example. Real runs use the songs on your cards and pay real coins toward \(goalArtistPhrase) pack.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 10)

                OnboardingPrimaryButton(title: "GET YOUR PACK", action: onContinue)
                    .padding(.horizontal, 24)

                Button("Play again", action: replay)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
                    .padding(.top, 4)
            }
        }
    }

    private func failurePanel(_ message: String) -> some View {
        VStack(spacing: 16) {
            Text("Play your cards to earn coins")
                .font(.monumentExtended(size: 20))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
            Text("The practice round couldn't start on this device. You'll play for real once you have a card.")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            OnboardingPrimaryButton(title: "GET YOUR PACK", action: onContinue)
                .padding(.top, 8)
        }
        .padding(.horizontal, 24)
        .onAppear { print("⚠️ [Onboarding] Rhythm practice unavailable: \(message)") }
    }

    // MARK: - Example reward

    /// Half a coin a note, and never less than the 5 a real run pays for a decent try.
    private func exampleCoins(for summary: RhythmRunSummary) -> Double {
        let hits = summary.perfect + summary.great + summary.good
        return max(5, (Double(hits) * 0.5).rounded())
    }

    /// A goal like a new player's first one (30 coins for the pack), filled by this run's coins.
    private func exampleGoal(earned: Double) -> ArtistGoal? {
        var fields: [String: Any] = [
            "crate_id": 0,
            "artist_name": sampleArtist?.artistName ?? "The Weeknd",
            "artist_image_url": sampleArtist?.imageUrl ?? "https://api.deezer.com/artist/4050205/image?size=big",
            "progress": earned,
            "target": 30,
            "goals_completed": 0,
            "applied": true,
            "earned": earned,
            "progress_before": 0,
            "target_before": 30,
            "crates_granted": 0
        ]
        if let artistId = sampleArtist?.artistSpotifyId { fields["artist_spotify_id"] = artistId }
        guard let data = try? JSONSerialization.data(withJSONObject: fields) else { return nil }
        return try? JSONDecoder().decode(ArtistGoal.self, from: data)
    }

    // MARK: - Running it

    private func prepare() async {
        do {
            try await session.loadChart(notes: PracticeTrack.notes)
            session.setThemeColor(hex: "#7F6CFF")
            let audioURL = try await PracticeTrack.audioFileURL()
            try await session.prepareAudio(url: audioURL)
            audioPrepared = true
            maybeStartCountdown()
        } catch {
            failure = error.localizedDescription
        }
    }

    private func maybeStartCountdown() {
        guard !showIntro, audioPrepared, rendererReady, scenePhase == .active,
              !isCountingDown, !isRunning, summary == nil, failure == nil else { return }
        isCountingDown = true
        session.setCountdownText("3")

        // The same lead-in as a real run: the song starts just after "GO!".
        let startHostTime = session.scheduledStartHostTime(after: 3.1)
        countdownTask = Task { @MainActor in
            for label in ["2", "1", "GO!"] {
                do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
                guard !Task.isCancelled else { return }
                session.setCountdownText(label)
            }

            isRunning = true
            isCountingDown = false
            session.startScheduled(at: startHostTime)

            do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return }
            guard !Task.isCancelled else { return }
            session.setCountdownText(nil)
            countdownTask = nil

            // The caption has done its job once the first notes are through.
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            withAnimation(.easeOut(duration: 0.4)) { showCaption = false }
        }
    }

    private func pauseForBackground() {
        if isCountingDown {
            countdownTask?.cancel()
            countdownTask = nil
            isCountingDown = false
            session.setCountdownText(nil)
            session.restart()
            rendererReady = false
        } else if isRunning {
            session.pause()
        }
    }

    private func replay() {
        countdownTask?.cancel()
        countdownTask = nil
        withAnimation(.easeOut(duration: 0.2)) { summary = nil }
        showReward = false
        isRunning = false
        isCountingDown = false
        showCaption = true
        session.restart()
        // The renderer reports ready again for the new run, which starts the countdown.
        rendererReady = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if !rendererReady, summary == nil, !isRunning, !isCountingDown {
                rendererReady = true
                maybeStartCountdown()
            }
        }
    }
}

private final class DemoSessionOwner: ObservableObject {
    let session = MetalRhythmSession()
}

// MARK: - The practice track

/// A fourteen-second beat and the notes that go with it, both made here: no song is used, so the
/// practice round needs no licence, no download and no account.
private enum PracticeTrack {
    static let bpm: Double = 120
    private static let beat = 60.0 / bpm
    private static let beats = 28
    private static let sampleRate = 44_100.0
    /// One pitch per lane (A minor pentatonic), so the lane you tap is the note you hear.
    private static let lanePitches: [Double] = [440.0, 523.25, 587.33, 659.25]

    /// (beat, lane, length in beats; 0 is a tap)
    private static let pattern: [(Double, Int, Double)] = [
        (4, 0, 0), (5, 1, 0), (6, 2, 0), (7, 3, 0),
        (8, 2, 0), (9, 1, 0), (10, 0, 0), (10.5, 1, 0), (11, 2, 0),
        (12, 3, 1.5),
        (14, 0, 0), (14.5, 0, 0), (15, 1, 0),
        (16, 2, 0), (16.5, 3, 0), (17, 2, 0),
        (18, 1, 1.5),
        (20, 0, 0), (20.5, 1, 0), (21, 2, 0), (21.5, 3, 0),
        (22, 2, 0), (23, 1, 0), (24, 0, 0)
    ]

    static var notes: [ChartNote] {
        pattern.map { beatIndex, lane, length in
            ChartNote(
                timeSeconds: beatIndex * beat,
                lane: lane,
                type: length > 0 ? .hold : .tap,
                durationSeconds: length * beat,
                swipeDirection: .none
            )
        }
    }

    /// The beat as an audio file in the caches folder, written the first time it is needed.
    static func audioFileURL() async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            let url = caches.appendingPathComponent("onboarding-practice-v1.caf")
            if FileManager.default.fileExists(atPath: url.path) { return url }

            let samples = render()
            guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
                  let channels = buffer.floatChannelData else {
                throw NSError(domain: "OnboardingPractice", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Could not make the practice beat."
                ])
            }
            buffer.frameLength = AVAudioFrameCount(samples.count)
            for index in 0..<samples.count {
                channels[0][index] = samples[index]
                channels[1][index] = samples[index]
            }

            // Write to a temporary name first so a half-written file is never picked up.
            let temporary = caches.appendingPathComponent("onboarding-practice-\(UUID().uuidString).caf")
            do {
                let file = try AVAudioFile(forWriting: temporary, settings: format.settings)
                try file.write(from: buffer)
            }
            try? FileManager.default.removeItem(at: url)
            try FileManager.default.moveItem(at: temporary, to: url)
            return url
        }.value
    }

    /// Kick on every beat, a snare on the backbeat, hats in between, a bass note per beat and a
    /// plucked note for every chart note.
    private static func render() -> [Float] {
        let count = Int(Double(beats) * beat * sampleRate)
        var out = [Float](repeating: 0, count: count)
        var seed: UInt32 = 0x1234_5678

        func noise() -> Double {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Double(seed >> 8) / Double(1 << 23) - 1
        }

        func add(at time: Double, length: Double, _ sample: (Double) -> Double) {
            let start = Int(time * sampleRate)
            let frames = Int(length * sampleRate)
            guard start < count else { return }
            for frame in 0..<min(frames, count - start) {
                out[start + frame] += Float(sample(Double(frame) / sampleRate))
            }
        }

        let bassRoots: [Double] = [110.0, 87.31, 130.81, 98.0]

        for beatIndex in 0..<beats {
            let time = Double(beatIndex) * beat

            // Kick: a sine that drops quickly in pitch.
            var phase = 0.0
            add(at: time, length: 0.28) { t in
                let frequency = 45 + 95 * exp(-t * 28)
                phase += 2 * Double.pi * frequency / sampleRate
                return 0.85 * exp(-t * 13) * sin(phase)
            }

            // Snare on beats two and four.
            if beatIndex % 2 == 1 {
                add(at: time, length: 0.2) { t in
                    0.26 * exp(-t * 22) * noise() + 0.16 * exp(-t * 26) * sin(2 * Double.pi * 190 * t)
                }
            }

            // Hat between beats.
            add(at: time + beat / 2, length: 0.07) { t in
                0.13 * exp(-t * 70) * noise()
            }

            // Bass: one note per beat, a new root every bar.
            let root = bassRoots[(beatIndex / 4) % bassRoots.count]
            add(at: time, length: 0.45) { t in
                let attack = min(1, t * 200)
                return 0.24 * attack * exp(-t * 5) * (sin(2 * Double.pi * root * t) + 0.3 * sin(4 * Double.pi * root * t))
            }
        }

        // Lead: a pluck for each note the player taps, held for the long ones.
        for (beatIndex, lane, length) in pattern {
            let pitch = lanePitches[lane]
            let duration = max(0.42, length * beat + 0.2)
            let decay = length > 0 ? 1.6 : 7.0
            add(at: beatIndex * beat, length: duration) { t in
                let attack = min(1, t * 300)
                let release = min(1, (duration - t) * 40)
                return 0.2 * attack * release * exp(-t * decay)
                    * (sin(2 * Double.pi * pitch * t) + 0.35 * sin(4 * Double.pi * pitch * t))
            }
        }

        // Gentle limiting so stacked hits don't clip.
        for index in 0..<count {
            out[index] = Float(tanh(Double(out[index]) * 1.1))
        }
        return out
    }
}
