import Foundation
import UIKit

/// Drives the radio: keeps the session's clock, mixes the static against the stations as the dial
/// moves, pulses haptics near a live station, and records a station once the dial has held inside
/// its band for `lockMs`.
@MainActor
final class RadioViewModel: ObservableObject {
    enum Phase: Equatable {
        case off
        case loading
        case playing
        case ended
    }

    @Published private(set) var phase: Phase = .off
    /// The dial, in MHz.
    @Published private(set) var frequency: Double = 98.0
    /// 0...1: the strongest station at the dial right now (the signal meter).
    @Published private(set) var signal: Double = 0
    /// 0...1 toward recording the station the dial is locked on.
    @Published private(set) var lockProgress: Double = 0
    /// Rarity of the station the dial is inside the band of, while it is.
    @Published private(set) var lockRarity: String?
    @Published private(set) var isCapturing = false
    @Published private(set) var capturesLeft: Int?
    @Published private(set) var capturesPerDay: Int
    @Published private(set) var secondsLeft: Int = 0
    @Published var revealCard: GrantedCard?
    @Published var revealFrequency: Double?
    @Published var errorMessage: String?

    private var sessionId: String?
    private var stations: [RadioStation] = []
    private var captured: Set<String> = []
    private var sessionMs: Double = 600_000
    private var lockMs: Double = 1500
    /// The session clock: the server's elapsed time when it answered, counted on with the device's
    /// uptime (which doesn't jump when the wall clock is changed).
    private var elapsedAtReceive: Double = 0
    private var uptimeAtReceive: TimeInterval = 0
    private var lastTick: TimeInterval = 0

    private var lockStationId: String?
    private var levels: [String: Float] = [:]
    private var noiseLevel: Float = 0.4

    private let audio = RadioAudioEngine()
    private var loop: Task<Void, Never>?

    private let pulse = UIImpactFeedbackGenerator(style: .rigid)
    private let detent = UISelectionFeedbackGenerator()
    private var nextPulseAt: TimeInterval = 0
    private var lastDetent = 0

    init() {
        capturesPerDay = Int(FeatureFlagService.shared.number(.radio, "captures_per_day", fallback: 3))
    }

    var canRecord: Bool { (capturesLeft ?? 0) > 0 }

    // MARK: - Session

    func switchOn() async {
        guard phase != .loading else { return }
        stop()
        phase = .loading
        errorMessage = nil
        do {
            let session = try await RadioService.startSession()
            // The player left while the stations were loading: stay silent.
            guard phase == .loading else { return }
            guard let sessionId = session.sessionId, let stations = session.stations, !stations.isEmpty else {
                throw CollectorError.server(code: "radio_unavailable", message: "No stations are broadcasting right now. Try again soon.")
            }
            self.sessionId = sessionId
            self.stations = stations
            captured = []
            sessionMs = Double(session.sessionMs ?? 600_000)
            lockMs = Double(max(300, session.lockMs ?? 1500))
            capturesLeft = session.capturesLeft
            if let perDay = session.capturesPerDay { capturesPerDay = perDay }

            try audio.start(clips: stations.compactMap { station in
                station.clipData.map { (stationId: station.stationId, data: $0) }
            })

            elapsedAtReceive = Double(session.elapsedMs ?? 0)
            uptimeAtReceive = ProcessInfo.processInfo.systemUptime
            lastTick = uptimeAtReceive
            lastDetent = Int(frequency * 2)
            pulse.prepare()
            phase = .playing
            startLoop()
        } catch {
            audio.stop()
            phase = .off
            errorMessage = error.localizedDescription
        }
    }

    /// Stops all sound and the clock (leaving the screen, or the broadcast ending).
    func stop() {
        loop?.cancel()
        loop = nil
        audio.stop()
        lockProgress = 0
        lockStationId = nil
        lockRarity = nil
        signal = 0
    }

    /// The screen went away or the app went to the background: silence the radio. Coming back
    /// means switching it on again (a new session), so no clip keeps playing unseen.
    func leave() {
        stop()
        if phase == .playing || phase == .loading { phase = .off }
    }

    private func startLoop() {
        loop?.cancel()
        loop = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(nanoseconds: 33_000_000)
            }
        }
    }

    private func elapsedMs(at uptime: TimeInterval) -> Double {
        elapsedAtReceive + (uptime - uptimeAtReceive) * 1000
    }

    // MARK: - Tuning

    func tune(by deltaMHz: Double) {
        setFrequency(frequency + deltaMHz)
    }

    func setFrequency(_ value: Double) {
        // Hundredths of a MHz: finer than a real dial, so narrow rare bands can be found.
        let next = (RadioTuning.clamp(value) * 100).rounded() / 100
        guard next != frequency else { return }
        frequency = next
        // A soft click every half MHz, like the detents on an old tuning wheel.
        let detentIndex = Int((next * 2).rounded(.down))
        if detentIndex != lastDetent {
            lastDetent = detentIndex
            if phase == .playing { detent.selectionChanged() }
        }
    }

    // MARK: - The loop

    private func tick() {
        guard phase == .playing else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let dt = max(0, now - lastTick)
        lastTick = now
        let elapsed = elapsedMs(at: now)

        if elapsed >= sessionMs {
            endBroadcast()
            return
        }
        secondsLeft = Int(((sessionMs - elapsed) / 1000).rounded(.up))

        // Signal and mix. A recorded station goes quiet so the dial is free for the others.
        var strongest = 0.0
        var targets: [String: Float] = [:]
        for station in stations {
            let strength = captured.contains(station.stationId)
                ? 0
                : RadioTuning.strength(station, frequency: frequency, elapsedMs: elapsed)
            strongest = max(strongest, strength)
            targets[station.stationId] = Float(strength)
        }
        signal = strongest

        let ducked: Float = revealCard == nil ? 1 : 0.15
        let noiseTarget = Float(0.06 + 0.38 * (1 - min(1, strongest * 1.15)))
        noiseLevel += (noiseTarget - noiseLevel) * 0.35
        for (stationId, target) in targets {
            let current = levels[stationId] ?? 0
            levels[stationId] = current + (target * 0.95 - current) * 0.35
        }
        audio.setLevels(noise: noiseLevel * ducked, stations: levels.mapValues { $0 * ducked })

        if revealCard == nil {
            pulseHaptics(strength: strongest, now: now)
        }
        updateLock(elapsed: elapsed, dt: dt)
    }

    /// Taps that come faster and harder as a live station gets clearer.
    private func pulseHaptics(strength: Double, now: TimeInterval) {
        guard strength > 0.12, now >= nextPulseAt else { return }
        pulse.impactOccurred(intensity: CGFloat(0.25 + 0.75 * strength))
        nextPulseAt = now + (0.55 - 0.45 * strength)
    }

    private func updateLock(elapsed: Double, dt: TimeInterval) {
        guard !isCapturing else { return }
        let candidates = stations.filter {
            !captured.contains($0.stationId) && RadioTuning.isLockable($0, frequency: frequency, elapsedMs: elapsed)
        }
        let target = candidates.max {
            RadioTuning.strength($0, frequency: frequency, elapsedMs: elapsed) < RadioTuning.strength($1, frequency: frequency, elapsedMs: elapsed)
        }

        guard let target, canRecord, revealCard == nil else {
            lockRarity = target?.rarity
            // Losing the signal drains the ring quickly rather than resetting it outright, so a
            // twitch of the finger isn't fatal.
            lockProgress = max(0, lockProgress - dt * 2.5)
            if lockProgress == 0 { lockStationId = nil }
            return
        }

        if lockStationId != target.stationId {
            lockStationId = target.stationId
            lockProgress = 0
        }
        lockRarity = target.rarity
        lockProgress = min(1, lockProgress + dt * 1000 / lockMs)
        if lockProgress >= 1 {
            capture(target, elapsed: elapsed)
        }
    }

    private func capture(_ station: RadioStation, elapsed: Double) {
        guard let sessionId else { return }
        isCapturing = true
        let tunedTo = frequency
        Task { @MainActor in
            defer {
                isCapturing = false
                lockProgress = 0
                lockStationId = nil
            }
            do {
                let response = try await RadioService.capture(
                    sessionId: sessionId,
                    stationId: station.stationId,
                    frequency: tunedTo,
                    elapsedMs: Int(elapsed)
                )
                captured.insert(station.stationId)
                if let left = response.capturesLeft { capturesLeft = left }
                if let perDay = response.capturesPerDay { capturesPerDay = perDay }
                errorMessage = nil
                revealFrequency = tunedTo
                revealCard = response.card
            } catch let error as CollectorError {
                switch error.code {
                case "already_captured":
                    captured.insert(station.stationId)
                case "daily_limit_reached":
                    capturesLeft = 0
                case "session_expired", "session_not_found", "station_not_found":
                    endBroadcast()
                default:
                    break
                }
                errorMessage = error.localizedDescription
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            } catch {
                errorMessage = "Lost the signal. Check your connection and try again."
            }
        }
    }

    private func endBroadcast() {
        stop()
        phase = .ended
        secondsLeft = 0
    }
}
