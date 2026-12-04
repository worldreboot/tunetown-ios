import AVFoundation
import XCTest
@testable import TuneTown

/// The "In the Wild" listening meter: microphone loudness mapped to 0...1.
final class ScanMeterLevelTests: XCTestCase {
    func testSilenceIsZero() {
        XCTAssertEqual(SongRecognizer.meterLevel(rms: 0), 0)
    }

    func testFullScaleIsOne() {
        XCTAssertEqual(SongRecognizer.meterLevel(rms: 1), 1, accuracy: 0.0001)
    }

    func testMinus25DecibelsIsHalfway() {
        let rms = Float(pow(10.0, -25.0 / 20.0))
        XCTAssertEqual(SongRecognizer.meterLevel(rms: rms), 0.5, accuracy: 0.001)
    }

    func testQuieterThanTheFloorIsZero() {
        XCTAssertEqual(SongRecognizer.meterLevel(rms: 0.0001), 0)
    }

    func testBufferLevelUsesRMS() {
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024)!
        buffer.frameLength = 1024
        for frame in 0..<1024 {
            buffer.floatChannelData![0][frame] = frame.isMultiple(of: 2) ? 1 : -1
        }
        XCTAssertEqual(SongRecognizer.meterLevel(of: buffer), 1, accuracy: 0.0001)
    }
}
