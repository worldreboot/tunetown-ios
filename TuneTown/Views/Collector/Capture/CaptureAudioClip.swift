import AVFoundation
import Foundation

/// Cuts the chorus window out of a song's preview for a capture fight. The rhythm session plays
/// a file from its start, so the fight plays this cut with every note shifted back by the
/// window's start (see RhythmGameView's capture context); the times are shifted forward again
/// before the fight is submitted.
enum CaptureAudioClip {
    static func windowFile(remoteURL: URL, startMs: Int, endMs: Int) async throws -> URL {
        let downloaded: URL
        if remoteURL.isFileURL {
            downloaded = remoteURL
        } else {
            let (temporary, response) = try await URLSession.shared.download(from: remoteURL)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw CaptureAudioClip.clipError("Audio unavailable. Preview download returned HTTP \(http.statusCode).")
            }
            // The download's temporary file is removed when this call returns; keep a copy.
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("capture-source-\(UUID().uuidString).mp3")
            try FileManager.default.moveItem(at: temporary, to: copy)
            downloaded = copy
        }

        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("capture-window-\(startMs)-\(endMs)-\(UUID().uuidString).caf")

        try await Task.detached(priority: .userInitiated) {
            defer {
                if !remoteURL.isFileURL { try? FileManager.default.removeItem(at: downloaded) }
            }
            let source = try AVAudioFile(forReading: downloaded)
            let format = source.processingFormat
            let sampleRate = format.sampleRate
            let startFrame = AVAudioFramePosition(Double(startMs) / 1000 * sampleRate)
            guard startFrame < source.length else {
                throw CaptureAudioClip.clipError("Audio unavailable. The song's preview is shorter than its chorus.")
            }
            let wantedFrames = AVAudioFramePosition(Double(endMs - startMs) / 1000 * sampleRate)
            let frameCount = AVAudioFrameCount(min(wantedFrames, source.length - startFrame))
            guard frameCount > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
                throw CaptureAudioClip.clipError("Audio unavailable. Couldn't prepare the chorus.")
            }
            source.framePosition = startFrame
            try source.read(into: buffer, frameCount: frameCount)

            let destination = try AVAudioFile(
                forWriting: output,
                settings: format.settings,
                commonFormat: format.commonFormat,
                interleaved: format.isInterleaved
            )
            try destination.write(from: buffer)
        }.value

        return output
    }

    private static func clipError(_ message: String) -> NSError {
        NSError(domain: "CaptureAudioClip", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
