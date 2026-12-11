import SwiftUI
import AVFoundation

/// What a rhythm run is for: one of the player's cards (coins, leaderboard), a capture fight
/// over the chorus window of a song they don't own yet (see Views/Collector/Capture), or free
/// play: a song the server picked for a player with no cards yet (coins, no leaderboard entry).
enum RhythmRunContext {
    case drop(OpenedDrop)
    case capture(CaptureFightContext)
    case freePlay(FreePlaySong)
}

/// A song from pick_free_play_song, playable by a player who has no cards yet.
struct FreePlaySong: Decodable, Equatable {
    let trackId: String
    let title: String
    let artistName: String
    let coverUrl: String?
    let byGoalArtist: Bool

    enum CodingKeys: String, CodingKey {
        case trackId = "track_id"
        case title
        case artistName = "artist_name"
        case coverUrl = "cover_url"
        case byGoalArtist = "by_goal_artist"
    }
}

struct RhythmGameView: View {
    @Environment(\.scenePhase) private var scenePhase
    let context: RhythmRunContext
    /// Capture fights hand the server's verdict here instead of showing the coin popup.
    private var onCaptureFinished: (@MainActor (CaptureFightResult) -> Void)?
    // Chart already fetched by the presenting screen (selection view), so we
    // can skip a duplicate round of Supabase queries on appear.
    let preloadedChart: RhythmGameService.BeatChartResponse?
    
    // Owned through a holder that never publishes, so this view doesn't re-render (and re-run
    // updateUIView on the Metal view) on every HUD update. Only the HUD views observe the session.
    @StateObject private var sessionOwner = RhythmSessionOwner()
    private var session: MetalRhythmSession { sessionOwner.session }
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var chartData: RhythmGameService.BeatChartResponse?
    @State private var countdown: Int?
    @State private var isRunning = false
    @State private var isPaused = false
    @State private var isFinished = false
    @State private var completedRun: RhythmRunSummary?
    @State private var scoreSubmitted = false
    @State private var showLeaderboard = false
    @State private var showTutorial = false
    @State private var showCalibration = false
    @State private var audioPrepared = false
    @State private var submissionErrorMessage: String?
    @State private var loadingMessage = "Loading beatmap..."
    @State private var loadingIconRaised = false
    @State private var countdownTask: Task<Void, Never>?
    
    @State private var showCoinReward = false
    @State private var coinsAwarded: Double = 0
    @State private var previousBalance: Double = 0
    @State private var newBalance: Double = 0
    @State private var dailyCapReached = false
    /// The artist goal this run's coins filled, shown in the reward popup instead of the balance.
    @State private var runGoal: ArtistGoal?
    /// Server run token for the current run, requested when the countdown starts.
    @State private var runIdTask: Task<String?, Never>?
    @State private var rendererReady = false
    @State private var countdownInterrupted = false
    
    init(drop: OpenedDrop, preloadedChart: RhythmGameService.BeatChartResponse? = nil, width: Int = 375, height: Int = 812) {
        self.context = .drop(drop)
        self.preloadedChart = preloadedChart
    }

    /// Free play: a whole song with no card behind it, paid like a card run.
    init(freePlay song: FreePlaySong) {
        self.context = .freePlay(song)
        self.preloadedChart = nil
    }

    /// A capture fight: plays only the encounter's chorus window and reports the verdict.
    init(capture fight: CaptureFightContext, onCaptureFinished: @escaping @MainActor (CaptureFightResult) -> Void) {
        self.context = .capture(fight)
        self.preloadedChart = nil
        self.onCaptureFinished = onCaptureFinished
    }

    private var captureFight: CaptureFightContext? {
        if case let .capture(fight) = context { return fight }
        return nil
    }

    // Title, artist and art to show until the chart arrives.
    private var fallbackTitle: String {
        switch context {
        case let .drop(drop): return drop.trackName
        case let .capture(fight): return fight.title
        case let .freePlay(song): return song.title
        }
    }

    private var fallbackArtist: String {
        switch context {
        case let .drop(drop): return drop.artistName
        case let .capture(fight): return fight.artistName
        case let .freePlay(song): return song.artistName
        }
    }

    private var fallbackImageURL: String? {
        switch context {
        case let .drop(drop): return drop.imageUrl
        case let .capture(fight): return fight.imageUrl
        case let .freePlay(song): return song.coverUrl
        }
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if isLoading {
                loadingView
            } else if let errorMessage {
                errorView(errorMessage)
            } else {
                gameView
            }
        }
        .modifier(RhythmGameplaySystemGestures(active: isRunning && !isPaused && !isFinished))
        .onAppear {
            AppDelegate.setOrientationLock(.portrait)
        }
        .task {
            await loadChart()
        }
        .onDisappear {
            countdownTask?.cancel()
            countdownTask = nil
            AppDelegate.setOrientationLock(.portrait)
            // Left while the song was still going.
            if isRunning && !isFinished {
                EventLogger.log("run_abandoned", runEventProps)
            }
            GameState.shared.setPlaying(false)
            isPaused = false
            rendererReady = false
            session.stop()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { maybeStartCountdown() } else { pauseForBackground() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            if let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
               type == AVAudioSession.InterruptionType.began.rawValue {
                pauseForBackground()
            }
        }
        .overlay {
            if showTutorial {
                RhythmGameTutorialView(onDismiss: {
                    showTutorial = false
                    UserDefaults.standard.set(true, forKey: "rhythmGameTutorialDismissed")
                    maybeStartCountdown()
                })
                .transition(.scale.combined(with: .opacity))
                .zIndex(1001)
            }
        }
        .overlay {
            if showCoinReward {
                CoinRewardPopupView(
                    coinsAwarded: coinsAwarded,
                    previousBalance: previousBalance,
                    newBalance: newBalance,
                    dailyCapReached: dailyCapReached,
                    goal: runGoal,
                    // Not in the tutorial, which leads the player through their first pack itself.
                    onOpenPack: OnboardingService.isRunning ? nil : {
                        showCoinReward = false
                        EventLogger.log("run_finished", [
                            "coins": .number(Double(coinsAwarded)),
                            "tutorial": .bool(false),
                        ])
                        EventLogger.log("open_pack_after_run_tapped")
                        // Home closes the game, gets the pack with the wallet's coins and opens it.
                        NotificationCenter.default.post(name: .openGoalPack, object: nil)
                    },
                    onDismiss: {
                        showCoinReward = false
                        EventLogger.log("run_finished", [
                            "coins": .number(Double(coinsAwarded)),
                            "tutorial": .bool(OnboardingService.isRunning),
                        ])
                        // Right after the player sees their first reward is a good paywall moment
                        // (but not in the middle of the onboarding tutorial).
                        if !OnboardingService.isRunning {
                            SuperwallManager.shared.registerFirstTime(placement: "first_run_finished")
                        }
                    }
                )
                .transition(.scale.combined(with: .opacity))
                .zIndex(1000)
            }
        }
        .sheet(isPresented: $showLeaderboard) {
            if let chartData {
                NavigationView {
                    RhythmGameLeaderboardView(
                        trackId: chartData.trackId,
                        trackTitle: chartData.trackTitle,
                        artistName: chartData.artistName
                    )
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Close") {
                                showLeaderboard = false
                            }
                            .foregroundColor(.white)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showCalibration, onDismiss: {
            session.refreshCalibration()
        }) {
            RhythmCalibrationView {
                showCalibration = false
            }
            .presentationDetents([.height(360), .medium])
            .presentationDragIndicator(.visible)
        }
    }
    
    private var loadingView: some View {
        VStack(spacing: 20) {
            if let iconURL = Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png") {
                CachedAsyncImage(url: iconURL) { image in
                    image
                        .resizable()
                        .scaledToFit()
                } placeholder: {
                    Image("app-icon-transparent")
                        .resizable()
                        .scaledToFit()
                }
                .frame(width: 72, height: 72)
                .shadow(color: Color(red: 0.55, green: 0.80, blue: 1).opacity(0.35), radius: 18, y: 10)
                .scaleEffect(loadingIconRaised ? 1.06 : 0.96)
                .offset(y: loadingIconRaised ? -12 : 6)
                .animation(
                    .easeInOut(duration: 0.58).repeatForever(autoreverses: true),
                    value: loadingIconRaised
                )
            } else {
                Image("app-icon-transparent")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                    .scaleEffect(loadingIconRaised ? 1.06 : 0.96)
                    .offset(y: loadingIconRaised ? -12 : 6)
                    .animation(
                        .easeInOut(duration: 0.58).repeatForever(autoreverses: true),
                        value: loadingIconRaised
                    )
            }
            Text(loadingMessage)
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .onAppear {
            loadingIconRaised = true
        }
        .onDisappear {
            loadingIconRaised = false
        }
    }
    
    private func errorView(_ message: String) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 50))
                .foregroundColor(.red)
            Text(message.contains("Audio unavailable") ? "Audio unavailable" : "Error loading chart")
                .font(.headline)
                .foregroundColor(.white)
            Text(message)
                .font(.caption)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("Retry") {
                Task {
                    await loadChart()
                }
            }
            .foregroundColor(.white)
            .padding()
            .background(Color.blue)
            .cornerRadius(8)
        }
    }
    
    private var gameView: some View {
        ZStack(alignment: .topTrailing) {
            if isRunning || countdown != nil {
                Color.black.ignoresSafeArea()
            } else {
                RhythmGameplayBackdrop(
                    imageURLString: chartData?.imageUrl ?? fallbackImageURL,
                    tintHex: chartData?.colors?.background ?? chartData?.colors?.border
                )
            }

            PortraitRhythmGameView(
                session: session,
                title: chartData?.trackTitle ?? fallbackTitle,
                artist: chartData?.artistName ?? fallbackArtist,
                bpm: chartData?.beats.tempo,
                color: chartData?.colors?.border ?? chartData?.colors?.background,
                onRendererReady: { ready in
                    rendererReady = ready
                    if ready { maybeStartCountdown() }
                },
                onRendererFailure: handleRendererFailure,
                onRunCompleted: handleRunCompleted
            )
            .ignoresSafeArea()
            
            PortraitRhythmGameplayHUD(session: session)
                .opacity(isFinished ? 0 : 1)
                .allowsHitTesting(false)
                .ignoresSafeArea()

            RhythmTopControls(
                session: session,
                onPause: togglePause,
                onCalibration: openCalibration
            )
                .opacity(isFinished || countdown != nil || !rendererReady ? 0 : 1)
                .allowsHitTesting(!isFinished && countdown == nil && rendererReady)

            if !rendererReady && !isFinished {
                VStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text("Preparing rhythm game…").font(.subheadline).foregroundColor(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.75))
            }

            if isPaused || countdownInterrupted {
                VStack(spacing: 20) {
                    Text("Paused").font(.title.bold()).foregroundColor(.white)
                    Button("Resume") {
                        if countdownInterrupted {
                            countdownInterrupted = false
                            maybeStartCountdown()
                        } else {
                            togglePause()
                        }
                    }
                    .font(.headline)
                    .buttonStyle(.borderedProminent)
                    .disabled(!rendererReady || scenePhase != .active)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.65))
            }
            
            if countdown != nil {
                countdownSongInfoView
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .allowsHitTesting(false)
            }
            
            if !isRunning && countdown == nil {
                VStack {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 8) {
                            if let chartData {
                                Text(chartData.trackTitle ?? fallbackTitle)
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(chartData.artistName ?? fallbackArtist)
                                    .font(.subheadline)
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                            }
                            
                        }
                        
                        Spacer()
                        
                        if chartData != nil, captureFight == nil {
                            Button {
                                showLeaderboard = true
                            } label: {
                                Image(systemName: "trophy.fill")
                                    .font(.title2)
                                    .foregroundColor(.yellow)
                                    .padding(12)
                                    .background(Color.black.opacity(0.6))
                                    .clipShape(Circle())
                            }
                        }
                    }
                    .padding()
                    
                    Spacer()
                }
            }
            
            if isFinished, completedRun != nil, captureFight != nil, submissionErrorMessage == nil {
                // A capture fight has no replay or leaderboard: the server's verdict comes next.
                VStack(spacing: 14) {
                    ProgressView().tint(.white)
                    Text("Judging your fight…")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.75))
                .transition(.opacity)
            } else if isFinished, let completedRun, captureFight == nil {
                RhythmResultsView(
                    summary: completedRun,
                    trackTitle: chartData?.trackTitle ?? fallbackTitle,
                    artistName: chartData?.artistName ?? fallbackArtist,
                    onReplay: { replayGame() },
                    onShowLeaderboard: { showLeaderboard = true }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            
            if let submissionErrorMessage, isFinished {
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.yellow)
                        Text(submissionErrorMessage)
                            .font(.caption)
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Button("Retry") {
                            self.submissionErrorMessage = nil
                            Task {
                                await submitScore()
                            }
                        }
                        .font(.caption.bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .cornerRadius(8)
                    }
                    .padding(12)
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(10)
                    .padding()
                }
            }
        }
    }
    
    private var countdownSongInfoView: some View {
        VStack {
            VStack(spacing: 6) {
                Text(chartData?.trackTitle ?? fallbackTitle)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                
                Text(chartData?.artistName ?? fallbackArtist)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.78))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .frame(maxWidth: 360)
            .background(
                Capsule()
                    .fill(Color.black.opacity(0.58))
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
            .padding(.top, 135)
            
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 24)
        .animation(.easeInOut(duration: 0.18), value: countdown)
    }
    
    private func loadChart() async {
        await MainActor.run {
            countdownTask?.cancel()
            countdownTask = nil
            countdown = nil
            isLoading = true
            errorMessage = nil
            audioPrepared = false
            rendererReady = false
            countdownInterrupted = false
            session.stop()
            isFinished = false
            isRunning = false
            isPaused = false
            scoreSubmitted = false
            completedRun = nil
            submissionErrorMessage = nil
            loadingMessage = "Loading beatmap..."
        }
        
        do {
            let chart: RhythmGameService.BeatChartResponse
            if let preloadedChart,
               preloadedChart.beats.isProcessing != true,
               isPlayable(preloadedChart) {
                chart = preloadedChart
            } else {
                chart = try await loadPlayableChart()
            }
            // Note mapping + chart build (sort, lane indexing) run off the
            // main thread; only the final assignment happens on MainActor.
            let notes = captureFight.map { captureNotes(from: chart, fight: $0) } ?? makeNotes(from: chart)
            try await session.loadChart(notes: notes)
            await MainActor.run {
                chartData = chart
                session.setThemeColor(hex: chart.colors?.border ?? chart.colors?.background)
            }
            
            let previewURLString = try await previewURLString(for: chart)
            guard let previewURL = URL(string: previewURLString) else {
                throw NSError(
                    domain: "RhythmGameView",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Audio unavailable. The preview URL is invalid."]
                )
            }
            do {
                try await session.prepareAudio(url: audioURL(for: previewURL))
            } catch {
                let freshPreviewURLString = try await RhythmGameService.shared.fetchDeezerPreviewUrl(trackId: chart.trackId)
                guard freshPreviewURLString != previewURLString,
                      let freshPreviewURL = URL(string: freshPreviewURLString) else {
                    throw error
                }
                try await session.prepareAudio(url: audioURL(for: freshPreviewURL))
            }
            
            await MainActor.run {
                audioPrepared = true
                isLoading = false
                if !UserDefaults.standard.bool(forKey: "rhythmGameTutorialDismissed") {
                    showTutorial = true
                }
                maybeStartCountdown()
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
                GameState.shared.setPlaying(false)
            }
        }
    }
    
    /// A chart fetched for the leaderboard may be a minimal placeholder with no
    /// notes/beats (see RhythmGameSelectionView's error fallback) - only reuse
    /// it if it can actually drive gameplay.
    private func isPlayable(_ chart: RhythmGameService.BeatChartResponse) -> Bool {
        guard let notes = chart.notes else { return false }
        return !notes.isEmpty
    }
    
    private func loadPlayableChart() async throws -> RhythmGameService.BeatChartResponse {
        while true {
            try Task.checkCancellation()
            let chart: RhythmGameService.BeatChartResponse
            switch context {
            case let .drop(drop):
                chart = try await RhythmGameService.shared.getBeatChart(dropId: drop.id)
            case let .capture(fight):
                chart = try await CaptureService.chart(trackId: fight.trackId)
            case let .freePlay(song):
                // Same chart call as a capture: by song id, allowed while free play is open.
                chart = try await CaptureService.chart(trackId: song.trackId)
            }
            if isPlayable(chart), chart.beats.isProcessing != true {
                return chart
            }
            
            let retryAfterMs = chart.retryAfterMs ?? 5000
            let delayMs = min(max(retryAfterMs, 1000), 15000)
            await MainActor.run {
                chartData = chart
                loadingMessage = "Loading beatmap..."
            }
            try await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
        }
    }
    
    private func makeNotes(from chart: RhythmGameService.BeatChartResponse) -> [ChartNote] {
        if let chartNotes = chart.notes, !chartNotes.isEmpty {
            return chartNotes.map { note in
                ChartNote(
                    timeSeconds: note.time,
                    lane: note.lane,
                    type: noteType(note.type),
                    durationSeconds: note.duration,
                    swipeDirection: swipeDirection(note.dir)
                )
            }
        }
        
        return chart.beats.times.map { beatTime in
            ChartNote(
                timeSeconds: beatTime,
                lane: Int(beatTime * 4) % 4,
                type: .tap,
                durationSeconds: 0,
                swipeDirection: .none
            )
        }
    }
    
    /// A capture fight plays only the notes inside the encounter's window (a note counts when it
    /// starts and ends inside it, as the server decides), moved back so the window starts at 0,
    /// to match the cut audio (audioURL(for:)).
    private func captureNotes(from chart: RhythmGameService.BeatChartResponse, fight: CaptureFightContext) -> [ChartNote] {
        let startMs = Double(fight.windowStartMs)
        let endMs = Double(fight.windowEndMs)
        let offset = startMs / 1000
        return (chart.notes ?? []).filter { note in
            let end = note.type.lowercased() == "hold" ? note.time + max(0, note.duration) : note.time
            return note.time * 1000 >= startMs && end * 1000 <= endMs
        }.map { note in
            ChartNote(
                timeSeconds: note.time - offset,
                lane: note.lane,
                type: noteType(note.type),
                durationSeconds: note.duration,
                swipeDirection: swipeDirection(note.dir)
            )
        }
    }

    /// The audio to play: the whole preview, or for a capture fight just its chorus window.
    private func audioURL(for previewURL: URL) async throws -> URL {
        guard let fight = captureFight else { return previewURL }
        return try await CaptureAudioClip.windowFile(
            remoteURL: previewURL,
            startMs: fight.windowStartMs,
            endMs: fight.windowEndMs
        )
    }

    private func noteType(_ rawValue: String) -> NoteType {
        switch rawValue.lowercased() {
        case "hold": return .hold
        case "swipe": return .swipe
        default: return .tap
        }
    }
    
    private func swipeDirection(_ rawValue: String?) -> SwipeDirection {
        switch rawValue?.lowercased() {
        case "up": return .up
        case "down": return .down
        case "left": return .left
        case "right": return .right
        default: return .none
        }
    }
    
    private func previewURLString(for chart: RhythmGameService.BeatChartResponse) async throws -> String {
        return try await RhythmGameService.shared.fetchDeezerPreviewUrl(trackId: chart.trackId)
    }
    
    private func maybeStartCountdown() {
        guard chartData != nil, audioPrepared, rendererReady, scenePhase == .active,
              !countdownInterrupted, !showCalibration else { return }
        guard UserDefaults.standard.bool(forKey: "rhythmGameTutorialDismissed") else { return }
        guard countdown == nil, !isRunning, !isFinished else { return }
        startCountdown()
    }
    
    private func startCountdown() {
        guard rendererReady, scenePhase == .active else { return }
        countdownTask?.cancel()
        countdown = 3
        session.setCountdownText("3")
        isRunning = false
        // Start the server-side run now, during the 3-second countdown, so it's recorded before
        // the song begins. Each countdown (including replays) is a new run.
        switch context {
        case let .drop(drop):
            let dropId = drop.id
            runIdTask = Task { await RhythmGameService.shared.startRun(dropId: dropId) }
        case let .capture(fight):
            // Each start uses one of the encounter's attempts, so a countdown restarted after a
            // trip to the background keeps the token it already has.
            if runIdTask == nil {
                let encounterId = fight.encounterId
                runIdTask = Task { await CaptureService.startRun(encounterId: encounterId) }
            }
        case let .freePlay(song):
            let trackId = song.trackId
            runIdTask = Task { await RhythmGameService.shared.startFreePlayRun(trackId: trackId) }
        }

        // The song starts 0.1 s after "GO!". The countdown's sleeps always finish a little late,
        // and a start time already in the past gets pushed back, which made the notes jump
        // backwards slightly at the start. The extra 0.1 s keeps the planned start in the future.
        let startHostTime = session.scheduledStartHostTime(after: 3.1)
        countdownTask = Task { @MainActor in
            let ticks: [(display: Int?, label: String?)] = [
                (2, "2"),
                (1, "1"),
                (0, "GO!")
            ]

            for tick in ticks {
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.3)) {
                    countdown = tick.display
                }
                session.setCountdownText(tick.label)
            }

            isRunning = true
            isPaused = false
            isFinished = false
            completedRun = nil
            scoreSubmitted = false
            submissionErrorMessage = nil
            GameState.shared.setPlaying(true)
            session.startScheduled(at: startHostTime)
            EventLogger.log("run_started", runEventProps)

            do {
                try await Task.sleep(nanoseconds: 500_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            countdown = nil
            session.setCountdownText(nil)
            countdownTask = nil
        }
    }
    
    /// What kind of run this is, for the events.
    private var runEventProps: [String: EventLogger.Value] {
        var props: [String: EventLogger.Value] = ["tutorial": .bool(OnboardingService.isRunning)]
        switch context {
        case let .drop(drop):
            props["mode"] = .string("drop")
            props["drop_id"] = .number(Double(drop.id))
        case .capture:
            props["mode"] = .string("capture")
        case let .freePlay(song):
            props["mode"] = .string("free_play")
            props["track_id"] = .string(song.trackId)
            props["by_goal_artist"] = .bool(song.byGoalArtist)
        }
        return props
    }

    private func handleRunCompleted(_ summary: RhythmRunSummary) {
        guard !isFinished else { return }
        EventLogger.log("run_completed", runEventProps)
        countdownTask?.cancel()
        countdownTask = nil
        isRunning = false
        isPaused = false
        completedRun = summary
        GameState.shared.setPlaying(false)
        Task {
            try? await Task.sleep(nanoseconds: 100_000_000)
            await MainActor.run {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                    isFinished = true
                }
            }
            await submitScore()
        }
    }
    
    private func replayGame() {
        EventLogger.log("run_replayed", runEventProps)
        countdownTask?.cancel()
        countdownTask = nil
        session.restart()
        rendererReady = false
        countdownInterrupted = false
        isFinished = false
        isRunning = false
        isPaused = false
        completedRun = nil
        countdown = nil
        scoreSubmitted = false
        submissionErrorMessage = nil
        showCoinReward = false
        GameState.shared.setPlaying(false)
        // Reconfiguration acknowledges the new generation before starting.
    }

    private func togglePause() {
        guard isRunning, !isFinished, rendererReady, scenePhase == .active else { return }
        if isPaused {
            // Stays paused if audio can't restart yet (e.g. a call is still active).
            guard session.resume() else { return }
            GameState.shared.setPlaying(true)
            isPaused = false
        } else {
            session.pause()
            GameState.shared.setPlaying(false)
            isPaused = true
        }
    }

    private func openCalibration() {
        if isRunning, !isPaused, !isFinished {
            togglePause()
        }
        showCalibration = true
    }

    private func pauseForBackground() {
        guard !isFinished else { return }
        if countdown != nil {
            countdownTask?.cancel()
            countdownTask = nil
            countdown = nil
            session.restart()
            rendererReady = false
            countdownInterrupted = true
            isRunning = false
        } else if isRunning && !isPaused {
            session.pause()
            isPaused = true
        }
        GameState.shared.setPlaying(false)
    }

    private func handleRendererFailure(_ message: String) {
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
        runIdTask?.cancel()
        runIdTask = nil
        rendererReady = false
        isRunning = false
        isPaused = false
        completedRun = nil
        session.rendererFailed()
        GameState.shared.setPlaying(false)
        errorMessage = message
    }
    
    private func submitScore() async {
        guard !scoreSubmitted else { return }
        guard let summary = completedRun else { return }
        
        scoreSubmitted = true
        if let fight = captureFight {
            await submitCaptureFight(summary, fight: fight)
            return
        }
        let dropId: Int
        var freePlayTrackId: String?
        switch context {
        case let .drop(drop):
            dropId = drop.id
        case let .freePlay(song):
            // The server reads the song from free_play_track_id; there's no card id.
            dropId = 0
            freePlayTrackId = song.trackId
        case .capture:
            return
        }
        let replayEvents = summary.events.sorted { lhs, rhs in
            if abs(lhs.noteTimeSeconds - rhs.noteTimeSeconds) > 0.0005 {
                return lhs.noteTimeSeconds < rhs.noteTimeSeconds
            }
            return lhs.lane < rhs.lane
        }.map { event -> RhythmGameService.ReplayEvent in
            RhythmGameService.ReplayEvent(
                noteTime: event.noteTimeSeconds,
                inputTime: event.inputTimeSeconds,
                judgement: replayJudgement(event.type),
                lane: event.lane
            )
        }

        // Timeout misses aren't replay events, so a run with no taps has nothing to submit.
        // The server would count every note as a miss and award nothing, so skip the call
        // instead of showing a "replay_data_required" error.
        guard !replayEvents.isEmpty else { return }

        var payload: [String: AnyCodable] = [
            "perfect": AnyCodable(summary.perfect),
            "great": AnyCodable(summary.great),
            "good": AnyCodable(summary.good),
            "miss": AnyCodable(summary.miss),
            "max_combo": AnyCodable(summary.maxCombo),
            "accuracy": AnyCodable(Double(summary.accuracy) / 100.0),
            // Run coins go to the wallet, and the goal pack is paid for from it (see ArtistGoal).
            "goal_wallet": AnyCodable(true)
        ]

        if let freePlayTrackId {
            payload["free_play_track_id"] = AnyCodable(freePlayTrackId)
        } else {
            payload["drop_id"] = AnyCodable(dropId)
        }
        if let durationMs = summary.durationMs {
            payload["duration_ms"] = AnyCodable(durationMs)
        }
        let runId = await runIdTask?.value
        if let runId {
            payload["run_id"] = AnyCodable(runId)
        }
        if !replayEvents.isEmpty {
            payload["replay_data"] = AnyCodable(replayEvents.map { event in
                [
                    "note_time": AnyCodable(event.noteTime),
                    "input_time": AnyCodable(event.inputTime),
                    "judgement": AnyCodable(event.judgement),
                    "lane": AnyCodable(event.lane)
                ]
            })
        }
        
        do {
            let (keyId, assertion, signedBodyData) = try await signPayloadWithAttestationRecovery(payload)
            let response = try await RhythmGameService.shared.submitRun(
                dropId: dropId,
                perfect: summary.perfect,
                great: summary.great,
                good: summary.good,
                miss: summary.miss,
                maxCombo: summary.maxCombo,
                accuracy: summary.accuracy,
                durationMs: summary.durationMs,
                replayData: replayEvents,
                runId: runId,
                attestationKeyId: keyId,
                attestationAssertion: assertion,
                signedBodyData: signedBodyData,
                freePlayTrackId: freePlayTrackId
            )
            
            if let balance = response.newBalance {
                await MainActor.run {
                    submissionErrorMessage = nil
                    coinsAwarded = response.coinsAwarded
                    dailyCapReached = response.dailyCapReached ?? false
                    // Coins put on the goal's own meter (an older server) never reached the wallet.
                    let coinsWentToMeter = response.goal != nil && response.goal?.applied != false
                    runGoal = coinsWentToMeter ? response.goal : response.goal?.withWallet(balance)
                    newBalance = balance
                    previousBalance = coinsWentToMeter ? balance : balance - response.coinsAwarded
                    showCoinReward = true
                    if let goal = response.goal {
                        NotificationCenter.default.post(name: .artistGoalDidChange, object: goal)
                    }
                }
            }
        } catch {
            await MainActor.run {
                scoreSubmitted = false
                submissionErrorMessage = error.localizedDescription
            }
        }
    }
    
    /// Sends a capture fight. Times go back to seconds from the start of the song (the fight
    /// played the window from 0). A fight with no taps is still sent: missing everything is a
    /// result (the song escapes), not an error.
    private func submitCaptureFight(_ summary: RhythmRunSummary, fight: CaptureFightContext) async {
        let offset = Double(fight.windowStartMs) / 1000
        let events = summary.events.sorted { lhs, rhs in
            if abs(lhs.noteTimeSeconds - rhs.noteTimeSeconds) > 0.0005 {
                return lhs.noteTimeSeconds < rhs.noteTimeSeconds
            }
            return lhs.lane < rhs.lane
        }.map { event -> [String: AnyCodable] in
            [
                "note_time": AnyCodable(event.noteTimeSeconds + offset),
                "input_time": AnyCodable(event.inputTimeSeconds + offset),
                "judgement": AnyCodable(replayJudgement(event.type)),
                "lane": AnyCodable(event.lane)
            ]
        }

        var payload: [String: AnyCodable] = [
            "encounter_id": AnyCodable(fight.encounterId),
            "perfect": AnyCodable(summary.perfect),
            "great": AnyCodable(summary.great),
            "good": AnyCodable(summary.good),
            "miss": AnyCodable(summary.miss),
            "max_combo": AnyCodable(summary.maxCombo),
            "replay_data": AnyCodable(events)
        ]
        if let durationMs = summary.durationMs {
            payload["duration_ms"] = AnyCodable(durationMs)
        }
        guard let runId = await runIdTask?.value else {
            await MainActor.run {
                scoreSubmitted = false
                submissionErrorMessage = "This fight couldn't be started on the server. Close it and fight again if you have an attempt left."
            }
            return
        }
        payload["run_id"] = AnyCodable(runId)

        do {
            let result = try await CaptureService.submitFight(payload: payload)
            await MainActor.run {
                submissionErrorMessage = nil
                onCaptureFinished?(result)
            }
        } catch {
            await MainActor.run {
                scoreSubmitted = false
                submissionErrorMessage = error.localizedDescription
            }
        }
    }

    private func replayJudgement(_ type: JudgementType) -> String {
        switch type {
        case .perfect: return "perfect"
        case .great: return "great"
        case .good, .okay: return "good"
        case .miss: return "miss"
        }
    }
    
    private func signPayloadWithAttestationRecovery(_ payload: [String: AnyCodable]) async throws -> (keyId: String, assertion: String, signedBodyData: Data) {
        do {
            return try await AttestationService.shared.signRequest(body: payload)
        } catch {
            let nsError = error as NSError
            guard nsError.domain == "AttestationService", nsError.code == 410 else {
                throw error
            }
            
            let authSession = try await SupabaseManager.client.auth.session
            try await AttestationService.shared.registerDevice(userId: authSession.user.id.uuidString)
            return try await AttestationService.shared.signRequest(body: payload)
        }
    }
}

/// Native account score stays separate from the original canvas judgment VFX.
struct PortraitRhythmGameplayHUD: View {
    @ObservedObject var session: MetalRhythmSession

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                VStack(spacing: 3) {
                    Text(session.hudSnapshot.score.formatted())
                        .font(.system(size: 23, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                    Text(String(format: "%.1f%%", session.hudSnapshot.accuracy))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.6), radius: 4)
                .position(x: geometry.size.width * 0.5, y: geometry.size.height * 0.085)

                if let text = session.hudSnapshot.countdownText {
                    Text(text)
                        .font(.system(size: 64, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.6), radius: 12)
                        .position(x: geometry.size.width * 0.5, y: geometry.size.height * 0.45)
                }
            }
        }
    }
}

private struct RhythmGameplayHUD: View {
    @ObservedObject var session: MetalRhythmSession
    
    private var snapshot: RhythmSessionSnapshot {
        session.hudSnapshot
    }

    private var hpValue: Int {
        max(0, min(1000, 1000 - snapshot.miss * 125))
    }

    private var hpProgress: CGFloat {
        CGFloat(hpValue) / 1000
    }

    private var gradeProgress: CGFloat {
        CGFloat(max(0, min(100, snapshot.accuracy))) / 100
    }

    private var timingText: String? {
        guard let delta = snapshot.latestDeltaSeconds,
              snapshot.latestJudgement != .miss,
              abs(delta) > 0.012 else {
            return nil
        }
        return delta < 0 ? "FAST" : "LATE"
    }

    private var timingColor: Color {
        guard let delta = snapshot.latestDeltaSeconds else {
            return .white
        }
        return delta < 0 ? Color(red: 0.36, green: 0.78, blue: 1) : Color(red: 1, green: 0.58, blue: 0.24)
    }
    
    var body: some View {
        GeometryReader { geometry in
            let topInset = max(geometry.safeAreaInsets.top, 8)

            ZStack {
                VStack {
                    HStack(alignment: .top, spacing: 14) {
                        scorePanel
                            .allowsHitTesting(false)
                        Spacer(minLength: 8)
                        hpPanel
                            .padding(.trailing, 41)
                    }
                    .padding(.top, topInset + 8)
                    .padding(.horizontal, 18)

                    Spacer()
                }

                if let countdownText = snapshot.countdownText {
                    Text(countdownText)
                        .font(.system(size: countdownText == "GO!" ? 58 : 72, weight: .black, design: .rounded))
                        .foregroundColor(countdownText == "GO!" ? Color(red: 0.30, green: 1, blue: 0.45) : .white)
                        .monospacedDigit()
                        .shadow(color: .black.opacity(0.55), radius: 16, y: 8)
                        .transition(.scale.combined(with: .opacity))
                        .id(countdownText)
                        .allowsHitTesting(false)
                }

                VStack {
                    Spacer()
                        .frame(height: topInset + max(86, geometry.size.height * 0.13))
                    HStack {
                        Spacer()
                        comboPanel
                            .padding(.trailing, 22)
                            .allowsHitTesting(false)
                    }
                    Spacer()
                }

                VStack {
                    Spacer()
                    judgementPanel
                        .allowsHitTesting(false)
                    Spacer()
                        .frame(height: max(185, geometry.size.height * 0.28))
                }
            }
        }
        .animation(.spring(response: 0.24, dampingFraction: 0.72), value: snapshot.countdownText)
        .animation(.spring(response: 0.18, dampingFraction: 0.62), value: snapshot.combo)
        .animation(.spring(response: 0.20, dampingFraction: 0.65), value: snapshot.judgementID)
    }

    private var scorePanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .bottom, spacing: 10) {
                Text("SCORE")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(.white.opacity(0.78))
                HStack(spacing: 13) {
                    ForEach(["C", "B", "A", "S", "SS"], id: \.self) { grade in
                        Text(grade)
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.62))
                    }
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.22))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.25, green: 0.78, blue: 1),
                                    Color(red: 0.44, green: 1, blue: 0.58),
                                    Color(red: 1, green: 0.78, blue: 0.28)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(9, proxy.size.width * gradeProgress))
                    HStack(spacing: 0) {
                        ForEach(0..<5, id: \.self) { index in
                            Rectangle()
                                .fill(index == 0 ? Color.clear : Color.black.opacity(0.36))
                                .frame(width: index == 0 ? 0 : 1)
                            Spacer(minLength: 0)
                        }
                    }
                    .clipShape(Capsule())
                }
            }
            .frame(width: 205, height: 10)
            .overlay(Capsule().stroke(Color.white.opacity(0.55), lineWidth: 1))

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(String(format: "%08d", snapshot.score))
                    .font(.system(size: 14, weight: .black, design: .monospaced))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.55), radius: 8, y: 4)
                Text(String(format: "%.1f%%", snapshot.accuracy))
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundColor(Color(red: 1, green: 0.86, blue: 0.32))
                    .monospacedDigit()
            }
        }
    }

    private var hpPanel: some View {
        HStack(alignment: .top, spacing: 9) {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(red: 0.45, green: 1, blue: 0.77))
                    Text("HP")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundColor(.white.opacity(0.76))
                    Text("\(hpValue)")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(Color(red: 0.49, green: 1, blue: 0.72))
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.20))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.36, green: 1, blue: 0.62),
                                        Color(red: 0.24, green: 0.85, blue: 1)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(7, proxy.size.width * hpProgress))
                    }
                }
                .frame(width: 118, height: 10)
                .overlay(Capsule().stroke(Color.white.opacity(0.50), lineWidth: 1))
            }
            .allowsHitTesting(false)
        }
    }

    private var comboPanel: some View {
        VStack(spacing: 0) {
            if snapshot.combo > 0 {
                Text("\(snapshot.combo)")
                    .font(.system(size: 62, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .monospacedDigit()
                    .minimumScaleFactor(0.72)
                    .shadow(color: Color(red: 0.35, green: 0.82, blue: 1).opacity(0.70), radius: 10)
                    .shadow(color: .black.opacity(0.55), radius: 16, y: 8)
                    .transition(.scale.combined(with: .opacity))
                Text("COMBO")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(.white.opacity(0.88))
                    .shadow(color: .black.opacity(0.55), radius: 8, y: 4)
            }
        }
        .frame(width: 118)
    }

    private var judgementPanel: some View {
        let judgement = snapshot.latestJudgement ?? .perfect
        let hasJudgement = snapshot.latestJudgement != nil
        let visibleTimingText = timingText ?? "FAST"
        
        return VStack(spacing: 4) {
            Text(judgementText(judgement))
                .font(.system(size: 30, weight: .black, design: .rounded))
                .foregroundColor(judgementColor(judgement))
                .shadow(color: judgementColor(judgement).opacity(0.52), radius: 10)
                .shadow(color: .black.opacity(0.55), radius: 12, y: 6)
                .scaleEffect(hasJudgement ? 1 : 0.98)
                .opacity(hasJudgement ? 1 : 0)
                .id(hasJudgement ? snapshot.judgementID : -1)

            Text(visibleTimingText)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundColor(timingColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.48))
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(timingColor.opacity(0.82), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                .shadow(color: timingColor.opacity(0.55), radius: 7)
                .scaleEffect(timingText == nil ? 0.98 : 1)
                .opacity(timingText == nil ? 0 : 1)
        }
        .frame(height: 62)
    }
    
    private func judgementText(_ judgement: JudgementType) -> String {
        switch judgement {
        case .perfect: return "PERFECT+"
        case .great: return "PERFECT"
        case .good, .okay: return "GREAT"
        case .miss: return "MISS"
        }
    }

    private func judgementColor(_ judgement: JudgementType) -> Color {
        switch judgement {
        case .perfect: return Color(red: 1, green: 0.82, blue: 0.28)
        case .great: return Color(red: 0.43, green: 1, blue: 0.60)
        case .good, .okay: return Color(red: 0.48, green: 0.76, blue: 1)
        case .miss: return Color.white.opacity(0.48)
        }
    }
}

private final class RhythmSessionOwner: ObservableObject {
    let session = MetalRhythmSession()
}

/// While a song is playing, edge swipes (home indicator, Notification and Control
/// Center) need a second swipe and the home indicator hides. Without this, iOS
/// holds back touches near the screen edges while it decides whether a swipe is
/// starting, which delays or drops taps on the lanes there.
private struct RhythmGameplaySystemGestures: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .defersSystemGestures(on: active ? .all : [])
            .persistentSystemOverlays(active ? .hidden : .automatic)
        #else
        content
        #endif
    }
}

private struct RhythmTopControls: View {
    // Not observed here: only RhythmPauseButton reads the HUD state.
    let session: MetalRhythmSession
    let onPause: () -> Void
    let onCalibration: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            RhythmIconControlButton(systemName: "slider.horizontal.3", action: onCalibration)
            RhythmPauseButton(session: session, onPause: onPause)
        }
        .padding(.top, 22)
        .padding(.trailing, 18)
    }
}

private struct RhythmPauseButton: View {
    @ObservedObject var session: MetalRhythmSession
    let onPause: () -> Void

    private var iconName: String {
        session.hudSnapshot.state == .paused ? "play.fill" : "pause.fill"
    }

    var body: some View {
        RhythmIconControlButton(systemName: iconName, action: onPause)
    }
}

private struct RhythmIconControlButton: View {
    let systemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .black))
                .foregroundColor(.black.opacity(0.70))
                .frame(width: 32, height: 32)
                .background(Color.white.opacity(0.90))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(0.32), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(systemName == "pause.fill" ? "Pause" : systemName == "play.fill" ? "Resume" : "Calibration"))
    }
}

private struct RhythmCalibrationView: View {
    @AppStorage("rhythm.inputOffsetSeconds") private var inputOffsetSeconds = 0.0
    @AppStorage("rhythm.visualOffsetSeconds") private var visualOffsetSeconds = 0.0
    @AppStorage("rhythm.compensateSystemOutputLatency") private var compensateSystemOutputLatency = true

    let onDone: () -> Void

    private var inputOffsetMs: Binding<Double> {
        Binding(
            get: { inputOffsetSeconds * 1000 },
            set: { inputOffsetSeconds = $0 / 1000 }
        )
    }

    private var visualOffsetMs: Binding<Double> {
        Binding(
            get: { visualOffsetSeconds * 1000 },
            set: { visualOffsetSeconds = $0 / 1000 }
        )
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 18) {
                calibrationSlider(
                    title: "Input",
                    value: inputOffsetMs,
                    range: -120...120
                )

                calibrationSlider(
                    title: "Visual",
                    value: visualOffsetMs,
                    range: -120...120
                )

                Toggle(isOn: $compensateSystemOutputLatency) {
                    Text("System Latency")
                        .font(.subheadline.weight(.semibold))
                }
                .toggleStyle(.switch)
                .padding(.horizontal, 2)

                Spacer(minLength: 0)

                HStack(spacing: 12) {
                    Button {
                        inputOffsetSeconds = 0
                        visualOffsetSeconds = 0
                        compensateSystemOutputLatency = true
                    } label: {
                        Label("Reset", systemImage: "arrow.counterclockwise")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.white.opacity(0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button(action: onDone) {
                        Text("Done")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.white)
                            .foregroundColor(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .background(Color(red: 0.06, green: 0.06, blue: 0.09))
            .foregroundColor(.white)
            .navigationTitle("Calibration")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }

    private func calibrationSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int(value.wrappedValue.rounded())) ms")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.72))
            }

            Slider(value: value, in: range, step: 1)
                .tint(Color(red: 0.36, green: 0.78, blue: 1))
        }
    }
}

private struct RhythmGameplayBackdrop: View {
    let imageURLString: String?
    let tintHex: String?

    private var imageURL: URL? {
        guard let imageURLString else { return nil }
        return URL(string: imageURLString)
    }

    private var tint: Color {
        Color.rhythmHex(tintHex) ?? Color(red: 0.18, green: 0.28, blue: 0.48)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [
                        tint.opacity(0.44),
                        Color(red: 0.03, green: 0.03, blue: 0.06)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if let imageURL {
                    CachedAsyncImage(url: imageURL) { phase in
                        switch phase {
                        case .success(let image):
                            coverArtBackground(image, in: proxy.size)
                        default:
                            LinearGradient(
                                colors: [
                                    tint.opacity(0.55),
                                    Color(red: 0.04, green: 0.04, blue: 0.08)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                    }
                }

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.08),
                        Color.black.opacity(0.18),
                        Color.black.opacity(0.44)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RadialGradient(
                    colors: [
                        Color.clear,
                        Color.black.opacity(0.44)
                    ],
                    center: .center,
                    startRadius: min(proxy.size.width, proxy.size.height) * 0.18,
                    endRadius: max(proxy.size.width, proxy.size.height) * 0.74
                )

                Rectangle()
                    .fill(tint.opacity(0.04))
            }
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private func coverArtBackground(_ image: Image, in size: CGSize) -> some View {
        let shortestSide = min(size.width, size.height)
        let coverSize = min(max(shortestSide * 0.82, 260), 520)

        ZStack {
            image
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
                .blur(radius: 7)
                .saturation(1.72)
                .contrast(1.18)
                .opacity(1)

            image
                .resizable()
                .scaledToFill()
                .frame(width: coverSize, height: coverSize)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: Color.black.opacity(0.42), radius: 34, y: 18)
                .saturation(1.36)
                .contrast(1.08)
                .opacity(0.68)
        }
    }
}

private extension Color {
    static func rhythmHex(_ hex: String?) -> Color? {
        guard var cleaned = hex?.trimmingCharacters(in: .whitespacesAndNewlines), !cleaned.isEmpty else {
            return nil
        }
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            return nil
        }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

// MARK: - Sekai-style results screen

struct RhythmResultsView: View {
    let summary: RhythmRunSummary
    let trackTitle: String
    let artistName: String
    let onReplay: () -> Void
    let onShowLeaderboard: () -> Void
    
    @State private var appeared = false
    
    private var score: Int {
        summary.score
    }
    
    private var isFullCombo: Bool {
        summary.miss == 0 && (summary.perfect + summary.great + summary.good) > 0
    }
    
    private var rank: String {
        switch summary.accuracy {
        case 95...: return "S"
        case 90..<95: return "A"
        case 80..<90: return "B"
        case 70..<80: return "C"
        default: return "D"
        }
    }
    
    private var rankGradient: LinearGradient {
        let colors: [Color]
        switch rank {
        case "S": colors = [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 1, green: 0.55, blue: 0.75), Color(red: 0.55, green: 0.80, blue: 1)]
        case "A": colors = [Color(red: 1, green: 0.45, blue: 0.65), Color(red: 1, green: 0.70, blue: 0.45)]
        case "B": colors = [Color(red: 0.45, green: 0.80, blue: 1), Color(red: 0.55, green: 0.95, blue: 0.80)]
        case "C": colors = [Color(red: 0.65, green: 0.75, blue: 0.95), Color(red: 0.50, green: 0.55, blue: 0.85)]
        default: colors = [Color(white: 0.65), Color(white: 0.45)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    
    var body: some View {
        GeometryReader { geometry in
            let isLandscape = geometry.size.width > geometry.size.height
            let isCompactLandscape = isLandscape && geometry.size.height < 500
            let cardMaxWidth = isCompactLandscape ? min(geometry.size.width - 48, 690) : min(geometry.size.width - 48, 430)
            let verticalPadding: CGFloat = isCompactLandscape ? 16 : 28
            let horizontalPadding: CGFloat = isCompactLandscape ? 20 : 24

            ZStack {
                Color.black.opacity(0.72).ignoresSafeArea()

                Group {
                    if isCompactLandscape {
                        compactLandscapeContent
                    } else {
                        stackedContent
                    }
                }
                .padding(.vertical, verticalPadding)
                .padding(.horizontal, horizontalPadding)
                .frame(maxWidth: cardMaxWidth)
                .frame(maxHeight: max(260, geometry.size.height - 24))
                .background(
                    RoundedRectangle(cornerRadius: 24)
                        .fill(Color(red: 0.07, green: 0.07, blue: 0.12).opacity(0.96))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24)
                                .stroke(Color.white.opacity(0.12), lineWidth: 1)
                        )
                )
                .padding(.horizontal, 24)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.65).delay(0.1)) {
                appeared = true
            }
        }
    }

    private var stackedContent: some View {
        VStack(spacing: 18) {
            header
            rankBadge(size: 120, fontSize: 72, ringWidth: 5)
            fullComboBadge
            statsRow(spacing: 28)
            judgementList(rowWidth: 220, verticalPadding: 12, horizontalPadding: 20)
            actionButtons(buttonWidth: 132, verticalPadding: 13)
        }
    }

    private var compactLandscapeContent: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(spacing: 8) {
                header
                rankBadge(size: 92, fontSize: 56, ringWidth: 4)
                fullComboBadge
            }
            .frame(width: 190)

            VStack(spacing: 12) {
                statsRow(spacing: 18)
                judgementList(rowWidth: 245, verticalPadding: 8, horizontalPadding: 16)
                actionButtons(buttonWidth: 118, verticalPadding: 10)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("RESULT")
                .font(.caption.weight(.heavy))
                .tracking(6)
                .foregroundColor(.white.opacity(0.55))
            Text(trackTitle)
                .font(.headline)
                .foregroundColor(.white)
                .lineLimit(1)
            Text(artistName)
                .font(.caption)
                .foregroundColor(.white.opacity(0.6))
                .lineLimit(1)
        }
    }

    private func rankBadge(size: CGFloat, fontSize: CGFloat, ringWidth: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(rankGradient, lineWidth: ringWidth)
                .frame(width: size, height: size)
                .opacity(0.55)
            Text(rank)
                .font(.system(size: fontSize, weight: .black, design: .rounded))
                .foregroundStyle(rankGradient)
                .shadow(color: .white.opacity(0.25), radius: 12)
        }
        .scaleEffect(appeared ? 1 : 1.6)
        .opacity(appeared ? 1 : 0)
    }

    @ViewBuilder
    private var fullComboBadge: some View {
        if isFullCombo {
            Text("FULL COMBO")
                .font(.subheadline.weight(.black))
                .tracking(3)
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 1, green: 0.5, blue: 0.7), Color(red: 0.5, green: 0.8, blue: 1)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .padding(.horizontal, 18)
                .padding(.vertical, 6)
                .background(
                    Capsule().stroke(
                        LinearGradient(
                            colors: [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 0.5, green: 0.8, blue: 1)],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        lineWidth: 1.5
                    )
                )
        }
    }

    private func statsRow(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            statColumn(label: "SCORE", value: "\(score)")
            statColumn(label: "ACCURACY", value: String(format: "%.2f%%", summary.accuracy))
            statColumn(label: "MAX COMBO", value: "\(summary.maxCombo)")
        }
    }

    private func judgementList(rowWidth: CGFloat, verticalPadding: CGFloat, horizontalPadding: CGFloat) -> some View {
        VStack(spacing: 8) {
            // Same names the in-game popups use (PortraitRhythmMetalHUD): perfect, great and good
            // hits show as PERFECT+, PERFECT and GREAT.
            judgementRow(label: "PERFECT+", count: summary.perfect, color: Color(red: 1, green: 0.85, blue: 0.35), width: rowWidth)
            judgementRow(label: "PERFECT", count: summary.great, color: Color(red: 0.4, green: 1, blue: 0.6), width: rowWidth)
            judgementRow(label: "GREAT", count: summary.good, color: Color(red: 0.45, green: 0.75, blue: 1), width: rowWidth)
            judgementRow(label: "MISS", count: summary.miss, color: Color(white: 0.6), width: rowWidth)
        }
        .padding(.vertical, verticalPadding)
        .padding(.horizontal, horizontalPadding)
        .background(Color.white.opacity(0.06))
        .cornerRadius(14)
    }

    private func actionButtons(buttonWidth: CGFloat, verticalPadding: CGFloat) -> some View {
        HStack(spacing: 14) {
            Button(action: onReplay) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                    Text("Replay")
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                .font(.headline)
                .foregroundColor(.white)
                .frame(width: buttonWidth)
                .padding(.vertical, verticalPadding)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.55, green: 0.40, blue: 0.95), Color(red: 0.35, green: 0.55, blue: 0.95)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
            }

            Button(action: onShowLeaderboard) {
                HStack(spacing: 8) {
                    Image(systemName: "trophy.fill")
                    Text("Ranking")
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                .font(.headline)
                .foregroundColor(.white)
                .frame(width: buttonWidth)
                .padding(.vertical, verticalPadding)
                .background(Color.white.opacity(0.12))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
            }
        }
    }
    
    private func statColumn(label: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .tracking(1.5)
                .foregroundColor(.white.opacity(0.5))
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundColor(.white)
        }
    }
    
    private func judgementRow(label: String, count: Int, color: Color, width: CGFloat = 220) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13, weight: .heavy))
                .tracking(2)
                .foregroundColor(color)
            Spacer()
            Text("\(count)")
                .font(.system(.body, design: .rounded).weight(.bold))
                .foregroundColor(.white)
        }
        .frame(width: width)
    }
}
