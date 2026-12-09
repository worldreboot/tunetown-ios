import AVFoundation
import Metal
import MetalKit
import os
import QuartzCore
import SwiftUI
import UIKit

struct RhythmSessionSnapshot: Equatable {
    let score: Int
    let combo: Int
    let maxCombo: Int
    let accuracy: Float
    let perfect: Int
    let great: Int
    let good: Int
    let miss: Int
    let state: RhythmSessionState
    let countdownText: String?
    let latestJudgement: JudgementType?
    let latestDeltaSeconds: Double?
    let judgementID: Int
}

private extension RhythmSessionSnapshot {
    func requiresImmediateHUDPublish(comparedTo previous: RhythmSessionSnapshot) -> Bool {
        state != previous.state ||
        countdownText != previous.countdownText ||
        combo != previous.combo ||
        latestJudgement != previous.latestJudgement ||
        latestDeltaSeconds != previous.latestDeltaSeconds ||
        judgementID != previous.judgementID
    }
}

enum RhythmSessionState: Equatable {
    case idle
    case prepared
    case countdown
    case running
    case paused
    case finished
    case failed(String)
}

struct RhythmRunSummary {
    let score: Int
    let perfect: Int
    let great: Int
    let good: Int
    let miss: Int
    let maxCombo: Int
    let accuracy: Float
    let durationMs: Int?
    let events: [JudgementEvent]
}

private struct RhythmChart {
    let notes: [ChartNote]
    let endTimes: [Double]
    let lanes: [[Int]]
    let durationSeconds: Double

    init(notes rawNotes: [ChartNote]) throws {
        let invalidLane = rawNotes.first { !(0...3).contains($0.lane) }
        if let invalidLane {
            throw NSError(
                domain: "RhythmChart",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Beat chart contains invalid lane \(invalidLane.lane)."]
            )
        }

        var sorted = rawNotes.sorted {
            if abs($0.timeSeconds - $1.timeSeconds) > 0.0005 {
                return $0.timeSeconds < $1.timeSeconds
            }
            return $0.lane < $1.lane
        }

        for index in sorted.indices {
            if sorted[index].type == .swipe {
                sorted[index] = ChartNote(
                    timeSeconds: sorted[index].timeSeconds,
                    lane: sorted[index].lane,
                    type: .tap,
                    durationSeconds: 0,
                    swipeDirection: .none
                )
            } else if sorted[index].type == .hold && sorted[index].durationSeconds <= 0.01 {
                sorted[index] = ChartNote(
                    timeSeconds: sorted[index].timeSeconds,
                    lane: sorted[index].lane,
                    type: .tap,
                    durationSeconds: 0,
                    swipeDirection: sorted[index].swipeDirection
                )
            }
        }

        var laneIndexes = Array(repeating: [Int](), count: 4)
        for (index, note) in sorted.enumerated() {
            laneIndexes[note.lane].append(index)
        }

        let computedEndTimes = sorted.map { $0.timeSeconds + max(0, $0.durationSeconds) }

        self.notes = sorted
        self.endTimes = computedEndTimes
        self.lanes = laneIndexes
        self.durationSeconds = computedEndTimes.max() ?? 0
    }
}

private enum RhythmRules {
    static let perfectWindow = 0.050
    static let greatWindow = 0.100
    static let goodWindow = 0.150
    static let missWindow = 0.200
    /// Extra time before a note times out. Taps are judged by their own
    /// timestamp, but UIKit can deliver one a frame or two late (a main-thread
    /// hitch); without this the note was already marked missed when a tap that
    /// was inside the window arrived. Judgment windows are unchanged.
    static let timeoutGrace = 0.050
    static let travelTime = 2.2
    static let countdownPreviewSeconds = 3.0
    static let comboBonusDivisor = 25.0
    static let hudPublishInterval = 0.10

    static func judgement(delta: Double) -> JudgementType {
        let absDelta = abs(delta)
        if absDelta <= perfectWindow { return .perfect }
        if absDelta <= greatWindow { return .great }
        if absDelta <= goodWindow { return .good }
        return .miss
    }

    static func points(_ judgement: JudgementType) -> Int {
        switch judgement {
        case .perfect: return 300
        case .great: return 200
        case .good, .okay: return 100
        case .miss: return 0
        }
    }

    static func score(_ judgement: JudgementType, comboBeforeHit: Int) -> Int {
        let basePoints = points(judgement)
        guard basePoints > 0 else { return 0 }
        return Int(Double(basePoints) * (1 + Double(comboBeforeHit) / comboBonusDivisor))
    }

    static func accuracy(_ judgement: JudgementType) -> Float {
        switch judgement {
        case .perfect: return 1
        case .great: return 0.8
        case .good, .okay: return 0.5
        case .miss: return 0
        }
    }
}

#if DEBUG
private enum RhythmDebugLogging {
    static let framePrintsEnabled = ProcessInfo.processInfo.environment["RHYTHM_FRAME_PRINTS"] == "1"
}
#endif

enum RhythmHostClock {
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    static func now() -> UInt64 {
        mach_absolute_time()
    }

    static func seconds(from: UInt64, to: UInt64) -> Double {
        guard to >= from else {
            return -seconds(from: to, to: from)
        }
        let nanos = Double(to - from) * Double(timebase.numer) / Double(timebase.denom)
        return nanos / 1_000_000_000
    }

    static func ticks(forSeconds seconds: Double) -> UInt64 {
        let nanos = max(0, seconds) * 1_000_000_000
        return UInt64(nanos * Double(timebase.denom) / Double(timebase.numer))
    }

    /// Converts a CACurrentMediaTime()-based timestamp (e.g. CADisplayLink.targetTimestamp) to host ticks.
    static func hostTime(forMediaTime mediaTime: CFTimeInterval) -> UInt64 {
        let now = now()
        let delta = mediaTime - CACurrentMediaTime()
        if delta >= 0 {
            return now + ticks(forSeconds: delta)
        }
        return now - min(now, ticks(forSeconds: -delta))
    }
}

/// Advances the visual song time by exactly the time between frames and eases it toward the
/// audio clock, instead of jumping to each audio-derived value. The audio position only updates
/// once per audio buffer, so following it directly makes note scrolling micro-stutter.
struct RhythmVisualClock {
    /// Fraction of the remaining drift corrected each frame.
    static let correctionRate = 0.1
    /// Drift beyond this (a seek, pause or resync) snaps instead of easing.
    static let snapThreshold = 0.05

    private var lastVisualTime: Double?
    private var lastHostTime: UInt64 = 0

    mutating func reset() {
        lastVisualTime = nil
        lastHostTime = 0
    }

    mutating func advance(to hostTime: UInt64, target: Double) -> Double {
        guard let lastVisualTime, hostTime > lastHostTime else {
            self.lastVisualTime = target
            lastHostTime = hostTime
            return target
        }
        let predicted = lastVisualTime + RhythmHostClock.seconds(from: lastHostTime, to: hostTime)
        let drift = target - predicted
        let next = abs(drift) > Self.snapThreshold ? target : predicted + drift * Self.correctionRate
        self.lastVisualTime = next
        lastHostTime = hostTime
        return next
    }
}

struct RhythmLatencyCalibration {
    private static let inputOffsetKey = "rhythm.inputOffsetSeconds"
    private static let visualOffsetKey = "rhythm.visualOffsetSeconds"
    private static let compensateSystemLatencyKey = "rhythm.compensateSystemOutputLatency"

    var inputOffsetSeconds: Double
    var visualOffsetSeconds: Double
    var compensatesSystemOutputLatency: Bool

    static var current: RhythmLatencyCalibration {
        let defaults = UserDefaults.standard
        let compensatesSystemLatency: Bool
        if defaults.object(forKey: compensateSystemLatencyKey) == nil {
            compensatesSystemLatency = true
        } else {
            compensatesSystemLatency = defaults.bool(forKey: compensateSystemLatencyKey)
        }
        return RhythmLatencyCalibration(
            inputOffsetSeconds: defaults.double(forKey: inputOffsetKey),
            visualOffsetSeconds: defaults.double(forKey: visualOffsetKey),
            compensatesSystemOutputLatency: compensatesSystemLatency
        )
    }
}

struct RhythmAudioClock {
    private var scheduledStartHostTime: UInt64?
    private var lastRenderHostTime: UInt64?
    private var lastRawSongTimeAtRender = 0.0
    private var lastRawSongTime = 0.0
    private var lastCorrectedSongTime = 0.0
    private var pauseStartedHostTime: UInt64?
    private var accumulatedPauseSeconds = 0.0
    /// Song position (seconds) where the player's current schedule begins.
    /// Zero for a full-file schedule; non-zero after resuming mid-song on a
    /// restarted engine, where the player's sampleTime restarts at 0.
    private var segmentOffsetSeconds = 0.0
    private var calibration = RhythmLatencyCalibration.current
    private var systemOutputLatencySeconds = 0.0

    init(
        scheduledStartHostTime: UInt64? = nil,
        lastRenderHostTime: UInt64? = nil,
        lastRawSongTimeAtRender: Double = 0,
        lastRawSongTime: Double = 0,
        lastCorrectedSongTime: Double = 0,
        calibration: RhythmLatencyCalibration = .current,
        systemOutputLatencySeconds: Double = 0
    ) {
        self.scheduledStartHostTime = scheduledStartHostTime
        self.lastRenderHostTime = lastRenderHostTime
        self.lastRawSongTimeAtRender = lastRawSongTimeAtRender
        self.lastRawSongTime = lastRawSongTime
        self.lastCorrectedSongTime = lastCorrectedSongTime
        self.calibration = calibration
        self.systemOutputLatencySeconds = systemOutputLatencySeconds
    }

    mutating func refreshCalibration() {
        calibration = RhythmLatencyCalibration.current
        systemOutputLatencySeconds = calibration.compensatesSystemOutputLatency ? Self.currentSystemOutputLatencySeconds() : 0
    }

    mutating func start(at hostTime: UInt64) {
        scheduledStartHostTime = hostTime
        lastRenderHostTime = nil
        lastRawSongTimeAtRender = 0
        lastRawSongTime = 0
        lastCorrectedSongTime = 0
        pauseStartedHostTime = nil
        accumulatedPauseSeconds = 0
        segmentOffsetSeconds = 0
        refreshCalibration()
    }

    mutating func pause(at hostTime: UInt64) {
        guard pauseStartedHostTime == nil else { return }
        pauseStartedHostTime = hostTime
    }

    mutating func resume(at hostTime: UInt64) {
        guard let pauseStartedHostTime else { return }
        accumulatedPauseSeconds += RhythmHostClock.seconds(from: pauseStartedHostTime, to: hostTime)
        self.pauseStartedHostTime = nil
    }

    mutating func stop() {
        scheduledStartHostTime = nil
        lastRenderHostTime = nil
        lastRawSongTimeAtRender = 0
        lastRawSongTime = 0
        lastCorrectedSongTime = 0
        pauseStartedHostTime = nil
        accumulatedPauseSeconds = 0
        segmentOffsetSeconds = 0
    }

    mutating func resetForReplay() {
        lastRenderHostTime = nil
        lastRawSongTimeAtRender = 0
        lastRawSongTime = 0
        lastCorrectedSongTime = 0
        pauseStartedHostTime = nil
        accumulatedPauseSeconds = 0
        segmentOffsetSeconds = 0
        refreshCalibration()
    }

    /// Raw (uncorrected) song position last observed; frozen while paused.
    var rawSongPosition: Double { lastRawSongTime }

    /// Call after rescheduling the player to start at `songPosition`.
    mutating func rebase(toSongPosition songPosition: Double) {
        segmentOffsetSeconds = max(0, songPosition)
        lastRenderHostTime = nil
    }

    mutating func songTime(playerTime: AVAudioTime, renderHostTime: UInt64?, nowHostTime: UInt64) -> Double {
        let rawSongTimeAtRender = Double(playerTime.sampleTime) / playerTime.sampleRate + segmentOffsetSeconds
        guard rawSongTimeAtRender.isFinite else {
            return lastCorrectedSongTime
        }

        let rawSongTimeNow: Double
        if let renderHostTime {
            let elapsedSinceRender = max(0, RhythmHostClock.seconds(from: renderHostTime, to: nowHostTime))
            rawSongTimeNow = rawSongTimeAtRender + elapsedSinceRender
            lastRawSongTimeAtRender = max(0, rawSongTimeAtRender)
            lastRenderHostTime = renderHostTime
        } else {
            rawSongTimeNow = rawSongTimeAtRender
            lastRawSongTimeAtRender = max(0, rawSongTimeAtRender)
        }

        lastRawSongTime = max(lastRawSongTime, max(0, rawSongTimeNow))
        lastCorrectedSongTime = correctedGameplaySongTime(rawSongTime: lastRawSongTime)
        return lastCorrectedSongTime
    }

    mutating func fallbackSongTime(hostTime: UInt64) -> Double {
        guard let scheduledStartHostTime else {
            return lastCorrectedSongTime
        }
        let activeElapsed = activeElapsedSeconds(from: scheduledStartHostTime, to: hostTime)
        lastRawSongTime = max(lastRawSongTime, activeElapsed)
        lastRawSongTimeAtRender = lastRawSongTime
        lastCorrectedSongTime = correctedGameplaySongTime(rawSongTime: activeElapsed)
        return lastCorrectedSongTime
    }

    func songTime(forInputHostTime hostTime: UInt64, fallbackSongTime: Double) -> Double {
        if let lastRenderHostTime {
            let deltaFromRender = RhythmHostClock.seconds(from: lastRenderHostTime, to: hostTime)
            let rawAtInput = max(0, lastRawSongTimeAtRender + deltaFromRender)
            return correctedInputSongTime(rawSongTime: rawAtInput)
        }

        guard let scheduledStartHostTime else {
            return fallbackSongTime
        }

        let rawAtInput = activeElapsedSeconds(from: scheduledStartHostTime, to: hostTime)
        return correctedInputSongTime(rawSongTime: rawAtInput)
    }

    func visualSongTime(forGameplaySongTime gameplaySongTime: Double) -> Double {
        max(0, previewSongTime(forGameplaySongTime: gameplaySongTime))
    }

    /// Same as visualSongTime, but allows negative times (before the song starts), for the
    /// countdown preview.
    func previewSongTime(forGameplaySongTime gameplaySongTime: Double) -> Double {
        gameplaySongTime - calibration.inputOffsetSeconds + calibration.visualOffsetSeconds
    }

    /// Visual song time worked out from the host clock alone: seconds since `startHostTime`
    /// (negative before it), corrected for output latency and calibration the same way
    /// songTime + visualSongTime are. Used before the song is audible, where the audio clock
    /// is pinned at 0. Ignores pauses, which can't happen before the song starts.
    func hostVisualSongTime(from startHostTime: UInt64, at hostTime: UInt64) -> Double {
        let rawSongTime = RhythmHostClock.seconds(from: startHostTime, to: hostTime)
        let gameplaySongTime = rawSongTime - systemOutputLatencySeconds + calibration.inputOffsetSeconds
        return previewSongTime(forGameplaySongTime: gameplaySongTime)
    }

    private func activeElapsedSeconds(from start: UInt64, to hostTime: UInt64) -> Double {
        guard hostTime > start else { return 0 }
        var elapsed = RhythmHostClock.seconds(from: start, to: hostTime) - accumulatedPauseSeconds
        if let pauseStartedHostTime, hostTime > pauseStartedHostTime {
            elapsed -= RhythmHostClock.seconds(from: pauseStartedHostTime, to: hostTime)
        }
        return max(0, elapsed)
    }

    private func correctedGameplaySongTime(rawSongTime: Double) -> Double {
        guard rawSongTime.isFinite else { return lastCorrectedSongTime }
        return max(0, rawSongTime - systemOutputLatencySeconds + calibration.inputOffsetSeconds)
    }

    private func correctedInputSongTime(rawSongTime: Double) -> Double {
        guard rawSongTime.isFinite else { return lastCorrectedSongTime }
        return max(0, rawSongTime - systemOutputLatencySeconds + calibration.inputOffsetSeconds)
    }

    private static func currentSystemOutputLatencySeconds() -> Double {
        let session = AVAudioSession.sharedInstance()
        return max(0, session.outputLatency + session.ioBufferDuration)
    }
}

struct RhythmInputRingBuffer {
    private var storage: [RhythmInputEvent?]
    private var readIndex = 0
    private var writeIndex = 0
    private(set) var count = 0

    init(capacity: Int) {
        storage = Array(repeating: nil, count: max(1, capacity))
    }

    mutating func push(_ event: RhythmInputEvent) -> Bool {
        guard count < storage.count else { return false }
        storage[writeIndex] = event
        writeIndex = (writeIndex + 1) % storage.count
        count += 1
        return true
    }

    mutating func removeOldestMoveEvent() -> Bool {
        guard count > 0 else { return false }
        for offset in 0..<count {
            let index = (readIndex + offset) % storage.count
            guard storage[index]?.phase == .move else { continue }
            var shiftIndex = index
            while shiftIndex != readIndex {
                let previousIndex = (shiftIndex - 1 + storage.count) % storage.count
                storage[shiftIndex] = storage[previousIndex]
                shiftIndex = previousIndex
            }
            storage[readIndex] = nil
            readIndex = (readIndex + 1) % storage.count
            count -= 1
            return true
        }
        return false
    }

    mutating func growCapacity() {
        let nextCapacity = max(storage.count + 1, storage.count * 2)
        var nextStorage = Array<RhythmInputEvent?>(repeating: nil, count: nextCapacity)
        for offset in 0..<count {
            nextStorage[offset] = storage[(readIndex + offset) % storage.count]
        }
        storage = nextStorage
        readIndex = 0
        writeIndex = count
    }

    mutating func pop() -> RhythmInputEvent? {
        guard count > 0 else { return nil }
        let event = storage[readIndex]
        storage[readIndex] = nil
        readIndex = (readIndex + 1) % storage.count
        count -= 1
        return event
    }

    mutating func removeAll() {
        while pop() != nil {}
    }
}

private struct RhythmNoteState {
    var hit = false
    var missed = false
    var holdingPointerId: Int?
    var holdStarted = false
    var holdStartAccuracy: Float = 0
    var visualHitTime: Double?
    var visualCompletionTime: Double?
    var visualResult: String?
}

enum RhythmInputPhase {
    case down
    case move
    case up
    /// The system took the touch (Notification/Control Center, an alert):
    /// the finger was not lifted, so it must not be judged as a release.
    case cancel
}

struct RhythmInputEvent {
    let phase: RhythmInputPhase
    let pointerId: Int
    let x: Float
    let y: Float
    let hostTime: UInt64
}

/// Logs fps, input latency and audio drift every 2 seconds. Runs in Debug and TestFlight
/// builds (see AppDiagnostics) so timing can be checked on a real device from Windows.
private struct RhythmSessionPerfStats {
    private var intervalStart = CACurrentMediaTime()
    private var lastFrameTime = CACurrentMediaTime()
    private var frameCount = 0
    private var slowFrameCount = 0
    private var hudPublishCount = 0
    private var inputCount = 0
    private var pendingInputHighWater = 0
    private var totalFrameMs = 0.0
    private var maxFrameMs = 0.0
    private var totalInputProcessLatencyMs = 0.0
    private var maxInputProcessLatencyMs = 0.0
    private var totalInputAudioLatencyMs = 0.0
    private var maxInputAudioLatencyMs = 0.0

    mutating func recordHUDPublish() {
        hudPublishCount += 1
    }

    mutating func recordInputLatency(processLatency: Double, audioLatency: Double) {
        inputCount += 1
        let processMs = max(0, processLatency * 1000)
        let audioMs = abs(audioLatency * 1000)
        totalInputProcessLatencyMs += processMs
        maxInputProcessLatencyMs = max(maxInputProcessLatencyMs, processMs)
        totalInputAudioLatencyMs += audioMs
        maxInputAudioLatencyMs = max(maxInputAudioLatencyMs, audioMs)
    }

    mutating func recordFrame(audioTime: Double, hostTime: UInt64, pendingInputCount: Int) {
        let now = CACurrentMediaTime()
        let frameMs = (now - lastFrameTime) * 1000
        lastFrameTime = now
        frameCount += 1
        totalFrameMs += frameMs
        maxFrameMs = max(maxFrameMs, frameMs)
        pendingInputHighWater = max(pendingInputHighWater, pendingInputCount)

        let targetMs = 1000.0 / Double(max(1, UIScreen.main.maximumFramesPerSecond))
        if frameMs > targetMs * 1.5 {
            slowFrameCount += 1
        }

        guard now - intervalStart >= 2 else { return }
        let seconds = now - intervalStart
        let averageFrameMs = totalFrameMs / Double(max(1, frameCount))
        let hudPerSecond = Double(hudPublishCount) / seconds
        let inputAverageProcessMs = totalInputProcessLatencyMs / Double(max(1, inputCount))
        let inputAverageAudioMs = totalInputAudioLatencyMs / Double(max(1, inputCount))

        print(String(
            format: "[RhythmPerf] fps %.1f avg %.2fms max %.2fms slow %d hud/s %.1f input avg %.2fms max %.2fms audioDelta avg %.2fms max %.2fms pending %d t %.2f",
            Double(frameCount) / seconds,
            averageFrameMs,
            maxFrameMs,
            slowFrameCount,
            hudPerSecond,
            inputAverageProcessMs,
            maxInputProcessLatencyMs,
            inputAverageAudioMs,
            maxInputAudioLatencyMs,
            pendingInputHighWater,
            audioTime
        ))

        intervalStart = now
        frameCount = 0
        slowFrameCount = 0
        hudPublishCount = 0
        inputCount = 0
        pendingInputHighWater = 0
        totalFrameMs = 0
        maxFrameMs = 0
        totalInputProcessLatencyMs = 0
        maxInputProcessLatencyMs = 0
        totalInputAudioLatencyMs = 0
        maxInputAudioLatencyMs = 0
    }
}

final class MetalRhythmSession: ObservableObject {
    /// A replay invalidates every frame from the preceding presentation.
    private(set) var portraitRhythmGeneration = 0
    private var portraitRhythmJudgments: [PortraitRhythmVisualJudgment] = []
    private let portraitRhythmRenderModel = RhythmRenderModel()
    @Published private(set) var hudSnapshot = RhythmSessionSnapshot(
        score: 0,
        combo: 0,
        maxCombo: 0,
        accuracy: 0,
        perfect: 0,
        great: 0,
        good: 0,
        miss: 0,
        state: .idle,
        countdownText: nil,
        latestJudgement: nil,
        latestDeltaSeconds: nil,
        judgementID: 0
    )

    private var chart: RhythmChart?
    private var noteStates: [RhythmNoteState] = []
    private var laneCursors = Array(repeating: 0, count: 4)
    private var visibleCursors = Array(repeating: 0, count: 4)
    private var activeTouches: [Int: (lane: Int, noteIndex: Int?)] = [:]
    private var lanePresses = Array(repeating: 0.0, count: 4)
    private var effects: [RhythmEffect] = []
    private var inputEvents = RhythmInputRingBuffer(capacity: 192)
    private var droppedInputCount = 0
    private var coalescedMoveInputCount = 0
    private var replayEvents: [JudgementEvent] = []
    private var completedRun: RhythmRunSummary?
    private var countdownText: String?
    private var latestJudgement: JudgementType?
    private var latestDeltaSeconds: Double?
    private var judgementID = 0
    private var shouldPrewarmHitEffects = false

    private var state: RhythmSessionState = .idle
    private var score = 0
    private var combo = 0
    private var maxCombo = 0
    private var perfect = 0
    private var great = 0
    private var good = 0
    private var miss = 0
    private var accuracyAccumulator: Float = 0
    private var judgedCount = 0
    private var runStartHostTime: UInt64?
    private var themeTint = SIMD3<Float>(0.45, 0.55, 1)
    private var lastHUDSnapshotPublishHostTime: UInt64 = 0
    // Last value sent to hudSnapshot. hudSnapshot itself belongs to the main thread, so the render
    // thread compares against this copy instead.
    private var publishedSnapshot = RhythmSessionSnapshot(
        score: 0,
        combo: 0,
        maxCombo: 0,
        accuracy: 0,
        perfect: 0,
        great: 0,
        good: 0,
        miss: 0,
        state: .idle,
        countdownText: nil,
        latestJudgement: nil,
        latestDeltaSeconds: nil,
        judgementID: 0
    )
    private var visualClock = RhythmVisualClock()
    private var lastAdvanceHostTime: UInt64 = 0

    // advanceFrame runs on the render thread, while touches, controls and loading run on the main
    // thread. Every entry point takes this lock. Recursive because entry points share helpers
    // (e.g. updateHUDSnapshot calls snapshot()).
    private let stateLock = NSRecursiveLock()

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        stateLock.lock()
        defer { stateLock.unlock() }
        return try body()
    }

    private let audioEngine = AVAudioEngine()
    private let portraitRhythmAudioMeter = PortraitRhythmAudioMeter()
    private let portraitRhythmSoundEffects = PortraitRhythmSoundEffects()
    private let playerNode = AVAudioPlayerNode()
    private var audioFile: AVAudioFile?
    private var preparedAudioURL: URL?
    private var countdownPreviewStartHostTime: UInt64?
    /// When the song is due to start, from scheduledStartHostTime(after:). The countdown preview
    /// counts down to this, so notes reach the same spot the audio clock puts them at "GO".
    private var plannedStartHostTime: UInt64?
    private var audioDurationSeconds: Double?
    private var audioPrepared = false
    private var lastAudioTime = 0.0
    private var audioClock = RhythmAudioClock()
    private var audioRouteChangeObserver: NSObjectProtocol?
#if DEBUG
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "RhythmSession")
#endif
    private var perfStats = RhythmSessionPerfStats()

    init() {
        audioEngine.attach(playerNode)
        audioEngine.connect(playerNode, to: audioEngine.mainMixerNode, format: nil)
        audioEngine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak meter = portraitRhythmAudioMeter] buffer, _ in
            meter?.consume(buffer)
        }
        audioRouteChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshCalibration()
        }
    }

    deinit {
        audioEngine.mainMixerNode.removeTap(onBus: 0)
        if let audioRouteChangeObserver {
            NotificationCenter.default.removeObserver(audioRouteChangeObserver)
        }
    }

    func loadChart(notes: [ChartNote]) async throws {
        // Sorting and lane indexing are O(n log n) over the whole chart; build
        // off the main thread, then publish to session state on the main
        // thread, under the session lock (the render thread reads it in advanceFrame).
        let chart = try await Task.detached(priority: .userInitiated) {
            try RhythmChart(notes: notes)
        }.value
        await MainActor.run {
            self.locked { self.apply(chart: chart) }
        }
    }

    private func apply(chart: RhythmChart) {
        portraitRhythmAudioMeter.reset()
        portraitRhythmGeneration += 1
        portraitRhythmJudgments.removeAll(keepingCapacity: true)
        self.chart = chart
        noteStates = Array(repeating: RhythmNoteState(), count: chart.notes.count)
        laneCursors = Array(repeating: 0, count: 4)
        visibleCursors = Array(repeating: 0, count: 4)
        activeTouches.removeAll(keepingCapacity: true)
        activeTouches.reserveCapacity(8)
        effects.removeAll(keepingCapacity: true)
        effects.reserveCapacity(32)
        inputEvents.removeAll()
        replayEvents.removeAll(keepingCapacity: true)
        replayEvents.reserveCapacity(chart.notes.count)
        completedRun = nil
        countdownText = nil
        latestJudgement = nil
        latestDeltaSeconds = nil
        shouldPrewarmHitEffects = false
        countdownPreviewStartHostTime = nil
        resetScore()
        state = .prepared
        updateHUDSnapshot()
    }

    func prepareAudio(url: URL) async throws {
        do {
            var localURL = try await cachedAudioURL(for: url)
            var file: AVAudioFile
            do {
                file = try AVAudioFile(forReading: localURL)
            } catch {
                if !url.isFileURL {
                    try? FileManager.default.removeItem(at: localURL)
                    localURL = try await cachedAudioURL(for: url)
                    file = try AVAudioFile(forReading: localURL)
                } else {
                    throw error
                }
            }
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(0.005)
            try AVAudioSession.sharedInstance().setActive(true)
            if !audioEngine.isRunning {
                try audioEngine.start()
            }

            let preparedURL = localURL
            let preparedFile = file
            await MainActor.run {
                self.locked {
                    self.preparedAudioURL = preparedURL
                    self.audioFile = preparedFile
                    self.audioDurationSeconds = Double(preparedFile.length) / preparedFile.fileFormat.sampleRate
                    self.audioPrepared = true
                    // A failed first attempt (e.g. an expired preview URL) leaves
                    // .failed behind; the renderer treats that as fatal, so a
                    // successful retry must clear it.
                    if case .failed = self.state {
                        self.state = self.chart != nil ? .prepared : .idle
                    }
                    self.updateHUDSnapshot()
                }
            }
        } catch {
            await MainActor.run {
                self.locked {
                    self.state = .failed("Audio unavailable. Check your connection and try again.")
                    self.updateHUDSnapshot()
                }
            }
            throw NSError(
                domain: "RhythmAudio",
                code: (error as NSError).code,
                userInfo: [
                    NSLocalizedDescriptionKey: "Audio unavailable. Check your connection and try again.",
                    NSUnderlyingErrorKey: error
                ]
            )
        }
    }

    /// Picks the host time the song will start at and remembers it for the countdown preview.
    func scheduledStartHostTime(after seconds: Double) -> UInt64 {
        locked {
            let hostTime = RhythmHostClock.now() + RhythmHostClock.ticks(forSeconds: seconds)
            plannedStartHostTime = hostTime
            return hostTime
        }
    }

    func startScheduled(at startHostTime: UInt64? = nil) {
        locked {
            guard audioPrepared, let audioFile, startAudioEngineIfNeeded() else {
                state = .failed("Audio unavailable. Check your connection and try again.")
                updateHUDSnapshot()
                return
            }

            resetForRun()
            state = .running
            countdownText = nil
            latestJudgement = nil
            latestDeltaSeconds = nil
            shouldPrewarmHitEffects = false
            countdownPreviewStartHostTime = nil
            let startHostTime = max(startHostTime ?? scheduledStartHostTime(after: 0.05), RhythmHostClock.now() + RhythmHostClock.ticks(forSeconds: 0.02))
            plannedStartHostTime = nil
            runStartHostTime = startHostTime
            audioClock.start(at: startHostTime)
            lastAudioTime = 0
            // The visual clock is not reset here: the countdown preview has been counting down to
            // this start, so it carries on into the run and eases out any small difference (for
            // example when the countdown finished a few milliseconds late) instead of jumping.

            playerNode.stop()
            let startTime = AVAudioTime(hostTime: startHostTime)
            playerNode.scheduleFile(audioFile, at: startTime, completionHandler: nil)
            playerNode.play(at: startTime)
            updateHUDSnapshot()
        }
    }

    func pause() {
        locked {
            guard case .running = state else { return }
            drainInputEvents(audioTime: currentSongTime())
            // UIKit may cancel the touches when the app deactivates. A stale
            // pointer must never keep earning hold credit after a pause.
            activeTouches.removeAll(keepingCapacity: true)
            inputEvents.removeAll()
            for index in noteStates.indices where noteStates[index].holdStarted {
                noteStates[index].holdingPointerId = nil
            }
            audioClock.pause(at: RhythmHostClock.now())
            playerNode.pause()
            portraitRhythmSoundEffects.play("pause")
            state = .paused
            updateHUDSnapshot()
        }
    }

    /// Returns false (and stays paused) when audio can't be restarted yet,
    /// e.g. a phone call still holds the audio session.
    @discardableResult
    func resume() -> Bool {
        locked {
            guard case .paused = state else { return false }
            if !audioEngine.isRunning {
                // An interruption (call, Siri, another app's audio) stopped the
                // engine. Calling play() on a stopped engine raises an exception,
                // and the stop also discards the player's schedule, so restart and
                // continue the song from the paused position.
                guard let audioFile, startAudioEngineIfNeeded() else { return false }
                let position = audioClock.rawSongPosition
                let startFrame = min(audioFile.length, max(0, AVAudioFramePosition(position * audioFile.processingFormat.sampleRate)))
                let remainingFrames = min(audioFile.length - startFrame, AVAudioFramePosition(AVAudioFrameCount.max))
                playerNode.stop()
                if remainingFrames > 0 {
                    playerNode.scheduleSegment(audioFile, startingFrame: startFrame, frameCount: AVAudioFrameCount(remainingFrames), at: nil, completionHandler: nil)
                }
                audioClock.rebase(toSongPosition: position)
            }
            audioClock.resume(at: RhythmHostClock.now())
            playerNode.play()
            portraitRhythmSoundEffects.play("resume")
            state = .running
            visualClock.reset()
            updateHUDSnapshot()
            return true
        }
    }

    private func startAudioEngineIfNeeded() -> Bool {
        if audioEngine.isRunning { return true }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try audioEngine.start()
            return true
        } catch {
#if DEBUG
            print("[RhythmAudio] engine restart failed: \(error.localizedDescription)")
#endif
            return false
        }
    }

    func stop() {
        locked {
            playerNode.stop()
            portraitRhythmAudioMeter.reset()
            portraitRhythmSoundEffects.stop()
            countdownText = nil
            inputEvents.removeAll()
            state = .idle
            latestJudgement = nil
            latestDeltaSeconds = nil
            shouldPrewarmHitEffects = false
            countdownPreviewStartHostTime = nil
            audioClock.stop()
            visualClock.reset()
            updateHUDSnapshot()
        }
    }

    func restart() {
        locked {
            portraitRhythmGeneration += 1
            portraitRhythmAudioMeter.reset()
            portraitRhythmSoundEffects.stop()
            playerNode.stop()
            audioClock.resetForReplay()
            resetForRun()
            visualClock.reset()
            plannedStartHostTime = nil
            state = audioPrepared ? .prepared : .idle
            updateHUDSnapshot()
        }
    }

    func rendererFailed() {
        stop()
        portraitRhythmSoundEffects.play("fail")
    }

    func setCountdownText(_ text: String?) {
        locked {
            if text != nil && countdownText == nil {
                countdownPreviewStartHostTime = RhythmHostClock.now()
                // A new countdown: the caller picks the new start next (scheduledStartHostTime).
                plannedStartHostTime = nil
                // Read the current output latency now (it changes with headphones), so the
                // preview and the run correct for the same value.
                audioClock.refreshCalibration()
                shouldPrewarmHitEffects = true
            } else if text == nil {
                countdownPreviewStartHostTime = nil
                plannedStartHostTime = nil
            }
            countdownText = text
            updateHUDSnapshot()
        }
    }

    /// Applies a per-track theme color (hex string like "#aabbcc") used to
    /// tint the highway, background gradient, and HUD accents.
    func setThemeColor(hex: String?) {
        guard let hex else { return }
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return }
        var tint = SIMD3<Float>(
            Float((value >> 16) & 0xFF) / 255,
            Float((value >> 8) & 0xFF) / 255,
            Float(value & 0xFF) / 255
        )
        // Very dark album colors wash out against the dark stage; lift them.
        let brightness = max(tint.x, max(tint.y, tint.z))
        if brightness < 0.35 {
            let boost = brightness < 0.01 ? 1 : 0.35 / brightness
            tint = brightness < 0.01 ? SIMD3(0.45, 0.55, 1) : SIMD3(min(1, tint.x * boost), min(1, tint.y * boost), min(1, tint.z * boost))
        }
        locked { themeTint = tint }
    }

    func refreshCalibration() {
        locked { audioClock.refreshCalibration() }
    }

    func queueInput(_ event: RhythmInputEvent) {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard case .running = state else { return }
        if inputEvents.push(event) { return }

        if inputEvents.removeOldestMoveEvent(), inputEvents.push(event) {
            coalescedMoveInputCount += 1
            return
        }

        if event.phase != .move {
            inputEvents.growCapacity()
            _ = inputEvents.push(event)
            return
        }

        droppedInputCount += 1
#if DEBUG
        if RhythmDebugLogging.framePrintsEnabled, droppedInputCount == 1 || droppedInputCount.isMultiple(of: 32) {
            print("[RhythmInput] dropped move input after overflow dropped=\(droppedInputCount)")
        }
#endif
    }

    private func handleTouchDown(pointerId: Int, x: Float, y: Float, audioTime: Double) {
        guard case .running = state, let chart else { return }
        func suspendedHold(in lane: Int) -> Int? {
            chart.lanes[lane].first(where: {
                noteStates[$0].holdStarted && noteStates[$0].holdingPointerId == nil &&
                !noteStates[$0].hit && !noteStates[$0].missed && audioTime <= chart.endTimes[$0]
            })
        }
        // The touched lane, then (near a lane edge) the neighbour across that edge.
        let lanes = RhythmLaneAssist.lanes(for: x * 4)
        var lane = lanes[0]
        var noteIndex: Int?
        if let suspended = suspendedHold(in: lane) {
            lanePresses[lane] = 1
            noteStates[suspended].holdingPointerId = pointerId
            activeTouches[pointerId] = (lane, suspended)
            return
        }
        noteIndex = candidateNote(in: lane, at: audioTime)
        if noteIndex == nil, lanes.count > 1 {
            // Only when the touched lane has nothing to hit: a tap just across the
            // edge of a lane with a note counts for that lane instead of nothing.
            // A neighbour note it would only MISS is left for a real attempt.
            let neighbour = lanes[1]
            if let suspended = suspendedHold(in: neighbour) {
                lanePresses[neighbour] = 1
                noteStates[suspended].holdingPointerId = pointerId
                activeTouches[pointerId] = (neighbour, suspended)
                return
            }
            if let candidate = candidateNote(in: neighbour, at: audioTime),
               abs(audioTime - chart.notes[candidate].timeSeconds) <= RhythmRules.goodWindow {
                lane = neighbour
                noteIndex = candidate
            }
        }
        lanePresses[lane] = 1
        activeTouches[pointerId] = (lane, noteIndex)

        guard let noteIndex else { return }
        let note = chart.notes[noteIndex]
        let delta = audioTime - note.timeSeconds
        let judgement = RhythmRules.judgement(delta: delta)
        if judgement == .miss {
            noteStates[noteIndex].missed = true
            let judgementTime = note.type == .hold ? chart.endTimes[noteIndex] : note.timeSeconds
            // Rejected hold heads have no release input; exporting the tail
            // time here can turn a late head into a valid short-hold release.
            enqueue(.miss, lane: lane, noteTime: judgementTime, inputTime: audioTime, delta: audioTime - judgementTime, coverage: 0, isHoldNote: note.type == .hold, noteIndex: noteIndex, replayable: note.type != .hold)
            advanceLaneCursor(lane)
            return
        }

        if note.type == .hold {
            noteStates[noteIndex].holdStarted = true
            noteStates[noteIndex].holdingPointerId = pointerId
            noteStates[noteIndex].holdStartAccuracy = RhythmRules.accuracy(judgement)
            noteStates[noteIndex].visualHitTime = audioTime
            noteStates[noteIndex].visualResult = PortraitRhythmVisualJudgment.result(judgement)
            recordPortraitRhythmJudgment(noteIndex: noteIndex, judgement: judgement, time: audioTime, delta: delta)
            return
        }

        noteStates[noteIndex].hit = true
        noteStates[noteIndex].visualHitTime = audioTime
        enqueue(judgement, lane: lane, noteTime: note.timeSeconds, inputTime: audioTime, delta: delta, coverage: 1, noteIndex: noteIndex)
        advanceLaneCursor(lane)
    }

    private func handleTouchMove(pointerId: Int, x: Float, y: Float) {
        guard activeTouches[pointerId] != nil else { return }
        let lane = lane(for: x)
        lanePresses[lane] = max(lanePresses[lane], 0.75)
    }

    private func handleTouchUp(pointerId: Int, x: Float, y: Float, audioTime: Double) {
        guard let touch = activeTouches.removeValue(forKey: pointerId) else { return }
        lanePresses[touch.lane] = 0.35
        guard let noteIndex = touch.noteIndex, let chart, chart.notes[noteIndex].type == .hold else { return }

        completeHold(noteIndex: noteIndex, audioTime: audioTime)
    }

    private func handleTouchCancel(pointerId: Int) {
        guard let touch = activeTouches.removeValue(forKey: pointerId) else { return }
        lanePresses[touch.lane] = 0.35
        // Suspend the hold the same way pause() does: a fresh press on the
        // lane before the tail picks it back up (handleTouchDown), otherwise
        // update() times it out. Judging it here would score an early release
        // the player never made.
        if let noteIndex = touch.noteIndex, noteStates.indices.contains(noteIndex),
           noteStates[noteIndex].holdingPointerId == pointerId {
            noteStates[noteIndex].holdingPointerId = nil
        }
    }

    func pollCompletedRun() -> RhythmRunSummary? {
        locked {
            let summary = completedRun
            completedRun = nil
            return summary
        }
    }

    func snapshot() -> RhythmSessionSnapshot {
        stateLock.lock()
        defer { stateLock.unlock() }
        return RhythmSessionSnapshot(
            score: score,
            combo: combo,
            maxCombo: maxCombo,
            accuracy: currentAccuracy,
            perfect: perfect,
            great: great,
            good: good,
            miss: miss,
            state: state,
            countdownText: countdownText,
            latestJudgement: latestJudgement,
            latestDeltaSeconds: latestDeltaSeconds,
            judgementID: judgementID
        )
    }

    func portraitRhythmConfiguration(title: String, artist: String, bpm: Double?, color: String?) -> PortraitRhythmConfiguration {
        locked {
            let notes = chart?.notes.enumerated().map { index, note in
                PortraitRhythmChartNote(id: index, lane: note.lane, time: note.timeSeconds,
                                 end: note.timeSeconds + max(0, note.durationSeconds),
                                 kind: note.type == .hold ? "hold" : "tap")
            } ?? []
            return PortraitRhythmConfiguration(generation: portraitRhythmGeneration, chart: PortraitRhythmChart(
                notes: notes, bpm: bpm.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 120,
                color: color ?? "#7390FF", title: title, artist: artist,
                duration: max(chart?.durationSeconds ?? 0, audioDurationSeconds ?? 0)))
        }
    }

    /// The portrait Metal renderer receives typed presentation state from
    /// the same native audio clock, touch queue and scoring code.
    /// The portrait renderer draws from MTKView's draw(in:) and has no presentation time for the
    /// frame, so it uses now: the visual clock then follows the audio clock as it did before.
    func advancePortraitRhythmFrame(sequence: Int, afterJudgmentID: Int) -> PortraitRhythmFrame {
        locked {
            advanceFrame(into: portraitRhythmRenderModel, presentationHostTime: RhythmHostClock.now())
            let states = noteStates.enumerated().map { index, note in
                PortraitRhythmNoteState(id: index, state: note.missed ? "missed" : note.hit ? "hit" : note.holdStarted ? "holding" : "pending",
                                  hitTime: note.visualHitTime, completedAt: note.visualCompletionTime, result: note.visualResult)
            }
            return PortraitRhythmFrame(generation: portraitRhythmGeneration, sequence: sequence,
                time: portraitRhythmRenderModel.audioTime, state: countdownText == nil ? PortraitRhythmFrame.state(state) : "countdown", countdownText: countdownText,
                score: score, combo: combo, maxCombo: maxCombo, accuracy: currentAccuracy,
                notes: states, judgments: portraitRhythmJudgments.filter { $0.id > afterJudgmentID },
                held: Array(Set(activeTouches.values.map { $0.lane })).sorted(), eq: portraitRhythmAudioMeter.levels())
        }
    }

    private func recordPortraitRhythmJudgment(noteIndex: Int, judgement: JudgementType, time: Double, delta: Double) {
        guard let chart, chart.notes.indices.contains(noteIndex) else { return }
        portraitRhythmJudgments.append(PortraitRhythmVisualJudgment(id: portraitRhythmJudgments.count + 1,
            noteId: noteIndex, lane: chart.notes[noteIndex].lane, time: time,
            result: PortraitRhythmVisualJudgment.result(judgement), delta: delta))
    }

    /// Runs on the render thread. presentationHostTime is when this frame will reach the screen.
    fileprivate func advanceFrame(into model: RhythmRenderModel, presentationHostTime: UInt64) {
        stateLock.lock()
        defer { stateLock.unlock() }
#if DEBUG
        let signpostState = signposter.beginInterval("AdvanceFrame")
        defer { signposter.endInterval("AdvanceFrame", signpostState) }
#endif
        let frameHostTime = RhythmHostClock.now()
        let audioTime = currentSongTime()
        let renderTime = visualRenderTime(audioTime: audioTime, frameHostTime: frameHostTime, presentationHostTime: presentationHostTime)
        let frameSeconds = lastAdvanceHostTime == 0
            ? 1.0 / 60.0
            : min(0.1, max(0, RhythmHostClock.seconds(from: lastAdvanceHostTime, to: presentationHostTime)))
        lastAdvanceHostTime = presentationHostTime
        if case .running = state {
            drainInputEvents(audioTime: audioTime)
            update(audioTime: audioTime)
        }

        // Lane glow fades at the same speed at 60Hz and 120Hz (0.08 per 60Hz frame).
        let pressDecay = 0.08 * frameSeconds * 60
        for index in lanePresses.indices {
            lanePresses[index] = max(0, lanePresses[index] - pressDecay)
        }
        effects.removeAll { audioTime - $0.startTime > $0.duration }
        if effects.isEmpty, latestJudgement != nil {
            latestJudgement = nil
            latestDeltaSeconds = nil
        }

        writeRenderModel(into: model, audioTime: renderTime)
        updateHUDSnapshot()
        if AppDiagnostics.isEnabled {
            perfStats.recordFrame(audioTime: audioTime, hostTime: RhythmHostClock.now(), pendingInputCount: inputEvents.count)
        }
    }

    private func drainInputEvents(audioTime: Double) {
        guard inputEvents.count > 0 else { return }
        let frameHostTime = RhythmHostClock.now()
        while let event = inputEvents.pop() {
            let eventAudioTime = songTime(forInputHostTime: event.hostTime, fallbackAudioTime: audioTime)
            if event.phase == .down {
                RhythmRunProfiler.shared?.recordInput(milliseconds: RhythmHostClock.seconds(from: event.hostTime, to: frameHostTime) * 1000)
            }
            if AppDiagnostics.isEnabled {
                perfStats.recordInputLatency(
                    processLatency: RhythmHostClock.seconds(from: event.hostTime, to: frameHostTime),
                    audioLatency: audioTime - eventAudioTime
                )
            }
            switch event.phase {
            case .down:
                handleTouchDown(pointerId: event.pointerId, x: event.x, y: event.y, audioTime: eventAudioTime)
            case .move:
                handleTouchMove(pointerId: event.pointerId, x: event.x, y: event.y)
            case .up:
                handleTouchUp(pointerId: event.pointerId, x: event.x, y: event.y, audioTime: eventAudioTime)
            case .cancel:
                handleTouchCancel(pointerId: event.pointerId)
            }
        }
    }

    private func writeRenderModel(into model: RhythmRenderModel, audioTime: Double) {
        model.reset(
            audioTime: audioTime,
            score: score,
            combo: combo,
            accuracy: currentAccuracy,
            state: state,
            countdownText: countdownText,
            latestJudgement: latestJudgement,
            latestDeltaSeconds: latestDeltaSeconds
        )

        model.themeTint = themeTint
        model.shouldPrewarmHitEffects = shouldPrewarmHitEffects
        shouldPrewarmHitEffects = false
        if let chart {
            model.songDuration = max(chart.durationSeconds, audioDurationSeconds ?? chart.durationSeconds)
        } else {
            model.songDuration = audioDurationSeconds ?? 0
        }

        for lane in 0..<4 {
            model.lanePresses[lane] = Float(lanePresses[lane])
        }

        if let chart {
            let minTime = audioTime - 0.35
            let maxTime = audioTime + RhythmRules.travelTime
            for lane in 0..<4 {
                let laneIndexes = chart.lanes[lane]
                while visibleCursors[lane] < laneIndexes.count {
                    let index = laneIndexes[visibleCursors[lane]]
                    let endTime = chart.endTimes[index]
                    if endTime >= minTime { break }
                    visibleCursors[lane] += 1
                }

                var cursor = visibleCursors[lane]
                while cursor < laneIndexes.count {
                    let index = laneIndexes[cursor]
                    let note = chart.notes[index]
                    if note.timeSeconds > maxTime { break }

                    let endTime = chart.endTimes[index]
                    let noteState = noteStates[index]
                    let activeHitHold = note.type == .hold && noteState.holdStarted && !noteState.hit && !noteState.missed && audioTime <= endTime
                    if !noteState.missed && (!noteState.hit || activeHitHold) {
                        model.notes.append(
                            RhythmRenderNote(
                                lane: note.lane,
                                timeSeconds: note.timeSeconds,
                                durationSeconds: max(0, note.durationSeconds),
                                type: note.type,
                                swipeDirection: note.swipeDirection,
                                activeHitHold: activeHitHold
                            )
                        )
                    }
                    cursor += 1
                }
            }
        }

        for effect in effects {
            model.effects.append(effect)
        }
    }

    private func update(audioTime: Double) {
        guard let chart else { return }
        lastAudioTime = audioTime
        for lane in 0..<4 {
            while laneCursors[lane] < chart.lanes[lane].count {
                let noteIndex = chart.lanes[lane][laneCursors[lane]]
                let note = chart.notes[noteIndex]
                if noteStates[noteIndex].hit || noteStates[noteIndex].missed {
                    laneCursors[lane] += 1
                    continue
                }

                if note.type == .hold {
                    if noteStates[noteIndex].holdStarted {
                        let releaseTarget = chart.endTimes[noteIndex]
                        if let pointerId = noteStates[noteIndex].holdingPointerId,
                           activeTouches[pointerId] != nil,
                           audioTime >= releaseTarget {
                            completeHold(noteIndex: noteIndex, audioTime: audioTime)
                            continue
                        }
                        if audioTime > releaseTarget + RhythmRules.missWindow + RhythmRules.timeoutGrace {
                            noteStates[noteIndex].holdStarted = false
                            noteStates[noteIndex].holdingPointerId = nil
                            noteStates[noteIndex].missed = true
                            enqueue(.miss, lane: lane, noteTime: releaseTarget, inputTime: audioTime, delta: audioTime - releaseTarget, coverage: 0, isHoldNote: true, noteIndex: noteIndex, replayable: false)
                            laneCursors[lane] += 1
                            continue
                        }
                    } else if audioTime > note.timeSeconds + RhythmRules.missWindow + RhythmRules.timeoutGrace {
                        noteStates[noteIndex].missed = true
                        let noteTime = chart.endTimes[noteIndex]
                        enqueue(.miss, lane: lane, noteTime: noteTime, inputTime: audioTime, delta: audioTime - noteTime, coverage: 0, isHoldNote: true, noteIndex: noteIndex, replayable: false)
                        laneCursors[lane] += 1
                        continue
                    }
                    break
                }

                if audioTime > note.timeSeconds + RhythmRules.missWindow + RhythmRules.timeoutGrace {
                    noteStates[noteIndex].missed = true
                    enqueue(.miss, lane: lane, noteTime: note.timeSeconds, inputTime: audioTime, delta: audioTime - note.timeSeconds, coverage: 0, noteIndex: noteIndex, replayable: false)
                    laneCursors[lane] += 1
                    continue
                }
                break
            }
        }

        let chartEnd = max(chart.durationSeconds, audioDurationSeconds ?? chart.durationSeconds)
        if audioTime > chartEnd + RhythmRules.missWindow + RhythmRules.timeoutGrace {
            finishRun()
        }
    }

    private func finishRun() {
        guard case .running = state else { return }
        state = .finished
        playerNode.stop()
        let durationMs: Int?
        if let runStartHostTime {
            durationMs = Int(RhythmHostClock.seconds(from: runStartHostTime, to: RhythmHostClock.now()) * 1000)
        } else {
            durationMs = nil
        }
        completedRun = RhythmRunSummary(
            score: score,
            perfect: perfect,
            great: great,
            good: good,
            miss: miss,
            maxCombo: maxCombo,
            accuracy: currentAccuracy,
            durationMs: durationMs,
            events: replayEvents
        )
        updateHUDSnapshot()
    }

    private func candidateNote(in lane: Int, at audioTime: Double) -> Int? {
        guard let chart else { return nil }
        var best: (index: Int, delta: Double)?
        let laneNotes = chart.lanes[lane]
        var cursor = laneCursors[lane]
        while cursor < laneNotes.count {
            let index = laneNotes[cursor]
            let note = chart.notes[index]
            if noteStates[index].hit || noteStates[index].missed || noteStates[index].holdStarted {
                cursor += 1
                continue
            }
            let delta = audioTime - note.timeSeconds
            if delta < -RhythmRules.missWindow { break }
            if abs(delta) <= RhythmRules.missWindow {
                if best == nil || abs(delta) < abs(best!.delta) {
                    best = (index, delta)
                }
            }
            cursor += 1
        }
        return best?.index
    }

    private func completeHold(noteIndex: Int, audioTime: Double) {
        guard let chart, chart.notes.indices.contains(noteIndex) else { return }
        guard noteStates[noteIndex].holdStarted, !noteStates[noteIndex].hit, !noteStates[noteIndex].missed else { return }

        let note = chart.notes[noteIndex]
        let releaseTarget = chart.endTimes[noteIndex]
        let delta = audioTime - releaseTarget
        let judgement = RhythmRules.judgement(delta: delta)
        let startAccuracy = noteStates[noteIndex].holdStartAccuracy
        let pointerId = noteStates[noteIndex].holdingPointerId

        noteStates[noteIndex].holdStarted = false
        noteStates[noteIndex].holdingPointerId = nil

        if judgement == .miss {
            noteStates[noteIndex].missed = true
            enqueue(.miss, lane: note.lane, noteTime: releaseTarget, inputTime: audioTime, delta: delta, coverage: 0, isHoldNote: true, noteIndex: noteIndex)
        } else {
            noteStates[noteIndex].hit = true
            let finalAccuracy = min(startAccuracy, RhythmRules.accuracy(judgement))
            enqueue(judgement, lane: note.lane, noteTime: releaseTarget, inputTime: audioTime, delta: delta, coverage: finalAccuracy, isHoldNote: true, noteIndex: noteIndex)
        }

        if let pointerId, var touch = activeTouches[pointerId], touch.noteIndex == noteIndex {
            touch.noteIndex = nil
            activeTouches[pointerId] = touch
        }
        advanceLaneCursor(note.lane)
    }

    private func advanceLaneCursor(_ lane: Int) {
        guard let chart else { return }
        while laneCursors[lane] < chart.lanes[lane].count {
            let index = chart.lanes[lane][laneCursors[lane]]
            if noteStates[index].hit || noteStates[index].missed {
                laneCursors[lane] += 1
            } else {
                break
            }
        }
    }

    private func enqueue(_ judgement: JudgementType, lane: Int, noteTime: Double, inputTime: Double, delta: Double, coverage: Float, isHoldNote: Bool = false, noteIndex: Int, replayable: Bool = true) {
        let comboBeforeHit = combo
        switch judgement {
        case .perfect:
            perfect += 1
            combo += 1
        case .great:
            great += 1
            combo += 1
        case .good, .okay:
            good += 1
            combo += 1
        case .miss:
            miss += 1
            combo = 0
            if comboBeforeHit > 0 { portraitRhythmSoundEffects.play("streakDrop") }
        }
        maxCombo = max(maxCombo, combo)
        score += RhythmRules.score(judgement, comboBeforeHit: comboBeforeHit)
        judgedCount += 1
        accuracyAccumulator += RhythmRules.accuracy(judgement)

        let event = JudgementEvent(
            type: judgement,
            lane: lane,
            noteTimeSeconds: noteTime,
            inputTimeSeconds: inputTime,
            deltaSeconds: delta,
            coverage: coverage,
            detectedDirection: .none
        )
        // A generated timeout is not a physical input. Sending its timestamp
        // can incorrectly regrade an unstarted hold at the server's tail.
        if replayable { replayEvents.append(event) }
        noteStates[noteIndex].visualCompletionTime = inputTime
        noteStates[noteIndex].visualResult = PortraitRhythmVisualJudgment.result(judgement)
        recordPortraitRhythmJudgment(noteIndex: noteIndex, judgement: judgement, time: inputTime, delta: delta)
        effects.append(RhythmEffect(type: judgement, lane: lane, startTime: inputTime, duration: 0.65, isHoldNote: isHoldNote))
        latestJudgement = judgement
        latestDeltaSeconds = delta
        judgementID += 1
        updateHUDSnapshot()
    }

    private var currentAccuracy: Float {
        judgedCount == 0 ? 0 : (accuracyAccumulator / Float(judgedCount)) * 100
    }

    private func resetScore() {
        score = 0
        combo = 0
        maxCombo = 0
        perfect = 0
        great = 0
        good = 0
        miss = 0
        accuracyAccumulator = 0
        judgedCount = 0
    }

    private func resetForRun() {
        guard let chart else { return }
        portraitRhythmJudgments.removeAll(keepingCapacity: true)
        noteStates = Array(repeating: RhythmNoteState(), count: chart.notes.count)
        laneCursors = Array(repeating: 0, count: 4)
        visibleCursors = Array(repeating: 0, count: 4)
        activeTouches.removeAll(keepingCapacity: true)
        activeTouches.reserveCapacity(8)
        lanePresses = Array(repeating: 0, count: 4)
        effects.removeAll(keepingCapacity: true)
        effects.reserveCapacity(32)
        inputEvents.removeAll()
        replayEvents.removeAll(keepingCapacity: true)
        replayEvents.reserveCapacity(chart.notes.count)
        completedRun = nil
        countdownText = nil
        latestJudgement = nil
        latestDeltaSeconds = nil
        shouldPrewarmHitEffects = false
        countdownPreviewStartHostTime = nil
        resetScore()
        updateHUDSnapshot()
    }

    private func updateHUDSnapshot(force: Bool = false) {
        let snapshot = self.snapshot()
        guard snapshot != publishedSnapshot else { return }
        if !force, case .running = state, !snapshot.requiresImmediateHUDPublish(comparedTo: publishedSnapshot) {
            let now = RhythmHostClock.now()
            if lastHUDSnapshotPublishHostTime != 0,
               RhythmHostClock.seconds(from: lastHUDSnapshotPublishHostTime, to: now) < RhythmRules.hudPublishInterval {
                return
            }
        }
        lastHUDSnapshotPublishHostTime = RhythmHostClock.now()
        if AppDiagnostics.isEnabled {
            perfStats.recordHUDPublish()
        }
        publishedSnapshot = snapshot
        // Always go through the main queue, even from the main thread, so snapshots from the
        // render thread and from controls (pause, stop) are applied in the order they were made.
        DispatchQueue.main.async { [weak self] in
            self?.hudSnapshot = snapshot
        }
    }

    private func lane(for x: Float) -> Int {
        min(3, max(0, Int(x * 4)))
    }

    private func currentSongTime() -> Double {
        let now = RhythmHostClock.now()
        guard let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            if case .running = state {
                lastAudioTime = audioClock.fallbackSongTime(hostTime: now)
                return lastAudioTime
            }
            return lastAudioTime
        }
        let audioTime = audioClock.songTime(playerTime: playerTime, renderHostTime: nodeTime.hostTime, nowHostTime: now)
        if audioTime.isFinite {
            lastAudioTime = max(0, audioTime)
        }
        return lastAudioTime
    }

    private func songTime(forInputHostTime hostTime: UInt64, fallbackAudioTime: Double) -> Double {
        audioClock.songTime(forInputHostTime: hostTime, fallbackSongTime: fallbackAudioTime)
    }

    private func visualSongTime(audioTime: Double, at hostTime: UInt64) -> Double {
        guard countdownText != nil, let countdownPreviewStartHostTime else {
            // Until the song is audible the audio clock is pinned at 0 (it subtracts the output
            // latency and can't go negative), which froze the notes for a moment after "GO".
            // Use the host clock from the actual start instead; it reads the same once the song
            // is audible, so the hand-over is seamless.
            if case .running = state, audioTime <= 0, let runStartHostTime {
                return audioClock.hostVisualSongTime(from: runStartHostTime, at: hostTime)
            }
            return audioClock.visualSongTime(forGameplaySongTime: audioTime)
        }
        if let plannedStartHostTime {
            // Count down to the song's planned start (negative until then), corrected for audio
            // output latency and calibration exactly like gameplay, so the notes are where the
            // audio clock will put them. It used to assume the song started
            // countdownPreviewSeconds (3.5 s) after the countdown, but the countdown is 3 s, so
            // every note jumped half a second at "GO".
            return audioClock.hostVisualSongTime(from: plannedStartHostTime, at: hostTime)
        }
        let elapsed = RhythmHostClock.seconds(from: countdownPreviewStartHostTime, to: hostTime)
        return min(0, elapsed - RhythmRules.countdownPreviewSeconds)
    }

    /// Song time to draw notes at: positioned for when the frame reaches the screen rather than
    /// when it was built, and advanced smoothly frame to frame while a run is playing.
    private func visualRenderTime(audioTime: Double, frameHostTime: UInt64, presentationHostTime: UInt64) -> Double {
        guard case .running = state, countdownText == nil else {
            let target = visualSongTime(audioTime: audioTime, at: presentationHostTime)
            if countdownText != nil, countdownPreviewStartHostTime != nil {
                // Countdown preview: keep the visual clock running so it hands over to the run
                // without a jump.
                return visualClock.advance(to: presentationHostTime, target: target)
            }
            visualClock.reset()
            return target
        }
        let leadSeconds = min(0.05, max(0, RhythmHostClock.seconds(from: frameHostTime, to: presentationHostTime)))
        // audioTime was sampled when the frame was built, so the host-clock fallback in
        // visualSongTime is read at the same moment; leadSeconds then moves both to presentation.
        let target = visualSongTime(audioTime: audioTime, at: frameHostTime) + leadSeconds
        return visualClock.advance(to: presentationHostTime, target: target)
    }

    private func cachedAudioURL(for remoteURL: URL) async throws -> URL {
        if remoteURL.isFileURL { return remoteURL }
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let fileName = "rhythm-preview-\(abs(remoteURL.absoluteString.hashValue)).mp3"
        let destination = caches.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: destination.path) {
            return destination
        }
        let (downloaded, response) = try await URLSession.shared.download(from: remoteURL)
        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            throw NSError(
                domain: "RhythmAudio",
                code: httpResponse.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Audio unavailable. Preview download returned HTTP \(httpResponse.statusCode)."]
            )
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: downloaded, to: destination)
        let attributes = try FileManager.default.attributesOfItem(atPath: destination.path)
        let fileSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
        if fileSize == 0 {
            try? FileManager.default.removeItem(at: destination)
            throw NSError(
                domain: "RhythmAudio",
                code: 0,
                userInfo: [NSLocalizedDescriptionKey: "Audio unavailable. Preview download was empty."]
            )
        }
        return destination
    }

}

private struct RhythmEffect {
    let type: JudgementType
    let lane: Int
    let startTime: Double
    let duration: Double
    let isHoldNote: Bool
}

private struct RhythmRenderNote {
    let lane: Int
    let timeSeconds: Double
    let durationSeconds: Double
    let type: NoteType
    let swipeDirection: SwipeDirection
    let activeHitHold: Bool
}

private final class RhythmRenderModel {
    var audioTime = 0.0
    var score = 0
    var combo = 0
    var accuracy: Float = 0
    var state: RhythmSessionState = .idle
    var countdownText: String?
    var latestJudgement: JudgementType?
    var latestDeltaSeconds: Double?
    var lanePresses = Array(repeating: Float(0), count: 4)
    var notes: [RhythmRenderNote] = []
    var effects: [RhythmEffect] = []
    var themeTint = SIMD3<Float>(0.45, 0.55, 1)
    var songDuration = 0.0
    var shouldPrewarmHitEffects = false

    init() {
        notes.reserveCapacity(128)
        effects.reserveCapacity(32)
    }

    func reset(
        audioTime: Double,
        score: Int,
        combo: Int,
        accuracy: Float,
        state: RhythmSessionState,
        countdownText: String?,
        latestJudgement: JudgementType?,
        latestDeltaSeconds: Double?
    ) {
        self.audioTime = audioTime
        self.score = score
        self.combo = combo
        self.accuracy = accuracy
        self.state = state
        self.countdownText = countdownText
        self.latestJudgement = latestJudgement
        self.latestDeltaSeconds = latestDeltaSeconds
        notes.removeAll(keepingCapacity: true)
        effects.removeAll(keepingCapacity: true)
        shouldPrewarmHitEffects = false
    }
}

struct MetalRhythmGameView: UIViewRepresentable {
    let session: MetalRhythmSession
    let imageURLString: String?
    var onRunCompleted: (RhythmRunSummary) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session, imageURLString: imageURLString, onRunCompleted: onRunCompleted)
    }

    func makeUIView(context: Context) -> RhythmMetalLayerView {
        let view = RhythmMetalLayerView()
        view.session = session
        view.renderLoop = context.coordinator.renderLoop
        context.coordinator.imageURLString = imageURLString
        context.coordinator.configure(view: view)
        return view
    }

    func updateUIView(_ uiView: RhythmMetalLayerView, context: Context) {
        context.coordinator.onRunCompleted = onRunCompleted
        context.coordinator.imageURLString = imageURLString
        context.coordinator.recoverRendererIfNeeded(view: uiView)
        context.coordinator.updateBackdropIfNeeded()
    }

    static func dismantleUIView(_ uiView: RhythmMetalLayerView, coordinator: Coordinator) {
        coordinator.renderLoop.stop()
    }

    final class Coordinator: NSObject {
        private enum RendererBuildState {
            case idle
            case building(UInt64)
            case ready

            var traceName: String {
                switch self {
                case .idle:
                    return "idle"
                case .building(let buildID):
                    return "building:\(buildID)"
                case .ready:
                    return "ready"
                }
            }
        }

        let renderLoop: RhythmRenderLoop
        private var renderer: RhythmMetalRenderer?
        private var rendererBuildState = RendererBuildState.idle
        private var rendererBuildID: UInt64 = 0
        var imageURLString: String?
        var onRunCompleted: (RhythmRunSummary) -> Void

        init(session: MetalRhythmSession, imageURLString: String?, onRunCompleted: @escaping (RhythmRunSummary) -> Void) {
            self.renderLoop = RhythmRenderLoop(session: session)
            self.imageURLString = imageURLString
            self.onRunCompleted = onRunCompleted
            super.init()
            renderLoop.onRunCompleted = { [weak self] summary in
                self?.onRunCompleted(summary)
            }
        }

        func configure(view: RhythmMetalLayerView) {
            guard let device = view.metalLayer.device else { return }
            let pixelFormat = view.metalLayer.pixelFormat
            let maximumFPS = UIScreen.main.maximumFramesPerSecond
#if DEBUG
            RhythmLifecycleTelemetry.shared.configureCalled(buildID: rendererBuildID, state: rendererBuildState.traceName)
#endif
            switch rendererBuildState {
            case .ready:
#if DEBUG
                RhythmLifecycleTelemetry.shared.configureSkipped(buildID: rendererBuildID, reason: "ready")
#endif
                return
            case .building(let buildID):
#if DEBUG
                RhythmLifecycleTelemetry.shared.configureSkipped(buildID: buildID, reason: "building")
#endif
                return
            case .idle:
                break
            }

            rendererBuildID += 1
            let buildID = rendererBuildID
            rendererBuildState = .building(buildID)
#if DEBUG
            RhythmLifecycleTelemetry.shared.buildStarted(buildID: buildID, pixelFormat: pixelFormat, maximumFPS: maximumFPS)
#endif
            // Shader compilation + pipeline creation can take 100ms+ on older
            // devices; build the renderer off the main thread so presenting
            // the game doesn't hang the UI. The render loop skips frames until
            // it has a renderer (the view just shows black, behind the loading state).
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let buildStart = CACurrentMediaTime()
                let renderer = RhythmMetalRenderer(device: device, colorPixelFormat: pixelFormat)
                let durationMs = (CACurrentMediaTime() - buildStart) * 1000
#if DEBUG
                RhythmLifecycleTelemetry.shared.buildFinished(buildID: buildID, durationMs: durationMs, success: renderer != nil)
#endif
                DispatchQueue.main.async {
                    guard let self else { return }
                    guard case .building(let currentBuildID) = self.rendererBuildState,
                          currentBuildID == buildID else {
#if DEBUG
                        RhythmLifecycleTelemetry.shared.buildDiscarded(buildID: buildID, currentBuildID: self.rendererBuildID)
#endif
                        return
                    }

                    if let renderer {
                        self.renderer = renderer
                        self.rendererBuildState = .ready
                        self.updateBackdropIfNeeded()
                        self.renderLoop.setRenderer(renderer)
                    } else {
                        self.renderer = nil
                        self.rendererBuildState = .idle
                    }
#if DEBUG
                    RhythmLifecycleTelemetry.shared.buildApplied(buildID: buildID, durationMs: durationMs, success: renderer != nil)
#endif
                }
            }
        }

        func recoverRendererIfNeeded(view: RhythmMetalLayerView) {
            guard case .idle = rendererBuildState else { return }
            configure(view: view)
        }

        func updateBackdropIfNeeded() {
            renderer?.setBackdropImageURLString(imageURLString)
        }
    }
}

/// Drives the rhythm game from a dedicated thread with its own display link, so main-thread work
/// (SwiftUI updates, network callbacks, image decoding) can't make a frame miss its display slot.
final class RhythmRenderLoop: NSObject {
    private let session: MetalRhythmSession
    /// Called on the main thread when a run finishes.
    var onRunCompleted: ((RhythmRunSummary) -> Void)?

    // Shared between the main thread and the render thread; guarded by `lock`.
    private let lock = NSLock()
    private var renderer: RhythmMetalRenderer?
    private weak var metalLayer: CAMetalLayer?
    private var pendingDrawableSize: CGSize?
    private var isAppInForeground = UIApplication.shared.applicationState != .background
    private var isVisible = false
    private var isStopped = false
    private var runLoop: CFRunLoop?

    // Main thread only.
    private var thread: Thread?

    // Set in start() before the thread starts, then render thread only.
    private var maximumFPS = 60
    // Render thread only.
    private var currentFPS = 0
    private let renderModel = RhythmRenderModel()
    private var lifecycleObservers: [NSObjectProtocol] = []

    init(session: MetalRhythmSession) {
        self.session = session
        super.init()
        // GPU work isn't allowed in the background. Only background stops rendering: Control
        // Center or a call banner (inactive, not background) must not freeze the highway while
        // the song keeps playing.
        let center = NotificationCenter.default
        lifecycleObservers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.withLock { self?.isAppInForeground = false }
        })
        lifecycleObservers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.withLock { self?.isAppInForeground = true }
        })
    }

    deinit {
        lifecycleObservers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private func withLock(_ body: () -> Void) {
        lock.lock()
        body()
        lock.unlock()
    }

    fileprivate func setRenderer(_ renderer: RhythmMetalRenderer) {
        withLock { self.renderer = renderer }
    }

    func attach(layer: CAMetalLayer) {
        withLock { metalLayer = layer }
    }

    func setDrawableSize(_ size: CGSize) {
        withLock { pendingDrawableSize = size }
    }

    func setVisible(_ visible: Bool) {
        withLock { isVisible = visible }
    }

    func start() {
        guard thread == nil else { return }
        lock.lock()
        let stopped = isStopped
        lock.unlock()
        guard !stopped else { return }

        // UIScreen is main-thread API; read it here and hand it to the render thread.
        maximumFPS = UIScreen.main.maximumFramesPerSecond
        let newThread = Thread { [weak self] in
            self?.runThread()
        }
        newThread.name = "Rhythm Render"
        newThread.qualityOfService = .userInteractive
        thread = newThread
        newThread.start()
    }

    func stop() {
        lock.lock()
        isStopped = true
        let runLoop = self.runLoop
        lock.unlock()
        guard let runLoop else { return }
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) {
            CFRunLoopStop(CFRunLoopGetCurrent())
        }
        CFRunLoopWakeUp(runLoop)
    }

    private func runThread() {
        let proxy = RhythmDisplayLinkProxy(loop: self)
        let displayLink = CADisplayLink(target: proxy, selector: #selector(RhythmDisplayLinkProxy.tick(_:)))
        applyFrameRate(displayLink, fps: min(60, maximumFPS))
        displayLink.add(to: .current, forMode: .default)

        lock.lock()
        runLoop = CFRunLoopGetCurrent()
        let stopped = isStopped
        lock.unlock()

        if !stopped {
            CFRunLoopRun()
        }
        displayLink.invalidate()
        withLock { runLoop = nil }
    }

    fileprivate func tick(_ displayLink: CADisplayLink) {
        lock.lock()
        let renderer = self.renderer
        let layer = self.metalLayer
        // Apply a new size whenever there's a layer, even if this frame isn't rendered, so a size
        // from layout isn't lost while the renderer is still being built.
        let newDrawableSize = layer != nil ? pendingDrawableSize : nil
        if layer != nil {
            pendingDrawableSize = nil
        }
        let shouldRender = isAppInForeground && isVisible && !isStopped
        lock.unlock()

        if let layer, let newDrawableSize, newDrawableSize.width > 0, newDrawableSize.height > 0 {
            layer.drawableSize = newDrawableSize
        }
        guard shouldRender, let renderer, let layer else { return }
        let drawableSize = layer.drawableSize
        guard drawableSize.width > 0, drawableSize.height > 0 else { return }

        let presentationHostTime = RhythmHostClock.hostTime(forMediaTime: displayLink.targetTimestamp)
        autoreleasepool {
            renderer.profiler.beginFrame(targetFPS: renderer.targetFPS)
            session.advanceFrame(into: renderModel, presentationHostTime: presentationHostTime)
            renderer.profiler.markAdvanceComplete()
            renderer.draw(model: renderModel, layer: layer, drawableSize: drawableSize)
        }

        if renderer.targetFPS != currentFPS {
            applyFrameRate(displayLink, fps: renderer.targetFPS)
        }
        if let summary = session.pollCompletedRun() {
            DispatchQueue.main.async { [weak self] in
                self?.onRunCompleted?(summary)
            }
        }
    }

    private func applyFrameRate(_ displayLink: CADisplayLink, fps: Int) {
        currentFPS = fps
        let rate = Float(max(1, fps))
        displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, rate), maximum: rate, preferred: rate)
    }
}

/// CADisplayLink retains its target; this keeps the render loop from being retained by its own link.
private final class RhythmDisplayLinkProxy: NSObject {
    weak var loop: RhythmRenderLoop?

    init(loop: RhythmRenderLoop) {
        self.loop = loop
    }

    @objc func tick(_ displayLink: CADisplayLink) {
        loop?.tick(displayLink)
    }
}

final class RhythmMetalLayerView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }

    var metalLayer: CAMetalLayer {
        layer as! CAMetalLayer
    }

    weak var session: MetalRhythmSession?
    var renderLoop: RhythmRenderLoop?
    private var touchPointerIds: [UITouch: Int] = [:]
    private var nextPointerId = 0
    private let landscapeHighwayOverscan: CGFloat = 1.02

    override init(frame: CGRect) {
        super.init(frame: frame)
        metalLayer.device = MTLCreateSystemDefaultDevice()
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = true
        metalLayer.maximumDrawableCount = 3
        backgroundColor = .black
        isOpaque = true
        isMultipleTouchEnabled = true
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let renderLoop else { return }
        if let window {
            contentScaleFactor = window.screen.nativeScale
            metalLayer.contentsScale = window.screen.nativeScale
            renderLoop.attach(layer: metalLayer)
            updateDrawableSize()
            renderLoop.setVisible(true)
            renderLoop.start()
        } else {
            renderLoop.setVisible(false)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateDrawableSize()
    }

    private func updateDrawableSize() {
        let scale = window?.screen.nativeScale ?? contentScaleFactor
        renderLoop?.setDrawableSize(CGSize(width: bounds.width * scale, height: bounds.height * scale))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        handle(touches, phase: 0)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        handle(touches, phase: 1)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        handle(touches, phase: 2)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        handle(touches, phase: 2)
    }

    private func handle(_ touches: Set<UITouch>, phase: Int) {
        guard let session else { return }
        for touch in touches {
            let pointerId: Int
            if phase == 0 {
                pointerId = nextPointerId
                nextPointerId += 1
                touchPointerIds[touch] = pointerId
            } else {
                pointerId = touchPointerIds[touch] ?? 0
            }

            let point = touch.location(in: self)
            let normalizedX = highwayNormalizedX(for: point.x)
            let normalizedY = Float(point.y / max(1, bounds.height))
            // Judge the touch by when it happened, not when this handler ran: touches can be
            // delivered a while after the finger landed if the main thread is busy.
            // touch.timestamp uses the same uptime clock as CACurrentMediaTime().
            let now = RhythmHostClock.now()
            let touchAge = CACurrentMediaTime() - touch.timestamp
            let hostTime = touchAge > 0 && touchAge < 0.25
                ? now - RhythmHostClock.ticks(forSeconds: touchAge)
                : now

            if phase == 0 {
                session.queueInput(RhythmInputEvent(phase: .down, pointerId: pointerId, x: normalizedX, y: normalizedY, hostTime: hostTime))
            } else if phase == 1 {
                session.queueInput(RhythmInputEvent(phase: .move, pointerId: pointerId, x: normalizedX, y: normalizedY, hostTime: hostTime))
            } else {
                session.queueInput(RhythmInputEvent(phase: .up, pointerId: pointerId, x: normalizedX, y: normalizedY, hostTime: hostTime))
                touchPointerIds.removeValue(forKey: touch)
            }
        }
    }

    private func highwayNormalizedX(for screenX: CGFloat) -> Float {
        let width = max(1, bounds.width)
        let height = max(1, bounds.height)
        guard width > height else {
            return Float(screenX / width)
        }

        let activeWidth = min(width, height * landscapeHighwayOverscan)
        let activeLeft = (width - activeWidth) * 0.5
        return Float((screenX - activeLeft) / activeWidth)
    }
}

private struct RhythmVertex {
    var position: SIMD2<Float>
    var color: SIMD4<Float>
    var emissive: Float = 0
}

private struct RhythmDiamondInstance {
    var top: SIMD2<Float>
    var left: SIMD2<Float>
    var right: SIMD2<Float>
    var bottom: SIMD2<Float>
    var topColor: SIMD4<Float>
    var bottomColor: SIMD4<Float>
    var emissive: Float
}

private struct RhythmParticleInstance {
    var center: SIMD2<Float>
    var halfSize: SIMD2<Float>
    var color: SIMD4<Float>
    var emissive: Float
    var rotation: Float
}

private struct RhythmStaticStageKey: Equatable {
    let aspectBucket: Int
    let tintRedBucket: Int
    let tintGreenBucket: Int
    let tintBlueBucket: Int

    init(aspect: Float, tint: SIMD3<Float>) {
        aspectBucket = Int((aspect * 1_000).rounded())
        tintRedBucket = Int((tint.x * 255).rounded())
        tintGreenBucket = Int((tint.y * 255).rounded())
        tintBlueBucket = Int((tint.z * 255).rounded())
    }
}

private struct RhythmFrameProfile {
    var advanceMs: Double = 0
    var buildMs: Double = 0
    var drawableWaitMs: Double = 0
    var inFlightWaitMs: Double = 0
    var encodeMs: Double = 0
    var sceneEncodeMs: Double = 0
    var bloomEncodeMs: Double = 0
    var compositeEncodeMs: Double = 0
    var frameMs: Double = 0
    var visibleNotes: Int = 0
    var vertices: Int = 0
}

private final class RhythmFrameProfiler {
    private var frameStart = CACurrentMediaTime()
    private var advanceStart = CACurrentMediaTime()
    private var buildStart = CACurrentMediaTime()
    private var drawableStart = CACurrentMediaTime()
    private var encodeStart = CACurrentMediaTime()
    private var targetMs = 16.7
    private var frames = Array(repeating: RhythmFrameProfile(), count: 300)
    private var frameIndex = 0
    private var current = RhythmFrameProfile()
    private var lastSlowFrameLog = CACurrentMediaTime()

    func beginFrame(targetFPS: Int) {
        frameStart = CACurrentMediaTime()
        advanceStart = frameStart
        targetMs = 1000.0 / Double(max(1, targetFPS))
        current = RhythmFrameProfile()
    }

    func markAdvanceComplete() {
        current.advanceMs = (CACurrentMediaTime() - advanceStart) * 1000
    }

    func beginBuild() {
        buildStart = CACurrentMediaTime()
    }

    func endBuild(visibleNotes: Int, vertices: Int) {
        current.buildMs = (CACurrentMediaTime() - buildStart) * 1000
        current.visibleNotes = visibleNotes
        current.vertices = vertices
    }

    func beginDrawableWait() {
        drawableStart = CACurrentMediaTime()
    }

    func endDrawableWait() {
        current.drawableWaitMs = (CACurrentMediaTime() - drawableStart) * 1000
    }

    func setInFlightWait(ms: Double) {
        current.inFlightWaitMs = ms
    }

    func beginEncode() {
        encodeStart = CACurrentMediaTime()
    }

    func endEncode() {
        current.encodeMs = (CACurrentMediaTime() - encodeStart) * 1000
    }

    func setEncodeBreakdown(sceneMs: Double, bloomMs: Double, compositeMs: Double) {
        current.sceneEncodeMs = sceneMs
        current.bloomEncodeMs = bloomMs
        current.compositeEncodeMs = compositeMs
    }

    func endFrame() -> RhythmFrameProfile {
        current.frameMs = (CACurrentMediaTime() - frameStart) * 1000
        frames[frameIndex] = current
        frameIndex = (frameIndex + 1) % frames.count
#if DEBUG
        if current.frameMs > targetMs * 1.2 {
            let now = CACurrentMediaTime()
            if RhythmDebugLogging.framePrintsEnabled, now - lastSlowFrameLog > 1 {
                lastSlowFrameLog = now
                print(String(format: "[RhythmFrame] slow %.1fms advance %.1f build %.1f drawable %.1f encode %.1f notes %d vertices %d", current.frameMs, current.advanceMs, current.buildMs, current.drawableWaitMs, current.encodeMs, current.visibleNotes, current.vertices))
            }
        }
#endif
        return current
    }
}

#if DEBUG
private struct RhythmTraceTelemetry {
    let frameID: UInt64
    let profile: RhythmFrameProfile
    let commitTime: CFTimeInterval
    let bloomEnabled: Bool
}

private final class RhythmLifecycleTelemetry {
    static let shared = RhythmLifecycleTelemetry()

    private let logger = Logger(subsystem: "TuneTown", category: "RhythmLifecycle")
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "PointsOfInterest")

    private init() {}

    func configureCalled(buildID: UInt64, state: String) {
        signposter.emitEvent("RhythmRendererConfigure", "build=\(buildID) state=\(state)")
        logger.notice("RhythmRendererConfigure build=\(buildID, privacy: .public) state=\(state, privacy: .public)")
    }

    func configureSkipped(buildID: UInt64, reason: String) {
        signposter.emitEvent("RhythmRendererConfigureSkipped", "build=\(buildID) reason=\(reason)")
        logger.notice("RhythmRendererConfigureSkipped build=\(buildID, privacy: .public) reason=\(reason, privacy: .public)")
    }

    func buildStarted(buildID: UInt64, pixelFormat: MTLPixelFormat, maximumFPS: Int) {
        signposter.emitEvent("RhythmRendererBuildStarted", "build=\(buildID) pixel_format=\(pixelFormat.rawValue) maximum_fps=\(maximumFPS)")
        logger.notice("RhythmRendererBuildStarted build=\(buildID, privacy: .public) pixel_format=\(pixelFormat.rawValue, privacy: .public) maximum_fps=\(maximumFPS, privacy: .public)")
    }

    func buildFinished(buildID: UInt64, durationMs: Double, success: Bool) {
        signposter.emitEvent("RhythmRendererBuildFinished", "build=\(buildID) duration_ms=\(durationMs) success=\(success ? 1 : 0)")
        logger.notice("RhythmRendererBuildFinished build=\(buildID, privacy: .public) duration_ms=\(durationMs, privacy: .public) success=\(success ? 1 : 0, privacy: .public)")
    }

    func buildApplied(buildID: UInt64, durationMs: Double, success: Bool) {
        signposter.emitEvent("RhythmRendererBuildApplied", "build=\(buildID) duration_ms=\(durationMs) success=\(success ? 1 : 0)")
        logger.notice("RhythmRendererBuildApplied build=\(buildID, privacy: .public) duration_ms=\(durationMs, privacy: .public) success=\(success ? 1 : 0, privacy: .public)")
    }

    func buildDiscarded(buildID: UInt64, currentBuildID: UInt64) {
        signposter.emitEvent("RhythmRendererBuildDiscarded", "build=\(buildID) current_build=\(currentBuildID)")
        logger.notice("RhythmRendererBuildDiscarded build=\(buildID, privacy: .public) current_build=\(currentBuildID, privacy: .public)")
    }

    func rendererInit(durationMs: Double, shaderMs: Double, pipelineMs: Double, bufferMs: Double, success: Bool) {
        signposter.emitEvent("RhythmRendererInit", "duration_ms=\(durationMs) shader_ms=\(shaderMs) pipeline_ms=\(pipelineMs) buffer_ms=\(bufferMs) success=\(success ? 1 : 0)")
        logger.notice("RhythmRendererInit duration_ms=\(durationMs, privacy: .public) shader_ms=\(shaderMs, privacy: .public) pipeline_ms=\(pipelineMs, privacy: .public) buffer_ms=\(bufferMs, privacy: .public) success=\(success ? 1 : 0, privacy: .public)")
    }

    func targetResize(width: Int, height: Int, bloomWidth: Int, bloomHeight: Int, pixelFormat: MTLPixelFormat, success: Bool) {
        signposter.emitEvent("RhythmRenderTargetResize", "width=\(width) height=\(height) bloom_width=\(bloomWidth) bloom_height=\(bloomHeight) pixel_format=\(pixelFormat.rawValue) success=\(success ? 1 : 0)")
        logger.notice("RhythmRenderTargetResize width=\(width, privacy: .public) height=\(height, privacy: .public) bloom_width=\(bloomWidth, privacy: .public) bloom_height=\(bloomHeight, privacy: .public) pixel_format=\(pixelFormat.rawValue, privacy: .public) success=\(success ? 1 : 0, privacy: .public)")
    }
}

private final class RhythmTraceLogger {
    private let logger = Logger(subsystem: "TuneTown", category: "RhythmTrace")
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "PointsOfInterest")
    private var lastSummaryTime = CACurrentMediaTime()
    private var frameCount = 0
    private var completedCount = 0
    private var slowFrameCount = 0
    private var totalCPUFrameMs = 0.0
    private var totalAdvanceMs = 0.0
    private var totalBuildMs = 0.0
    private var totalEncodeMs = 0.0
    private var totalSceneEncodeMs = 0.0
    private var totalBloomEncodeMs = 0.0
    private var totalCompositeEncodeMs = 0.0
    private var totalDrawableWaitMs = 0.0
    private var totalCommandBufferMs = 0.0
    private var totalGPUMs = 0.0
    private var maxCPUFrameMs = 0.0
    private var maxCommandBufferMs = 0.0
    private var maxGPUMs = 0.0
    private var maxVisibleNotes = 0
    private var maxVertices = 0

    func recordCompletion(_ telemetry: RhythmTraceTelemetry, commandBuffer: MTLCommandBuffer) {
        let completionTime = CACurrentMediaTime()
        let commandBufferMs = max(0, (completionTime - telemetry.commitTime) * 1000)
        let gpuMs: Double
        if commandBuffer.gpuEndTime >= commandBuffer.gpuStartTime, commandBuffer.gpuEndTime > 0 {
            gpuMs = (commandBuffer.gpuEndTime - commandBuffer.gpuStartTime) * 1000
        } else {
            gpuMs = 0
        }
        let status = Self.statusName(commandBuffer.status)
        let errorCode = (commandBuffer.error as NSError?)?.code ?? 0
        let profile = telemetry.profile

        signposter.emitEvent(
            "RhythmTraceFrame",
            "frame=\(telemetry.frameID) cpu_ms=\(profile.frameMs) advance_ms=\(profile.advanceMs) build_ms=\(profile.buildMs) encode_ms=\(profile.encodeMs) scene_encode_ms=\(profile.sceneEncodeMs) bloom_encode_ms=\(profile.bloomEncodeMs) composite_encode_ms=\(profile.compositeEncodeMs) drawable_wait_ms=\(profile.drawableWaitMs) command_buffer_ms=\(commandBufferMs) gpu_ms=\(gpuMs) notes=\(profile.visibleNotes) vertices=\(profile.vertices) bloom=\(telemetry.bloomEnabled ? 1 : 0) status=\(status) error=\(errorCode)"
        )
        logger.info("RhythmTraceFrame frame=\(telemetry.frameID, privacy: .public) cpu_ms=\(profile.frameMs, privacy: .public) advance_ms=\(profile.advanceMs, privacy: .public) build_ms=\(profile.buildMs, privacy: .public) encode_ms=\(profile.encodeMs, privacy: .public) scene_encode_ms=\(profile.sceneEncodeMs, privacy: .public) bloom_encode_ms=\(profile.bloomEncodeMs, privacy: .public) composite_encode_ms=\(profile.compositeEncodeMs, privacy: .public) drawable_wait_ms=\(profile.drawableWaitMs, privacy: .public) command_buffer_ms=\(commandBufferMs, privacy: .public) gpu_ms=\(gpuMs, privacy: .public) notes=\(profile.visibleNotes, privacy: .public) vertices=\(profile.vertices, privacy: .public) bloom=\(telemetry.bloomEnabled ? 1 : 0, privacy: .public) status=\(status, privacy: .public) error=\(errorCode, privacy: .public)")

        frameCount += 1
        completedCount += commandBuffer.status == .completed ? 1 : 0
        totalCPUFrameMs += profile.frameMs
        totalAdvanceMs += profile.advanceMs
        totalBuildMs += profile.buildMs
        totalEncodeMs += profile.encodeMs
        totalSceneEncodeMs += profile.sceneEncodeMs
        totalBloomEncodeMs += profile.bloomEncodeMs
        totalCompositeEncodeMs += profile.compositeEncodeMs
        totalDrawableWaitMs += profile.drawableWaitMs
        totalCommandBufferMs += commandBufferMs
        totalGPUMs += gpuMs
        maxCPUFrameMs = max(maxCPUFrameMs, profile.frameMs)
        maxCommandBufferMs = max(maxCommandBufferMs, commandBufferMs)
        maxGPUMs = max(maxGPUMs, gpuMs)
        maxVisibleNotes = max(maxVisibleNotes, profile.visibleNotes)
        maxVertices = max(maxVertices, profile.vertices)

        if profile.frameMs > 16.67 {
            slowFrameCount += 1
        }

        let now = CACurrentMediaTime()
        guard now - lastSummaryTime >= 1 else { return }
        let samples = max(1, frameCount)
        let summaryFrameCount = frameCount
        let summaryCompletedCount = completedCount
        let summarySlowFrameCount = slowFrameCount
        let summaryMaxCPUFrameMs = maxCPUFrameMs
        let summaryMaxCommandBufferMs = maxCommandBufferMs
        let summaryMaxGPUMs = maxGPUMs
        let summaryMaxVisibleNotes = maxVisibleNotes
        let summaryMaxVertices = maxVertices
        let avgCPUFrameMs = totalCPUFrameMs / Double(samples)
        let avgAdvanceMs = totalAdvanceMs / Double(samples)
        let avgBuildMs = totalBuildMs / Double(samples)
        let avgEncodeMs = totalEncodeMs / Double(samples)
        let avgSceneEncodeMs = totalSceneEncodeMs / Double(samples)
        let avgBloomEncodeMs = totalBloomEncodeMs / Double(samples)
        let avgCompositeEncodeMs = totalCompositeEncodeMs / Double(samples)
        let avgDrawableWaitMs = totalDrawableWaitMs / Double(samples)
        let avgCommandBufferMs = totalCommandBufferMs / Double(samples)
        let avgGPUMs = totalGPUMs / Double(samples)
        signposter.emitEvent(
            "RhythmTraceSummary",
            "frames=\(summaryFrameCount) completed=\(summaryCompletedCount) slow_60hz=\(summarySlowFrameCount) avg_cpu_ms=\(avgCPUFrameMs) max_cpu_ms=\(summaryMaxCPUFrameMs) avg_advance_ms=\(avgAdvanceMs) avg_build_ms=\(avgBuildMs) avg_encode_ms=\(avgEncodeMs) avg_scene_encode_ms=\(avgSceneEncodeMs) avg_bloom_encode_ms=\(avgBloomEncodeMs) avg_composite_encode_ms=\(avgCompositeEncodeMs) avg_drawable_wait_ms=\(avgDrawableWaitMs) avg_command_buffer_ms=\(avgCommandBufferMs) max_command_buffer_ms=\(summaryMaxCommandBufferMs) avg_gpu_ms=\(avgGPUMs) max_gpu_ms=\(summaryMaxGPUMs) max_notes=\(summaryMaxVisibleNotes) max_vertices=\(summaryMaxVertices)"
        )
        logger.info("RhythmTraceSummary frames=\(self.frameCount, privacy: .public) completed=\(self.completedCount, privacy: .public) slow_60hz=\(self.slowFrameCount, privacy: .public) avg_cpu_ms=\(self.totalCPUFrameMs / Double(samples), privacy: .public) max_cpu_ms=\(self.maxCPUFrameMs, privacy: .public) avg_advance_ms=\(self.totalAdvanceMs / Double(samples), privacy: .public) avg_build_ms=\(self.totalBuildMs / Double(samples), privacy: .public) avg_encode_ms=\(self.totalEncodeMs / Double(samples), privacy: .public) avg_scene_encode_ms=\(self.totalSceneEncodeMs / Double(samples), privacy: .public) avg_bloom_encode_ms=\(self.totalBloomEncodeMs / Double(samples), privacy: .public) avg_composite_encode_ms=\(self.totalCompositeEncodeMs / Double(samples), privacy: .public) avg_drawable_wait_ms=\(self.totalDrawableWaitMs / Double(samples), privacy: .public) avg_command_buffer_ms=\(self.totalCommandBufferMs / Double(samples), privacy: .public) max_command_buffer_ms=\(self.maxCommandBufferMs, privacy: .public) avg_gpu_ms=\(self.totalGPUMs / Double(samples), privacy: .public) max_gpu_ms=\(self.maxGPUMs, privacy: .public) max_notes=\(self.maxVisibleNotes, privacy: .public) max_vertices=\(self.maxVertices, privacy: .public)")
        resetSummary(now: now)
    }

    private func resetSummary(now: CFTimeInterval) {
        lastSummaryTime = now
        frameCount = 0
        completedCount = 0
        slowFrameCount = 0
        totalCPUFrameMs = 0
        totalAdvanceMs = 0
        totalBuildMs = 0
        totalEncodeMs = 0
        totalSceneEncodeMs = 0
        totalBloomEncodeMs = 0
        totalCompositeEncodeMs = 0
        totalDrawableWaitMs = 0
        totalCommandBufferMs = 0
        totalGPUMs = 0
        maxCPUFrameMs = 0
        maxCommandBufferMs = 0
        maxGPUMs = 0
        maxVisibleNotes = 0
        maxVertices = 0
    }

    private static func statusName(_ status: MTLCommandBufferStatus) -> String {
        switch status {
        case .notEnqueued: return "notEnqueued"
        case .enqueued: return "enqueued"
        case .committed: return "committed"
        case .scheduled: return "scheduled"
        case .completed: return "completed"
        case .error: return "error"
        @unknown default: return "unknown"
        }
    }
}
#endif

private struct RhythmTextKey: Hashable {
    let text: String
    let xBits: Int
    let yBits: Int
    let scaleBits: Int
    let rBits: Int
    let gBits: Int
    let bBits: Int
    let aBits: Int
    let emissiveBits: Int

    init(_ text: String, x: Float, y: Float, scale: Float, color: SIMD4<Float>, emissive: Float) {
        self.text = text.uppercased()
        self.xBits = Int((x * 10_000).rounded())
        self.yBits = Int((y * 10_000).rounded())
        self.scaleBits = Int((scale * 10_000).rounded())
        self.rBits = Int((color.x * 1_000).rounded())
        self.gBits = Int((color.y * 1_000).rounded())
        self.bBits = Int((color.z * 1_000).rounded())
        self.aBits = Int((color.w * 1_000).rounded())
        self.emissiveBits = Int((emissive * 1_000).rounded())
    }
}

private enum RhythmTextStyle {
    static let cellWidth: Float = 0.74
    static let cellHeight: Float = 0.88
    static let characterAdvance: Float = 5.55
    static let spaceAdvance: Float = 3.15
    static let rowSlant: Float = 0.10
    static let shadowOffset: Float = 0.20
}

private final class RhythmTextMeshCache {
    private var meshes: [RhythmTextKey: [RhythmVertex]] = [:]
    private var order: [RhythmTextKey] = []
    private let maxEntries = 256

    func appendText(
        _ text: String,
        x: Float,
        y: Float,
        scale: Float,
        color: SIMD4<Float>,
        emissive: Float,
        glyphs: [Character: [Int]],
        vertices: inout [RhythmVertex],
        makeQuad: (inout [RhythmVertex], Float, Float, Float, Float, SIMD4<Float>, Float) -> Void
    ) {
        let key = RhythmTextKey(text, x: x, y: y, scale: scale, color: color, emissive: emissive)
        if let mesh = meshes[key] {
            vertices.append(contentsOf: mesh)
            return
        }

        var mesh: [RhythmVertex] = []
        mesh.reserveCapacity(text.count * 7 * 5 * 18)
        var cursor = x
        for character in key.text {
            if character == " " {
                cursor += scale * RhythmTextStyle.spaceAdvance
                continue
            }
            guard let rows = glyphs[character] else {
                cursor += scale * RhythmTextStyle.spaceAdvance
                continue
            }
            for (rowIndex, row) in rows.enumerated() {
                let rowSlant = Float(rowIndex) * scale * RhythmTextStyle.rowSlant
                for column in 0..<5 where (row & (1 << (4 - column))) != 0 {
                    let glyphX = cursor + Float(column) * scale + rowSlant
                    let glyphY = y - Float(rowIndex) * scale
                    let shadowColor = SIMD4<Float>(0, 0, 0, color.w * 0.42)
                    let faceLift = 0.15 * max(0, 1 - Float(rowIndex) / 6)
                    let faceColor = SIMD4<Float>(
                        min(1, color.x + faceLift),
                        min(1, color.y + faceLift),
                        min(1, color.z + faceLift),
                        color.w
                    )
                    makeQuad(
                        &mesh,
                        glyphX + scale * RhythmTextStyle.shadowOffset,
                        glyphY - scale * RhythmTextStyle.shadowOffset,
                        scale * RhythmTextStyle.cellWidth,
                        scale * RhythmTextStyle.cellHeight,
                        shadowColor,
                        0
                    )
                    makeQuad(
                        &mesh,
                        glyphX,
                        glyphY,
                        scale * RhythmTextStyle.cellWidth,
                        scale * RhythmTextStyle.cellHeight,
                        faceColor,
                        emissive
                    )
                }
            }
            cursor += scale * RhythmTextStyle.characterAdvance
        }

        if meshes.count >= maxEntries, let first = order.first {
            meshes.removeValue(forKey: first)
            order.removeFirst()
        }
        meshes[key] = mesh
        order.append(key)
        vertices.append(contentsOf: mesh)
    }
}

private enum RhythmVisualTuning {
    static let maxVertices = 24_000
    static let bloomScale = 4
    static let bloomBlurIterations = 2
    static let bloomThreshold: Float = 0.035
    static let bloomIntensity: Float = 1.12
    static let noteBorderScale: Float = 1.045
    static let noteEmissiveScale: Float = 0.58
    static let swipeMarkerAlpha: Float = 0.92
    static let holdScanStripeCount = 3
    static let holdScanStripesEnabled = false
    static let stageMotionEnabled = false
    static let missReceptorFeedbackEnabled = false
    static let holdMissReceptorFeedbackEnabled = false
    static let stageScanBandCount = 8
    static let stageScanSpeed: Float = 0.64
    static let judgementTextBaseScale: Float = 0.030
    static let vertexCapLogInterval: CFTimeInterval = 1.0
}

private struct RhythmQuality {
    var targetFPS: Int
    var bloomEnabled: Bool
    var bloomBlurIterations: Int
    var maxParticlesPerHit: Int
    var maxVertices: Int

    static func initial(device: MTLDevice?, maximumFPS: Int) -> RhythmQuality {
        let supportsHighRefreshBloom: Bool
        if let device {
            supportsHighRefreshBloom = device.supportsFamily(.apple8)
        } else {
            supportsHighRefreshBloom = false
        }

        let targetFPS = maximumFPS >= 120 && supportsHighRefreshBloom ? 120 : 60
        return RhythmQuality(
            targetFPS: min(maximumFPS, targetFPS),
            bloomEnabled: supportsHighRefreshBloom,
            bloomBlurIterations: supportsHighRefreshBloom ? RhythmVisualTuning.bloomBlurIterations : 0,
            maxParticlesPerHit: supportsHighRefreshBloom ? 18 : 8,
            maxVertices: RhythmVisualTuning.maxVertices
        )
    }
}

private struct RhythmBloomUniforms {
    var texelSize: SIMD2<Float>
    var direction: SIMD2<Float>
    var intensity: Float
    var threshold: Float
}

private struct RhythmBackdropUniforms {
    var textureSize: SIMD2<Float>
    var drawableSize: SIMD2<Float>
    var tint: SIMD3<Float>
    var opacity: Float
}

private struct RhythmShaderFunctions {
    let rhythmVertex: MTLFunction
    let diamondInstanceVertex: MTLFunction
    let particleInstanceVertex: MTLFunction
    let rhythmFragment: MTLFunction
    let fullscreenVertex: MTLFunction
    let backdropFragment: MTLFunction
    let bloomDownsample: MTLFunction
    let bloomBlur: MTLFunction
    let bloomComposite: MTLFunction

    init?(library: MTLLibrary) {
        guard let rhythmVertex = library.makeFunction(name: "rhythm_vertex"),
              let diamondInstanceVertex = library.makeFunction(name: "rhythm_diamond_instance_vertex"),
              let particleInstanceVertex = library.makeFunction(name: "rhythm_particle_instance_vertex"),
              let rhythmFragment = library.makeFunction(name: "rhythm_fragment"),
              let fullscreenVertex = library.makeFunction(name: "rhythm_fullscreen_vertex"),
              let backdropFragment = library.makeFunction(name: "rhythm_backdrop_fragment"),
              let bloomDownsample = library.makeFunction(name: "rhythm_bloom_downsample"),
              let bloomBlur = library.makeFunction(name: "rhythm_bloom_blur"),
              let bloomComposite = library.makeFunction(name: "rhythm_bloom_composite") else {
            return nil
        }

        self.rhythmVertex = rhythmVertex
        self.diamondInstanceVertex = diamondInstanceVertex
        self.particleInstanceVertex = particleInstanceVertex
        self.rhythmFragment = rhythmFragment
        self.fullscreenVertex = fullscreenVertex
        self.backdropFragment = backdropFragment
        self.bloomDownsample = bloomDownsample
        self.bloomBlur = bloomBlur
        self.bloomComposite = bloomComposite
    }
}

private final class RhythmPostProcessTargets {
    private(set) var width = 0
    private(set) var height = 0
    private(set) var bloomWidth = 0
    private(set) var bloomHeight = 0
    private var scenePixelFormat: MTLPixelFormat = .bgra8Unorm

    var sceneTexture: MTLTexture?
    var brightTexture: MTLTexture?
    var bloomA: MTLTexture?
    var bloomB: MTLTexture?

    func resizeIfNeeded(device: MTLDevice, drawableSize: CGSize, scenePixelFormat: MTLPixelFormat) -> Bool {
        let nextWidth = max(1, Int(drawableSize.width.rounded(.toNearestOrAwayFromZero)))
        let nextHeight = max(1, Int(drawableSize.height.rounded(.toNearestOrAwayFromZero)))
        let nextBloomWidth = max(1, nextWidth / RhythmVisualTuning.bloomScale)
        let nextBloomHeight = max(1, nextHeight / RhythmVisualTuning.bloomScale)

        guard nextWidth != width ||
              nextHeight != height ||
              nextBloomWidth != bloomWidth ||
              nextBloomHeight != bloomHeight ||
              scenePixelFormat != self.scenePixelFormat else {
            return sceneTexture != nil && brightTexture != nil && bloomA != nil && bloomB != nil
        }

        width = nextWidth
        height = nextHeight
        bloomWidth = nextBloomWidth
        bloomHeight = nextBloomHeight
        self.scenePixelFormat = scenePixelFormat

        sceneTexture = makeTexture(
            device: device,
            width: width,
            height: height,
            pixelFormat: scenePixelFormat,
            label: "Rhythm Scene"
        )
        brightTexture = makeTexture(
            device: device,
            width: width,
            height: height,
            pixelFormat: .rgba16Float,
            label: "Rhythm Bright"
        )
        bloomA = makeTexture(
            device: device,
            width: bloomWidth,
            height: bloomHeight,
            pixelFormat: .rgba16Float,
            label: "Rhythm Bloom A"
        )
        bloomB = makeTexture(
            device: device,
            width: bloomWidth,
            height: bloomHeight,
            pixelFormat: .rgba16Float,
            label: "Rhythm Bloom B"
        )

        let success = sceneTexture != nil && brightTexture != nil && bloomA != nil && bloomB != nil
#if DEBUG
        RhythmLifecycleTelemetry.shared.targetResize(
            width: width,
            height: height,
            bloomWidth: bloomWidth,
            bloomHeight: bloomHeight,
            pixelFormat: scenePixelFormat,
            success: success
        )
#endif
        return success
    }

    func makeScenePassDescriptor() -> MTLRenderPassDescriptor? {
        guard let sceneTexture, let brightTexture else { return nil }
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = sceneTexture
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        descriptor.colorAttachments[1].texture = brightTexture
        descriptor.colorAttachments[1].loadAction = .clear
        descriptor.colorAttachments[1].storeAction = .store
        descriptor.colorAttachments[1].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        return descriptor
    }

    func makePassDescriptor(texture: MTLTexture) -> MTLRenderPassDescriptor {
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = texture
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        return descriptor
    }

    private func makeTexture(device: MTLDevice, width: Int, height: Int, pixelFormat: MTLPixelFormat, label: String) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: pixelFormat,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        let texture = device.makeTexture(descriptor: descriptor)
        texture?.label = label
        return texture
    }
}

/// A scene pipeline in two variants: one that also writes the bloom "bright" target, and one that
/// writes only the drawable, used to draw straight to the screen when bloom is off.
private struct RhythmPipelinePair {
    let bloom: MTLRenderPipelineState
    let direct: MTLRenderPipelineState?

    func state(direct useDirect: Bool) -> MTLRenderPipelineState {
        useDirect ? (direct ?? bloom) : bloom
    }
}

/// This frame's dynamic geometry, already copied into the in-flight buffers.
private struct RhythmSceneGeometry {
    let vertexBuffer: MTLBuffer
    let vertexCount: Int
    let foregroundStart: Int
    let diamondInstanceBuffer: MTLBuffer
    let diamondInstanceCount: Int
    let particleInstanceBuffer: MTLBuffer
    let particleInstanceCount: Int
}

private final class RhythmMetalRenderer {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let scenePipeline: RhythmPipelinePair
    private let diamondInstancePipeline: RhythmPipelinePair
    private let particleInstancePipeline: RhythmPipelinePair
    private let backdropPipeline: RhythmPipelinePair
    private let downsamplePipeline: MTLRenderPipelineState
    private let blurPipeline: MTLRenderPipelineState
    private let compositePipeline: MTLRenderPipelineState
    private let targets = RhythmPostProcessTargets()
    private lazy var textureLoader = MTKTextureLoader(device: device)
    private var backdropURLString: String?
    private var loadingBackdropURLString: String?
    private var backdropLoadGeneration: UInt64 = 0
    // Set on the main thread, read by the render thread; guarded by backdropLock.
    private var backdropTexture: MTLTexture?
    private let backdropLock = NSLock()
    private var dynamicBuffers: [MTLBuffer] = []
    private var diamondInstanceBuffers: [MTLBuffer] = []
    private var particleInstanceBuffers: [MTLBuffer] = []
    private let inFlightSemaphore = DispatchSemaphore(value: 3)
    private var bufferIndex = 0
    private var quality: RhythmQuality
    private var slowQualityFrameCount = 0
    private var vertices: [RhythmVertex] = []
    private var diamondInstances: [RhythmDiamondInstance] = []
    private var particleInstances: [RhythmParticleInstance] = []
    private var staticStageVertices: [RhythmVertex] = []
    private var staticStageOverlayVertices: [RhythmVertex] = []
    private var staticStageBuffer: MTLBuffer?
    private var staticStageOverlayBuffer: MTLBuffer?
    private var staticStageVertexCount = 0
    private var staticStageOverlayVertexCount = 0
    private var staticStageKey: RhythmStaticStageKey?
    private var viewportAspect: Float = 1
    private var didPrewarmHitEffects = false
    let profiler = RhythmFrameProfiler()
    private let textCache = RhythmTextMeshCache()
#if DEBUG
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "RhythmRenderer")
    private let traceLogger = RhythmTraceLogger()
    private var lastVertexCapLog = CACurrentMediaTime()
    private var frameID: UInt64 = 0
#endif

    init?(device: MTLDevice, colorPixelFormat: MTLPixelFormat) {
#if DEBUG
        let initStart = CACurrentMediaTime()
        var shaderMs = 0.0
        var pipelineMs = 0.0
        var bufferMs = 0.0
        func recordInit(success: Bool) {
            RhythmLifecycleTelemetry.shared.rendererInit(
                durationMs: (CACurrentMediaTime() - initStart) * 1000,
                shaderMs: shaderMs,
                pipelineMs: pipelineMs,
                bufferMs: bufferMs,
                success: success
            )
        }
#endif
        self.device = device
        self.quality = RhythmQuality.initial(device: device, maximumFPS: UIScreen.main.maximumFramesPerSecond)
        guard let commandQueue = device.makeCommandQueue() else { return nil }
        self.commandQueue = commandQueue

#if DEBUG
        let shaderStart = CACurrentMediaTime()
#endif
        guard let shaderFunctions = Self.makeShaderFunctions(device: device) else {
#if DEBUG
            shaderMs = (CACurrentMediaTime() - shaderStart) * 1000
            recordInit(success: false)
#endif
            return nil
        }
#if DEBUG
        shaderMs = (CACurrentMediaTime() - shaderStart) * 1000
        let pipelineStart = CACurrentMediaTime()
#endif

        guard let scenePipeline = Self.makeScenePipeline(
            device: device,
            functions: shaderFunctions,
            colorPixelFormat: colorPixelFormat
        ),
              let diamondInstancePipeline = Self.makeDiamondInstancePipeline(
                device: device,
                functions: shaderFunctions,
                colorPixelFormat: colorPixelFormat
        ),
              let particleInstancePipeline = Self.makeParticleInstancePipeline(
                device: device,
                functions: shaderFunctions,
                colorPixelFormat: colorPixelFormat
        ),
              let backdropPipeline = Self.makeBackdropPipeline(
                device: device,
                functions: shaderFunctions,
                colorPixelFormat: colorPixelFormat
              ),
              let downsamplePipeline = Self.makeFullscreenPipeline(
                device: device,
                vertex: shaderFunctions.fullscreenVertex,
                fragment: shaderFunctions.bloomDownsample,
                colorPixelFormat: .rgba16Float,
                label: "Rhythm Bloom Downsample"
              ),
              let blurPipeline = Self.makeFullscreenPipeline(
                device: device,
                vertex: shaderFunctions.fullscreenVertex,
                fragment: shaderFunctions.bloomBlur,
                colorPixelFormat: .rgba16Float,
                label: "Rhythm Bloom Blur"
              ),
              let compositePipeline = Self.makeFullscreenPipeline(
                device: device,
                vertex: shaderFunctions.fullscreenVertex,
                fragment: shaderFunctions.bloomComposite,
                colorPixelFormat: colorPixelFormat,
                label: "Rhythm Bloom Composite"
              ) else {
#if DEBUG
            pipelineMs = (CACurrentMediaTime() - pipelineStart) * 1000
            recordInit(success: false)
#endif
            return nil
        }
#if DEBUG
        pipelineMs = (CACurrentMediaTime() - pipelineStart) * 1000
#endif

        self.scenePipeline = scenePipeline
        self.diamondInstancePipeline = diamondInstancePipeline
        self.particleInstancePipeline = particleInstancePipeline
        self.backdropPipeline = backdropPipeline
        self.downsamplePipeline = downsamplePipeline
        self.blurPipeline = blurPipeline
        self.compositePipeline = compositePipeline

#if DEBUG
        let bufferStart = CACurrentMediaTime()
#endif
        let bytes = quality.maxVertices * MemoryLayout<RhythmVertex>.stride
        let instanceBytes = RhythmVisualTuning.maxVertices / 2 * MemoryLayout<RhythmDiamondInstance>.stride
        let particleBytes = RhythmVisualTuning.maxVertices / 2 * MemoryLayout<RhythmParticleInstance>.stride
        for _ in 0..<3 {
            if let buffer = device.makeBuffer(length: bytes, options: .storageModeShared) {
                dynamicBuffers.append(buffer)
            }
            if let instanceBuffer = device.makeBuffer(length: instanceBytes, options: .storageModeShared) {
                diamondInstanceBuffers.append(instanceBuffer)
            }
            if let particleBuffer = device.makeBuffer(length: particleBytes, options: .storageModeShared) {
                particleInstanceBuffers.append(particleBuffer)
            }
        }
        guard dynamicBuffers.count == 3, diamondInstanceBuffers.count == 3, particleInstanceBuffers.count == 3 else {
#if DEBUG
            bufferMs = (CACurrentMediaTime() - bufferStart) * 1000
            recordInit(success: false)
#endif
            return nil
        }
        vertices.reserveCapacity(8_000)
        diamondInstances.reserveCapacity(1_000)
        particleInstances.reserveCapacity(512)
#if DEBUG
        bufferMs = (CACurrentMediaTime() - bufferStart) * 1000
        recordInit(success: true)
#endif
    }

    func setBackdropImageURLString(_ imageURLString: String?) {
        guard backdropURLString != imageURLString else { return }
        backdropURLString = imageURLString
        backdropLock.lock()
        backdropTexture = nil
        backdropLock.unlock()
        loadingBackdropURLString = nil
        backdropLoadGeneration &+= 1

        guard let imageURLString,
              let url = URL(string: imageURLString) else {
            return
        }

        let generation = backdropLoadGeneration
        loadingBackdropURLString = imageURLString

        let loadTexture: (Data) -> Void = { [weak self] data in
            guard let self,
                  let image = UIImage(data: data)?.cgImage else { return }
            let options: [MTKTextureLoader.Option: Any] = [
                .SRGB: false,
                .origin: MTKTextureLoader.Origin.topLeft
            ]
            self.textureLoader.newTexture(cgImage: image, options: options) { [weak self] texture, _ in
                DispatchQueue.main.async {
                    guard let self,
                          self.backdropLoadGeneration == generation,
                          self.backdropURLString == imageURLString else { return }
                    self.backdropLock.lock()
                    self.backdropTexture = texture
                    self.backdropLock.unlock()
                    self.loadingBackdropURLString = nil
                }
            }
        }

        if url.isFileURL {
            DispatchQueue.global(qos: .userInitiated).async {
                guard let data = try? Data(contentsOf: url) else { return }
                loadTexture(data)
            }
        } else {
            URLSession.shared.dataTask(with: url) { data, _, _ in
                guard let data else { return }
                loadTexture(data)
            }.resume()
        }
    }

    /// Builds the pipeline as described plus a variant without the bright attachment (index 1).
    /// The fragment functions still output a bright value; with no attachment it is discarded.
    /// If the variant can't be built, the renderer keeps using the offscreen path.
    private static func makePipelinePair(device: MTLDevice, descriptor: MTLRenderPipelineDescriptor) -> RhythmPipelinePair? {
        guard let bloom = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        descriptor.colorAttachments[1].pixelFormat = .invalid
        descriptor.colorAttachments[1].isBlendingEnabled = false
        descriptor.label = (descriptor.label ?? "Rhythm") + " Direct"
        let direct = try? device.makeRenderPipelineState(descriptor: descriptor)
        return RhythmPipelinePair(bloom: bloom, direct: direct)
    }

    private static func makeScenePipeline(device: MTLDevice, functions: RhythmShaderFunctions, colorPixelFormat: MTLPixelFormat) -> RhythmPipelinePair? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Rhythm Scene"
        descriptor.vertexFunction = functions.rhythmVertex
        descriptor.fragmentFunction = functions.rhythmFragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[1].pixelFormat = .rgba16Float
        descriptor.colorAttachments[1].isBlendingEnabled = true
        descriptor.colorAttachments[1].rgbBlendOperation = .add
        descriptor.colorAttachments[1].alphaBlendOperation = .add
        descriptor.colorAttachments[1].sourceRGBBlendFactor = .one
        descriptor.colorAttachments[1].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[1].destinationRGBBlendFactor = .one
        descriptor.colorAttachments[1].destinationAlphaBlendFactor = .one

        return makePipelinePair(device: device, descriptor: descriptor)
    }

    private static func makeDiamondInstancePipeline(device: MTLDevice, functions: RhythmShaderFunctions, colorPixelFormat: MTLPixelFormat) -> RhythmPipelinePair? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Rhythm Diamond Instances"
        descriptor.vertexFunction = functions.diamondInstanceVertex
        descriptor.fragmentFunction = functions.rhythmFragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[1].pixelFormat = .rgba16Float
        descriptor.colorAttachments[1].isBlendingEnabled = true
        descriptor.colorAttachments[1].rgbBlendOperation = .add
        descriptor.colorAttachments[1].alphaBlendOperation = .add
        descriptor.colorAttachments[1].sourceRGBBlendFactor = .one
        descriptor.colorAttachments[1].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[1].destinationRGBBlendFactor = .one
        descriptor.colorAttachments[1].destinationAlphaBlendFactor = .one

        return makePipelinePair(device: device, descriptor: descriptor)
    }

    private static func makeParticleInstancePipeline(device: MTLDevice, functions: RhythmShaderFunctions, colorPixelFormat: MTLPixelFormat) -> RhythmPipelinePair? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Rhythm Particle Instances"
        descriptor.vertexFunction = functions.particleInstanceVertex
        descriptor.fragmentFunction = functions.rhythmFragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[1].pixelFormat = .rgba16Float
        descriptor.colorAttachments[1].isBlendingEnabled = true
        descriptor.colorAttachments[1].rgbBlendOperation = .add
        descriptor.colorAttachments[1].alphaBlendOperation = .add
        descriptor.colorAttachments[1].sourceRGBBlendFactor = .one
        descriptor.colorAttachments[1].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[1].destinationRGBBlendFactor = .one
        descriptor.colorAttachments[1].destinationAlphaBlendFactor = .one

        return makePipelinePair(device: device, descriptor: descriptor)
    }

    private static func makeBackdropPipeline(device: MTLDevice, functions: RhythmShaderFunctions, colorPixelFormat: MTLPixelFormat) -> RhythmPipelinePair? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Rhythm Backdrop"
        descriptor.vertexFunction = functions.fullscreenVertex
        descriptor.fragmentFunction = functions.backdropFragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = false
        descriptor.colorAttachments[1].pixelFormat = .rgba16Float
        descriptor.colorAttachments[1].isBlendingEnabled = false
        return makePipelinePair(device: device, descriptor: descriptor)
    }

    private static func makeFullscreenPipeline(
        device: MTLDevice,
        vertex: MTLFunction,
        fragment: MTLFunction,
        colorPixelFormat: MTLPixelFormat,
        label: String
    ) -> MTLRenderPipelineState? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = label
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = false
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeShaderFunctions(device: MTLDevice) -> RhythmShaderFunctions? {
        if let library = device.makeDefaultLibrary(),
           let functions = RhythmShaderFunctions(library: library) {
            return functions
        }

        let fallbackSource = """
        #include <metal_stdlib>
        using namespace metal;

        struct RhythmVertexIn { float2 position; float4 color; float emissive; };
        struct RhythmDiamondInstance { float2 top; float2 left; float2 right; float2 bottom; float4 topColor; float4 bottomColor; float emissive; };
        struct RhythmParticleInstance { float2 center; float2 halfSize; float4 color; float emissive; float rotation; };
        struct RhythmVertexOut { float4 position [[position]]; float4 color; float emissive; };
        struct RhythmFragmentOut { float4 scene [[color(0)]]; float4 bright [[color(1)]]; };
        struct RhythmFullscreenOut { float4 position [[position]]; float2 uv; };
        struct RhythmBloomUniforms { float2 texelSize; float2 direction; float intensity; float threshold; };
        struct RhythmBackdropUniforms { float2 textureSize; float2 drawableSize; float3 tint; float opacity; };

        constexpr sampler rhythmPostSampler(coord::normalized, address::clamp_to_edge, filter::linear);

        vertex RhythmVertexOut rhythm_vertex(uint vertexID [[vertex_id]], constant RhythmVertexIn *vertices [[buffer(0)]]) {
            RhythmVertexIn inputVertex = vertices[vertexID];
            RhythmVertexOut out;
            out.position = float4(inputVertex.position, 0.0, 1.0);
            out.color = inputVertex.color;
            out.emissive = inputVertex.emissive;
            return out;
        }

        vertex RhythmVertexOut rhythm_diamond_instance_vertex(uint vertexID [[vertex_id]], uint instanceID [[instance_id]], constant RhythmDiamondInstance *instances [[buffer(0)]]) {
            RhythmDiamondInstance instance = instances[instanceID];
            uint localID = vertexID % 6;
            float4 midColor = (instance.topColor + instance.bottomColor) * 0.5;
            RhythmVertexOut out;
            switch (localID) {
            case 0:
                out.position = float4(instance.top, 0.0, 1.0);
                out.color = instance.topColor;
                break;
            case 1:
                out.position = float4(instance.left, 0.0, 1.0);
                out.color = midColor;
                break;
            case 2:
                out.position = float4(instance.right, 0.0, 1.0);
                out.color = midColor;
                break;
            case 3:
                out.position = float4(instance.bottom, 0.0, 1.0);
                out.color = instance.bottomColor;
                break;
            case 4:
                out.position = float4(instance.right, 0.0, 1.0);
                out.color = midColor;
                break;
            default:
                out.position = float4(instance.left, 0.0, 1.0);
                out.color = midColor;
                break;
            }
            out.emissive = instance.emissive;
            return out;
        }

        vertex RhythmVertexOut rhythm_particle_instance_vertex(uint vertexID [[vertex_id]], uint instanceID [[instance_id]], constant RhythmParticleInstance *instances [[buffer(0)]]) {
            RhythmParticleInstance instance = instances[instanceID];
            uint localID = vertexID % 6;
            float2 corners[6] = {
                float2(0.0, 1.0),
                float2(-1.0, 0.0),
                float2(1.0, 0.0),
                float2(0.0, -1.0),
                float2(1.0, 0.0),
                float2(-1.0, 0.0)
            };
            float2 local = corners[localID] * instance.halfSize;
            float c = cos(instance.rotation);
            float s = sin(instance.rotation);
            float2 rotated = float2(local.x * c - local.y * s, local.x * s + local.y * c);
            RhythmVertexOut out;
            out.position = float4(instance.center + rotated, 0.0, 1.0);
            out.color = instance.color;
            out.emissive = instance.emissive;
            return out;
        }

        fragment RhythmFragmentOut rhythm_fragment(RhythmVertexOut in [[stage_in]]) {
            RhythmFragmentOut out;
            float alpha = saturate(in.color.a);
            float emission = max(0.0, in.emissive);
            float brightAlpha = saturate(alpha * emission);
            out.scene = in.color;
            out.bright = float4(in.color.rgb * brightAlpha, brightAlpha);
            return out;
        }

        vertex RhythmFullscreenOut rhythm_fullscreen_vertex(uint vertexID [[vertex_id]]) {
            float2 positions[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
            float2 position = positions[vertexID];
            RhythmFullscreenOut out;
            out.position = float4(position, 0.0, 1.0);
            out.uv = float2((position.x + 1.0) * 0.5, (1.0 - position.y) * 0.5);
            return out;
        }

        fragment RhythmFragmentOut rhythm_backdrop_fragment(RhythmFullscreenOut in [[stage_in]], texture2d<float> backdropTexture [[texture(0)]], constant RhythmBackdropUniforms &uniforms [[buffer(0)]]) {
            float viewAspect = uniforms.drawableSize.x / max(1.0, uniforms.drawableSize.y);
            float textureAspect = uniforms.textureSize.x / max(1.0, uniforms.textureSize.y);
            float2 sampleUV = in.uv;
            if (textureAspect > viewAspect) {
                float visibleWidth = viewAspect / textureAspect;
                sampleUV.x = (in.uv.x - 0.5) * visibleWidth + 0.5;
            } else {
                float visibleHeight = textureAspect / viewAspect;
                sampleUV.y = (in.uv.y - 0.5) * visibleHeight + 0.5;
            }
            float3 cover = backdropTexture.sample(rhythmPostSampler, sampleUV).rgb;
            float2 texel = 1.0 / max(uniforms.textureSize, float2(1.0));
            float2 blurRadius = texel * 10.0;
            cover = cover * 0.28;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(blurRadius.x, 0.0)).rgb * 0.10;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(-blurRadius.x, 0.0)).rgb * 0.10;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(0.0, blurRadius.y)).rgb * 0.10;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(0.0, -blurRadius.y)).rgb * 0.10;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + blurRadius).rgb * 0.08;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV - blurRadius).rgb * 0.08;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(blurRadius.x, -blurRadius.y)).rgb * 0.08;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(-blurRadius.x, blurRadius.y)).rgb * 0.08;
            float luma = dot(cover, float3(0.2126, 0.7152, 0.0722));
            float3 saturated = mix(float3(luma), cover, 1.28);
            float3 tinted = mix(saturated, uniforms.tint, 0.24);
            float3 color = tinted * 0.42 + uniforms.tint * 0.06;
            RhythmFragmentOut out;
            out.scene = float4(color, uniforms.opacity);
            out.bright = float4(0.0);
            return out;
        }

        fragment float4 rhythm_bloom_downsample(RhythmFullscreenOut in [[stage_in]], texture2d<float> sourceTexture [[texture(0)]], constant RhythmBloomUniforms &uniforms [[buffer(0)]]) {
            float2 d = uniforms.texelSize;
            float4 color = sourceTexture.sample(rhythmPostSampler, in.uv) * 0.40;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(d.x, d.y)) * 0.15;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(-d.x, d.y)) * 0.15;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(d.x, -d.y)) * 0.15;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(-d.x, -d.y)) * 0.15;
            float luma = dot(color.rgb, float3(0.2126, 0.7152, 0.0722));
            float gate = smoothstep(uniforms.threshold, uniforms.threshold + 0.18, max(luma, color.a));
            return float4(color.rgb * gate, color.a * gate);
        }

        fragment float4 rhythm_bloom_blur(RhythmFullscreenOut in [[stage_in]], texture2d<float> sourceTexture [[texture(0)]], constant RhythmBloomUniforms &uniforms [[buffer(0)]]) {
            float2 offset = uniforms.direction * uniforms.texelSize;
            float4 color = sourceTexture.sample(rhythmPostSampler, in.uv) * 0.22702703;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + offset * 1.38461538) * 0.31621622;
            color += sourceTexture.sample(rhythmPostSampler, in.uv - offset * 1.38461538) * 0.31621622;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + offset * 3.23076923) * 0.07027027;
            color += sourceTexture.sample(rhythmPostSampler, in.uv - offset * 3.23076923) * 0.07027027;
            return color;
        }

        fragment float4 rhythm_bloom_composite(RhythmFullscreenOut in [[stage_in]], texture2d<float> sceneTexture [[texture(0)]], texture2d<float> bloomTexture [[texture(1)]], constant RhythmBloomUniforms &uniforms [[buffer(0)]]) {
            float4 scene = sceneTexture.sample(rhythmPostSampler, in.uv);
            float4 bloom = bloomTexture.sample(rhythmPostSampler, in.uv);
            float3 color = scene.rgb + bloom.rgb * uniforms.intensity;
            return float4(color, 1.0);
        }
        """

        guard let library = try? device.makeLibrary(source: fallbackSource, options: nil),
              let functions = RhythmShaderFunctions(library: library) else {
            return nil
        }
        return functions
    }

    var targetFPS: Int { quality.targetFPS }

    /// True when every scene pipeline has a variant without the bloom bright attachment.
    private var directPipelinesAvailable: Bool {
        scenePipeline.direct != nil &&
            diamondInstancePipeline.direct != nil &&
            particleInstancePipeline.direct != nil &&
            backdropPipeline.direct != nil
    }

    /// Runs on the render thread.
    func draw(model: RhythmRenderModel, layer: CAMetalLayer, drawableSize: CGSize) {
#if DEBUG
        let drawSignpost = signposter.beginInterval("Draw")
        defer { signposter.endInterval("Draw", drawSignpost) }
#endif
        guard !dynamicBuffers.isEmpty else { return }

#if DEBUG
        let buildSignpost = signposter.beginInterval("BuildScene")
#endif
        profiler.beginBuild()
        vertices.removeAll(keepingCapacity: true)
        diamondInstances.removeAll(keepingCapacity: true)
        particleInstances.removeAll(keepingCapacity: true)
        viewportAspect = Float(drawableSize.width / max(1, drawableSize.height))
        updateStaticStageCacheIfNeeded(model: model)
        var visibleNoteCount = 0
        var dynamicForegroundStart = 0
        buildScene(
            model: model,
            vertices: &vertices,
            diamondInstances: &diamondInstances,
            particleInstances: &particleInstances,
            visibleNoteCount: &visibleNoteCount,
            foregroundStart: &dynamicForegroundStart
        )
        let staticVertexCount = staticStageVertexCount + staticStageOverlayVertexCount
        let totalVertexCount = staticVertexCount + vertices.count
        profiler.endBuild(visibleNotes: visibleNoteCount, vertices: totalVertexCount)
#if DEBUG
        signposter.endInterval("BuildScene", buildSignpost)
        if RhythmDebugLogging.framePrintsEnabled, totalVertexCount > quality.maxVertices {
            let now = CACurrentMediaTime()
            if now - lastVertexCapLog > RhythmVisualTuning.vertexCapLogInterval {
                lastVertexCapLog = now
                print("[RhythmFrame] vertex cap clipped \(totalVertexCount) to \(quality.maxVertices)")
            }
        }
#endif

        let dynamicVertexLimit = max(0, quality.maxVertices - staticVertexCount)
        let vertexCount = min(vertices.count, dynamicVertexLimit)

        // With bloom off, the composite pass would only copy the scene to the screen, so draw the
        // scene straight to the drawable and skip the offscreen targets.
        let drawDirect = !quality.bloomEnabled && directPipelinesAvailable
        if !drawDirect {
            guard targets.resizeIfNeeded(
                device: device,
                drawableSize: drawableSize,
                scenePixelFormat: layer.pixelFormat
            ) else {
                return
            }
        }

        // Wait for a free buffer slot before taking a drawable, so a drawable is never held while
        // the GPU catches up. The drawable is only acquired for the pass that writes to it.
        let inFlightWaitStart = CACurrentMediaTime()
        inFlightSemaphore.wait()
        profiler.setInFlightWait(ms: (CACurrentMediaTime() - inFlightWaitStart) * 1000)
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            inFlightSemaphore.signal()
            return
        }
        let buffer = dynamicBuffers[bufferIndex]
        let instanceBuffer = diamondInstanceBuffers[bufferIndex]
        let particleBuffer = particleInstanceBuffers[bufferIndex]
        bufferIndex = (bufferIndex + 1) % dynamicBuffers.count
        vertices.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress {
                memcpy(buffer.contents(), baseAddress, vertexCount * MemoryLayout<RhythmVertex>.stride)
            }
        }
        let instanceCapacity = instanceBuffer.length / MemoryLayout<RhythmDiamondInstance>.stride
        let diamondInstanceCount = min(diamondInstances.count, instanceCapacity)
        diamondInstances.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress, diamondInstanceCount > 0 {
                memcpy(instanceBuffer.contents(), baseAddress, diamondInstanceCount * MemoryLayout<RhythmDiamondInstance>.stride)
            }
        }
        let particleCapacity = particleBuffer.length / MemoryLayout<RhythmParticleInstance>.stride
        let particleInstanceCount = min(particleInstances.count, particleCapacity)
        particleInstances.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress, particleInstanceCount > 0 {
                memcpy(particleBuffer.contents(), baseAddress, particleInstanceCount * MemoryLayout<RhythmParticleInstance>.stride)
            }
        }

        let sceneGeometry = RhythmSceneGeometry(
            vertexBuffer: buffer,
            vertexCount: vertexCount,
            foregroundStart: dynamicForegroundStart,
            diamondInstanceBuffer: instanceBuffer,
            diamondInstanceCount: diamondInstanceCount,
            particleInstanceBuffer: particleBuffer,
            particleInstanceCount: particleInstanceCount
        )

        profiler.beginEncode()
        var sceneEncodeMs = 0.0
        var bloomEncodeMs = 0.0
        var compositeEncodeMs = 0.0
        let drawable: CAMetalDrawable

        if drawDirect {
            guard let pass = nextDrawablePass(layer: layer, loadAction: .clear),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass.descriptor) else {
                inFlightSemaphore.signal()
                return
            }
            drawable = pass.drawable
            let sceneEncodeStart = CACurrentMediaTime()
            encoder.label = "Rhythm Scene Pass (Direct)"
            encodeScene(encoder: encoder, direct: true, geometry: sceneGeometry, drawableSize: drawableSize, tint: model.themeTint)
            encoder.endEncoding()
            sceneEncodeMs = (CACurrentMediaTime() - sceneEncodeStart) * 1000
        } else {
            guard let scenePassDescriptor = targets.makeScenePassDescriptor(),
                  let sceneTexture = targets.sceneTexture,
                  let brightTexture = targets.brightTexture,
                  let bloomA = targets.bloomA,
                  let bloomB = targets.bloomB else {
                inFlightSemaphore.signal()
                return
            }

            let sceneEncodeStart = CACurrentMediaTime()
            if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: scenePassDescriptor) {
                encoder.label = "Rhythm Scene Pass"
                encodeScene(encoder: encoder, direct: false, geometry: sceneGeometry, drawableSize: drawableSize, tint: model.themeTint)
                encoder.endEncoding()
            }
            sceneEncodeMs = (CACurrentMediaTime() - sceneEncodeStart) * 1000

            bloomEncodeMs = encodeBloomPasses(commandBuffer: commandBuffer, brightTexture: brightTexture, bloomA: bloomA, bloomB: bloomB)

            // The composite covers every pixel, so the drawable doesn't need clearing first.
            guard let pass = nextDrawablePass(layer: layer, loadAction: .dontCare),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass.descriptor) else {
                inFlightSemaphore.signal()
                return
            }
            drawable = pass.drawable

            var uniforms = makeBloomUniforms(
                width: max(1, bloomA.width),
                height: max(1, bloomA.height),
                direction: SIMD2<Float>(0, 0)
            )
            if !quality.bloomEnabled {
                uniforms.intensity = 0
            }
            let compositeEncodeStart = CACurrentMediaTime()
            encoder.label = "Rhythm Composite Pass"
            encoder.setRenderPipelineState(compositePipeline)
            encoder.setFragmentTexture(sceneTexture, index: 0)
            encoder.setFragmentTexture(bloomA, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<RhythmBloomUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            compositeEncodeMs = (CACurrentMediaTime() - compositeEncodeStart) * 1000
        }

        commandBuffer.present(drawable)
        profiler.setEncodeBreakdown(sceneMs: sceneEncodeMs, bloomMs: bloomEncodeMs, compositeMs: compositeEncodeMs)
        profiler.endEncode()
        let profile = profiler.endFrame()
        updateQuality(after: profile)
        commandBuffer.addCompletedHandler { [inFlightSemaphore] _ in
            inFlightSemaphore.signal()
        }
#if DEBUG
        signposter.emitEvent("CommandBufferCommit")
        frameID += 1
        let telemetry = RhythmTraceTelemetry(
            frameID: frameID,
            profile: profile,
            commitTime: CACurrentMediaTime(),
            bloomEnabled: quality.bloomEnabled
        )
        commandBuffer.addCompletedHandler { [traceLogger] completedBuffer in
            traceLogger.recordCompletion(telemetry, commandBuffer: completedBuffer)
        }
#endif
        commandBuffer.commit()
    }

    /// Takes the next drawable from the layer (this can block until one is free) and a pass that
    /// renders into it.
    private func nextDrawablePass(layer: CAMetalLayer, loadAction: MTLLoadAction) -> (drawable: CAMetalDrawable, descriptor: MTLRenderPassDescriptor)? {
        profiler.beginDrawableWait()
        let drawable = layer.nextDrawable()
        profiler.endDrawableWait()
        guard let drawable else { return nil }
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = drawable.texture
        descriptor.colorAttachments[0].loadAction = loadAction
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        return (drawable, descriptor)
    }

    private func encodeScene(
        encoder: MTLRenderCommandEncoder,
        direct: Bool,
        geometry: RhythmSceneGeometry,
        drawableSize: CGSize,
        tint: SIMD3<Float>
    ) {
        let scene = scenePipeline.state(direct: direct)
        encodeBackdropIfAvailable(encoder: encoder, direct: direct, drawableSize: drawableSize, tint: tint)
        encoder.setRenderPipelineState(scene)
        if let staticStageBuffer, staticStageVertexCount > 0 {
            encoder.setVertexBuffer(staticStageBuffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticStageVertexCount)
        }
        let underlayVertexCount = min(geometry.foregroundStart, geometry.vertexCount)
        if underlayVertexCount > 0 {
            encoder.setVertexBuffer(geometry.vertexBuffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: underlayVertexCount)
        }
        if let staticStageOverlayBuffer, staticStageOverlayVertexCount > 0 {
            encoder.setVertexBuffer(staticStageOverlayBuffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticStageOverlayVertexCount)
        }
        let foregroundVertexCount = geometry.vertexCount - underlayVertexCount
        if geometry.diamondInstanceCount > 0 {
            encoder.setRenderPipelineState(diamondInstancePipeline.state(direct: direct))
            encoder.setVertexBuffer(geometry.diamondInstanceBuffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: geometry.diamondInstanceCount)
            encoder.setRenderPipelineState(scene)
        }
        if foregroundVertexCount > 0 {
            encoder.setVertexBuffer(geometry.vertexBuffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: underlayVertexCount, vertexCount: foregroundVertexCount)
        }
        if geometry.particleInstanceCount > 0 {
            encoder.setRenderPipelineState(particleInstancePipeline.state(direct: direct))
            encoder.setVertexBuffer(geometry.particleInstanceBuffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: geometry.particleInstanceCount)
            encoder.setRenderPipelineState(scene)
        }
    }

    private func encodeBackdropIfAvailable(encoder: MTLRenderCommandEncoder, direct: Bool, drawableSize: CGSize, tint: SIMD3<Float>) {
        backdropLock.lock()
        let backdropTexture = self.backdropTexture
        backdropLock.unlock()
        guard let backdropTexture else { return }
        var uniforms = RhythmBackdropUniforms(
            textureSize: SIMD2(Float(backdropTexture.width), Float(backdropTexture.height)),
            drawableSize: SIMD2(Float(max(1, drawableSize.width)), Float(max(1, drawableSize.height))),
            tint: liftedColor(tint, minimumBrightness: 0.38),
            opacity: 1
        )
        encoder.setRenderPipelineState(backdropPipeline.state(direct: direct))
        encoder.setFragmentTexture(backdropTexture, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<RhythmBackdropUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    private func updateQuality(after profile: RhythmFrameProfile) {
        // Waiting for a drawable or a free buffer is frame pacing, not work. Counting it made normal
        // 120Hz frames look slow and switched bloom off for no reason.
        let workMs = profile.frameMs - profile.drawableWaitMs - profile.inFlightWaitMs
        let targetMs = 1000.0 / Double(max(1, quality.targetFPS))
        if workMs > targetMs * 0.85 {
            slowQualityFrameCount += 1
        } else {
            slowQualityFrameCount = max(0, slowQualityFrameCount - 2)
        }

        // Only downgrade after about two seconds of sustained slow frames, not a short spike.
        guard slowQualityFrameCount >= quality.targetFPS * 2 else { return }
        slowQualityFrameCount = 0

        if quality.bloomEnabled {
            quality.bloomEnabled = false
            quality.bloomBlurIterations = 0
            quality.maxParticlesPerHit = min(quality.maxParticlesPerHit, 8)
            return
        }

        if quality.targetFPS > 60 {
            quality.targetFPS = 60
            quality.maxParticlesPerHit = min(quality.maxParticlesPerHit, 8)
        }
    }

    private func encodeBloomPasses(commandBuffer: MTLCommandBuffer, brightTexture: MTLTexture, bloomA: MTLTexture, bloomB: MTLTexture) -> Double {
        guard quality.bloomEnabled else { return 0 }
        let start = CACurrentMediaTime()

        var downsampleUniforms = makeBloomUniforms(
            width: max(1, brightTexture.width),
            height: max(1, brightTexture.height),
            direction: SIMD2<Float>(0, 0)
        )
        encodeFullscreenPass(
            commandBuffer: commandBuffer,
            descriptor: targets.makePassDescriptor(texture: bloomA),
            pipeline: downsamplePipeline,
            texture0: brightTexture,
            texture1: nil,
            uniforms: &downsampleUniforms,
            label: "Rhythm Bloom Downsample"
        )

        for _ in 0..<quality.bloomBlurIterations {
            var horizontalUniforms = makeBloomUniforms(
                width: max(1, bloomA.width),
                height: max(1, bloomA.height),
                direction: SIMD2<Float>(1, 0)
            )
            encodeFullscreenPass(
                commandBuffer: commandBuffer,
                descriptor: targets.makePassDescriptor(texture: bloomB),
                pipeline: blurPipeline,
                texture0: bloomA,
                texture1: nil,
                uniforms: &horizontalUniforms,
                label: "Rhythm Bloom Blur H"
            )

            var verticalUniforms = makeBloomUniforms(
                width: max(1, bloomB.width),
                height: max(1, bloomB.height),
                direction: SIMD2<Float>(0, 1)
            )
            encodeFullscreenPass(
                commandBuffer: commandBuffer,
                descriptor: targets.makePassDescriptor(texture: bloomA),
                pipeline: blurPipeline,
                texture0: bloomB,
                texture1: nil,
                uniforms: &verticalUniforms,
                label: "Rhythm Bloom Blur V"
            )
        }
        return (CACurrentMediaTime() - start) * 1000
    }

    private func encodeFullscreenPass(
        commandBuffer: MTLCommandBuffer,
        descriptor: MTLRenderPassDescriptor,
        pipeline: MTLRenderPipelineState,
        texture0: MTLTexture,
        texture1: MTLTexture?,
        uniforms: inout RhythmBloomUniforms,
        label: String
    ) {
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        encoder.label = label
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(texture0, index: 0)
        if let texture1 {
            encoder.setFragmentTexture(texture1, index: 1)
        }
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<RhythmBloomUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func makeBloomUniforms(width: Int, height: Int, direction: SIMD2<Float>) -> RhythmBloomUniforms {
        RhythmBloomUniforms(
            texelSize: SIMD2<Float>(1 / Float(max(1, width)), 1 / Float(max(1, height))),
            direction: direction,
            intensity: RhythmVisualTuning.bloomIntensity,
            threshold: RhythmVisualTuning.bloomThreshold
        )
    }

    // MARK: Perspective highway

    /// Pseudo-3D stage layout. `p` is normalized track distance: 0 at the
    /// judgment line, 1 at the spawn horizon, slightly negative below the line.
    private enum Stage {
        static let hitY: Float = -0.56
        static let topY: Float = 0.88
        static let bottomHalfWidth: Float = 1.02
        static let depth: Float = 4.25
        /// p value where the highway reaches the bottom edge of the screen.
        static let bottomP: Float = -0.075
        /// Lateral lane width in stage fraction space ([-1, 1] across 4 lanes).
        static let laneFracWidth: Float = 0.5
    }

    private func perspectiveScale(_ p: Float) -> Float {
        1 / (1 + Stage.depth * max(p, Stage.bottomP))
    }

    /// Clip-space X distances are physically wider on a landscape viewport.
    /// Keep the whole highway close to its portrait physical width in landscape.
    private var highwayXScale: Float {
        min(1, 1 / max(1, viewportAspect))
    }

    /// Keep note gems and particles close to the same physical proportions as
    /// the scaled highway.
    private var visualXScale: Float {
        highwayXScale
    }

    private var beatNoteHalfFrac: Float {
        Stage.laneFracWidth * 0.40
    }

    /// Maps a lateral stage fraction (-1 left edge ... 1 right edge) and track
    /// distance p to screen space, foreshortening toward the vanishing point.
    private func project(frac: Float, p: Float) -> SIMD2<Float> {
        let s = perspectiveScale(p)
        let norm = Stage.depth / (1 + Stage.depth)
        let y = Stage.hitY + (Stage.topY - Stage.hitY) * ((1 - s) / norm)
        return SIMD2(frac * Stage.bottomHalfWidth * s * highwayXScale, y)
    }

    private func updateStaticStageCacheIfNeeded(model: RhythmRenderModel) {
        let key = RhythmStaticStageKey(aspect: viewportAspect, tint: model.themeTint)
        guard key != staticStageKey else { return }

        staticStageVertices.removeAll(keepingCapacity: true)
        staticStageOverlayVertices.removeAll(keepingCapacity: true)
        buildStaticStage(tint: model.themeTint, vertices: &staticStageVertices)
        buildStaticStageOverlay(vertices: &staticStageOverlayVertices)
        staticStageVertexCount = staticStageVertices.count
        staticStageOverlayVertexCount = staticStageOverlayVertices.count

        let byteCount = staticStageVertexCount * MemoryLayout<RhythmVertex>.stride
        let overlayByteCount = staticStageOverlayVertexCount * MemoryLayout<RhythmVertex>.stride
        guard byteCount > 0,
              overlayByteCount > 0,
              let buffer = device.makeBuffer(length: byteCount, options: .storageModeShared),
              let overlayBuffer = device.makeBuffer(length: overlayByteCount, options: .storageModeShared) else {
            staticStageBuffer = nil
            staticStageOverlayBuffer = nil
            staticStageVertexCount = 0
            staticStageOverlayVertexCount = 0
            staticStageKey = nil
            return
        }

        staticStageVertices.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress {
                memcpy(buffer.contents(), baseAddress, byteCount)
            }
        }
        staticStageOverlayVertices.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress {
                memcpy(overlayBuffer.contents(), baseAddress, overlayByteCount)
            }
        }
        staticStageBuffer = buffer
        staticStageOverlayBuffer = overlayBuffer
        staticStageKey = key
    }

    private func buildStaticStage(tint: SIMD3<Float>, vertices: inout [RhythmVertex]) {
        let backgroundBottom = SIMD4<Float>(0.010 + tint.x * 0.050, 0.010 + tint.y * 0.050, 0.022 + tint.z * 0.062, 0.70)
        let backgroundTop = SIMD4<Float>(0.004, 0.004, 0.014, 0.58)
        quadCorners(
            &vertices,
            bl: SIMD2(-1, -1), br: SIMD2(1, -1), tl: SIMD2(-1, 1), tr: SIMD2(1, 1),
            colorBL: backgroundBottom, colorBR: backgroundBottom,
            colorTL: backgroundTop, colorTR: backgroundTop
        )
        quadCorners(
            &vertices,
            bl: SIMD2(-1, -1), br: SIMD2(-0.58, -1), tl: SIMD2(-1, 1), tr: SIMD2(-0.70, 1),
            colorBL: SIMD4(0, 0, 0, 0.64), colorBR: SIMD4(0, 0, 0, 0),
            colorTL: SIMD4(0, 0, 0, 0.74), colorTR: SIMD4(0, 0, 0, 0)
        )
        quadCorners(
            &vertices,
            bl: SIMD2(0.58, -1), br: SIMD2(1, -1), tl: SIMD2(0.70, 1), tr: SIMD2(1, 1),
            colorBL: SIMD4(0, 0, 0, 0), colorBR: SIMD4(0, 0, 0, 0.64),
            colorTL: SIMD4(0, 0, 0, 0), colorTR: SIMD4(0, 0, 0, 0.74)
        )
    }

    private func buildStaticStageOverlay(vertices: inout [RhythmVertex]) {
        for divider in 1..<4 {
            let frac = -1 + Float(divider) * Stage.laneFracWidth
            stageQuad(
                &vertices,
                fracLeft: frac - 0.005, fracRight: frac + 0.005,
                pBottom: Stage.bottomP, pTop: 1,
                colorBottom: SIMD4(0.92, 0.94, 1, 0.48),
                colorTop: SIMD4(0.78, 0.88, 1, 0.10)
            )
        }

        for side in [Float(-1), Float(1)] {
            stageQuad(
                &vertices,
                fracLeft: side - 0.011, fracRight: side + 0.011,
                pBottom: Stage.bottomP, pTop: 1,
                colorBottom: SIMD4(0.98, 0.98, 1, 0.92),
                colorTop: SIMD4(0.88, 0.94, 1, 0.28),
                emissive: 0.42
            )
        }

        let lineLeft = project(frac: -1, p: 0).x
        let lineRight = project(frac: 1, p: 0).x
        let lineWidth = lineRight - lineLeft
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.078, w: lineWidth, h: 0.156, color: SIMD4(1.00, 0.28, 0.03, 0.14), emissive: 0.15)
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.038, w: lineWidth, h: 0.076, color: SIMD4(1.00, 0.54, 0.08, 0.30), emissive: 0.30)
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.014, w: lineWidth, h: 0.028, color: SIMD4(1.00, 0.86, 0.42, 0.64), emissive: 0.72)
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.004, w: lineWidth, h: 0.008, color: SIMD4(1, 1, 1, 0.92), emissive: 1.15)

        for marker in 0...4 {
            let frac = -1 + Float(marker) * Stage.laneFracWidth
            let pos = project(frac: frac, p: 0)
            gemDiamond(
                &vertices,
                cx: pos.x,
                cy: pos.y,
                halfWidth: 0.023,
                halfHeight: 0.020,
                topColor: SIMD4(1, 0.92, 0.55, 0.82),
                bottomColor: SIMD4(1, 0.34, 0.06, 0.62),
                emissive: 0.55
            )
        }
    }

    private func buildScene(
        model: RhythmRenderModel,
        vertices: inout [RhythmVertex],
        diamondInstances: inout [RhythmDiamondInstance],
        particleInstances: inout [RhythmParticleInstance],
        visibleNoteCount: inout Int,
        foregroundStart: inout Int
    ) {
        let tint = model.themeTint
        let audioTime = model.audioTime
        if model.shouldPrewarmHitEffects {
            prewarmHitEffectPaths(audioTime: audioTime)
        }

        // Highway lanes (trapezoids converging on the vanishing point).
        for lane in 0..<4 {
            let fracL = -1 + Float(lane) * Stage.laneFracWidth
            let press = model.lanePresses[lane]
            let bottom = SIMD4<Float>(
                0.030 + press * 0.075 + tint.x * 0.035,
                0.035 + press * 0.075 + tint.y * 0.035,
                0.055 + press * 0.105 + tint.z * 0.050,
                0.54
            )
            let top = SIMD4<Float>(0.012 + press * 0.025, 0.012 + press * 0.025, 0.026 + press * 0.035, 0.28)
            stageQuad(&vertices, fracLeft: fracL, fracRight: fracL + Stage.laneFracWidth, pBottom: Stage.bottomP, pTop: 1, colorBottom: bottom, colorTop: top)
        }

        if RhythmVisualTuning.stageMotionEnabled {
            drawStageMotion(audioTime: audioTime, tint: tint, vertices: &vertices)
        }
        foregroundStart = vertices.count

        // Notes.
        for note in model.notes {
            visibleNoteCount += 1
            let endTime = note.timeSeconds + note.durationSeconds
            let progress = Float((note.timeSeconds - audioTime) / RhythmRules.travelTime)
            let headP = note.activeHitHold ? 0 : max(Stage.bottomP, min(1, progress))
            let centerFrac = -1 + (Float(note.lane) + 0.5) * Stage.laneFracWidth
            let headFade = noteFade(progress: note.activeHitHold ? 0 : progress)

            if note.type == .hold {
                let endProgress = Float((endTime - audioTime) / RhythmRules.travelTime)
                let tailP = max(Stage.bottomP, min(1, endProgress))
                let tailFade = noteFade(progress: endProgress)
                if tailP > headP {
                    drawHoldRibbon(
                        &vertices,
                        centerFrac: centerFrac,
                        headP: headP,
                        tailP: tailP,
                        headFade: headFade,
                        tailFade: tailFade,
                        active: note.activeHitHold,
                        audioTime: audioTime,
                        tint: tint
                    )
                    noteGem(&vertices, centerFrac: centerFrac, p: tailP, style: .holdTail, fade: tailFade, tint: tint)
                }
                noteGem(&vertices, centerFrac: centerFrac, p: headP, style: note.activeHitHold ? .holdActive : .holdHead, fade: headFade, tint: tint)
            } else {
                noteGemInstance(
                    &diamondInstances,
                    centerFrac: centerFrac,
                    p: headP,
                    style: note.type == .swipe ? .accent : .tap,
                    fade: headFade,
                    tint: tint,
                    swipeDirection: note.swipeDirection
                )
                if note.type == .swipe {
                    let halfFrac = beatNoteHalfFrac
                    let centerP = max(Stage.bottomP, min(1, headP))
                    let halfP = stageDiamondHalfP(centerP: centerP, halfFrac: halfFrac)
                    drawSwipeMarker(&vertices, centerFrac: centerFrac, p: centerP, halfFrac: halfFrac, halfP: halfP, direction: note.swipeDirection, fade: headFade)
                }
            }
        }

        // Hit effects: hologram glow + particle burst per successful judgement.
        for effect in model.effects {
            drawHitHologram(effect, audioTime: audioTime, vertices: &vertices, particleInstances: &particleInstances)
        }
        // Song progress bar.
        if model.songDuration > 0 {
            let progress = Float(max(0, min(1, audioTime / model.songDuration)))
            quad(&vertices, x: -0.93, y: 0.965, w: 1.86, h: 0.012, color: SIMD4(1, 1, 1, 0.14))
            quad(&vertices, x: -0.93, y: 0.965, w: 1.86 * progress, h: 0.012, color: SIMD4(tint.x * 0.5 + 0.5, tint.y * 0.5 + 0.5, tint.z * 0.5 + 0.5, 0.85))
        }

    }

    private func drawActiveHUD(model: RhythmRenderModel, vertices: inout [RhythmVertex]) {
        let tint = liftedColor(model.themeTint, minimumBrightness: 0.45)
        let labelColor = SIMD4<Float>(0.72, 0.82, 1.0, 0.72)
        let valueColor = SIMD4<Float>(1, 1, 1, 0.95)
        let accentColor = SIMD4<Float>(tint.x * 0.42 + 0.58, tint.y * 0.42 + 0.58, tint.z * 0.42 + 0.58, 0.95)

        quad(&vertices, x: -0.97, y: 0.855, w: 0.45, h: 0.088, color: SIMD4(0, 0, 0, 0.34))
        drawText("SCORE", x: -0.94, y: 0.908, scale: 0.010, color: labelColor, emissive: 0.06, vertices: &vertices)
        drawText(String(format: "%08d", model.score), x: -0.94, y: 0.872, scale: 0.016, color: valueColor, emissive: 0.12, vertices: &vertices)
        drawText(String(format: "%.1f%%", model.accuracy), x: -0.70, y: 0.875, scale: 0.010, color: accentColor, emissive: 0.10, vertices: &vertices)

        if model.combo > 0 {
            let comboText = "\(model.combo)"
            let comboScale: Float = model.combo >= 100 ? 0.036 : 0.044
            drawTextRight(comboText, rightX: 0.92, y: 0.755, scale: comboScale, color: valueColor, emissive: 0.32, vertices: &vertices)
            drawTextRight("COMBO", rightX: 0.92, y: 0.713, scale: 0.012, color: labelColor, emissive: 0.10, vertices: &vertices)
        }

        if let countdownText = model.countdownText {
            let scale: Float = countdownText == "GO!" ? 0.050 : 0.068
            let color = countdownText == "GO!" ? SIMD4<Float>(0.30, 1, 0.45, 0.98) : valueColor
            drawTextCentered(countdownText, y: 0.08, scale: scale, color: color, emissive: 0.48, vertices: &vertices)
        }

        if let delta = model.latestDeltaSeconds {
            let timingText = delta < 0 ? "FAST" : "LATE"
            let timingColor = delta < 0 ? SIMD4<Float>(0.36, 0.78, 1, 0.9) : SIMD4<Float>(1, 0.58, 0.24, 0.9)
            drawTextCentered(timingText, y: -0.365, scale: 0.011, color: timingColor, emissive: 0.16, vertices: &vertices)
        }
    }

    private func noteFade(progress: Float) -> Float {
        if progress > 0.86 {
            return max(0, (1 - progress) / 0.14)
        }
        if progress < 0 {
            return max(0, 1 + progress / 0.16)
        }
        return 1
    }

    private func drawStageMotion(audioTime: Double, tint: SIMD3<Float>, vertices: inout [RhythmVertex]) {
        let count = RhythmVisualTuning.stageScanBandCount
        // Stage motion should flow in the same direction as note travel (toward the hit line).
        // Notes use (note.time - audioTime), which decreases over time => p moves downward.
        let phase = (Float(audioTime) * RhythmVisualTuning.stageScanSpeed).truncatingRemainder(dividingBy: 1)
        let wrappedPhase = phase < 0 ? phase + 1 : phase
        let pulse = 0.5 + 0.5 * sin(Float(audioTime) * 5.0)

        for index in 0..<count {
            let rawLocal = (Float(index) / Float(count) - wrappedPhase).truncatingRemainder(dividingBy: 1)
            let local = rawLocal < 0 ? rawLocal + 1 : rawLocal
            let p = Stage.bottomP + (1 - Stage.bottomP) * local
            let perspectiveWeight = 1 - max(0, min(1, p))
            let thickness = 0.0035 + perspectiveWeight * 0.0045
            let alpha = 0.020 + perspectiveWeight * 0.030 + pulse * 0.006
            stageQuad(
                &vertices,
                fracLeft: -0.98,
                fracRight: 0.98,
                pBottom: max(Stage.bottomP, p - thickness),
                pTop: min(1, p + thickness),
                colorBottom: SIMD4(1, 1, 1, alpha),
                colorTop: SIMD4(tint.x * 0.35 + 0.65, tint.y * 0.35 + 0.65, tint.z * 0.35 + 0.65, alpha * 0.22)
            )
        }

        let anchorAlpha = 0.050 + pulse * 0.018
        for lane in 0..<4 {
            let fracL = -1 + Float(lane) * Stage.laneFracWidth
            let inset = Stage.laneFracWidth * 0.11
            stageQuad(
                &vertices,
                fracLeft: fracL + inset,
                fracRight: fracL + Stage.laneFracWidth - inset,
                pBottom: 0.17,
                pTop: 0.18,
                colorBottom: SIMD4(tint.x * 0.55 + 0.45, tint.y * 0.55 + 0.45, tint.z * 0.55 + 0.45, anchorAlpha),
                colorTop: SIMD4(1, 1, 1, anchorAlpha * 0.42)
            )
        }
    }

    private func drawHoldRibbon(
        _ vertices: inout [RhythmVertex],
        centerFrac: Float,
        headP: Float,
        tailP: Float,
        headFade: Float,
        tailFade: Float,
        active: Bool,
        audioTime: Double,
        tint: SIMD3<Float>
    ) {
        guard tailP > headP else { return }

        let palette = notePalette(for: active ? .holdActive : .holdHead, tint: tint, fade: 1)
        let bodyHalfFrac = Stage.laneFracWidth * 0.5 * 0.58
        let edgeHalfFrac = Stage.laneFracWidth * 0.5 * 0.67
        let spineHalfFrac = Stage.laneFracWidth * 0.5 * 0.13
        let bodyAlpha: Float = active ? 0.64 : 0.46

        stageQuad(
            &vertices,
            fracLeft: centerFrac - edgeHalfFrac,
            fracRight: centerFrac + edgeHalfFrac,
            pBottom: headP,
            pTop: tailP,
            colorBottom: SIMD4(palette.border.x, palette.border.y, palette.border.z, 0.34 * headFade),
            colorTop: SIMD4(palette.border.x * 0.62, palette.border.y * 0.62, palette.border.z * 0.62, 0.14 * tailFade)
        )
        stageQuad(
            &vertices,
            fracLeft: centerFrac - bodyHalfFrac,
            fracRight: centerFrac + bodyHalfFrac,
            pBottom: headP,
            pTop: tailP,
            colorBottom: SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, bodyAlpha * headFade),
            colorTop: SIMD4(palette.bodyBottom.x, palette.bodyBottom.y, palette.bodyBottom.z, bodyAlpha * 0.70 * tailFade),
            emissive: active ? 0.44 : 0.26
        )
        stageQuad(
            &vertices,
            fracLeft: centerFrac - spineHalfFrac,
            fracRight: centerFrac + spineHalfFrac,
            pBottom: headP,
            pTop: tailP,
            colorBottom: SIMD4(1, 1, 1, (active ? 0.72 : 0.42) * headFade),
            colorTop: SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, (active ? 0.38 : 0.20) * tailFade),
            emissive: active ? 0.92 : 0.55
        )

        if RhythmVisualTuning.holdScanStripesEnabled {
            let stripeCount = RhythmVisualTuning.holdScanStripeCount
            let span = tailP - headP
            let phase = Float(audioTime * (active ? 2.5 : 1.7)).truncatingRemainder(dividingBy: 1)
            for index in 0..<stripeCount {
                let local = (Float(index) / Float(stripeCount) + phase).truncatingRemainder(dividingBy: 1)
                let scanP = headP + span * local
                let scanAlpha = (active ? 0.34 : 0.18) * (1 - abs(local - 0.5) * 0.55)
                stageQuad(
                    &vertices,
                    fracLeft: centerFrac - bodyHalfFrac * 0.92,
                    fracRight: centerFrac + bodyHalfFrac * 0.92,
                    pBottom: max(headP, scanP - 0.006),
                    pTop: min(tailP, scanP + 0.006),
                    colorBottom: SIMD4(1, 1, 1, scanAlpha),
                    colorTop: SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, scanAlpha * 0.42),
                    emissive: active ? 0.75 : 0.38
                )
            }
        }
    }

    private func drawJudgement(_ effect: RhythmEffect, audioTime: Double, vertices: inout [RhythmVertex]) {
        let age = max(0, Float(audioTime - effect.startTime))
        let t = min(1, age / Float(effect.duration))
        let pop = 1 + 0.40 * max(0, 1 - age / 0.12)
        let alpha = t < 0.6 ? 1 : max(0, 1 - (t - 0.6) / 0.4)
        var textColor = color(for: effect.type, alpha: alpha)
        if effect.type == .perfect {
            // Quick gold-to-white shimmer on perfects.
            let pulse = (0.5 + 0.5 * sin(age * 24)) * 0.6
            textColor = SIMD4(
                textColor.x + (1 - textColor.x) * pulse,
                textColor.y + (1 - textColor.y) * pulse,
                textColor.z + (1 - textColor.z) * pulse,
                alpha
            )
        }
        drawTextCentered(judgementText(effect.type), y: -0.30, scale: RhythmVisualTuning.judgementTextBaseScale * pop, color: textColor, emissive: effect.type == .miss ? 0.25 : 0.85, vertices: &vertices)
    }

    private func prewarmHitEffectPaths(audioTime: Double) {
        guard !didPrewarmHitEffects else { return }
        didPrewarmHitEffects = true

        var warmupVertices: [RhythmVertex] = []
        warmupVertices.reserveCapacity(2_500)
        let startTime = audioTime - 0.02
        for judgement in [JudgementType.perfect, .great, .good, .miss] {
            let effect = RhythmEffect(
                type: judgement,
                lane: judgement.rawValue % 4,
                startTime: startTime,
                duration: 0.65,
                isHoldNote: false
            )
            var warmupParticles: [RhythmParticleInstance] = []
            drawHitHologram(effect, audioTime: audioTime, vertices: &warmupVertices, particleInstances: &warmupParticles)
            drawJudgement(effect, audioTime: audioTime, vertices: &warmupVertices)
        }
    }

    private func drawHitHologram(
        _ effect: RhythmEffect,
        audioTime: Double,
        vertices: inout [RhythmVertex],
        particleInstances: inout [RhythmParticleInstance]
    ) {
        let age = max(0, Float(audioTime - effect.startTime))
        let t = min(1, age / Float(effect.duration))
        let fade = max(0, 1 - t)
        let fastFlash = max(0, 1 - age / 0.12)

        if effect.type == .miss {
            let enabled = effect.isHoldNote
                ? RhythmVisualTuning.holdMissReceptorFeedbackEnabled
                : RhythmVisualTuning.missReceptorFeedbackEnabled
            if enabled {
                drawMissFeedback(effect, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
            }
            return
        }

        let color = hitHologramColor(for: effect.type)
        let centerFrac = -1 + (Float(effect.lane) + 0.5) * Stage.laneFracWidth
        let origin = project(frac: centerFrac, p: 0)

        drawHitBeam(effect, origin: origin, color: color, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
        drawHitPulse(centerFrac: centerFrac, origin: origin, color: color, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
        drawHitReceptor(centerFrac: centerFrac, color: color, fade: fade, fastFlash: fastFlash, vertices: &vertices)
        hitParticles(&particleInstances, effect: effect, t: t)
    }

    private func drawMissFeedback(
        _ effect: RhythmEffect,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let centerFrac = -1 + (Float(effect.lane) + 0.5) * Stage.laneFracWidth
        let origin = project(frac: centerFrac, p: 0)
        let fracL = -1 + Float(effect.lane) * Stage.laneFracWidth
        let alpha = max(0, fade * 0.55 + fastFlash * 0.26)

        stageQuad(
            &vertices,
            fracLeft: fracL + Stage.laneFracWidth * 0.08,
            fracRight: fracL + Stage.laneFracWidth * 0.92,
            pBottom: Stage.bottomP,
            pTop: 0.62,
            colorBottom: SIMD4(0.95, 0.10, 0.14, alpha * 0.34),
            colorTop: SIMD4(0.28, 0.02, 0.04, 0),
            emissive: 0.25
        )

        let size = (0.085 + 0.035 * t) * visualXScale
        let height = 0.050 + 0.020 * t
        let color = SIMD4<Float>(1, 0.16, 0.18, 0.74 * fade)
        let shadow = SIMD4<Float>(0, 0, 0, 0.44 * fade)
        diagonalBar(&vertices, center: SIMD2(origin.x + 0.004, origin.y - 0.004), halfWidth: size, halfHeight: height, rising: true, color: shadow)
        diagonalBar(&vertices, center: SIMD2(origin.x + 0.004, origin.y - 0.004), halfWidth: size, halfHeight: height, rising: false, color: shadow)
        diagonalBar(&vertices, center: origin, halfWidth: size, halfHeight: height, rising: true, color: color, emissive: 0.90)
        diagonalBar(&vertices, center: origin, halfWidth: size, halfHeight: height, rising: false, color: color, emissive: 0.90)
    }

    private func drawHitBeam(
        _ effect: RhythmEffect,
        origin: SIMD2<Float>,
        color: SIMD3<Float>,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        drawLaneHitHighlight(effect, color: color, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
        drawScreenSpaceHitColumn(origin: origin, color: color, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
    }

    private func drawLaneHitHighlight(
        _ effect: RhythmEffect,
        color: SIMD3<Float>,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let alpha = (fade * fade * 0.18) + (fastFlash * 0.14)
        guard alpha > 0.004 else { return }

        let fracL = -1 + Float(effect.lane) * Stage.laneFracWidth
        stageQuad(
            &vertices,
            fracLeft: fracL + Stage.laneFracWidth * 0.06,
            fracRight: fracL + Stage.laneFracWidth * 0.94,
            pBottom: Stage.bottomP,
            pTop: 1,
            colorBottom: SIMD4(color.x, color.y, color.z, alpha),
            colorTop: SIMD4(color.x, color.y, color.z, alpha * 0.08),
            emissive: 0.35
        )
        stageQuad(
            &vertices,
            fracLeft: fracL + Stage.laneFracWidth * 0.28,
            fracRight: fracL + Stage.laneFracWidth * 0.72,
            pBottom: 0,
            pTop: 1,
            colorBottom: SIMD4(1, 1, 1, alpha * 0.46),
            colorTop: SIMD4(1, 1, 1, 0),
            emissive: 0.70
        )
    }

    private func drawScreenSpaceHitColumn(
        origin: SIMD2<Float>,
        color: SIMD3<Float>,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let columnAlpha = max(0, 1 - t * 1.55)
        guard columnAlpha > 0.004 else { return }

        let laneHalfWidth = Stage.laneFracWidth * Stage.bottomHalfWidth * visualXScale
        let bottomY = origin.y - 0.018
        let topY = min(0.50, origin.y + 0.76 + 0.16 * fastFlash)
        let broadHalfWidth = laneHalfWidth * (0.26 + 0.06 * fastFlash)
        let coreHalfWidth = laneHalfWidth * (0.105 + 0.035 * fastFlash)
        let needleHalfWidth = laneHalfWidth * 0.030

        quadCorners(
            &vertices,
            bl: SIMD2(origin.x - broadHalfWidth, bottomY),
            br: SIMD2(origin.x + broadHalfWidth, bottomY),
            tl: SIMD2(origin.x - broadHalfWidth * 0.28, topY),
            tr: SIMD2(origin.x + broadHalfWidth * 0.28, topY),
            colorBL: SIMD4(color.x, color.y, color.z, 0.18 * columnAlpha + 0.05 * fastFlash),
            colorBR: SIMD4(color.x, color.y, color.z, 0.18 * columnAlpha + 0.05 * fastFlash),
            colorTL: SIMD4(color.x, color.y, color.z, 0.02 * fade),
            colorTR: SIMD4(color.x, color.y, color.z, 0.02 * fade),
            emissive: 0.42
        )
        quadCorners(
            &vertices,
            bl: SIMD2(origin.x - coreHalfWidth, bottomY),
            br: SIMD2(origin.x + coreHalfWidth, bottomY),
            tl: SIMD2(origin.x - coreHalfWidth * 0.42, topY + 0.05),
            tr: SIMD2(origin.x + coreHalfWidth * 0.42, topY + 0.05),
            colorBL: SIMD4(1, 1, 1, 0.58 * columnAlpha + 0.18 * fastFlash),
            colorBR: SIMD4(1, 1, 1, 0.58 * columnAlpha + 0.18 * fastFlash),
            colorTL: SIMD4(1, 1, 1, 0.04 * fade),
            colorTR: SIMD4(1, 1, 1, 0.04 * fade),
            emissive: 1.15
        )
        quadCorners(
            &vertices,
            bl: SIMD2(origin.x - needleHalfWidth, bottomY - 0.012),
            br: SIMD2(origin.x + needleHalfWidth, bottomY - 0.012),
            tl: SIMD2(origin.x - needleHalfWidth * 0.36, topY + 0.11),
            tr: SIMD2(origin.x + needleHalfWidth * 0.36, topY + 0.11),
            colorBL: SIMD4(1, 1, 1, 0.95 * columnAlpha),
            colorBR: SIMD4(1, 1, 1, 0.95 * columnAlpha),
            colorTL: SIMD4(1, 1, 1, 0.06 * fade),
            colorTR: SIMD4(1, 1, 1, 0.06 * fade),
            emissive: 1.65
        )
    }

    private func drawHitPulse(
        centerFrac: Float,
        origin: SIMD2<Float>,
        color: SIMD3<Float>,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let ringAlpha = fade * fade
        let noteHalfWidth = beatNoteHalfFrac * Stage.bottomHalfWidth

        let outerHalfFrac = beatNoteHalfFrac * (1.34 + 0.64 * t)
        let outerHalfP = stageDiamondHalfP(centerP: 0, halfFrac: outerHalfFrac) * (1.08 + 0.12 * t)
        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: 0,
            halfFrac: outerHalfFrac, halfP: outerHalfP,
            topColor: SIMD4(color.x, color.y, color.z, 0.20 * ringAlpha),
            bottomColor: SIMD4(color.x, color.y, color.z, 0.08 * ringAlpha),
            emissive: 0.58
        )
        let innerHalfFrac = beatNoteHalfFrac * (1.08 + 0.38 * t)
        let innerHalfP = stageDiamondHalfP(centerP: 0, halfFrac: innerHalfFrac) * (0.98 + 0.10 * t)
        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: 0,
            halfFrac: innerHalfFrac, halfP: innerHalfP,
            topColor: SIMD4(1, 1, 1, 0.34 * ringAlpha + 0.20 * fastFlash),
            bottomColor: SIMD4(color.x, color.y, color.z, 0.26 * ringAlpha),
            emissive: 0.90
        )

        let lineWidth = noteHalfWidth * (1.56 + 0.80 * t) * visualXScale
        let scanAlpha = max(0, fade - 0.18 * t)
        quad(
            &vertices,
            x: origin.x - lineWidth,
            y: origin.y - 0.004,
            w: lineWidth * 2,
            h: 0.008,
            color: SIMD4(1, 1, 1, 0.42 * scanAlpha),
            emissive: 1.15
        )
        quad(
            &vertices,
            x: origin.x - lineWidth * 0.70,
            y: origin.y + 0.028 + 0.020 * t,
            w: lineWidth * 1.40,
            h: 0.004,
            color: SIMD4(color.x, color.y, color.z, 0.30 * scanAlpha),
            emissive: 0.80
        )
        quad(
            &vertices,
            x: origin.x - lineWidth * 0.46,
            y: origin.y - 0.034 - 0.012 * t,
            w: lineWidth * 0.92,
            h: 0.004,
            color: SIMD4(1, 1, 1, 0.24 * scanAlpha),
            emissive: 0.80
        )
    }

    private func drawHitReceptor(
        centerFrac: Float,
        color: SIMD3<Float>,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let alpha = max(0, min(1, fade * fade * 0.78 + fastFlash * 0.34))
        guard alpha > 0.004 else { return }

        let halfFrac = beatNoteHalfFrac
        let halfP = stageDiamondHalfP(centerP: 0, halfFrac: halfFrac)
        let coreHalfFrac = halfFrac * 0.34
        let coreP = halfP * 0.10
        let coreHalfP = stageDiamondHalfP(centerP: coreP, halfFrac: coreHalfFrac) * 1.18

        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: 0,
            halfFrac: halfFrac * 1.14, halfP: halfP * 1.14,
            topColor: SIMD4(color.x, color.y, color.z, 0.12 * alpha),
            bottomColor: SIMD4(color.x, color.y, color.z, 0.06 * alpha),
            emissive: 0.45
        )
        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: 0,
            halfFrac: halfFrac, halfP: halfP,
            topColor: SIMD4(1, 0.92, 0.48, 0.40 * alpha),
            bottomColor: SIMD4(color.x, color.y, color.z, 0.34 * alpha),
            emissive: 0.90
        )
        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: coreP,
            halfFrac: coreHalfFrac, halfP: coreHalfP,
            topColor: SIMD4(1, 1, 1, 0.82 * alpha),
            bottomColor: SIMD4(1, 0.90, 0.58, 0.58 * alpha),
            emissive: 1.35
        )
    }

    private func hitParticles(_ instances: inout [RhythmParticleInstance], effect: RhythmEffect, t: Float) {
        let life = t / 0.55
        guard life < 1 else { return }
        let base = color(for: effect.type, alpha: 1)
        let centerFrac = -1 + (Float(effect.lane) + 0.5) * Stage.laneFracWidth
        let origin = project(frac: centerFrac, p: 0)
        let seed = UInt32(truncatingIfNeeded: effect.lane &+ Int(effect.startTime * 1000))
        for index in 0..<min(22, quality.maxParticlesPerHit) {
            // Deterministic pseudo-random spray derived from the effect identity,
            // so no extra per-particle state needs to live in the session.
            var h = seed &+ UInt32(index) &* 668_265_263
            h = (h ^ (h >> 13)) &* 1_274_126_177
            h = h ^ (h >> 16)
            let r0 = Float(h & 0xFFFF) / 65_535
            let r1 = Float((h >> 16) & 0xFFFF) / 65_535
            let angle = Float.pi * (0.10 + 0.80 * r0)
            let speed = 0.36 + 0.86 * r1
            let dist = speed * life * 0.44
            let px = origin.x + cos(angle) * dist * visualXScale
            let py = origin.y + sin(angle) * dist - 0.12 * life * life
            let size = 0.025 * (1 - life * 0.72) * (0.68 + 0.62 * r1)
            let whiten = 0.45 * (1 - life)
            let sparkColor = SIMD4<Float>(
                base.x + (1 - base.x) * whiten,
                base.y + (1 - base.y) * whiten,
                base.z + (1 - base.z) * whiten,
                (1 - life) * 0.95
            )
            instances.append(
                RhythmParticleInstance(
                    center: SIMD2(px, py),
                    halfSize: SIMD2(size * 0.62 * visualXScale, size),
                    color: sparkColor,
                    emissive: 1.00,
                    rotation: (r0 - 0.5) * 0.72
                )
            )
        }
    }

    private func hitHologramColor(for judgement: JudgementType) -> SIMD3<Float> {
        switch judgement {
        case .perfect: return SIMD3<Float>(1.00, 0.88, 0.28)
        case .great: return SIMD3<Float>(0.35, 1.00, 0.66)
        case .good, .okay: return SIMD3<Float>(0.38, 0.78, 1.00)
        case .miss: return SIMD3<Float>(0.62, 0.62, 0.68)
        }
    }

    private enum NoteStyle {
        case tap
        case accent
        case holdHead
        case holdTail
        case holdActive
    }
    
    private struct NotePalette {
        let bodyTop: SIMD3<Float>
        let bodyBottom: SIMD3<Float>
        let border: SIMD3<Float>
        let emissive: Float
    }
    
    private func notePalette(for style: NoteStyle, tint: SIMD3<Float>, fade: Float) -> NotePalette {
        let readableTint = liftedColor(tint, minimumBrightness: 0.48)
        let styleColor: SIMD3<Float>
        let emissive: Float
        
        switch style {
        case .tap:
            styleColor = mix(readableTint, SIMD3<Float>(0.36, 0.78, 1.00), amount: 0.24)
            emissive = 0.50
        case .accent:
            styleColor = mix(readableTint, SIMD3<Float>(1.00, 0.42, 0.86), amount: 0.28)
            emissive = 0.62
        case .holdHead, .holdTail:
            styleColor = mix(readableTint, SIMD3<Float>(0.38, 1.00, 0.66), amount: 0.22)
            emissive = 0.48
        case .holdActive:
            styleColor = mix(readableTint, SIMD3<Float>(0.70, 1.00, 0.84), amount: 0.30)
            emissive = 0.72
        }
        
        return NotePalette(
            bodyTop: lighten(styleColor, amount: style == .accent ? 0.30 : 0.24),
            bodyBottom: darken(styleColor, amount: style == .tap ? 0.24 : 0.18),
            border: darken(styleColor, amount: 0.58),
            emissive: emissive * fade
        )
    }
    
    private func liftedColor(_ color: SIMD3<Float>, minimumBrightness: Float) -> SIMD3<Float> {
        let brightness = max(color.x, max(color.y, color.z))
        guard brightness < minimumBrightness else { return color }
        let boost = brightness < 0.01 ? 1 : minimumBrightness / brightness
        return brightness < 0.01 ? SIMD3<Float>(0.45, 0.55, 1.0) : clampColor(color * boost)
    }
    
    private func mix(_ lhs: SIMD3<Float>, _ rhs: SIMD3<Float>, amount: Float) -> SIMD3<Float> {
        lhs * (1 - amount) + rhs * amount
    }
    
    private func lighten(_ color: SIMD3<Float>, amount: Float) -> SIMD3<Float> {
        clampColor(mix(color, SIMD3<Float>(1, 1, 1), amount: amount))
    }
    
    private func darken(_ color: SIMD3<Float>, amount: Float) -> SIMD3<Float> {
        clampColor(color * (1 - amount))
    }
    
    private func clampColor(_ color: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3<Float>(
            max(0, min(1, color.x)),
            max(0, min(1, color.y)),
            max(0, min(1, color.z))
        )
    }

    /// Faceted note gem: glow shell + dark rim + colored face + bright core,
    /// projected as a tile on the highway plane.
    private func noteGemInstance(
        _ instances: inout [RhythmDiamondInstance],
        centerFrac: Float,
        p: Float,
        style: NoteStyle,
        fade: Float,
        tint: SIMD3<Float>,
        swipeDirection: SwipeDirection = .none
    ) {
        guard fade > 0.01 else { return }
        let noteGlow = RhythmVisualTuning.noteEmissiveScale
        let centerP = max(Stage.bottomP, min(1, p))
        let halfFrac = beatNoteHalfFrac
        let halfP = stageDiamondHalfP(centerP: centerP, halfFrac: halfFrac)

        let palette = notePalette(for: style, tint: tint, fade: fade)
        let bodyTop = SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, fade)
        let bodyBottom = SIMD4(palette.bodyBottom.x, palette.bodyBottom.y, palette.bodyBottom.z, fade)
        let border = SIMD4(palette.border.x, palette.border.y, palette.border.z, fade)

        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: centerP - halfP * 0.08,
            halfFrac: halfFrac * 1.08,
            halfP: halfP * 0.94,
            topColor: SIMD4(0, 0, 0, fade * 0.08),
            bottomColor: SIMD4(0, 0, 0, fade * 0.18)
        )
        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: centerP,
            halfFrac: halfFrac * RhythmVisualTuning.noteBorderScale,
            halfP: halfP * RhythmVisualTuning.noteBorderScale,
            topColor: border,
            bottomColor: border
        )
        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: centerP,
            halfFrac: halfFrac,
            halfP: halfP,
            topColor: bodyTop,
            bottomColor: bodyBottom,
            emissive: palette.emissive * noteGlow
        )

        let coreP = centerP + halfP * 0.10
        let coreHalfFrac = halfFrac * 0.34
        let coreHalfP = stageDiamondHalfP(centerP: coreP, halfFrac: coreHalfFrac) * 1.18
        let shadeP = centerP - halfP * 0.18
        let shadeHalfFrac = halfFrac * 0.26
        let shadeHalfP = stageDiamondHalfP(centerP: shadeP, halfFrac: shadeHalfFrac)
        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: coreP,
            halfFrac: coreHalfFrac,
            halfP: coreHalfP,
            topColor: SIMD4(1, 1, 1, fade * 0.98),
            bottomColor: SIMD4(1, 1, 1, fade * 0.58),
            emissive: 1.35 * noteGlow
        )
        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: shadeP,
            halfFrac: shadeHalfFrac,
            halfP: shadeHalfP,
            topColor: SIMD4(0, 0, 0, fade * 0.08),
            bottomColor: SIMD4(0, 0, 0, fade * 0.18)
        )
    }

    private func appendStageDiamondInstance(
        _ instances: inout [RhythmDiamondInstance],
        centerFrac: Float,
        p: Float,
        halfFrac: Float,
        halfP: Float,
        topColor: SIMD4<Float>,
        bottomColor: SIMD4<Float>,
        emissive: Float = 0
    ) {
        guard halfFrac > 0, halfP > 0 else { return }
        let centerP = max(Stage.bottomP, min(1, p))
        let topP = min(1, centerP + halfP)
        let bottomP = max(Stage.bottomP, centerP - halfP)
        let leftFrac = centerFrac - halfFrac
        let rightFrac = centerFrac + halfFrac
        instances.append(
            RhythmDiamondInstance(
                top: project(frac: centerFrac, p: topP),
                left: project(frac: leftFrac, p: centerP),
                right: project(frac: rightFrac, p: centerP),
                bottom: project(frac: centerFrac, p: bottomP),
                topColor: topColor,
                bottomColor: bottomColor,
                emissive: emissive
            )
        )
    }

    private func noteGem(
        _ vertices: inout [RhythmVertex],
        centerFrac: Float,
        p: Float,
        style: NoteStyle,
        fade: Float,
        tint: SIMD3<Float>,
        swipeDirection: SwipeDirection = .none
    ) {
        guard fade > 0.01 else { return }
        let noteGlow = RhythmVisualTuning.noteEmissiveScale
        let centerP = max(Stage.bottomP, min(1, p))
        let halfFrac = beatNoteHalfFrac
        let halfP = stageDiamondHalfP(centerP: centerP, halfFrac: halfFrac)

        let palette = notePalette(for: style, tint: tint, fade: fade)
        let bodyTop = SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, fade)
        let bodyBottom = SIMD4(palette.bodyBottom.x, palette.bodyBottom.y, palette.bodyBottom.z, fade)
        let border = SIMD4(palette.border.x, palette.border.y, palette.border.z, fade)

        stageDiamond(&vertices, centerFrac: centerFrac, p: centerP - halfP * 0.08, halfFrac: halfFrac * 1.08, halfP: halfP * 0.94, topColor: SIMD4(0, 0, 0, fade * 0.08), bottomColor: SIMD4(0, 0, 0, fade * 0.18))
        stageDiamond(&vertices, centerFrac: centerFrac, p: centerP, halfFrac: halfFrac * RhythmVisualTuning.noteBorderScale, halfP: halfP * RhythmVisualTuning.noteBorderScale, topColor: border, bottomColor: border)
        stageDiamond(&vertices, centerFrac: centerFrac, p: centerP, halfFrac: halfFrac, halfP: halfP, topColor: bodyTop, bottomColor: bodyBottom, emissive: palette.emissive * noteGlow)
        let coreP = centerP + halfP * 0.10
        let coreHalfFrac = halfFrac * 0.34
        let coreHalfP = stageDiamondHalfP(centerP: coreP, halfFrac: coreHalfFrac) * 1.18
        let shadeP = centerP - halfP * 0.18
        let shadeHalfFrac = halfFrac * 0.26
        let shadeHalfP = stageDiamondHalfP(centerP: shadeP, halfFrac: shadeHalfFrac)
        stageDiamond(&vertices, centerFrac: centerFrac, p: coreP, halfFrac: coreHalfFrac, halfP: coreHalfP, topColor: SIMD4(1, 1, 1, fade * 0.98), bottomColor: SIMD4(1, 1, 1, fade * 0.58), emissive: 1.35 * noteGlow)
        stageDiamond(&vertices, centerFrac: centerFrac, p: shadeP, halfFrac: shadeHalfFrac, halfP: shadeHalfP, topColor: SIMD4(0, 0, 0, fade * 0.08), bottomColor: SIMD4(0, 0, 0, fade * 0.18))
        if style == .accent {
            drawSwipeMarker(&vertices, centerFrac: centerFrac, p: centerP, halfFrac: halfFrac, halfP: halfP, direction: swipeDirection, fade: fade)
        }
    }

    private func drawSwipeMarker(
        _ vertices: inout [RhythmVertex],
        centerFrac: Float,
        p: Float,
        halfFrac: Float,
        halfP: Float,
        direction: SwipeDirection,
        fade: Float
    ) {
        let center = project(frac: centerFrac, p: p)
        let xHalf = abs(project(frac: centerFrac + halfFrac * 0.45, p: p).x - center.x)
        let yHalf = abs(project(frac: centerFrac, p: p + halfP * 0.56).y - center.y)
        let marker = SIMD4<Float>(1, 1, 1, RhythmVisualTuning.swipeMarkerAlpha * fade)
        let shadow = SIMD4<Float>(0.18, 0.02, 0.22, 0.42 * fade)
        let noteGlow = RhythmVisualTuning.noteEmissiveScale

        func markerTriangle(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, color: SIMD4<Float>) {
            triangle(&vertices, a: a, b: b, c: c, color: color, emissive: color.w > 0.5 ? 0.95 * noteGlow : 0)
        }

        switch direction {
        case .left:
            markerTriangle(
                SIMD2(center.x - xHalf * 0.95, center.y),
                SIMD2(center.x + xHalf * 0.32, center.y + yHalf * 0.76),
                SIMD2(center.x + xHalf * 0.32, center.y - yHalf * 0.76),
                color: shadow
            )
            markerTriangle(
                SIMD2(center.x - xHalf * 0.78, center.y),
                SIMD2(center.x + xHalf * 0.22, center.y + yHalf * 0.58),
                SIMD2(center.x + xHalf * 0.22, center.y - yHalf * 0.58),
                color: marker
            )
        case .right:
            markerTriangle(
                SIMD2(center.x + xHalf * 0.95, center.y),
                SIMD2(center.x - xHalf * 0.32, center.y + yHalf * 0.76),
                SIMD2(center.x - xHalf * 0.32, center.y - yHalf * 0.76),
                color: shadow
            )
            markerTriangle(
                SIMD2(center.x + xHalf * 0.78, center.y),
                SIMD2(center.x - xHalf * 0.22, center.y + yHalf * 0.58),
                SIMD2(center.x - xHalf * 0.22, center.y - yHalf * 0.58),
                color: marker
            )
        case .up:
            markerTriangle(
                SIMD2(center.x, center.y + yHalf * 0.95),
                SIMD2(center.x - xHalf * 0.82, center.y - yHalf * 0.22),
                SIMD2(center.x + xHalf * 0.82, center.y - yHalf * 0.22),
                color: shadow
            )
            markerTriangle(
                SIMD2(center.x, center.y + yHalf * 0.76),
                SIMD2(center.x - xHalf * 0.62, center.y - yHalf * 0.16),
                SIMD2(center.x + xHalf * 0.62, center.y - yHalf * 0.16),
                color: marker
            )
        case .down:
            markerTriangle(
                SIMD2(center.x, center.y - yHalf * 0.95),
                SIMD2(center.x - xHalf * 0.82, center.y + yHalf * 0.22),
                SIMD2(center.x + xHalf * 0.82, center.y + yHalf * 0.22),
                color: shadow
            )
            markerTriangle(
                SIMD2(center.x, center.y - yHalf * 0.76),
                SIMD2(center.x - xHalf * 0.62, center.y + yHalf * 0.16),
                SIMD2(center.x + xHalf * 0.62, center.y + yHalf * 0.16),
                color: marker
            )
        case .none:
            quad(
                &vertices,
                x: center.x - xHalf * 0.62,
                y: center.y - yHalf * 0.10,
                w: xHalf * 1.24,
                h: yHalf * 0.20,
                color: marker,
                emissive: 0.95
            )
        }
    }

    /// Horizontal capsule (rounded-ended bar) with a vertical color gradient.
    private func capsule(_ vertices: inout [RhythmVertex], cx: Float, cy: Float, halfWidth: Float, halfHeight: Float, topColor: SIMD4<Float>, bottomColor: SIMD4<Float>, emissive: Float = 0) {
        guard halfWidth > 0, halfHeight > 0 else { return }
        let straightHalf = max(0, halfWidth - halfHeight)
        quadCorners(
            &vertices,
            bl: SIMD2(cx - straightHalf, cy - halfHeight),
            br: SIMD2(cx + straightHalf, cy - halfHeight),
            tl: SIMD2(cx - straightHalf, cy + halfHeight),
            tr: SIMD2(cx + straightHalf, cy + halfHeight),
            colorBL: bottomColor, colorBR: bottomColor, colorTL: topColor, colorTR: topColor,
            emissive: emissive
        )
        // Rounded end caps as half-disc fans.
        let segments = 8
        for side in [Float(-1), Float(1)] {
            let endX = cx + side * straightHalf
            // Left cap sweeps pi/2 -> 3pi/2, right cap -pi/2 -> pi/2.
            let startAngle = side < 0 ? Float.pi / 2 : -Float.pi / 2
            for index in 0..<segments {
                let a0 = startAngle + Float(index) / Float(segments) * Float.pi
                let a1 = startAngle + Float(index + 1) / Float(segments) * Float.pi
                let midColor = SIMD4<Float>(
                    (topColor.x + bottomColor.x) * 0.5,
                    (topColor.y + bottomColor.y) * 0.5,
                    (topColor.z + bottomColor.z) * 0.5,
                    (topColor.w + bottomColor.w) * 0.5
                )
                let c0 = sin(a0) > 0 ? topColor : bottomColor
                let c1 = sin(a1) > 0 ? topColor : bottomColor
                vertices.append(RhythmVertex(position: SIMD2(endX, cy), color: midColor, emissive: emissive))
                vertices.append(RhythmVertex(position: SIMD2(endX + cos(a0) * halfHeight, cy + sin(a0) * halfHeight), color: c0, emissive: emissive))
                vertices.append(RhythmVertex(position: SIMD2(endX + cos(a1) * halfHeight, cy + sin(a1) * halfHeight), color: c1, emissive: emissive))
            }
        }
    }

    private func diamond(_ vertices: inout [RhythmVertex], cx: Float, cy: Float, radius: Float, color: SIMD4<Float>, emissive: Float = 0) {
        let top = RhythmVertex(position: SIMD2(cx, cy + radius), color: color, emissive: emissive)
        let bottom = RhythmVertex(position: SIMD2(cx, cy - radius), color: color, emissive: emissive)
        let halfWidth = radius * 0.62 * visualXScale
        let left = RhythmVertex(position: SIMD2(cx - halfWidth, cy), color: color, emissive: emissive)
        let right = RhythmVertex(position: SIMD2(cx + halfWidth, cy), color: color, emissive: emissive)
        vertices.append(top)
        vertices.append(left)
        vertices.append(right)
        vertices.append(bottom)
        vertices.append(right)
        vertices.append(left)
    }

    private func gemDiamond(_ vertices: inout [RhythmVertex], cx: Float, cy: Float, halfWidth: Float, halfHeight: Float, topColor: SIMD4<Float>, bottomColor: SIMD4<Float>, emissive: Float = 0) {
        guard halfWidth > 0, halfHeight > 0 else { return }
        let scaledHalfWidth = halfWidth * visualXScale
        let midColor = SIMD4<Float>(
            (topColor.x + bottomColor.x) * 0.5,
            (topColor.y + bottomColor.y) * 0.5,
            (topColor.z + bottomColor.z) * 0.5,
            (topColor.w + bottomColor.w) * 0.5
        )
        let top = RhythmVertex(position: SIMD2(cx, cy + halfHeight), color: topColor, emissive: emissive)
        let bottom = RhythmVertex(position: SIMD2(cx, cy - halfHeight), color: bottomColor, emissive: emissive)
        let left = RhythmVertex(position: SIMD2(cx - scaledHalfWidth, cy), color: midColor, emissive: emissive)
        let right = RhythmVertex(position: SIMD2(cx + scaledHalfWidth, cy), color: midColor, emissive: emissive)
        vertices.append(top)
        vertices.append(left)
        vertices.append(right)
        vertices.append(bottom)
        vertices.append(right)
        vertices.append(left)
    }

    private func stageDiamondHalfP(centerP: Float, halfFrac: Float) -> Float {
        let safeP = max(Stage.bottomP, min(1, centerP))
        let scale = perspectiveScale(safeP)
        let xHalfClip = halfFrac * Stage.bottomHalfWidth * scale * highwayXScale
        let desiredYHalf = xHalfClip * max(0.1, viewportAspect) * 0.62
        let depthDenominator = 1 + Stage.depth * max(safeP, Stage.bottomP)
        let norm = Stage.depth / (1 + Stage.depth)
        let dyDP = (Stage.topY - Stage.hitY) * Stage.depth / (norm * depthDenominator * depthDenominator)
        return min(0.14, max(0.006, desiredYHalf / max(0.001, dyDP)))
    }

    private func stageDiamond(_ vertices: inout [RhythmVertex], centerFrac: Float, p: Float, halfFrac: Float, halfP: Float, topColor: SIMD4<Float>, bottomColor: SIMD4<Float>, emissive: Float = 0) {
        guard halfFrac > 0, halfP > 0 else { return }
        let centerP = max(Stage.bottomP, min(1, p))
        let topP = min(1, centerP + halfP)
        let bottomP = max(Stage.bottomP, centerP - halfP)
        let midColor = SIMD4<Float>(
            (topColor.x + bottomColor.x) * 0.5,
            (topColor.y + bottomColor.y) * 0.5,
            (topColor.z + bottomColor.z) * 0.5,
            (topColor.w + bottomColor.w) * 0.5
        )
        let top = RhythmVertex(position: project(frac: centerFrac, p: topP), color: topColor, emissive: emissive)
        let bottom = RhythmVertex(position: project(frac: centerFrac, p: bottomP), color: bottomColor, emissive: emissive)
        let left = RhythmVertex(position: project(frac: centerFrac - halfFrac, p: centerP), color: midColor, emissive: emissive)
        let right = RhythmVertex(position: project(frac: centerFrac + halfFrac, p: centerP), color: midColor, emissive: emissive)
        vertices.append(top)
        vertices.append(left)
        vertices.append(right)
        vertices.append(bottom)
        vertices.append(right)
        vertices.append(left)
    }

    /// Quad in highway space: lateral fractions + track distances, projected.
    private func stageQuad(_ vertices: inout [RhythmVertex], fracLeft: Float, fracRight: Float, pBottom: Float, pTop: Float, colorBottom: SIMD4<Float>, colorTop: SIMD4<Float>, emissive: Float = 0) {
        stageQuadCorners(
            &vertices,
            fracLeft: fracLeft, fracRight: fracRight, pBottom: pBottom, pTop: pTop,
            colorBL: colorBottom, colorBR: colorBottom, colorTL: colorTop, colorTR: colorTop,
            emissive: emissive
        )
    }

    private func stageQuadCorners(_ vertices: inout [RhythmVertex], fracLeft: Float, fracRight: Float, pBottom: Float, pTop: Float, colorBL: SIMD4<Float>, colorBR: SIMD4<Float>, colorTL: SIMD4<Float>, colorTR: SIMD4<Float>, emissive: Float = 0) {
        quadCorners(
            &vertices,
            bl: project(frac: fracLeft, p: pBottom),
            br: project(frac: fracRight, p: pBottom),
            tl: project(frac: fracLeft, p: pTop),
            tr: project(frac: fracRight, p: pTop),
            colorBL: colorBL, colorBR: colorBR, colorTL: colorTL, colorTR: colorTR,
            emissive: emissive
        )
    }

    private func quadCorners(_ vertices: inout [RhythmVertex], bl: SIMD2<Float>, br: SIMD2<Float>, tl: SIMD2<Float>, tr: SIMD2<Float>, colorBL: SIMD4<Float>, colorBR: SIMD4<Float>, colorTL: SIMD4<Float>, colorTR: SIMD4<Float>, emissive: Float = 0) {
        let a = RhythmVertex(position: bl, color: colorBL, emissive: emissive)
        let b = RhythmVertex(position: br, color: colorBR, emissive: emissive)
        let c = RhythmVertex(position: tl, color: colorTL, emissive: emissive)
        let d = RhythmVertex(position: tr, color: colorTR, emissive: emissive)
        vertices.append(a)
        vertices.append(b)
        vertices.append(c)
        vertices.append(b)
        vertices.append(d)
        vertices.append(c)
    }

    private func textWidth(_ text: String, scale: Float) -> Float {
        var width: Float = 0
        for character in text.uppercased() {
            width += scale * (character == " " ? RhythmTextStyle.spaceAdvance : RhythmTextStyle.characterAdvance)
        }
        return max(0, width - scale * (RhythmTextStyle.characterAdvance - 5 * RhythmTextStyle.cellWidth))
    }

    private func drawTextCentered(_ text: String, y: Float, scale: Float, color: SIMD4<Float>, emissive: Float = 0, vertices: inout [RhythmVertex]) {
        drawText(text, x: -textWidth(text, scale: scale) / 2, y: y, scale: scale, color: color, emissive: emissive, vertices: &vertices)
    }

    private func drawTextRight(_ text: String, rightX: Float, y: Float, scale: Float, color: SIMD4<Float>, emissive: Float = 0, vertices: inout [RhythmVertex]) {
        drawText(text, x: rightX - textWidth(text, scale: scale), y: y, scale: scale, color: color, emissive: emissive, vertices: &vertices)
    }

    private func color(for judgement: JudgementType, alpha: Float) -> SIMD4<Float> {
        switch judgement {
        case .perfect: return SIMD4(1, 0.86, 0.30, alpha)
        case .great: return SIMD4(0.35, 1, 0.55, alpha)
        case .good, .okay: return SIMD4(0.40, 0.72, 1, alpha)
        case .miss: return SIMD4(0.62, 0.62, 0.68, alpha)
        }
    }

    private func judgementText(_ judgement: JudgementType) -> String {
        switch judgement {
        case .perfect: return "PERFECT"
        case .great: return "GREAT"
        case .good, .okay: return "GOOD"
        case .miss: return "MISS"
        }
    }

    private func quad(_ vertices: inout [RhythmVertex], x: Float, y: Float, w: Float, h: Float, color: SIMD4<Float>, emissive: Float = 0) {
        let a = RhythmVertex(position: SIMD2(x, y), color: color, emissive: emissive)
        let b = RhythmVertex(position: SIMD2(x + w, y), color: color, emissive: emissive)
        let c = RhythmVertex(position: SIMD2(x, y + h), color: color, emissive: emissive)
        let d = RhythmVertex(position: SIMD2(x + w, y + h), color: color, emissive: emissive)
        vertices.append(a)
        vertices.append(b)
        vertices.append(c)
        vertices.append(b)
        vertices.append(d)
        vertices.append(c)
    }

    private func triangle(_ vertices: inout [RhythmVertex], a: SIMD2<Float>, b: SIMD2<Float>, c: SIMD2<Float>, color: SIMD4<Float>, emissive: Float = 0) {
        vertices.append(RhythmVertex(position: a, color: color, emissive: emissive))
        vertices.append(RhythmVertex(position: b, color: color, emissive: emissive))
        vertices.append(RhythmVertex(position: c, color: color, emissive: emissive))
    }

    private func diagonalBar(
        _ vertices: inout [RhythmVertex],
        center: SIMD2<Float>,
        halfWidth: Float,
        halfHeight: Float,
        rising: Bool,
        color: SIMD4<Float>,
        emissive: Float = 0
    ) {
        let start = SIMD2(center.x - halfWidth, center.y + (rising ? -halfHeight : halfHeight))
        let end = SIMD2(center.x + halfWidth, center.y + (rising ? halfHeight : -halfHeight))
        let direction = end - start
        let length = max(0.001, sqrt(direction.x * direction.x + direction.y * direction.y))
        let normal = SIMD2(-direction.y / length, direction.x / length) * 0.012
        quadCorners(
            &vertices,
            bl: start - normal,
            br: start + normal,
            tl: end - normal,
            tr: end + normal,
            colorBL: color,
            colorBR: color,
            colorTL: color,
            colorTR: color,
            emissive: emissive
        )
    }

    private func drawText(_ text: String, x: Float, y: Float, scale: Float, color: SIMD4<Float>, emissive: Float = 0, vertices: inout [RhythmVertex]) {
        textCache.appendText(text, x: x, y: y, scale: scale, color: color, emissive: emissive, glyphs: glyphs, vertices: &vertices, makeQuad: quad)
    }

    private let glyphs: [Character: [Int]] = [
        "0": [0b11111, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b11111],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b11110, 0b00001, 0b00001, 0b11110, 0b10000, 0b10000, 0b11111],
        "3": [0b11110, 0b00001, 0b00001, 0b01110, 0b00001, 0b00001, 0b11110],
        "4": [0b10010, 0b10010, 0b10010, 0b11111, 0b00010, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b10000, 0b11110, 0b00001, 0b00001, 0b11110],
        "6": [0b01111, 0b10000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00001, 0b11110],
        "A": [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "B": [0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110],
        "C": [0b01111, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b01111],
        "D": [0b11110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b11110],
        "E": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111],
        "F": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b10000],
        "G": [0b01111, 0b10000, 0b10000, 0b10111, 0b10001, 0b10001, 0b01111],
        "I": [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b11111],
        "L": [0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b11111],
        "M": [0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001],
        "N": [0b10001, 0b11001, 0b10101, 0b10011, 0b10001, 0b10001, 0b10001],
        "O": [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "P": [0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000],
        "R": [0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001],
        "S": [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110],
        "T": [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100],
        "U": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "V": [0b10001, 0b10001, 0b10001, 0b10001, 0b01010, 0b01010, 0b00100],
        "W": [0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001],
        ".": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b01100, 0b01100],
        "!": [0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00000, 0b00100],
        "%": [0b11001, 0b11010, 0b00100, 0b01000, 0b10110, 0b00110, 0b00000]
    ]
}
