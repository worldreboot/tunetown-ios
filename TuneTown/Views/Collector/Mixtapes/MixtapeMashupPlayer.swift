import Foundation

/// Plays a mixtape as a 15-second mashup: the first 3 seconds of each of its 5 songs (cut by the
/// server, track-clip with ms 3000), each crossfading into the next. Two PreviewPlayers take turns
/// so one song fades out while the next fades in.
@MainActor
final class MixtapeMashupPlayer: ObservableObject {
    /// The mixtape playing now, and which of its songs.
    @Published private(set) var playingId: Int?
    @Published private(set) var loadingId: Int?
    @Published private(set) var currentIndex: Int?

    static let clipMs = 3000
    static let crossfade: TimeInterval = 0.4

    private let players = [PreviewPlayer(), PreviewPlayer()]
    private var task: Task<Void, Never>?
    private var clipCache: [String: Data] = [:]

    func isPlaying(_ mixtapeId: Int) -> Bool { playingId == mixtapeId }
    func isLoading(_ mixtapeId: Int) -> Bool { loadingId == mixtapeId }

    /// Starts (or, if it's already playing, stops) the mashup of a mixtape's songs.
    func toggle(mixtapeId: Int, trackIds: [String]) {
        if playingId == mixtapeId || loadingId == mixtapeId {
            stop()
        } else {
            play(mixtapeId: mixtapeId, trackIds: trackIds)
        }
    }

    func play(mixtapeId: Int, trackIds: [String]) {
        stop()
        loadingId = mixtapeId
        task = Task { [weak self] in
            guard let self else { return }
            let clips = await self.loadClips(trackIds)
            if Task.isCancelled { return }
            self.loadingId = nil
            self.playingId = mixtapeId

            let hold = Double(Self.clipMs) / 1000 - Self.crossfade
            for (index, clip) in clips.enumerated() {
                if Task.isCancelled { return }
                self.currentIndex = index
                guard let clip else {
                    // A song without a preview: a short gap instead of 3 seconds of silence.
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    continue
                }
                let player = self.players[index % 2]
                player.play(clip: clip, volume: 0)
                player.fade(to: 1, over: Self.crossfade)
                try? await Task.sleep(nanoseconds: UInt64(hold * 1_000_000_000))
                if Task.isCancelled { return }
                // Fade this one out while the next one fades in on the other player.
                player.fade(to: 0, over: Self.crossfade)
            }
            try? await Task.sleep(nanoseconds: UInt64(Self.crossfade * 1_000_000_000))
            if !Task.isCancelled { self.reset() }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        reset()
    }

    private func reset() {
        for player in players { player.stop() }
        playingId = nil
        loadingId = nil
        currentIndex = nil
    }

    /// Fetches every clip at once; a song that fails comes back nil and is skipped.
    private func loadClips(_ trackIds: [String]) async -> [Data?] {
        var results = [Data?](repeating: nil, count: trackIds.count)
        let cached = clipCache
        let ms = Self.clipMs
        await withTaskGroup(of: (Int, String, Data?).self) { group in
            for (index, trackId) in trackIds.enumerated() {
                if let data = cached[trackId] {
                    results[index] = data
                    continue
                }
                group.addTask {
                    let data = try? await ClipService.clip(trackId: trackId, ms: ms)
                    return (index, trackId, data)
                }
            }
            for await (index, trackId, data) in group {
                results[index] = data
                if let data { clipCache[trackId] = data }
            }
        }
        return results
    }
}
