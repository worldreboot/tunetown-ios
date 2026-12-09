import AVFoundation
import Foundation

/// Plays song previews and server-cut clips for the collector features (Soundcheck, the radio,
/// mixtape voting, jukeboxes). One player per screen; it stops when the screen goes away.
@MainActor
final class PreviewPlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    /// 0...1 through the current item, for progress rings.
    @Published private(set) var progress: Double = 0

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var stopTask: Task<Void, Never>?
    private var fadeTask: Task<Void, Never>?
    private var tempFiles: [URL] = []

    var volume: Float {
        get { player?.volume ?? 1 }
        set { player?.volume = max(0, min(1, newValue)) }
    }

    deinit {
        let files = tempFiles
        for file in files { try? FileManager.default.removeItem(at: file) }
    }

    /// Plays a remote preview URL, optionally from `start` for `duration` seconds.
    func play(url: URL, from start: TimeInterval = 0, duration: TimeInterval? = nil, volume: Float = 1) {
        load(AVPlayerItem(url: url), from: start, duration: duration, volume: volume)
    }

    /// Plays MP3 bytes cut by the server (the whole clip is all the app gets).
    func play(clip: Data, volume: Float = 1) {
        guard let url = Self.writeTemp(clip) else { return }
        tempFiles.append(url)
        load(AVPlayerItem(url: url), from: 0, duration: nil, volume: volume)
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func resume() {
        player?.play()
        isPlaying = player != nil
    }

    func stop() {
        stopTask?.cancel()
        fadeTask?.cancel()
        player?.pause()
        removeObservers()
        player = nil
        isPlaying = false
        progress = 0
    }

    /// Ramps the volume to `target` over `duration` seconds (crossfades, radio signal strength).
    func fade(to target: Float, over duration: TimeInterval) {
        fadeTask?.cancel()
        guard let player else { return }
        let start = player.volume
        let steps = max(1, Int(duration / 0.05))
        fadeTask = Task { [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: 50_000_000)
                if Task.isCancelled { return }
                let fraction = Float(step) / Float(steps)
                self?.player?.volume = start + (target - start) * fraction
            }
        }
    }

    private func load(_ item: AVPlayerItem, from start: TimeInterval, duration: TimeInterval?, volume: Float) {
        stop()
        Self.activateSession()

        let player = AVPlayer(playerItem: item)
        player.volume = volume
        self.player = player

        if start > 0 {
            player.seek(to: CMTime(seconds: start, preferredTimescale: 600))
        }

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self else { return }
            let total = duration ?? item.duration.seconds
            guard total.isFinite, total > 0 else { return }
            let elapsed = time.seconds - start
            Task { @MainActor in self.progress = max(0, min(1, elapsed / total)) }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
                self?.progress = 1
            }
        }

        player.play()
        isPlaying = true

        if let duration {
            stopTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
                if Task.isCancelled { return }
                self?.pause()
                self?.progress = 1
            }
        }
    }

    private func removeObservers() {
        if let timeObserver, let player { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
    }

    static func activateSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("⚠️ [PreviewPlayer] Audio session: \(error)")
        }
    }

    private static func writeTemp(_ data: Data) -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("clip-\(UUID().uuidString)")
            .appendingPathExtension("mp3")
        do {
            try data.write(to: url)
            return url
        } catch {
            print("⚠️ [PreviewPlayer] Could not write clip: \(error)")
            return nil
        }
    }
}
