import SwiftUI

struct RhythmGameView: View {
    let drop: OpenedDrop
    // Chart already fetched by the presenting screen (selection view), so we
    // can skip a duplicate round of Supabase queries on appear.
    let preloadedChart: RhythmGameService.BeatChartResponse?
    
    @StateObject private var session = MetalRhythmSession()
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var chartData: RhythmGameService.BeatChartResponse?
    @State private var countdown: Int?
    @State private var isRunning = false
    @State private var isFinished = false
    @State private var completedRun: RhythmRunSummary?
    @State private var scoreSubmitted = false
    @State private var showLeaderboard = false
    @State private var showTutorial = false
    @State private var audioPrepared = false
    @State private var submissionErrorMessage: String?
    @State private var loadingMessage = "Loading beatmap..."
    @State private var loadingIconRaised = false
    
    @State private var showCoinReward = false
    @State private var coinsAwarded: Double = 0
    @State private var previousBalance: Double = 0
    @State private var newBalance: Double = 0
    
    init(drop: OpenedDrop, preloadedChart: RhythmGameService.BeatChartResponse? = nil, width: Int = 375, height: Int = 812) {
        self.drop = drop
        self.preloadedChart = preloadedChart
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
        .task {
            await loadChart()
        }
        .onDisappear {
            GameState.shared.setPlaying(false)
            session.stop()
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
                    onDismiss: {
                        showCoinReward = false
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
    }
    
    private var loadingView: some View {
        VStack(spacing: 20) {
            if let iconURL = Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png") {
                AsyncImage(url: iconURL) { image in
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
        ZStack {
            MetalRhythmGameView(session: session) { summary in
                handleRunCompleted(summary)
            }
            .ignoresSafeArea()
            
            RhythmGameplayHUD(session: session)
                .allowsHitTesting(false)
                .opacity(isFinished ? 0 : 1)
            
            if !isRunning && countdown == nil {
                VStack {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 8) {
                            if let chartData {
                                Text(chartData.trackTitle ?? drop.trackName)
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(chartData.artistName ?? drop.artistName)
                                    .font(.subheadline)
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                            }
                            
                        }
                        
                        Spacer()
                        
                        if chartData != nil {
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
            
            if isFinished, let completedRun {
                RhythmResultsView(
                    summary: completedRun,
                    trackTitle: chartData?.trackTitle ?? drop.trackName,
                    artistName: chartData?.artistName ?? drop.artistName,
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
    
    private func loadChart() async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
            audioPrepared = false
            isFinished = false
            isRunning = false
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
            let notes = makeNotes(from: chart)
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
                try await session.prepareAudio(url: previewURL)
            } catch {
                let freshPreviewURLString = try await RhythmGameService.shared.fetchDeezerPreviewUrl(trackId: chart.trackId)
                guard freshPreviewURLString != previewURLString,
                      let freshPreviewURL = URL(string: freshPreviewURLString) else {
                    throw error
                }
                try await session.prepareAudio(url: freshPreviewURL)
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
            let chart = try await RhythmGameService.shared.getBeatChart(dropId: drop.id)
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
        guard chartData != nil, audioPrepared else { return }
        guard UserDefaults.standard.bool(forKey: "rhythmGameTutorialDismissed") else { return }
        guard countdown == nil, !isRunning, !isFinished else { return }
        startCountdown()
    }
    
    private func startCountdown() {
        countdown = 3
        session.setCountdownText("3")
        isRunning = false
        
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            guard let current = countdown else {
                timer.invalidate()
                return
            }
            
            if current > 1 {
                withAnimation(.easeOut(duration: 0.3)) {
                    countdown = current - 1
                }
                session.setCountdownText("\(current - 1)")
            } else if current == 1 {
                withAnimation(.easeOut(duration: 0.3)) {
                    countdown = 0
                }
                session.setCountdownText("GO!")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    countdown = nil
                    session.setCountdownText(nil)
                    isRunning = true
                    isFinished = false
                    completedRun = nil
                    scoreSubmitted = false
                    submissionErrorMessage = nil
                    GameState.shared.setPlaying(true)
                    session.startScheduled()
                    timer.invalidate()
                }
            }
        }
    }
    
    private func handleRunCompleted(_ summary: RhythmRunSummary) {
        guard !isFinished else { return }
        isRunning = false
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
        session.restart()
        isFinished = false
        isRunning = false
        completedRun = nil
        countdown = nil
        scoreSubmitted = false
        submissionErrorMessage = nil
        showCoinReward = false
        GameState.shared.setPlaying(false)
        startCountdown()
    }
    
    private func submitScore() async {
        guard !scoreSubmitted else { return }
        guard let summary = completedRun else { return }
        
        scoreSubmitted = true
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
        
        var payload: [String: AnyCodable] = [
            "drop_id": AnyCodable(drop.id),
            "perfect": AnyCodable(summary.perfect),
            "great": AnyCodable(summary.great),
            "good": AnyCodable(summary.good),
            "miss": AnyCodable(summary.miss),
            "max_combo": AnyCodable(summary.maxCombo),
            "accuracy": AnyCodable(Double(summary.accuracy) / 100.0)
        ]
        
        if let durationMs = summary.durationMs {
            payload["duration_ms"] = AnyCodable(durationMs)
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
                dropId: drop.id,
                perfect: summary.perfect,
                great: summary.great,
                good: summary.good,
                miss: summary.miss,
                maxCombo: summary.maxCombo,
                accuracy: summary.accuracy,
                durationMs: summary.durationMs,
                replayData: replayEvents,
                attestationKeyId: keyId,
                attestationAssertion: assertion,
                signedBodyData: signedBodyData
            )
            
            if let balance = response.newBalance {
                await MainActor.run {
                    submissionErrorMessage = nil
                    coinsAwarded = response.coinsAwarded
                    newBalance = balance
                    previousBalance = balance - response.coinsAwarded
                    showCoinReward = true
                }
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

private struct RhythmGameplayHUD: View {
    @ObservedObject var session: MetalRhythmSession
    
    private var snapshot: RhythmSessionSnapshot {
        session.hudSnapshot
    }
    
    var body: some View {
        ZStack {
            VStack {
                HStack {
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("SCORE")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundColor(.white.opacity(0.55))
                        Text("\(snapshot.score)")
                            .font(.system(size: 22, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                            .monospacedDigit()
                        Text(String(format: "%.1f%%", snapshot.accuracy))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(Color(red: 1, green: 0.90, blue: 0.45).opacity(0.85))
                            .monospacedDigit()
                    }
                    .padding(.top, 22)
                    .padding(.trailing, 18)
                }
                Spacer()
            }
            
            if let countdownText = snapshot.countdownText {
                Text(countdownText)
                    .font(.system(size: countdownText == "GO!" ? 58 : 72, weight: .black, design: .rounded))
                    .foregroundColor(countdownText == "GO!" ? Color(red: 0.30, green: 1, blue: 0.45) : .white)
                    .monospacedDigit()
                    .shadow(color: .black.opacity(0.45), radius: 14, y: 8)
                    .transition(.scale.combined(with: .opacity))
                    .id(countdownText)
            }
            
            VStack(spacing: 6) {
                if snapshot.combo > 0 {
                    Text("COMBO")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundColor(.white.opacity(0.82))
                    Text("\(snapshot.combo)")
                        .font(.system(size: 46, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .monospacedDigit()
                        .shadow(color: .black.opacity(0.40), radius: 12, y: 8)
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer()
                    .frame(height: 18)
            }
            .offset(y: -58)
            
            VStack {
                Spacer()
                if let judgement = snapshot.latestJudgement {
                    Text(judgementText(judgement))
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundColor(judgementColor(judgement))
                        .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                        .transition(.scale.combined(with: .opacity))
                        .id(snapshot.judgementID)
                }
                Spacer()
                    .frame(height: 245)
            }
        }
        .animation(.spring(response: 0.24, dampingFraction: 0.72), value: snapshot.countdownText)
        .animation(.spring(response: 0.18, dampingFraction: 0.62), value: snapshot.combo)
        .animation(.spring(response: 0.20, dampingFraction: 0.65), value: snapshot.judgementID)
    }
    
    private func judgementText(_ judgement: JudgementType) -> String {
        switch judgement {
        case .perfect: return "PERFECT"
        case .great: return "GREAT"
        case .good, .okay: return "GOOD"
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
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
            
            VStack(spacing: 18) {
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
                
                ZStack {
                    Circle()
                        .stroke(rankGradient, lineWidth: 5)
                        .frame(width: 120, height: 120)
                        .opacity(0.55)
                    Text(rank)
                        .font(.system(size: 72, weight: .black, design: .rounded))
                        .foregroundStyle(rankGradient)
                        .shadow(color: .white.opacity(0.25), radius: 12)
                }
                .scaleEffect(appeared ? 1 : 1.6)
                .opacity(appeared ? 1 : 0)
                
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
                
                HStack(spacing: 28) {
                    statColumn(label: "SCORE", value: "\(score)")
                    statColumn(label: "ACCURACY", value: String(format: "%.2f%%", summary.accuracy))
                    statColumn(label: "MAX COMBO", value: "\(summary.maxCombo)")
                }
                
                VStack(spacing: 8) {
                    judgementRow(label: "PERFECT", count: summary.perfect, color: Color(red: 1, green: 0.85, blue: 0.35))
                    judgementRow(label: "GREAT", count: summary.great, color: Color(red: 0.4, green: 1, blue: 0.6))
                    judgementRow(label: "GOOD", count: summary.good, color: Color(red: 0.45, green: 0.75, blue: 1))
                    judgementRow(label: "MISS", count: summary.miss, color: Color(white: 0.6))
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 20)
                .background(Color.white.opacity(0.06))
                .cornerRadius(14)
                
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
                        .frame(width: 132)
                        .padding(.vertical, 13)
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
                        .frame(width: 132)
                        .padding(.vertical, 13)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                    }
                }
            }
            .padding(.vertical, 28)
            .padding(.horizontal, 24)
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
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.65).delay(0.1)) {
                appeared = true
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
    
    private func judgementRow(label: String, count: Int, color: Color) -> some View {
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
        .frame(width: 220)
    }
}
