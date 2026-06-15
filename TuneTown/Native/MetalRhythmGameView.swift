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
    let judgementID: Int
}

private extension RhythmSessionSnapshot {
    func requiresImmediateHUDPublish(comparedTo previous: RhythmSessionSnapshot) -> Bool {
        state != previous.state ||
        countdownText != previous.countdownText ||
        combo != previous.combo ||
        latestJudgement != previous.latestJudgement ||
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

        self.notes = sorted
        self.lanes = laneIndexes
        self.durationSeconds = sorted.map { $0.timeSeconds + max(0, $0.durationSeconds) }.max() ?? 0
    }
}

private enum RhythmRules {
    static let perfectWindow = 0.050
    static let greatWindow = 0.100
    static let goodWindow = 0.150
    static let missWindow = 0.200
    static let travelTime = 2.2
    static let countdownPreviewSeconds = 3.5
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

private struct RhythmNoteState {
    var hit = false
    var missed = false
    var holdingPointerId: Int?
    var holdStarted = false
    var holdStartAccuracy: Float = 0
}

private enum RhythmInputPhase {
    case down
    case move
    case up
}

private struct RhythmInputEvent {
    let phase: RhythmInputPhase
    let pointerId: Int
    let x: Float
    let y: Float
    let hostTime: UInt64
}

#if DEBUG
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
#endif

final class MetalRhythmSession: ObservableObject {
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
        judgementID: 0
    )

    private var chart: RhythmChart?
    private var noteStates: [RhythmNoteState] = []
    private var laneCursors = Array(repeating: 0, count: 4)
    private var visibleCursors = Array(repeating: 0, count: 4)
    private var activeTouches: [Int: (lane: Int, noteIndex: Int?)] = [:]
    private var lanePresses = Array(repeating: 0.0, count: 4)
    private var effects: [RhythmEffect] = []
    private var inputEvents: [RhythmInputEvent] = []
    private var replayEvents: [JudgementEvent] = []
    private var completedRun: RhythmRunSummary?
    private var countdownText: String?
    private var latestJudgement: JudgementType?
    private var judgementID = 0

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

    private let audioEngine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private var audioFile: AVAudioFile?
    private var preparedAudioURL: URL?
    private var scheduledStartHostTime: UInt64?
    private var countdownPreviewStartHostTime: UInt64?
    private var audioDurationSeconds: Double?
    private var audioPrepared = false
    private var lastAudioTime = 0.0
#if DEBUG
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "RhythmSession")
    private var perfStats = RhythmSessionPerfStats()
#endif

    init() {
        audioEngine.attach(playerNode)
        audioEngine.connect(playerNode, to: audioEngine.mainMixerNode, format: nil)
    }

    func loadChart(notes: [ChartNote]) async throws {
        // Sorting and lane indexing are O(n log n) over the whole chart; build
        // off the main thread, then publish to session state on the main
        // thread (where the MTKView draw loop reads it).
        let chart = try await Task.detached(priority: .userInitiated) {
            try RhythmChart(notes: notes)
        }.value
        await MainActor.run {
            self.apply(chart: chart)
        }
    }

    private func apply(chart: RhythmChart) {
        self.chart = chart
        noteStates = Array(repeating: RhythmNoteState(), count: chart.notes.count)
        laneCursors = Array(repeating: 0, count: 4)
        visibleCursors = Array(repeating: 0, count: 4)
        activeTouches.removeAll(keepingCapacity: true)
        effects.removeAll(keepingCapacity: true)
        inputEvents.removeAll(keepingCapacity: true)
        replayEvents.removeAll(keepingCapacity: true)
        completedRun = nil
        countdownText = nil
        latestJudgement = nil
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
            try AVAudioSession.sharedInstance().setActive(true)
            if !audioEngine.isRunning {
                try audioEngine.start()
            }

            let preparedURL = localURL
            let preparedFile = file
            await MainActor.run {
                self.preparedAudioURL = preparedURL
                self.audioFile = preparedFile
                self.audioDurationSeconds = Double(preparedFile.length) / preparedFile.fileFormat.sampleRate
                self.audioPrepared = true
                self.updateHUDSnapshot()
            }
        } catch {
            await MainActor.run {
                self.state = .failed("Audio unavailable. Check your connection and try again.")
                self.updateHUDSnapshot()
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

    func startScheduled() {
        guard audioPrepared, let audioFile else {
            state = .failed("Audio unavailable. Check your connection and try again.")
            updateHUDSnapshot()
            return
        }

        resetForRun()
        state = .running
        countdownText = nil
        latestJudgement = nil
        countdownPreviewStartHostTime = nil
        let startHostTime = mach_absolute_time() + hostTicks(forSeconds: 0.05)
        runStartHostTime = startHostTime
        scheduledStartHostTime = startHostTime
        lastAudioTime = 0

        playerNode.stop()
        let startTime = AVAudioTime(hostTime: startHostTime)
        playerNode.scheduleFile(audioFile, at: startTime, completionHandler: nil)
        playerNode.play(at: startTime)
        updateHUDSnapshot()
    }

    func pause() {
        guard case .running = state else { return }
        playerNode.pause()
        state = .paused
        updateHUDSnapshot()
    }

    func resume() {
        guard case .paused = state else { return }
        playerNode.play()
        state = .running
        updateHUDSnapshot()
    }

    func stop() {
        playerNode.stop()
        countdownText = nil
        inputEvents.removeAll(keepingCapacity: true)
        state = .idle
        latestJudgement = nil
        countdownPreviewStartHostTime = nil
        updateHUDSnapshot()
    }

    func restart() {
        playerNode.stop()
        resetForRun()
        state = audioPrepared ? .prepared : .idle
        updateHUDSnapshot()
    }

    func setCountdownText(_ text: String?) {
        if text != nil && countdownText == nil {
            countdownPreviewStartHostTime = mach_absolute_time()
        } else if text == nil {
            countdownPreviewStartHostTime = nil
        }
        countdownText = text
        updateHUDSnapshot()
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
        themeTint = tint
    }

    fileprivate func queueInput(_ event: RhythmInputEvent) {
        guard case .running = state else { return }
        guard inputEvents.count < 64 else { return }
        inputEvents.append(event)
    }

    private func handleTouchDown(pointerId: Int, x: Float, y: Float, audioTime: Double) {
        guard case .running = state, let chart else { return }
        let lane = lane(for: x)
        lanePresses[lane] = 1
        let noteIndex = candidateNote(in: lane, at: audioTime)
        activeTouches[pointerId] = (lane, noteIndex)

        guard let noteIndex else { return }
        let note = chart.notes[noteIndex]
        let delta = audioTime - note.timeSeconds
        let judgement = RhythmRules.judgement(delta: delta)
        if judgement == .miss {
            noteStates[noteIndex].missed = true
            let judgementTime = judgementTime(for: note)
            enqueue(.miss, lane: lane, noteTime: judgementTime, inputTime: audioTime, delta: audioTime - judgementTime, coverage: 0)
            advanceLaneCursor(lane)
            return
        }

        if note.type == .hold {
            noteStates[noteIndex].holdStarted = true
            noteStates[noteIndex].holdingPointerId = pointerId
            noteStates[noteIndex].holdStartAccuracy = RhythmRules.accuracy(judgement)
            return
        }

        noteStates[noteIndex].hit = true
        enqueue(judgement, lane: lane, noteTime: note.timeSeconds, inputTime: audioTime, delta: delta, coverage: 1)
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

    func pollCompletedRun() -> RhythmRunSummary? {
        let summary = completedRun
        completedRun = nil
        return summary
    }

    func snapshot() -> RhythmSessionSnapshot {
        RhythmSessionSnapshot(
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
            judgementID: judgementID
        )
    }

    fileprivate func advanceFrame(into model: RhythmRenderModel) {
#if DEBUG
        let signpostState = signposter.beginInterval("AdvanceFrame")
        defer { signposter.endInterval("AdvanceFrame", signpostState) }
#endif
        let audioTime = currentSongTime()
        let renderTime = visualSongTime(audioTime: audioTime)
        if case .running = state {
            drainInputEvents(audioTime: audioTime)
            update(audioTime: audioTime)
        }

        for index in lanePresses.indices {
            lanePresses[index] = max(0, lanePresses[index] - 0.08)
        }
        effects.removeAll { audioTime - $0.startTime > $0.duration }
        if effects.isEmpty, latestJudgement != nil {
            latestJudgement = nil
        }

        writeRenderModel(into: model, audioTime: renderTime)
        updateHUDSnapshot()
#if DEBUG
        perfStats.recordFrame(audioTime: audioTime, hostTime: mach_absolute_time(), pendingInputCount: inputEvents.count)
#endif
    }

    private func drainInputEvents(audioTime: Double) {
        guard !inputEvents.isEmpty else { return }
        let frameHostTime = mach_absolute_time()
        for event in inputEvents {
            let eventAudioTime = songTime(forInputHostTime: event.hostTime, fallbackAudioTime: audioTime)
#if DEBUG
            perfStats.recordInputLatency(
                processLatency: hostTimeDeltaSeconds(from: event.hostTime, to: frameHostTime),
                audioLatency: audioTime - eventAudioTime
            )
#endif
            switch event.phase {
            case .down:
                handleTouchDown(pointerId: event.pointerId, x: event.x, y: event.y, audioTime: eventAudioTime)
            case .move:
                handleTouchMove(pointerId: event.pointerId, x: event.x, y: event.y)
            case .up:
                handleTouchUp(pointerId: event.pointerId, x: event.x, y: event.y, audioTime: eventAudioTime)
            }
        }
        inputEvents.removeAll(keepingCapacity: true)
    }

    private func writeRenderModel(into model: RhythmRenderModel, audioTime: Double) {
        model.reset(
            audioTime: audioTime,
            score: score,
            combo: combo,
            accuracy: currentAccuracy,
            state: state,
            countdownText: countdownText
        )

        model.themeTint = themeTint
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
                    let note = chart.notes[index]
                    let endTime = note.timeSeconds + max(0, note.durationSeconds)
                    if endTime >= minTime { break }
                    visibleCursors[lane] += 1
                }

                var cursor = visibleCursors[lane]
                while cursor < laneIndexes.count {
                    let index = laneIndexes[cursor]
                    let note = chart.notes[index]
                    if note.timeSeconds > maxTime { break }

                    let endTime = note.timeSeconds + max(0, note.durationSeconds)
                    let noteState = noteStates[index]
                    let activeHitHold = note.type == .hold && noteState.holdStarted && !noteState.hit && !noteState.missed && audioTime <= endTime
                    if !noteState.missed && (!noteState.hit || activeHitHold) {
                        model.notes.append(
                            RhythmRenderNote(
                                lane: note.lane,
                                timeSeconds: note.timeSeconds,
                                durationSeconds: max(0, note.durationSeconds),
                                type: note.type,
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
                        let releaseTarget = note.timeSeconds + max(0, note.durationSeconds)
                        if let pointerId = noteStates[noteIndex].holdingPointerId,
                           activeTouches[pointerId] != nil,
                           audioTime >= releaseTarget {
                            completeHold(noteIndex: noteIndex, audioTime: audioTime)
                            continue
                        }
                        if audioTime > releaseTarget + RhythmRules.missWindow {
                            noteStates[noteIndex].holdStarted = false
                            noteStates[noteIndex].holdingPointerId = nil
                            noteStates[noteIndex].missed = true
                            enqueue(.miss, lane: lane, noteTime: releaseTarget, inputTime: audioTime, delta: audioTime - releaseTarget, coverage: 0)
                            laneCursors[lane] += 1
                            continue
                        }
                    } else if audioTime > note.timeSeconds + RhythmRules.missWindow {
                        noteStates[noteIndex].missed = true
                        let noteTime = judgementTime(for: note)
                        enqueue(.miss, lane: lane, noteTime: noteTime, inputTime: audioTime, delta: audioTime - noteTime, coverage: 0)
                        laneCursors[lane] += 1
                        continue
                    }
                    break
                }

                if audioTime > note.timeSeconds + RhythmRules.missWindow {
                    noteStates[noteIndex].missed = true
                    enqueue(.miss, lane: lane, noteTime: note.timeSeconds, inputTime: audioTime, delta: audioTime - note.timeSeconds, coverage: 0)
                    laneCursors[lane] += 1
                    continue
                }
                break
            }
        }

        let chartEnd = max(chart.durationSeconds, audioDurationSeconds ?? chart.durationSeconds)
        if audioTime > chartEnd + RhythmRules.missWindow {
            finishRun()
        }
    }

    private func finishRun() {
        guard case .running = state else { return }
        state = .finished
        playerNode.stop()
        let durationMs: Int?
        if let runStartHostTime {
            durationMs = Int(hostTimeDeltaSeconds(from: runStartHostTime, to: mach_absolute_time()) * 1000)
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

    private func judgementTime(for note: ChartNote) -> Double {
        if note.type == .hold {
            return note.timeSeconds + max(0, note.durationSeconds)
        }
        return note.timeSeconds
    }

    private func completeHold(noteIndex: Int, audioTime: Double) {
        guard let chart, chart.notes.indices.contains(noteIndex) else { return }
        guard noteStates[noteIndex].holdStarted, !noteStates[noteIndex].hit, !noteStates[noteIndex].missed else { return }

        let note = chart.notes[noteIndex]
        let releaseTarget = note.timeSeconds + max(0, note.durationSeconds)
        let delta = audioTime - releaseTarget
        let judgement = RhythmRules.judgement(delta: delta)
        let startAccuracy = noteStates[noteIndex].holdStartAccuracy
        let pointerId = noteStates[noteIndex].holdingPointerId

        noteStates[noteIndex].holdStarted = false
        noteStates[noteIndex].holdingPointerId = nil

        if judgement == .miss {
            noteStates[noteIndex].missed = true
            enqueue(.miss, lane: note.lane, noteTime: releaseTarget, inputTime: audioTime, delta: delta, coverage: 0)
        } else {
            noteStates[noteIndex].hit = true
            let finalAccuracy = min(startAccuracy, RhythmRules.accuracy(judgement))
            enqueue(judgement, lane: note.lane, noteTime: releaseTarget, inputTime: audioTime, delta: delta, coverage: finalAccuracy)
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

    private func enqueue(_ judgement: JudgementType, lane: Int, noteTime: Double, inputTime: Double, delta: Double, coverage: Float) {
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
        replayEvents.append(event)
        effects.append(RhythmEffect(type: judgement, lane: lane, startTime: inputTime, duration: 0.65))
        latestJudgement = judgement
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
        noteStates = Array(repeating: RhythmNoteState(), count: chart.notes.count)
        laneCursors = Array(repeating: 0, count: 4)
        visibleCursors = Array(repeating: 0, count: 4)
        activeTouches.removeAll(keepingCapacity: true)
        lanePresses = Array(repeating: 0, count: 4)
        effects.removeAll(keepingCapacity: true)
        inputEvents.removeAll(keepingCapacity: true)
        replayEvents.removeAll(keepingCapacity: true)
        completedRun = nil
        countdownText = nil
        latestJudgement = nil
        countdownPreviewStartHostTime = nil
        resetScore()
        updateHUDSnapshot()
    }

    private func updateHUDSnapshot(force: Bool = false) {
        let snapshot = self.snapshot()
        guard snapshot != hudSnapshot else { return }
        if !force, case .running = state, !snapshot.requiresImmediateHUDPublish(comparedTo: hudSnapshot) {
            let now = mach_absolute_time()
            if lastHUDSnapshotPublishHostTime != 0,
               hostTimeDeltaSeconds(from: lastHUDSnapshotPublishHostTime, to: now) < RhythmRules.hudPublishInterval {
                return
            }
        }
        lastHUDSnapshotPublishHostTime = mach_absolute_time()
#if DEBUG
        perfStats.recordHUDPublish()
#endif
        if Thread.isMainThread {
            hudSnapshot = snapshot
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.hudSnapshot != snapshot else { return }
                self.hudSnapshot = snapshot
            }
        }
    }

    private func lane(for x: Float) -> Int {
        min(3, max(0, Int(x * 4)))
    }

    private func currentSongTime() -> Double {
        guard let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            if case .running = state, let runStartHostTime {
                return max(0, hostTimeDeltaSeconds(from: runStartHostTime, to: mach_absolute_time()))
            }
            return lastAudioTime
        }
        let audioTime = Double(playerTime.sampleTime) / playerTime.sampleRate
        if audioTime.isFinite {
            lastAudioTime = max(0, audioTime)
        }
        return lastAudioTime
    }

    private func songTime(forInputHostTime hostTime: UInt64, fallbackAudioTime: Double) -> Double {
        guard let scheduledStartHostTime else {
            return fallbackAudioTime
        }
        if hostTime <= scheduledStartHostTime {
            return 0
        }
        let songTime = hostTimeDeltaSeconds(from: scheduledStartHostTime, to: hostTime)
        return songTime.isFinite ? max(0, songTime) : fallbackAudioTime
    }

    private func visualSongTime(audioTime: Double) -> Double {
        guard countdownText != nil, let countdownPreviewStartHostTime else {
            return audioTime
        }
        let elapsed = hostTimeDeltaSeconds(from: countdownPreviewStartHostTime, to: mach_absolute_time())
        return min(0, elapsed - RhythmRules.countdownPreviewSeconds)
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

    private func hostTimeDeltaSeconds(from: UInt64, to: UInt64) -> Double {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let nanos = Double(to - from) * Double(timebase.numer) / Double(timebase.denom)
        return nanos / 1_000_000_000
    }

    private func hostTicks(forSeconds seconds: Double) -> UInt64 {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let nanos = seconds * 1_000_000_000
        return UInt64(nanos * Double(timebase.denom) / Double(timebase.numer))
    }
}

private struct RhythmEffect {
    let type: JudgementType
    let lane: Int
    let startTime: Double
    let duration: Double
}

private struct RhythmRenderNote {
    let lane: Int
    let timeSeconds: Double
    let durationSeconds: Double
    let type: NoteType
    let activeHitHold: Bool
}

private final class RhythmRenderModel {
    var audioTime = 0.0
    var score = 0
    var combo = 0
    var accuracy: Float = 0
    var state: RhythmSessionState = .idle
    var countdownText: String?
    var lanePresses = Array(repeating: Float(0), count: 4)
    var notes: [RhythmRenderNote] = []
    var effects: [RhythmEffect] = []
    var themeTint = SIMD3<Float>(0.45, 0.55, 1)
    var songDuration = 0.0

    init() {
        notes.reserveCapacity(128)
        effects.reserveCapacity(32)
    }

    func reset(audioTime: Double, score: Int, combo: Int, accuracy: Float, state: RhythmSessionState, countdownText: String?) {
        self.audioTime = audioTime
        self.score = score
        self.combo = combo
        self.accuracy = accuracy
        self.state = state
        self.countdownText = countdownText
        notes.removeAll(keepingCapacity: true)
        effects.removeAll(keepingCapacity: true)
    }
}

struct MetalRhythmGameView: UIViewRepresentable {
    let session: MetalRhythmSession
    var onRunCompleted: (RhythmRunSummary) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session, onRunCompleted: onRunCompleted)
    }

    func makeUIView(context: Context) -> MTKView {
        let view = RhythmMTKView()
        view.device = MTLCreateSystemDefaultDevice()
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        view.preferredFramesPerSecond = min(120, max(1, UIScreen.main.maximumFramesPerSecond))
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.framebufferOnly = true
        view.isMultipleTouchEnabled = true
        view.session = session
        view.delegate = context.coordinator
        context.coordinator.configure(view: view)
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.onRunCompleted = onRunCompleted
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        private let session: MetalRhythmSession
        private var renderer: RhythmMetalRenderer?
        private let renderModel = RhythmRenderModel()
        var onRunCompleted: (RhythmRunSummary) -> Void

        init(session: MetalRhythmSession, onRunCompleted: @escaping (RhythmRunSummary) -> Void) {
            self.session = session
            self.onRunCompleted = onRunCompleted
        }

        func configure(view: MTKView) {
            guard let device = view.device else { return }
            let pixelFormat = view.colorPixelFormat
            // Shader compilation + pipeline creation can take 100ms+ on older
            // devices; build the renderer off the main thread so presenting
            // the game doesn't hang the UI. draw(in:) no-ops until it's ready
            // (the view just shows its clear color, behind the loading state).
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let renderer = RhythmMetalRenderer(device: device, colorPixelFormat: pixelFormat)
                DispatchQueue.main.async {
                    self?.renderer = renderer
                }
            }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let renderer else { return }
            renderer.profiler.beginFrame(targetFPS: min(view.preferredFramesPerSecond, UIScreen.main.maximumFramesPerSecond))
            session.advanceFrame(into: renderModel)
            renderer.profiler.markAdvanceComplete()
            renderer.draw(model: renderModel, in: view)
            if let summary = session.pollCompletedRun() {
                onRunCompleted(summary)
            }
        }
    }
}

private final class RhythmMTKView: MTKView {
    weak var session: MetalRhythmSession?
    private var touchPointerIds: [UITouch: Int] = [:]
    private var nextPointerId = 0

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
            let normalizedX = Float(point.x / max(1, bounds.width))
            let normalizedY = Float(point.y / max(1, bounds.height))
            let hostTime = mach_absolute_time()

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
}

private struct RhythmVertex {
    var position: SIMD2<Float>
    var color: SIMD4<Float>
}

private struct RhythmFrameProfile {
    var advanceMs: Double = 0
    var buildMs: Double = 0
    var drawableWaitMs: Double = 0
    var encodeMs: Double = 0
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

    func beginEncode() {
        encodeStart = CACurrentMediaTime()
    }

    func endEncode() {
        current.encodeMs = (CACurrentMediaTime() - encodeStart) * 1000
    }

    func endFrame() -> RhythmFrameProfile {
        current.frameMs = (CACurrentMediaTime() - frameStart) * 1000
        frames[frameIndex] = current
        frameIndex = (frameIndex + 1) % frames.count
#if DEBUG
        if current.frameMs > targetMs * 1.2 {
            let now = CACurrentMediaTime()
            if now - lastSlowFrameLog > 1 {
                lastSlowFrameLog = now
                print(String(format: "[RhythmFrame] slow %.1fms advance %.1f build %.1f drawable %.1f encode %.1f notes %d vertices %d", current.frameMs, current.advanceMs, current.buildMs, current.drawableWaitMs, current.encodeMs, current.visibleNotes, current.vertices))
            }
        }
#endif
        return current
    }
}

private struct RhythmTextKey: Hashable {
    let text: String
    let xBits: Int
    let yBits: Int
    let scaleBits: Int
    let rBits: Int
    let gBits: Int
    let bBits: Int
    let aBits: Int

    init(_ text: String, x: Float, y: Float, scale: Float, color: SIMD4<Float>) {
        self.text = text.uppercased()
        self.xBits = Int((x * 10_000).rounded())
        self.yBits = Int((y * 10_000).rounded())
        self.scaleBits = Int((scale * 10_000).rounded())
        self.rBits = Int((color.x * 1_000).rounded())
        self.gBits = Int((color.y * 1_000).rounded())
        self.bBits = Int((color.z * 1_000).rounded())
        self.aBits = Int((color.w * 1_000).rounded())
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
        glyphs: [Character: [Int]],
        vertices: inout [RhythmVertex],
        makeQuad: (inout [RhythmVertex], Float, Float, Float, Float, SIMD4<Float>) -> Void
    ) {
        let key = RhythmTextKey(text, x: x, y: y, scale: scale, color: color)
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
                        shadowColor
                    )
                    makeQuad(
                        &mesh,
                        glyphX,
                        glyphY,
                        scale * RhythmTextStyle.cellWidth,
                        scale * RhythmTextStyle.cellHeight,
                        faceColor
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

private final class RhythmMetalRenderer {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var dynamicBuffers: [MTLBuffer] = []
    private var bufferIndex = 0
    private let maxVertices = 24_000
    private var vertices: [RhythmVertex] = []
    let profiler = RhythmFrameProfiler()
    private let textCache = RhythmTextMeshCache()
#if DEBUG
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "RhythmRenderer")
#endif

    init?(device: MTLDevice, colorPixelFormat: MTLPixelFormat) {
        self.device = device
        guard let commandQueue = device.makeCommandQueue() else { return nil }
        self.commandQueue = commandQueue

        let shaderSource = """
        #include <metal_stdlib>
        using namespace metal;
        struct VertexIn { float2 position; float4 color; };
        struct VertexOut { float4 position [[position]]; float4 color; };
        vertex VertexOut rhythm_vertex(uint vertexID [[vertex_id]], constant VertexIn *vertices [[buffer(0)]]) {
            VertexOut out;
            out.position = float4(vertices[vertexID].position, 0.0, 1.0);
            out.color = vertices[vertexID].color;
            return out;
        }
        fragment float4 rhythm_fragment(VertexOut in [[stage_in]]) {
            return in.color;
        }
        """

        guard let library = try? device.makeLibrary(source: shaderSource, options: nil),
              let vertex = library.makeFunction(name: "rhythm_vertex"),
              let fragment = library.makeFunction(name: "rhythm_fragment") else {
            return nil
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        self.pipeline = pipeline

        let bytes = maxVertices * MemoryLayout<RhythmVertex>.stride
        for _ in 0..<3 {
            if let buffer = device.makeBuffer(length: bytes, options: .storageModeShared) {
                dynamicBuffers.append(buffer)
            }
        }
        vertices.reserveCapacity(8_000)
    }

    func draw(model: RhythmRenderModel, in view: MTKView) {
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
        var visibleNoteCount = 0
        buildScene(model: model, vertices: &vertices, visibleNoteCount: &visibleNoteCount)
        profiler.endBuild(visibleNotes: visibleNoteCount, vertices: vertices.count)
#if DEBUG
        signposter.endInterval("BuildScene", buildSignpost)
#endif

        let vertexCount = min(vertices.count, maxVertices)
        let buffer = dynamicBuffers[bufferIndex]
        bufferIndex = (bufferIndex + 1) % dynamicBuffers.count
        vertices.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress {
                memcpy(buffer.contents(), baseAddress, vertexCount * MemoryLayout<RhythmVertex>.stride)
            }
        }

        profiler.beginDrawableWait()
        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        profiler.endDrawableWait()

        profiler.beginEncode()
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertexCount)
        encoder.endEncoding()
        commandBuffer.present(drawable)
#if DEBUG
        signposter.emitEvent("CommandBufferCommit")
#endif
        commandBuffer.commit()
        profiler.endEncode()
        _ = profiler.endFrame()
    }

    // MARK: Perspective highway

    /// Pseudo-3D stage layout. `p` is normalized track distance: 0 at the
    /// judgment line, 1 at the spawn horizon, slightly negative below the line.
    private enum Stage {
        static let hitY: Float = -0.62
        static let topY: Float = 0.82
        static let bottomHalfWidth: Float = 0.94
        static let depth: Float = 3.0
        /// p value where the highway reaches the bottom edge of the screen.
        static let bottomP: Float = -0.055
        /// Lateral lane width in stage fraction space ([-1, 1] across 4 lanes).
        static let laneFracWidth: Float = 0.5
    }

    private func perspectiveScale(_ p: Float) -> Float {
        1 / (1 + Stage.depth * max(p, Stage.bottomP))
    }

    /// Maps a lateral stage fraction (-1 left edge ... 1 right edge) and track
    /// distance p to screen space, foreshortening toward the vanishing point.
    private func project(frac: Float, p: Float) -> SIMD2<Float> {
        let s = perspectiveScale(p)
        let norm = Stage.depth / (1 + Stage.depth)
        let y = Stage.hitY + (Stage.topY - Stage.hitY) * ((1 - s) / norm)
        return SIMD2(frac * Stage.bottomHalfWidth * s, y)
    }

    private func buildScene(model: RhythmRenderModel, vertices: inout [RhythmVertex], visibleNoteCount: inout Int) {
        let tint = model.themeTint
        let audioTime = model.audioTime

        // Background: dark vertical gradient pulled toward the track's theme color.
        let backgroundBottom = SIMD4<Float>(0.015 + tint.x * 0.085, 0.015 + tint.y * 0.085, 0.03 + tint.z * 0.10, 1)
        let backgroundTop = SIMD4<Float>(0.01, 0.01, 0.025, 1)
        quadCorners(
            &vertices,
            bl: SIMD2(-1, -1), br: SIMD2(1, -1), tl: SIMD2(-1, 1), tr: SIMD2(1, 1),
            colorBL: backgroundBottom, colorBR: backgroundBottom,
            colorTL: backgroundTop, colorTR: backgroundTop
        )

        // Highway lanes (trapezoids converging on the vanishing point).
        for lane in 0..<4 {
            let fracL = -1 + Float(lane) * Stage.laneFracWidth
            let press = model.lanePresses[lane]
            let bottom = SIMD4<Float>(
                0.09 + press * 0.16 + tint.x * 0.06,
                0.09 + press * 0.16 + tint.y * 0.06,
                0.14 + press * 0.20 + tint.z * 0.08,
                0.90
            )
            let top = SIMD4<Float>(0.03 + press * 0.05, 0.03 + press * 0.05, 0.06 + press * 0.07, 0.92)
            stageQuad(&vertices, fracLeft: fracL, fracRight: fracL + Stage.laneFracWidth, pBottom: Stage.bottomP, pTop: 1, colorBottom: bottom, colorTop: top)
        }

        // Lane dividers fading toward the horizon.
        for divider in 1..<4 {
            let frac = -1 + Float(divider) * Stage.laneFracWidth
            stageQuad(
                &vertices,
                fracLeft: frac - 0.005, fracRight: frac + 0.005,
                pBottom: Stage.bottomP, pTop: 1,
                colorBottom: SIMD4(0.55, 0.58, 0.72, 0.42),
                colorTop: SIMD4(0.55, 0.58, 0.72, 0.10)
            )
        }

        // Stage frame: bright inner edge plus a soft theme-colored outer glow.
        for side in [Float(-1), Float(1)] {
            stageQuad(
                &vertices,
                fracLeft: side - 0.011, fracRight: side + 0.011,
                pBottom: Stage.bottomP, pTop: 1,
                colorBottom: SIMD4(0.95, 0.96, 1, 0.85),
                colorTop: SIMD4(0.95, 0.96, 1, 0.22)
            )
            let glowInner = SIMD4<Float>(tint.x, tint.y, tint.z, 0.45)
            let glowOuter = SIMD4<Float>(tint.x, tint.y, tint.z, 0)
            let glowInnerTop = SIMD4<Float>(tint.x, tint.y, tint.z, 0.10)
            stageQuadCorners(
                &vertices,
                fracLeft: side < 0 ? side - 0.09 : side + 0.011,
                fracRight: side < 0 ? side - 0.011 : side + 0.09,
                pBottom: Stage.bottomP, pTop: 1,
                colorBL: side < 0 ? glowOuter : glowInner,
                colorBR: side < 0 ? glowInner : glowOuter,
                colorTL: side < 0 ? glowOuter : glowInnerTop,
                colorTR: side < 0 ? glowInnerTop : glowOuter
            )
        }

        // Glowing judgment line.
        let lineLeft = project(frac: -1, p: 0).x
        let lineRight = project(frac: 1, p: 0).x
        let lineWidth = lineRight - lineLeft
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.055, w: lineWidth, h: 0.11, color: SIMD4(tint.x, tint.y, tint.z, 0.20))
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.024, w: lineWidth, h: 0.048, color: SIMD4(tint.x * 0.5 + 0.5, tint.y * 0.5 + 0.5, tint.z * 0.5 + 0.5, 0.30))
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.009, w: lineWidth, h: 0.018, color: SIMD4(1, 1, 1, 0.92))

        // Receptors: lane-width markers on the judgment line that flash on press.
        for lane in 0..<4 {
            let centerFrac = -1 + (Float(lane) + 0.5) * Stage.laneFracWidth
            let press = model.lanePresses[lane]
            let pos = project(frac: centerFrac, p: 0)
            capsule(
                &vertices,
                cx: pos.x, cy: pos.y,
                halfWidth: Stage.laneFracWidth * 0.5 * Stage.bottomHalfWidth * 0.74,
                halfHeight: 0.022,
                topColor: SIMD4(1, 1, 1, 0.10 + press * 0.42),
                bottomColor: SIMD4(1, 1, 1, 0.05 + press * 0.30)
            )
        }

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
                    let bodyHalfFrac = Stage.laneFracWidth * 0.5 * 0.60
                    let bodyAlpha: Float = note.activeHitHold ? 0.60 : 0.40
                    stageQuad(
                        &vertices,
                        fracLeft: centerFrac - bodyHalfFrac, fracRight: centerFrac + bodyHalfFrac,
                        pBottom: headP, pTop: tailP,
                        colorBottom: SIMD4(0.45, 1, 0.66, bodyAlpha * headFade),
                        colorTop: SIMD4(0.30, 0.88, 0.55, bodyAlpha * 0.8 * tailFade)
                    )
                    noteBar(&vertices, centerFrac: centerFrac, p: tailP, style: .holdTail, fade: tailFade)
                }
                noteBar(&vertices, centerFrac: centerFrac, p: headP, style: note.activeHitHold ? .holdActive : .holdHead, fade: headFade)
            } else {
                noteBar(&vertices, centerFrac: centerFrac, p: headP, style: .tap, fade: headFade)
            }
        }

        // Hit effects: lane flash + particle burst per judgement.
        var latestEffect: RhythmEffect?
        for effect in model.effects {
            if latestEffect == nil || effect.startTime > latestEffect!.startTime {
                latestEffect = effect
            }
            guard effect.type != .miss else { continue }
            let age = max(0, Float(audioTime - effect.startTime))
            let t = min(1, age / Float(effect.duration))

            let fracL = -1 + Float(effect.lane) * Stage.laneFracWidth
            let flashAlpha = max(0, 1 - t * 2.2) * 0.32
            if flashAlpha > 0.005 {
                stageQuad(
                    &vertices,
                    fracLeft: fracL + 0.015, fracRight: fracL + Stage.laneFracWidth - 0.015,
                    pBottom: 0, pTop: 0.40,
                    colorBottom: SIMD4(1, 1, 1, flashAlpha),
                    colorTop: SIMD4(1, 1, 1, 0)
                )
            }
            hitParticles(&vertices, effect: effect, t: t)
        }
        // Song progress bar.
        if model.songDuration > 0 {
            let progress = Float(max(0, min(1, audioTime / model.songDuration)))
            quad(&vertices, x: -0.93, y: 0.965, w: 1.86, h: 0.012, color: SIMD4(1, 1, 1, 0.14))
            quad(&vertices, x: -0.93, y: 0.965, w: 1.86 * progress, h: 0.012, color: SIMD4(tint.x * 0.5 + 0.5, tint.y * 0.5 + 0.5, tint.z * 0.5 + 0.5, 0.85))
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
        drawTextCentered(judgementText(effect.type), y: -0.30, scale: 0.030 * pop, color: textColor, vertices: &vertices)
    }

    private func hitParticles(_ vertices: inout [RhythmVertex], effect: RhythmEffect, t: Float) {
        let life = t / 0.55
        guard life < 1 else { return }
        let base = color(for: effect.type, alpha: 1)
        let centerFrac = -1 + (Float(effect.lane) + 0.5) * Stage.laneFracWidth
        let origin = project(frac: centerFrac, p: 0)
        let seed = UInt32(truncatingIfNeeded: effect.lane &+ Int(effect.startTime * 1000))
        for index in 0..<9 {
            // Deterministic pseudo-random spray derived from the effect identity,
            // so no extra per-particle state needs to live in the session.
            var h = seed &+ UInt32(index) &* 668_265_263
            h = (h ^ (h >> 13)) &* 1_274_126_177
            h = h ^ (h >> 16)
            let r0 = Float(h & 0xFFFF) / 65_535
            let r1 = Float((h >> 16) & 0xFFFF) / 65_535
            let angle = Float.pi * (0.12 + 0.76 * r0)
            let speed = 0.30 + 0.50 * r1
            let dist = speed * life * 0.42
            let px = origin.x + cos(angle) * dist
            let py = origin.y + sin(angle) * dist - 0.16 * life * life
            let size = 0.020 * (1 - life * 0.65) * (0.7 + 0.6 * r1)
            let whiten = 0.35 * (1 - life)
            let sparkColor = SIMD4<Float>(
                base.x + (1 - base.x) * whiten,
                base.y + (1 - base.y) * whiten,
                base.z + (1 - base.z) * whiten,
                (1 - life) * 0.95
            )
            diamond(&vertices, cx: px, cy: py, radius: size, color: sparkColor)
        }
    }

    private enum NoteStyle {
        case tap
        case holdHead
        case holdTail
        case holdActive
    }

    /// Sekai-style bar note: rounded capsule spanning most of the lane width,
    /// drawn as border + colored body + bright core stripe, scaled by perspective.
    private func noteBar(_ vertices: inout [RhythmVertex], centerFrac: Float, p: Float, style: NoteStyle, fade: Float) {
        guard fade > 0.01 else { return }
        let pos = project(frac: centerFrac, p: p)
        let scale = perspectiveScale(p)
        let halfWidth = Stage.laneFracWidth * 0.5 * Stage.bottomHalfWidth * 0.86 * scale
        let halfHeight: Float = 0.040 * scale

        let bodyTop: SIMD4<Float>
        let bodyBottom: SIMD4<Float>
        let border: SIMD4<Float>
        switch style {
        case .tap:
            bodyTop = SIMD4(0.45, 0.85, 1, fade)
            bodyBottom = SIMD4(0.10, 0.55, 0.95, fade)
            border = SIMD4(0.04, 0.26, 0.55, fade)
        case .holdHead, .holdTail:
            bodyTop = SIMD4(0.55, 1, 0.72, fade)
            bodyBottom = SIMD4(0.12, 0.78, 0.42, fade)
            border = SIMD4(0.03, 0.42, 0.22, fade)
        case .holdActive:
            bodyTop = SIMD4(0.72, 1, 0.84, fade)
            bodyBottom = SIMD4(0.30, 0.95, 0.58, fade)
            border = SIMD4(0.08, 0.55, 0.30, fade)
        }

        capsule(&vertices, cx: pos.x, cy: pos.y, halfWidth: halfWidth, halfHeight: halfHeight, topColor: border, bottomColor: border)
        capsule(&vertices, cx: pos.x, cy: pos.y, halfWidth: halfWidth - 0.010 * scale, halfHeight: halfHeight - 0.008 * scale, topColor: bodyTop, bottomColor: bodyBottom)
        capsule(&vertices, cx: pos.x, cy: pos.y, halfWidth: halfWidth * 0.62, halfHeight: halfHeight * 0.26, topColor: SIMD4(1, 1, 1, fade * 0.95), bottomColor: SIMD4(1, 1, 1, fade * 0.75))
    }

    /// Horizontal capsule (rounded-ended bar) with a vertical color gradient.
    private func capsule(_ vertices: inout [RhythmVertex], cx: Float, cy: Float, halfWidth: Float, halfHeight: Float, topColor: SIMD4<Float>, bottomColor: SIMD4<Float>) {
        guard halfWidth > 0, halfHeight > 0 else { return }
        let straightHalf = max(0, halfWidth - halfHeight)
        quadCorners(
            &vertices,
            bl: SIMD2(cx - straightHalf, cy - halfHeight),
            br: SIMD2(cx + straightHalf, cy - halfHeight),
            tl: SIMD2(cx - straightHalf, cy + halfHeight),
            tr: SIMD2(cx + straightHalf, cy + halfHeight),
            colorBL: bottomColor, colorBR: bottomColor, colorTL: topColor, colorTR: topColor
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
                vertices.append(RhythmVertex(position: SIMD2(endX, cy), color: midColor))
                vertices.append(RhythmVertex(position: SIMD2(endX + cos(a0) * halfHeight, cy + sin(a0) * halfHeight), color: c0))
                vertices.append(RhythmVertex(position: SIMD2(endX + cos(a1) * halfHeight, cy + sin(a1) * halfHeight), color: c1))
            }
        }
    }

    private func diamond(_ vertices: inout [RhythmVertex], cx: Float, cy: Float, radius: Float, color: SIMD4<Float>) {
        let top = RhythmVertex(position: SIMD2(cx, cy + radius), color: color)
        let bottom = RhythmVertex(position: SIMD2(cx, cy - radius), color: color)
        let left = RhythmVertex(position: SIMD2(cx - radius * 0.62, cy), color: color)
        let right = RhythmVertex(position: SIMD2(cx + radius * 0.62, cy), color: color)
        vertices.append(contentsOf: [top, left, right, bottom, right, left])
    }

    /// Quad in highway space: lateral fractions + track distances, projected.
    private func stageQuad(_ vertices: inout [RhythmVertex], fracLeft: Float, fracRight: Float, pBottom: Float, pTop: Float, colorBottom: SIMD4<Float>, colorTop: SIMD4<Float>) {
        stageQuadCorners(
            &vertices,
            fracLeft: fracLeft, fracRight: fracRight, pBottom: pBottom, pTop: pTop,
            colorBL: colorBottom, colorBR: colorBottom, colorTL: colorTop, colorTR: colorTop
        )
    }

    private func stageQuadCorners(_ vertices: inout [RhythmVertex], fracLeft: Float, fracRight: Float, pBottom: Float, pTop: Float, colorBL: SIMD4<Float>, colorBR: SIMD4<Float>, colorTL: SIMD4<Float>, colorTR: SIMD4<Float>) {
        quadCorners(
            &vertices,
            bl: project(frac: fracLeft, p: pBottom),
            br: project(frac: fracRight, p: pBottom),
            tl: project(frac: fracLeft, p: pTop),
            tr: project(frac: fracRight, p: pTop),
            colorBL: colorBL, colorBR: colorBR, colorTL: colorTL, colorTR: colorTR
        )
    }

    private func quadCorners(_ vertices: inout [RhythmVertex], bl: SIMD2<Float>, br: SIMD2<Float>, tl: SIMD2<Float>, tr: SIMD2<Float>, colorBL: SIMD4<Float>, colorBR: SIMD4<Float>, colorTL: SIMD4<Float>, colorTR: SIMD4<Float>) {
        let a = RhythmVertex(position: bl, color: colorBL)
        let b = RhythmVertex(position: br, color: colorBR)
        let c = RhythmVertex(position: tl, color: colorTL)
        let d = RhythmVertex(position: tr, color: colorTR)
        vertices.append(contentsOf: [a, b, c, b, d, c])
    }

    private func textWidth(_ text: String, scale: Float) -> Float {
        var width: Float = 0
        for character in text.uppercased() {
            width += scale * (character == " " ? RhythmTextStyle.spaceAdvance : RhythmTextStyle.characterAdvance)
        }
        return max(0, width - scale * (RhythmTextStyle.characterAdvance - 5 * RhythmTextStyle.cellWidth))
    }

    private func drawTextCentered(_ text: String, y: Float, scale: Float, color: SIMD4<Float>, vertices: inout [RhythmVertex]) {
        drawText(text, x: -textWidth(text, scale: scale) / 2, y: y, scale: scale, color: color, vertices: &vertices)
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

    private func quad(_ vertices: inout [RhythmVertex], x: Float, y: Float, w: Float, h: Float, color: SIMD4<Float>) {
        let a = RhythmVertex(position: SIMD2(x, y), color: color)
        let b = RhythmVertex(position: SIMD2(x + w, y), color: color)
        let c = RhythmVertex(position: SIMD2(x, y + h), color: color)
        let d = RhythmVertex(position: SIMD2(x + w, y + h), color: color)
        vertices.append(contentsOf: [a, b, c, b, d, c])
    }

    private func drawText(_ text: String, x: Float, y: Float, scale: Float, color: SIMD4<Float>, vertices: inout [RhythmVertex]) {
        textCache.appendText(text, x: x, y: y, scale: scale, color: color, glyphs: glyphs, vertices: &vertices, makeQuad: quad)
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
