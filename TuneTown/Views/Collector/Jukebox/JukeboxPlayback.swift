import Foundation
import SwiftUI

/// Plays a station's songs back to back, about 15 seconds each, wrapping round after the last.
/// One per station view; call `stop()` when the view goes away.
@MainActor
final class JukeboxPlayback: ObservableObject {
    static let secondsPerSong: TimeInterval = 15

    @Published private(set) var tracks: [JukeboxTrack] = []
    @Published private(set) var index = 0
    @Published private(set) var isRunning = false
    @Published private(set) var isLoading = false

    let player = PreviewPlayer()

    private var urls: [String: URL] = [:]
    private var advanceTask: Task<Void, Never>?

    var current: JukeboxTrack? { tracks.indices.contains(index) ? tracks[index] : nil }

    /// Swaps in a new list, keeping the current song when it is still there.
    func setTracks(_ newTracks: [JukeboxTrack]) {
        let currentId = current?.trackId
        tracks = newTracks
        if let currentId, let kept = newTracks.firstIndex(where: { $0.trackId == currentId }) {
            index = kept
        } else {
            index = 0
            if isRunning { playCurrent() }
        }
        if newTracks.isEmpty { stop() }
    }

    func start(at position: Int? = nil) {
        guard !tracks.isEmpty else { return }
        if let position, tracks.indices.contains(position) { index = position }
        isRunning = true
        playCurrent()
    }

    func toggle() {
        isRunning ? stop() : start()
    }

    func next() { step(1) }
    func previous() { step(-1) }

    func stop() {
        advanceTask?.cancel()
        advanceTask = nil
        player.stop()
        isRunning = false
        isLoading = false
    }

    private func step(_ delta: Int) {
        guard !tracks.isEmpty else { return }
        index = (index + delta + tracks.count) % tracks.count
        if isRunning { playCurrent() }
    }

    private func playCurrent() {
        advanceTask?.cancel()
        guard let track = current else { return }
        isLoading = true
        advanceTask = Task { [weak self] in
            guard let self else { return }
            let url = await self.previewURL(for: track.trackId)
            if Task.isCancelled { return }
            self.isLoading = false
            if let url {
                self.player.play(url: url, duration: Self.secondsPerSong)
            } else {
                self.player.stop()
            }
            // A song with no preview is skipped after a moment instead of stalling the station.
            let wait = url == nil ? 1.5 : Self.secondsPerSong
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            if Task.isCancelled { return }
            self.step(1)
        }
    }

    private func previewURL(for trackId: String) async -> URL? {
        if let cached = urls[trackId] { return cached }
        let url = try? await ClipService.previewURL(trackId: trackId)
        if let url { urls[trackId] = url }
        return url
    }
}

/// A thin bar showing how far through its 15 seconds the current song is.
struct JukeboxProgressBar: View {
    @ObservedObject var player: PreviewPlayer
    var tint: Color = CollectorStyle.pink

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(tint)
                    .frame(width: proxy.size.width * CGFloat(player.progress))
                    .animation(.linear(duration: 0.1), value: player.progress)
            }
        }
        .frame(height: 3)
    }
}
