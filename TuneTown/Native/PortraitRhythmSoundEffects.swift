import AVFoundation
import Foundation

/// Native playback of the configured short effects. The bundled manifest points
/// to PCM WAV conversions for iOS 16.4; source bank gain is already in each file.
/// This class never changes the audio session or the song playback clock.
final class PortraitRhythmSoundEffects: @unchecked Sendable {
    private struct Entry: Decodable {
        let clips: [String]
    }

    private let clipURLs: [String: [URL]]
    // All player access is confined to the main queue. Two prepared voices per
    // clip permit overlap without continually allocating audio players mid-song.
    private var players: [URL: [AVAudioPlayer]] = [:]
    private var nextVoice: [URL: Int] = [:]

    init(bundle: Bundle = .main) {
        let root = bundle.resourceURL?.appendingPathComponent("RhythmNative", isDirectory: true)
        let manifestURL = root?.appendingPathComponent("assets/visuals/sfx/manifest.json")
        if let root, let manifestURL,
           let data = try? Data(contentsOf: manifestURL),
           let manifest = try? JSONDecoder().decode([String: Entry].self, from: data) {
            clipURLs = manifest.mapValues { entry in
                entry.clips.compactMap { path in
                    guard path.hasPrefix("assets/visuals/sfx/"),
                          !path.split(separator: "/").contains(".."),
                          path.lowercased().hasSuffix(".wav") else { return nil }
                    return root.appendingPathComponent(path)
                }
            }
        } else {
            clipURLs = [:]
        }
        onMain { [weak self] in self?.preparePlayers() }
    }

    func play(_ name: String, index: Int = 0) {
        guard let clips = clipURLs[name], !clips.isEmpty else { return }
        let url = clips[min(max(0, index), clips.count - 1)]
        onMain { [weak self] in
            guard let self, let voices = self.players[url], !voices.isEmpty else { return }
            let selected: Int
            if let idle = voices.firstIndex(where: { !$0.isPlaying }) {
                selected = idle
            } else {
                selected = self.nextVoice[url, default: 0] % voices.count
            }
            self.nextVoice[url] = (selected + 1) % voices.count
            let player = voices[selected]
            player.currentTime = 0
            player.play()
        }
    }

    func stop() {
        onMain { [weak self] in
            guard let self else { return }
            for voices in self.players.values {
                for player in voices {
                    player.stop()
                    player.currentTime = 0
                    player.prepareToPlay()
                }
            }
        }
    }

    private func preparePlayers() {
        for clips in clipURLs.values {
            for url in clips where players[url] == nil {
                var voices: [AVAudioPlayer] = []
                for _ in 0..<2 {
                    guard let player = try? AVAudioPlayer(contentsOf: url) else { continue }
                    player.volume = 1
                    player.numberOfLoops = 0
                    player.prepareToPlay()
                    voices.append(player)
                }
                players[url] = voices
            }
        }
    }

    private func onMain(_ action: @escaping () -> Void) {
        if Thread.isMainThread { action() }
        else { DispatchQueue.main.async(execute: action) }
    }
}
