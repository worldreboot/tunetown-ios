import AVFoundation
import Foundation

/// The radio's sound: a bed of static generated on the fly, with every station's clip looping
/// underneath it at volume zero. The view model turns each station up as the dial nears it and
/// the static down, so the song seems to swim up out of the noise.
///
/// PreviewPlayer plays one clip at a time and can't loop, and the radio needs several clips and
/// the static mixed together, so it has its own AVAudioEngine. The owner calls stop() when the
/// screen goes away.
@MainActor
final class RadioAudioEngine {
    private let engine = AVAudioEngine()
    private var noiseNode: AVAudioSourceNode?
    private var players: [String: AVAudioPlayerNode] = [:]
    private var tempFiles: [URL] = []

    private(set) var isRunning = false

    /// Loads each station's clip and starts everything silent. Stations whose clip can't be
    /// decoded are left out (they stay silent).
    func start(clips: [(stationId: String, data: Data)]) throws {
        stop()
        PreviewPlayer.activateSession()

        let noiseFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        let noiseNode = Self.makeNoiseNode(format: noiseFormat)
        engine.attach(noiseNode)
        engine.connect(noiseNode, to: engine.mainMixerNode, format: noiseFormat)
        noiseNode.volume = 0.4
        self.noiseNode = noiseNode

        var buffers: [(AVAudioPlayerNode, AVAudioPCMBuffer)] = []
        for clip in clips {
            guard let buffer = decode(clip.data) else { continue }
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: buffer.format)
            player.volume = 0
            players[clip.stationId] = player
            buffers.append((player, buffer))
        }

        engine.prepare()
        try engine.start()
        for (player, buffer) in buffers {
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
        }
        isRunning = true
    }

    /// Sets the static's level and each station's level (0...1).
    func setLevels(noise: Float, stations: [String: Float]) {
        guard isRunning else { return }
        noiseNode?.volume = max(0, min(1, noise))
        for (stationId, level) in stations {
            players[stationId]?.volume = max(0, min(1, level))
        }
    }

    func stop() {
        for player in players.values {
            player.stop()
            engine.detach(player)
        }
        players.removeAll()
        if let noiseNode {
            engine.detach(noiseNode)
            self.noiseNode = nil
        }
        if engine.isRunning { engine.stop() }
        isRunning = false
        for file in tempFiles { try? FileManager.default.removeItem(at: file) }
        tempFiles.removeAll()
    }

    /// The static's source. Built outside the main actor: its render block runs on the audio thread.
    private nonisolated static func makeNoiseNode(format: AVAudioFormat) -> AVAudioSourceNode {
        let noise = StaticNoise()
        return AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let sample = noise.next()
                for buffer in buffers {
                    let samples = UnsafeMutableBufferPointer<Float>(buffer)
                    if frame < samples.count { samples[frame] = sample }
                }
            }
            return noErr
        }
    }

    /// MP3 bytes to PCM. AVAudioFile reads MP3 from a file, so the clip goes through a temp file.
    private func decode(_ data: Data) -> AVAudioPCMBuffer? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("radio-\(UUID().uuidString)")
            .appendingPathExtension("mp3")
        do {
            try data.write(to: url)
            tempFiles.append(url)
            let file = try AVAudioFile(forReading: url)
            guard file.length > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
            else { return nil }
            try file.read(into: buffer)
            return buffer
        } catch {
            print("⚠️ [RadioAudioEngine] Could not decode a station clip: \(error)")
            return nil
        }
    }
}

/// Radio static: pink noise (softer than white, like a real tuner between stations) with a little
/// hiss and the odd crackle. Runs on the audio thread, so it allocates nothing and uses its own
/// tiny random generator.
private final class StaticNoise {
    private var seed: UInt32 = 0x9E37_79B9
    private var b0: Float = 0
    private var b1: Float = 0
    private var b2: Float = 0
    private var crackle: Float = 0

    private func white() -> Float {
        // xorshift32
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Float(seed) / Float(UInt32.max) * 2 - 1
    }

    func next() -> Float {
        let w = white()
        // Paul Kellet's economy pink-noise filter.
        b0 = 0.99765 * b0 + w * 0.0990460
        b1 = 0.96300 * b1 + w * 0.2965164
        b2 = 0.57000 * b2 + w * 1.0526913
        let pink = (b0 + b1 + b2 + w * 0.1848) * 0.11
        // A rare pop that dies away quickly.
        if white() > 0.99985 { crackle = white() * 0.6 }
        crackle *= 0.985
        return pink * 0.8 + w * 0.06 + crackle
    }
}
