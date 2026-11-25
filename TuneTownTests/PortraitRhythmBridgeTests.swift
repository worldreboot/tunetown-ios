import AVFoundation
import XCTest
@testable import TuneTown

final class PortraitRhythmBridgeTests: XCTestCase {
    func testNativeTouchCoordinatesKeepFourIndependentLanes() {
        let width: CGFloat = 390
        let fraction: CGFloat = 0.8970855845842105
        let lanes = [63.8, 151.3, 238.7, 326.2].map {
            min(3, Int(PortraitRhythmTouchGeometry.normalizedX(CGFloat($0), width: width, perfectWidthFraction: fraction) * 4))
        }
        XCTAssertEqual(lanes, [0, 1, 2, 3])
        XCTAssertEqual(PortraitRhythmTouchGeometry.normalizedX(-20, width: width, perfectWidthFraction: fraction), 0)
        XCTAssertEqual(PortraitRhythmTouchGeometry.normalizedX(420, width: width, perfectWidthFraction: fraction), 1)
        // These were previously assigned to lanes 1 and 2 by viewport x/width.
        XCTAssertLessThan(PortraitRhythmTouchGeometry.normalizedX(103, width: width, perfectWidthFraction: fraction), 0.25)
        XCTAssertGreaterThan(PortraitRhythmTouchGeometry.normalizedX(287, width: width, perfectWidthFraction: fraction), 0.75)
    }

    func testTouchEventTimestampSurvivesHostClockConversion() {
        let timestamp = 1_234.567
        let hostTime = PortraitRhythmTouchGeometry.hostTime(timestamp: timestamp)
        XCTAssertEqual(AVAudioTime.seconds(forHostTime: hostTime), timestamp, accuracy: 0.000001)
    }

    @MainActor
    func testNativeChartPreservesFourthLaneAndReplayChangesGeneration() async throws {
        let session = MetalRhythmSession()
        try await session.loadChart(notes: [
            ChartNote(timeSeconds: 2, lane: 3, type: .hold, durationSeconds: 1.5, swipeDirection: .none),
            ChartNote(timeSeconds: 1, lane: 0, type: .tap, durationSeconds: 0, swipeDirection: .none)
        ])
        let configuration = session.portraitRhythmConfiguration(title: "TuneTown", artist: "Artist", bpm: 128, color: "#112233")
        XCTAssertEqual(configuration.laneCount, 4)
        XCTAssertTrue(configuration.nativeHUD)
        XCTAssertEqual(configuration.chart.notes.map(\.id), [0, 1])
        XCTAssertEqual(configuration.chart.notes.map(\.lane), [0, 3])
        XCTAssertEqual(configuration.chart.notes[1].end, 3.5)
        XCTAssertEqual(configuration.chart.notes[1].kind, "hold")
        session.restart()
        XCTAssertEqual(session.portraitRhythmGeneration, configuration.generation + 1)
        let frame = session.advancePortraitRhythmFrame(sequence: 1, afterJudgmentID: 0)
        XCTAssertEqual(frame.notes.map(\.state), ["pending", "pending"])
        XCTAssertTrue(frame.judgments.isEmpty)
        XCTAssertTrue(frame.held.isEmpty)
        session.stop()
    }

    @MainActor
    func testCountdownIsExportedBeforeAudioStarts() async throws {
        let session = MetalRhythmSession()
        try await session.loadChart(notes: [ChartNote(timeSeconds: 1, lane: 2, type: .tap, durationSeconds: 0, swipeDirection: .none)])
        session.setCountdownText("3")
        let frame = session.advancePortraitRhythmFrame(sequence: 3, afterJudgmentID: 0)
        XCTAssertEqual(frame.state, "countdown")
        XCTAssertEqual(frame.countdownText, "3")
        XCTAssertLessThan(frame.time, 0)
        XCTAssertGreaterThan(frame.time, -3.1)
        XCTAssertEqual(frame.score, 0)
        session.stop()
    }

    func testNativePresentationEncodesNoRewardOrAuthenticationFields() throws {
        let configuration = PortraitRhythmConfiguration(generation: 4, chart: PortraitRhythmChart(notes: [], bpm: 120, color: "#112233", title: "Quoted \" title", artist: "Artist", duration: 30))
        let data = try JSONEncoder().encode(configuration)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["type", "generation", "laneCount", "nativeHUD", "chart"])
        let chart = try XCTUnwrap(object["chart"] as? [String: Any])
        XCTAssertEqual(chart["title"] as? String, "Quoted \" title")
    }
}
