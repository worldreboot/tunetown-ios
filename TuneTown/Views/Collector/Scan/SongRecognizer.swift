import AVFoundation
import ShazamKit
import UIKit

/// Listens to the microphone for up to a few seconds and asks Shazam what is playing.
///
/// Audio comes from AVAudioEngine's input node and is streamed straight into an `SHSession`
/// (`matchStreamingBuffer`), which matches against Shazam's catalog as it goes. Nothing is
/// recorded or uploaded by us: only the match (ISRC, title, artist) goes to scan-submit.
/// Catalog matching needs the ShazamKit App Service enabled for the app's App ID.
@MainActor
final class SongRecognizer: NSObject, ObservableObject {
    enum Permission {
        case undetermined
        case granted
        case denied
    }

    enum Outcome {
        case match(RecognizedSong)
        case noMatch
    }

    enum ListenError: LocalizedError {
        case noMicrophone
        case recognitionFailed

        var errorDescription: String? {
            switch self {
            case .noMicrophone: return "We couldn't use the microphone. Check that no other app is recording."
            case .recognitionFailed: return "Song recognition isn't available right now. Please try again later."
            }
        }
    }

    /// The microphone level, 0...1, for the waveform while listening.
    @Published private(set) var level: Float = 0
    @Published private(set) var isListening = false

    private let engine = AVAudioEngine()
    private var session: SHSession?
    private var continuation: CheckedContinuation<Outcome, Error>?
    private var timeoutTask: Task<Void, Never>?

    // MARK: Permission

    static var permission: Permission {
        if #available(iOS 17.0, *) {
            switch AVAudioApplication.shared.recordPermission {
            case .granted: return .granted
            case .denied: return .denied
            default: return .undetermined
            }
        } else {
            switch AVAudioSession.sharedInstance().recordPermission {
            case .granted: return .granted
            case .denied: return .denied
            default: return .undetermined
            }
        }
    }

    /// Shows the system prompt the first time; afterwards returns the player's earlier answer.
    static func requestPermission() async -> Bool {
        if #available(iOS 17.0, *) {
            return await AVAudioApplication.requestRecordPermission()
        }
        return await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    // MARK: Listening

    /// Listens until Shazam finds the song or `timeout` seconds pass (then `.noMatch`).
    func listen(timeout: TimeInterval = 12) async throws -> Outcome {
        finish(.success(.noMatch))

        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.record, mode: .default)
        try audioSession.setActive(true)

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
            throw ListenError.noMicrophone
        }

        let session = SHSession()
        session.delegate = self
        self.session = session

        Self.installTap(on: input, format: format, session: session) { [weak self] level in
            Task { @MainActor [weak self] in
                guard let self, self.isListening else { return }
                // Rise fast, fall slowly, so the meter looks like a VU needle rather than flicker.
                self.level = level > self.level ? level : self.level * 0.85 + level * 0.15
            }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            self.session = nil
            try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
            throw ListenError.noMicrophone
        }
        isListening = true

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            self.timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.finish(.success(.noMatch))
            }
        }
    }

    /// Stops listening early (the player left the screen); the pending listen returns `.noMatch`.
    func cancel() {
        finish(.success(.noMatch))
    }

    private func finish(_ result: Result<Outcome, Error>) {
        timeoutTask?.cancel()
        timeoutTask = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        if session != nil {
            session?.delegate = nil
            session = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        isListening = false
        level = 0
        let pending = continuation
        continuation = nil
        pending?.resume(with: result)
    }

    /// Installed from a nonisolated context: the tap runs on the audio thread, so its closure must
    /// not be tied to the main actor.
    nonisolated private static func installTap(
        on input: AVAudioInputNode,
        format: AVAudioFormat,
        session: SHSession,
        onLevel: @escaping (Float) -> Void
    ) {
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, time in
            session.matchStreamingBuffer(buffer, at: time)
            onLevel(meterLevel(of: buffer))
        }
    }

    /// Loudness of a buffer mapped to 0...1: -50 dB (a quiet room) is 0, 0 dB is 1.
    nonisolated static func meterLevel(of buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for index in 0..<count {
            sum += samples[index] * samples[index]
        }
        return meterLevel(rms: (sum / Float(count)).squareRoot())
    }

    nonisolated static func meterLevel(rms: Float) -> Float {
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        return min(max((decibels + 50) / 50, 0), 1)
    }
}

extension SongRecognizer: SHSessionDelegate {
    nonisolated func session(_ session: SHSession, didFind match: SHMatch) {
        let item = match.mediaItems.first
        let song = RecognizedSong(
            isrc: item?.isrc,
            shazamId: item?.shazamID,
            title: item?.title,
            artist: item?.artist,
            artworkURL: item?.artworkURL
        )
        Task { @MainActor in
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            self.finish(.success(.match(song)))
        }
    }

    nonisolated func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature, error: Error?) {
        // While streaming this is called for every stretch of audio Shazam couldn't place yet
        // (error nil): keep listening until the timeout. An error means matching itself failed
        // (offline, or the ShazamKit service isn't enabled for this app).
        guard let error else { return }
        print("⚠️ [SongRecognizer] Shazam match failed: \(error)")
        Task { @MainActor in
            self.finish(.failure(ListenError.recognitionFailed))
        }
    }
}
