import AVFoundation
import XCTest
@testable import TuneTown

final class PortraitRhythmAudioMeterTests: XCTestCase {
    private let rate = 48_000.0

    private func buffer(frames: Int = 2048, channels: Int = 1, interleaved: Bool = false,
                        sample: (Int, Int) -> Float) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate,
                                   channels: AVAudioChannelCount(channels), interleaved: interleaved)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))!
        buffer.frameLength = AVAudioFrameCount(frames)
        let data = buffer.floatChannelData!
        for frame in 0..<frames {
            for channel in 0..<channels {
                if interleaved { data[0][frame * channels + channel] = sample(frame, channel) }
                else { data[channel][frame] = sample(frame, channel) }
            }
        }
        return buffer
    }

    private func tone(_ frame: Int, amplitude: Double = 0.5) -> Float {
        Float(amplitude * sin(2 * Double.pi * 64 * Double(frame) / 2048))
    }

    func testSilenceAndResetProduceNativeNegativeOneFloor() {
        let meter = PortraitRhythmAudioMeter()
        XCTAssertEqual(meter.levels(), Array(repeating: -1, count: 8))
        meter.consume(buffer { _, _ in 0 })
        XCTAssertEqual(meter.levels(), Array(repeating: -1, count: 8))
        meter.consume(buffer { frame, _ in self.tone(frame) })
        XCTAssertGreaterThan(meter.levels()[4], 0)
        meter.reset()
        XCTAssertEqual(meter.levels(), Array(repeating: -1, count: 8))
    }

    func testBinCenteredToneMatchesIndependentBlackmanPowerAndFFTScale() {
        let meter = PortraitRhythmAudioMeter()
        meter.consume(buffer { frame, _ in self.tone(frame) })
        let levels = meter.levels()
        // 1500 Hz = FFT bin64. Its periodic-Blackman spectrum occupies bins62..66,
        // all inside band4 (bins34..<73). The positive-frequency amplitudes are
        // 0.21, -0.125 at +/-1, and 0.02 at +/-2, scaled by the signal amplitude.
        // Split up with explicit types: as one literal-only expression, Xcode's type checker
        // gave up on it ("unable to type-check this expression in reasonable time").
        let centerBin: Double = 0.21 * 0.21
        let neighbourBins: Double = 2 * 0.125 * 0.125
        let outerBins: Double = 2 * 0.02 * 0.02
        let expectedPower: Double = 0.25 * (centerBin + neighbourBins + outerBins) / 39
        let expectedDecibels: Double = 10 * log10(expectedPower)
        let expected: Double = (expectedDecibels + 48) / 48
        XCTAssertEqual(levels[4], expected, accuracy: 0.00002)
        XCTAssertEqual(levels.firstIndex(of: levels.max()!), 4)

        meter.consume(buffer { frame, _ in self.tone(frame, amplitude: 1) })
        XCTAssertEqual(meter.levels()[4] - levels[4], 20 * log10(2) / 48, accuracy: 0.00002)
    }

    func testRollingWindowIsIndependentOfTapBufferSize() {
        let complete = PortraitRhythmAudioMeter()
        complete.consume(buffer { frame, _ in self.tone(frame) })
        let split = PortraitRhythmAudioMeter()
        split.consume(buffer(frames: 1024) { frame, _ in self.tone(frame) })
        split.consume(buffer(frames: 1024) { frame, _ in self.tone(frame + 1024) })
        for (lhs, rhs) in zip(complete.levels(), split.levels()) {
            XCTAssertEqual(lhs, rhs, accuracy: 0.000001)
        }
    }

    func testStereoDownmixHandlesBothLayoutsAndPhaseCancellation() {
        let planar = PortraitRhythmAudioMeter()
        planar.consume(buffer(channels: 2) { frame, _ in self.tone(frame) })
        let interleaved = PortraitRhythmAudioMeter()
        interleaved.consume(buffer(channels: 2, interleaved: true) { frame, _ in self.tone(frame) })
        for (lhs, rhs) in zip(planar.levels(), interleaved.levels()) {
            XCTAssertEqual(lhs, rhs, accuracy: 0.000001)
        }
        planar.consume(buffer(channels: 2) { frame, channel in
            self.tone(frame) * (channel == 0 ? 1 : -1)
        })
        XCTAssertEqual(planar.levels(), Array(repeating: -1, count: 8))
    }

    func testVeryQuietAudioAndNonFiniteSamplesRemainFinite() {
        let meter = PortraitRhythmAudioMeter()
        meter.consume(buffer { frame, _ in self.tone(frame, amplitude: 0.000001) })
        XCTAssertEqual(meter.levels(), Array(repeating: -1, count: 8))
        meter.consume(buffer { frame, _ in frame.isMultiple(of: 2) ? .nan : .infinity })
        XCTAssertEqual(meter.levels(), Array(repeating: -1, count: 8))
    }
}
