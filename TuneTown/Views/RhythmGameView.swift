import SwiftUI
import AVFoundation
import AVKit

struct RhythmGameView: View {
    let drop: OpenedDrop
    @StateObject private var engine: RhythmGameEngine
    @State private var accuracy: Float = 0.0
    @State private var isFinished: Bool = false
    @State private var recentEvents: [JudgementEvent] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var chartData: RhythmGameService.BeatChartResponse?
    @State private var countdown: Int? = nil
    @State private var gameStarted: Bool = false
    @State private var showLeaderboard = false
    @State private var gameStartTime: Date?
    @State private var scoreSubmitted = false
    
    // Coin reward popup
    @State private var showCoinReward = false
    @State private var coinsAwarded: Double = 0.0
    @State private var previousBalance: Double = 0.0
    @State private var newBalance: Double = 0.0
    
    // Tutorial popup
    @State private var showTutorial = false
    
    // Audio playback
    @State private var audioPlayer: AVPlayer?
    @State private var audioTimeObserver: Any?
    
    // Track judgement counts for score submission
    @State private var perfectCount = 0
    @State private var greatCount = 0
    @State private var goodCount = 0
    @State private var missCount = 0
    @State private var maxCombo = 0
    
    // SECURITY FIX 2: Store all judgement events for replay data verification
    @State private var allJudgementEvents: [JudgementEvent] = []
    
    // Track active judgement flashes
    struct JudgementFlash: Identifiable {
        let id = UUID()
        let type: JudgementType
        let coverage: Float
        let timestamp: Date
    }
    @State private var activeFlashes: [JudgementFlash] = []
    
    init(drop: OpenedDrop, width: Int = 375, height: Int = 812) {
        print("🎮 [RhythmGameView] init() called for drop: \(drop.trackName) (ID: \(drop.id))")
        self.drop = drop
        _engine = StateObject(wrappedValue: RhythmGameEngine(width: width, height: height))
        print("🎮 [RhythmGameView] Engine created in init")
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if isLoading {
                VStack(spacing: 20) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    Text("Loading beat chart...")
                        .foregroundColor(.white)
                }
                .onAppear {
                    print("🎮 [RhythmGameView] Showing loading state")
                }
            } else if let error = errorMessage {
                VStack(spacing: 20) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 50))
                        .foregroundColor(.red)
                    Text("Error loading chart")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(error)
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
            } else {
                ZStack {
                    // OpenGL ES rendering view
                    OpenGLESView(
                        engine: engine,
                        shouldUpdateEngine: gameStarted,
                        onEventsReceived: { events in
                            // Only process events if game has started
                            guard gameStarted else { return }
                            
                            // Update on main thread to ensure SwiftUI updates
                            DispatchQueue.main.async {
                                recentEvents = events
                                // Create flashes for new events and track counts
                                for event in events {
                                    print("🎮 [RhythmGameView] Judgement: \(event.type), Lane: \(event.lane), Coverage: \(event.coverage)")
                                    
                                    // SECURITY FIX 2: Store all events for replay data
                                    allJudgementEvents.append(event)
                                    
                                    // Track judgement counts and combo
                                    var currentCombo = 0
                                    switch event.type {
                                    case .perfect:
                                        perfectCount += 1
                                        currentCombo += 1
                                    case .great:
                                        greatCount += 1
                                        currentCombo += 1
                                    case .good:
                                        goodCount += 1
                                        currentCombo += 1
                                    case .okay:
                                        goodCount += 1 // Count "okay" as "good" for submission
                                        currentCombo += 1
                                    case .miss:
                                        missCount += 1
                                        currentCombo = 0 // Reset combo on miss
                                    }
                                    
                                    // Update max combo
                                    maxCombo = max(maxCombo, currentCombo)
                                    
                                    let flash = JudgementFlash(type: event.type, coverage: event.coverage, timestamp: Date())
                                    activeFlashes.append(flash)
                                    print("🎮 [RhythmGameView] Added flash, total active: \(activeFlashes.count)")
                                    
                                    // Remove flash after animation duration
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                        activeFlashes.removeAll { $0.id == flash.id }
                                        print("🎮 [RhythmGameView] Removed flash, remaining: \(activeFlashes.count)")
                                    }
                                }
                                
                                // Calculate max combo from all events
                                var currentCombo = 0
                                var trackedMaxCombo = 0
                                for event in recentEvents {
                                    if event.type == .miss {
                                        currentCombo = 0
                                    } else {
                                        currentCombo += 1
                                        trackedMaxCombo = max(trackedMaxCombo, currentCombo)
                                    }
                                }
                                maxCombo = max(maxCombo, trackedMaxCombo)
                            }
                        },
                        onAccuracyUpdate: { newAccuracy in
                            guard gameStarted else { return }
                            accuracy = newAccuracy
                        },
                        onFinished: { finished in
                            guard gameStarted else { return }
                            if finished && !isFinished {
                                // Game just finished - submit score
                                isFinished = finished
                                // Stop tracking game state
                                GameState.shared.setPlaying(false)
                                Task {
                                    await submitScore()
                                }
                            } else {
                                isFinished = finished
                            }
                        }
                    )
                    .edgesIgnoringSafeArea(.all)
                    .onAppear {
                        print("🎮 [RhythmGameView] OpenGLESView appeared - game should be visible")
                    }
                    
                    // Countdown overlay
                    if let countdownValue = countdown {
                        ZStack {
                            Color.black.opacity(0.5)
                                .ignoresSafeArea()
                            
                            VStack(spacing: 20) {
                                if countdownValue > 0 {
                                    Text("\(countdownValue)")
                                        .font(.system(size: 80, weight: .bold))
                                        .foregroundColor(.white)
                                        .shadow(color: .white.opacity(0.5), radius: 20)
                                } else {
                                    Text("GO!")
                                        .font(.system(size: 80, weight: .bold))
                                        .foregroundColor(.green)
                                        .shadow(color: .green.opacity(0.5), radius: 20)
                                }
                            }
                        }
                        .transition(.opacity)
                    }
                }
                
                // UI Overlay
                VStack {
                    HStack {
                        VStack(alignment: .leading, spacing: 8) {
                            // Track Info
                            if let chart = chartData {
                                Text(chart.trackTitle ?? drop.trackName)
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                
                                Text(chart.artistName ?? drop.artistName)
                                    .font(.subheadline)
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                            }
                            
                            Text("Accuracy: \(String(format: "%.2f", accuracy))%")
                                .font(.headline)
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.6))
                                .cornerRadius(8)
                            
                            if isFinished {
                                VStack(spacing: 12) {
                                    Text("Game Finished!")
                                        .font(.title2)
                                        .foregroundColor(.white)
                                        .padding()
                                        .background(Color.green.opacity(0.7))
                                        .cornerRadius(8)
                                    
                                    Button(action: {
                                        replayGame()
                                    }) {
                                        HStack {
                                            Image(systemName: "arrow.clockwise")
                                            Text("Replay")
                                        }
                                        .font(.headline)
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 12)
                                        .background(Color.blue)
                                        .cornerRadius(10)
                                    }
                                }
                            }
                        }
                        Spacer()
                        
                        // Leaderboard button
                        if let chart = chartData {
                            Button(action: {
                                showLeaderboard = true
                            }) {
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
                
                // Center judgement flashes - show only the most recent one
                if let latestFlash = activeFlashes.last {
                    JudgementFlashView(flash: latestFlash)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false) // Don't block touches
                        .id(latestFlash.id) // Force view recreation for each new flash
                }
            }
        }
            .onAppear {
                print("🎮 [RhythmGameView] onAppear called for drop: \(drop.trackName) (ID: \(drop.id))")
                print("🎮 [RhythmGameView] Current state - isLoading: \(isLoading), errorMessage: \(errorMessage ?? "nil")")
                Task {
                    print("🎮 [RhythmGameView] Starting loadChart task...")
                    await loadChart()
                }
            }
            .onDisappear {
                print("🎮 [RhythmGameView] onDisappear called - cleaning up audio")
                stopAudio()
            }
            .overlay(
                // Tutorial popup
                Group {
                    if showTutorial {
                        RhythmGameTutorialView(onDismiss: {
                            showTutorial = false
                            UserDefaults.standard.set(true, forKey: "rhythmGameTutorialDismissed")
                            // Start countdown after tutorial is dismissed
                            if chartData != nil {
                                print("🎮 [RhythmGameView] Tutorial dismissed, starting countdown...")
                                startCountdown()
                            }
                        })
                        .transition(.scale.combined(with: .opacity))
                        .zIndex(1001)
                    }
                }
            )
            .overlay(
                // Coin reward popup
                Group {
                    if showCoinReward {
                        CoinRewardPopupView(
                            coinsAwarded: coinsAwarded,
                            previousBalance: previousBalance,
                            newBalance: newBalance,
                            onDismiss: {
                                showCoinReward = false
                            }
                        )
                        .transition(.scale.combined(with: .opacity))
                        .zIndex(1000)
                    }
                }
            )
        .task {
            print("🎮 [RhythmGameView] .task modifier called - this ensures the view is fully initialized")
        }
        .sheet(isPresented: $showLeaderboard) {
            if let chart = chartData {
                NavigationView {
                    RhythmGameLeaderboardView(
                        trackId: chart.trackId,
                        trackTitle: chart.trackTitle,
                        artistName: chart.artistName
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
    }
    
    private func loadChart() async {
        print("🎮 [RhythmGameView] loadChart() called for drop ID: \(drop.id)")
        print("🎮 [RhythmGameView] Drop details - trackName: \(drop.trackName), spotifyTrackId: \(drop.spotifyTrackId ?? "nil")")
        isLoading = true
        errorMessage = nil
        
        do {
            print("🎮 [RhythmGameView] Calling RhythmGameService.getBeatChart(dropId: \(drop.id))...")
            let chart = try await RhythmGameService.shared.getBeatChart(dropId: drop.id)
            print("🎮 [RhythmGameView] ✅ Chart fetched successfully! Beats: \(chart.beats.times.count), Notes: \(chart.notes?.count ?? 0), tempo: \(chart.beats.tempo ?? 0)")
            
            await MainActor.run {
                print("🎮 [RhythmGameView] Updating UI on main thread...")
                chartData = chart
                setupChart(chart: chart)
                isLoading = false
                
                // Show tutorial if not dismissed before (after chart loads)
                let tutorialDismissed = UserDefaults.standard.bool(forKey: "rhythmGameTutorialDismissed")
                if !tutorialDismissed {
                    showTutorial = true
                }
                
                print("🎮 [RhythmGameView] ✅ Chart setup complete, isLoading set to false, game should be running")
            }
        } catch {
            print("❌ [RhythmGameView] Error loading chart: \(error)")
            print("❌ [RhythmGameView] Error details: \(error.localizedDescription)")
            if let nsError = error as NSError? {
                print("❌ [RhythmGameView] Error domain: \(nsError.domain), code: \(nsError.code), userInfo: \(nsError.userInfo)")
            }
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
                print("🎮 [RhythmGameView] Error state set, isLoading: false, errorMessage: \(errorMessage ?? "nil")")
            }
        }
    }
    
    private func setupChart(chart: RhythmGameService.BeatChartResponse) {
        print("🎮 [RhythmGameView] setupChart() called")
        print("🎮 [RhythmGameView] Chart data - beats: \(chart.beats.times.count), notes: \(chart.notes?.count ?? 0), tempo: \(chart.beats.tempo ?? 0)")
        
        // Convert beat chart to game notes
        var notes: [ChartNote] = []
        
        // If we have notes from the chart, use those
        if let chartNotes = chart.notes {
            print("🎮 [RhythmGameView] Using chart notes (\(chartNotes.count) notes)")
            for note in chartNotes {
                let noteType: NoteType
                switch note.type.lowercased() {
                case "hold":
                    noteType = .hold
                case "swipe":
                    noteType = .swipe
                default:
                    noteType = .tap
                }
                
                let swipeDir: SwipeDirection
                if let dir = note.dir {
                    switch dir.lowercased() {
                    case "up": swipeDir = .up
                    case "down": swipeDir = .down
                    case "left": swipeDir = .left
                    case "right": swipeDir = .right
                    default: swipeDir = .none
                    }
                } else {
                    swipeDir = .none
                }
                
                notes.append(ChartNote(
                    timeSeconds: note.time,
                    lane: note.lane,
                    type: noteType,
                    durationSeconds: note.duration,
                    swipeDirection: swipeDir
                ))
            }
        } else {
            // Fallback: create tap notes from beat times
            print("🎮 [RhythmGameView] No chart notes, creating from beat times (\(chart.beats.times.count) beats)")
            for beatTime in chart.beats.times {
                // Distribute beats across lanes (0, 1, 2)
                let lane = Int(beatTime * 3) % 3
                notes.append(ChartNote(
                    timeSeconds: beatTime,
                    lane: lane,
                    type: .tap,
                    durationSeconds: 0.0,
                    swipeDirection: .none
                ))
            }
        }
        
        print("🎮 [RhythmGameView] Created \(notes.count) game notes")
        print("🎮 [RhythmGameView] Setting chart with \(notes.count) notes")
        engine.setChart(notes: notes)
        print("🎮 [RhythmGameView] Chart set on engine")
        
        // Set travel time based on tempo if available
        let travelTime: Float = chart.beats.tempo.map { Float(60.0 / $0 * 2.0) } ?? 2.2
        print("🎮 [RhythmGameView] Setting options with travelTimeSeconds=\(travelTime)")
        engine.setOptions(travelTimeSeconds: travelTime)
        print("🎮 [RhythmGameView] Options set on engine")
        
        // Fetch preview URL from Deezer API independently
        Task {
            await loadPreviewUrl(trackId: chart.trackId)
        }
        
        // Start countdown only if tutorial is not showing
        let tutorialDismissed = UserDefaults.standard.bool(forKey: "rhythmGameTutorialDismissed")
        if tutorialDismissed {
            print("🎮 [RhythmGameView] Starting countdown...")
            startCountdown()
        } else {
            print("🎮 [RhythmGameView] Waiting for tutorial to be dismissed before starting countdown...")
        }
    }
    
    private func setupAudio(url: URL) {
        print("🎵 [RhythmGameView] Setting up audio playback from URL: \(url)")
        
        // Clean up previous player if any
        if let observer = audioTimeObserver {
            audioPlayer?.removeTimeObserver(observer)
            audioTimeObserver = nil
        }
        audioPlayer?.pause()
        audioPlayer = nil
        
        // Create new player
        let player = AVPlayer(url: url)
        player.volume = 1.0
        
        // Configure audio session for playback
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("❌ [RhythmGameView] Failed to configure audio session: \(error)")
        }
        
        audioPlayer = player
        print("✅ [RhythmGameView] Audio player created")
    }
    
    private func startAudio() {
        guard let player = audioPlayer else {
            print("⚠️ [RhythmGameView] Cannot start audio - player is nil")
            return
        }
        print("🎵 [RhythmGameView] Starting audio playback")
        player.seek(to: .zero) // Reset to beginning
        player.play()
    }
    
    private func stopAudio() {
        audioPlayer?.pause()
        if let observer = audioTimeObserver {
            audioPlayer?.removeTimeObserver(observer)
            audioTimeObserver = nil
        }
    }
    
    private func replayGame() {
        print("🔄 [RhythmGameView] Replaying game...")
        
        // Reset all game state
        isFinished = false
        gameStarted = false
        // Stop tracking game state
        GameState.shared.setPlaying(false)
        countdown = nil
        accuracy = 0.0
        perfectCount = 0
        greatCount = 0
        goodCount = 0
        missCount = 0
        maxCombo = 0
        activeFlashes = []
        scoreSubmitted = false
        gameStartTime = nil
        showCoinReward = false
        allJudgementEvents = [] // SECURITY FIX 2: Clear replay data on replay
        
        // Stop and reset audio
        audioPlayer?.pause()
        audioPlayer?.seek(to: .zero)
        
        // Restart the engine
        engine.restart()
        
        // Start countdown again
        startCountdown()
        
        print("✅ [RhythmGameView] Game reset, countdown starting...")
    }
    
    private func loadPreviewUrl(trackId: String) async {
        print("🎵 [RhythmGameView] Loading preview URL from Deezer for trackId: \(trackId)")
        do {
            let previewUrl = try await RhythmGameService.shared.fetchDeezerPreviewUrl(trackId: trackId)
            await MainActor.run {
                if let url = URL(string: previewUrl) {
                    print("✅ [RhythmGameView] Preview URL loaded, setting up audio: \(previewUrl)")
                    setupAudio(url: url)
                } else {
                    print("❌ [RhythmGameView] Invalid preview URL format: \(previewUrl)")
                }
            }
        } catch {
            print("❌ [RhythmGameView] Failed to load preview URL from Deezer: \(error)")
            // Don't show error to user - game can still be played without audio
        }
    }
    
    private func startCountdown() {
        countdown = 3
        gameStarted = false
        
        // Countdown: 3, 2, 1, GO!
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            if let current = countdown {
                if current > 1 {
                    withAnimation(.easeOut(duration: 0.3)) {
                        countdown = current - 1
                    }
                } else if current == 1 {
                    // Show "GO!" for 0.5 seconds
                    withAnimation(.easeOut(duration: 0.3)) {
                        countdown = 0
                    }
                    
                    // Start the game after "GO!" is shown
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        print("🎮 [RhythmGameView] Countdown complete - starting game!")
                        countdown = nil
                        gameStarted = true
                        gameStartTime = Date()
                        // Track game state for push notification suppression
                        GameState.shared.setPlaying(true)
                        // Reset counts
                        perfectCount = 0
                        greatCount = 0
                        goodCount = 0
                        missCount = 0
                        maxCombo = 0
                        allJudgementEvents = [] // SECURITY FIX 2: Clear replay data on game start
                        engine.start()
                        startAudio() // Start audio playback when game starts
                        print("✅ [RhythmGameView] Engine started - game is now running")
                        timer.invalidate()
                    }
                } else if current == 0 {
                    // This case handles the "GO!" display - timer will be invalidated in the async block above
                    // Do nothing here, just wait for the async block to execute
                }
            } else {
                timer.invalidate()
            }
        }
    }
    
    private func submitScore() async {
        guard !scoreSubmitted else {
            print("⚠️ [RhythmGameView] Score already submitted, skipping")
            return
        }
        
        guard let chart = chartData else {
            print("❌ [RhythmGameView] Cannot submit score - no chart data")
            return
        }
        
        scoreSubmitted = true
        
        // SECURITY FIX: Ensure all events (including final misses) are collected before submission
        // Give the engine a moment to process any final misses that occurred at game end
        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 second delay
        
        // Force a final poll of any remaining events from the engine
        // This ensures misses that were processed in the last frame are captured
        let bridgeEvents = engine.bridge.pollEvents()
        if !bridgeEvents.isEmpty {
            let finalEvents = bridgeEvents.map { bridgeEvent in
                JudgementEvent(
                    type: JudgementType(rawValue: bridgeEvent.type.rawValue) ?? .miss,
                    lane: bridgeEvent.lane,
                    noteTimeSeconds: bridgeEvent.noteTimeSeconds,
                    inputTimeSeconds: bridgeEvent.inputTimeSeconds,
                    deltaSeconds: bridgeEvent.deltaSeconds,
                    coverage: bridgeEvent.coverage,
                    detectedDirection: SwipeDirection(rawValue: bridgeEvent.detectedDirection.rawValue) ?? .none
                )
            }
            
            // Add any final events that weren't already captured (avoid duplicates)
            for event in finalEvents {
                // Check if we already have this event (same note time and lane)
                let isDuplicate = allJudgementEvents.contains { existingEvent in
                    abs(existingEvent.noteTimeSeconds - event.noteTimeSeconds) < 0.001 &&
                    existingEvent.lane == event.lane
                }
                
                if !isDuplicate {
                    allJudgementEvents.append(event)
                    print("🎮 [RhythmGameView] Added final event: \(event.type) at \(event.noteTimeSeconds)s, lane \(event.lane)")
                    
                    // Update counts if needed
                    switch event.type {
                    case .perfect:
                        perfectCount += 1
                    case .great:
                        greatCount += 1
                    case .good, .okay:
                        goodCount += 1
                    case .miss:
                        missCount += 1
                    }
                }
            }
        }
        
        // Calculate duration
        let durationMs: Int?
        if let startTime = gameStartTime {
            let duration = Date().timeIntervalSince(startTime)
            durationMs = Int(duration * 1000)
        } else {
            durationMs = nil
        }
        
        print("🏆 [RhythmGameView] Submitting score - perfect: \(perfectCount), great: \(greatCount), good: \(goodCount), miss: \(missCount), maxCombo: \(maxCombo), duration: \(durationMs ?? 0)ms")
        print("🏆 [RhythmGameView] Total replay events collected: \(allJudgementEvents.count)")
        
        // SECURITY FIX 2: Convert judgement events to replay data format
        let replayEvents = allJudgementEvents.map { event -> RhythmGameService.ReplayEvent in
            let judgement: String
            switch event.type {
            case .perfect:
                judgement = "perfect"
            case .great:
                judgement = "great"
            case .good, .okay:
                judgement = "good"
            case .miss:
                judgement = "miss"
            }
            return RhythmGameService.ReplayEvent(
                noteTime: event.noteTimeSeconds,
                inputTime: event.inputTimeSeconds,
                judgement: judgement,
                lane: event.lane
            )
        }
        
        // Build payload dictionary for App Attestation signing
        var payload: [String: AnyCodable] = [
            "drop_id": AnyCodable(drop.id),
            "perfect": AnyCodable(perfectCount),
            "great": AnyCodable(greatCount),
            "good": AnyCodable(goodCount),
            "miss": AnyCodable(missCount),
            "max_combo": AnyCodable(maxCombo),
            "accuracy": AnyCodable(Double(accuracy) / 100.0) // DEPRECATED: Server calculates its own
        ]
        
        if let duration = durationMs {
            payload["duration_ms"] = AnyCodable(duration)
        }
        
        if !replayEvents.isEmpty {
            let replayDataArray: [[String: AnyCodable]] = replayEvents.map { event in
                [
                    "note_time": AnyCodable(event.noteTime),
                    "input_time": AnyCodable(event.inputTime),
                    "judgement": AnyCodable(event.judgement),
                    "lane": AnyCodable(event.lane)
                ]
            }
            payload["replay_data"] = AnyCodable(replayDataArray)
        }
        
        do {
            // APP ATTESTATION: Sign the payload before submission
            print("🔐 [RhythmGameView] Signing run data for App Attestation...")
            let (keyId, assertion, signedBodyData) = try await AttestationService.shared.signRequest(body: payload)
            
            // Submit with attestation
            let response = try await RhythmGameService.shared.submitRun(
                dropId: drop.id,
                perfect: perfectCount,
                great: greatCount,
                good: goodCount,
                miss: missCount,
                maxCombo: maxCombo,
                accuracy: accuracy, // Server will ignore this and calculate its own, but keeping for backwards compatibility
                durationMs: durationMs,
                replayData: replayEvents,
                attestationKeyId: keyId,
                attestationAssertion: assertion,
                signedBodyData: signedBodyData
            )
            
            print("✅ [RhythmGameView] Score submitted successfully! Coins awarded: \(response.coinsAwarded), Score: \(response.score), New balance: \(response.newBalance ?? 0)")
            
            // Show coin reward popup
            if let balance = response.newBalance {
                await MainActor.run {
                    coinsAwarded = response.coinsAwarded
                    newBalance = balance
                    previousBalance = balance - response.coinsAwarded
                    showCoinReward = true
                }
            }
        } catch {
            print("❌ [RhythmGameView] Error submitting score: \(error)")
            // Self-healing removed - user will need to restart app or manually retry
            await MainActor.run {
                scoreSubmitted = false // Allow user to retry manually
            }
        }
    }
    
    private func judgementText(_ type: JudgementType) -> String {
        switch type {
        case .perfect: return "PERFECT"
        case .great: return "GREAT"
        case .good: return "GOOD"
        case .okay: return "OKAY"
        case .miss: return "MISS"
        }
    }
    
    private func judgementColor(_ type: JudgementType) -> Color {
        switch type {
        case .perfect: return .yellow
        case .great: return .green
        case .good: return .blue
        case .okay: return .orange
        case .miss: return .red
        }
    }
}

// Separate view for judgement flash animation
struct JudgementFlashView: View {
    let flash: RhythmGameView.JudgementFlash
    @State private var opacity: Double = 0.0
    @State private var scale: CGFloat = 1.2
    
    var body: some View {
        VStack(spacing: 4) {
            Text(judgementText(flash.type))
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(judgementColor(flash.type))
            Text("\(Int(flash.coverage * 100))%")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.9))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .shadow(color: judgementColor(flash.type).opacity(0.8), radius: 10)
        .opacity(opacity)
        .scaleEffect(scale)
        .onAppear {
            print("🎮 [JudgementFlashView] Flash appeared for \(judgementText(flash.type))")
            // Reset state and animate in
            opacity = 0.0
            scale = 1.2
            
            // Fade in quickly
            withAnimation(.easeOut(duration: 0.15)) {
                opacity = 1.0
                scale = 1.0
            }
            
            // Start fading out after 0.3 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(.easeOut(duration: 0.7)) {
                    opacity = 0.0
                    scale = 0.8
                }
            }
        }
    }
    
    private func judgementText(_ type: JudgementType) -> String {
        switch type {
        case .perfect: return "PERFECT"
        case .great: return "GREAT"
        case .good: return "GOOD"
        case .okay: return "OKAY"
        case .miss: return "MISS"
        }
    }
    
    private func judgementColor(_ type: JudgementType) -> Color {
        switch type {
        case .perfect: return .yellow
        case .great: return .green
        case .good: return .blue
        case .okay: return .orange
        case .miss: return .red
        }
    }
}

