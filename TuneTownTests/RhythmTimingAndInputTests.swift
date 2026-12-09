import AVFoundation
import XCTest
@testable import TuneTown

final class RhythmTimingAndInputTests: XCTestCase {
    private let calibration = RhythmLatencyCalibration(
        inputOffsetSeconds: 0,
        visualOffsetSeconds: 0,
        compensatesSystemOutputLatency: false
    )

    func testAudioClockExtrapolatesFromRenderHostTimeToNow() {
        let renderHostTime = RhythmHostClock.now()
        let nowHostTime = renderHostTime + RhythmHostClock.ticks(forSeconds: 0.125)
        let playerTime = AVAudioTime(sampleTime: 44_100, atRate: 44_100)
        var clock = RhythmAudioClock(calibration: calibration, systemOutputLatencySeconds: 0)

        let songTime = clock.songTime(playerTime: playerTime, renderHostTime: renderHostTime, nowHostTime: nowHostTime)

        XCTAssertEqual(songTime, 1.125, accuracy: 0.003)
    }

    func testAudioClockAppliesInputOffsetAndOutputLatency() {
        let renderHostTime = RhythmHostClock.now()
        let nowHostTime = renderHostTime + RhythmHostClock.ticks(forSeconds: 0.050)
        let playerTime = AVAudioTime(sampleTime: 48_000, atRate: 48_000)
        let calibration = RhythmLatencyCalibration(
            inputOffsetSeconds: 0.030,
            visualOffsetSeconds: 0,
            compensatesSystemOutputLatency: true
        )
        var clock = RhythmAudioClock(calibration: calibration, systemOutputLatencySeconds: 0.020)

        let songTime = clock.songTime(playerTime: playerTime, renderHostTime: renderHostTime, nowHostTime: nowHostTime)

        XCTAssertEqual(songTime, 1.060, accuracy: 0.003)
    }

    func testFallbackScheduledTimeHonorsPauseDuration() {
        let startHostTime = RhythmHostClock.now()
        let pauseHostTime = startHostTime + RhythmHostClock.ticks(forSeconds: 1.0)
        let resumeHostTime = pauseHostTime + RhythmHostClock.ticks(forSeconds: 0.5)
        let queryHostTime = resumeHostTime + RhythmHostClock.ticks(forSeconds: 1.0)
        var clock = RhythmAudioClock(
            scheduledStartHostTime: startHostTime,
            calibration: calibration,
            systemOutputLatencySeconds: 0
        )

        clock.pause(at: pauseHostTime)
        clock.resume(at: resumeHostTime)

        let songTime = clock.fallbackSongTime(hostTime: queryHostTime)

        XCTAssertEqual(songTime, 2.0, accuracy: 0.003)
    }

    func testRebasedClockContinuesFromPausedPositionAfterReschedule() {
        let renderHostTime = RhythmHostClock.now()
        var clock = RhythmAudioClock(calibration: calibration, systemOutputLatencySeconds: 0)
        _ = clock.songTime(
            playerTime: AVAudioTime(sampleTime: 480_000, atRate: 48_000),
            renderHostTime: renderHostTime,
            nowHostTime: renderHostTime
        )
        XCTAssertEqual(clock.rawSongPosition, 10.0, accuracy: 0.003)

        // Engine restarted after an interruption: the rescheduled player's
        // sampleTime starts again at 0 but the song resumes at 10 s.
        clock.rebase(toSongPosition: clock.rawSongPosition)
        let laterHostTime = renderHostTime + RhythmHostClock.ticks(forSeconds: 5)
        let songTime = clock.songTime(
            playerTime: AVAudioTime(sampleTime: 24_000, atRate: 48_000),
            renderHostTime: laterHostTime,
            nowHostTime: laterHostTime
        )

        XCTAssertEqual(songTime, 10.5, accuracy: 0.003)
    }

    func testInputTimestampUsesRenderAnchorSampleTime() {
        let renderHostTime = RhythmHostClock.now()
        let nowHostTime = renderHostTime + RhythmHostClock.ticks(forSeconds: 0.100)
        let inputHostTime = renderHostTime + RhythmHostClock.ticks(forSeconds: 0.040)
        let playerTime = AVAudioTime(sampleTime: 96_000, atRate: 48_000)
        var clock = RhythmAudioClock(calibration: calibration, systemOutputLatencySeconds: 0)

        _ = clock.songTime(playerTime: playerTime, renderHostTime: renderHostTime, nowHostTime: nowHostTime)
        let inputSongTime = clock.songTime(forInputHostTime: inputHostTime, fallbackSongTime: 0)

        XCTAssertEqual(inputSongTime, 2.040, accuracy: 0.003)
    }

    func testVisualSongTimeUsesVisualOffsetWithoutDoubleApplyingInputOffset() {
        let calibration = RhythmLatencyCalibration(
            inputOffsetSeconds: 0.030,
            visualOffsetSeconds: 0.050,
            compensatesSystemOutputLatency: false
        )
        let clock = RhythmAudioClock(calibration: calibration, systemOutputLatencySeconds: 0)

        XCTAssertEqual(clock.visualSongTime(forGameplaySongTime: 1.030), 1.050, accuracy: 0.0001)
    }

    func testInputRingBufferCoalescesOldestMoveEvent() {
        var buffer = RhythmInputRingBuffer(capacity: 3)

        XCTAssertTrue(buffer.push(event(.down, pointerId: 1)))
        XCTAssertTrue(buffer.push(event(.move, pointerId: 1, x: 0.25)))
        XCTAssertTrue(buffer.push(event(.up, pointerId: 1)))
        XCTAssertFalse(buffer.push(event(.down, pointerId: 2)))
        XCTAssertTrue(buffer.removeOldestMoveEvent())
        XCTAssertTrue(buffer.push(event(.down, pointerId: 2)))

        XCTAssertEqual(buffer.pop()?.phase, .down)
        XCTAssertEqual(buffer.pop()?.phase, .up)
        XCTAssertEqual(buffer.pop()?.pointerId, 2)
        XCTAssertNil(buffer.pop())
    }

    func testInputRingBufferGrowthPreservesOrder() {
        var buffer = RhythmInputRingBuffer(capacity: 2)

        XCTAssertTrue(buffer.push(event(.down, pointerId: 1)))
        XCTAssertTrue(buffer.push(event(.up, pointerId: 1)))
        buffer.growCapacity()
        XCTAssertTrue(buffer.push(event(.down, pointerId: 2)))

        XCTAssertEqual(buffer.pop()?.pointerId, 1)
        XCTAssertEqual(buffer.pop()?.phase, .up)
        XCTAssertEqual(buffer.pop()?.pointerId, 2)
        XCTAssertNil(buffer.pop())
    }

    func testScheduledStartHostTimeIsInFuture() {
        let session = MetalRhythmSession()
        let before = RhythmHostClock.now()
        let start = session.scheduledStartHostTime(after: 0.25)
        let after = RhythmHostClock.now()

        XCTAssertGreaterThan(start, after)
        XCTAssertEqual(RhythmHostClock.seconds(from: before, to: start), 0.25, accuracy: 0.020)
    }

    private func event(_ phase: RhythmInputPhase, pointerId: Int, x: Float = 0.5) -> RhythmInputEvent {
        RhythmInputEvent(phase: phase, pointerId: pointerId, x: x, y: 0.5, hostTime: RhythmHostClock.now())
    }
}
