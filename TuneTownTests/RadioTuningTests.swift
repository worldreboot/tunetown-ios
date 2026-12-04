import XCTest
@testable import TuneTown

final class RadioTuningTests: XCTestCase {
    private let station = RadioStation(
        stationId: "s1",
        rarity: "rare",
        bandWidth: 0.25,
        windows: [
            RadioWindow(startMs: 5_000, endMs: 15_000, frequency: 95.0, bandWidth: 0.25),
            RadioWindow(startMs: 25_000, endMs: 40_000, frequency: 102.3, bandWidth: 0.25),
        ],
        clipBase64: nil,
        clipDurationMs: nil
    )

    func testStrongestAtTheCentreWhileOnAir() {
        let centre = RadioTuning.strength(station, frequency: 95.0, elapsedMs: 10_000)
        let edge = RadioTuning.strength(station, frequency: 95.25, elapsedMs: 10_000)
        let faint = RadioTuning.strength(station, frequency: 95.8, elapsedMs: 10_000)
        XCTAssertEqual(centre, 1, accuracy: 0.0001)
        XCTAssertGreaterThan(centre, edge)
        XCTAssertGreaterThan(edge, faint)
        XCTAssertGreaterThan(faint, 0, "heard faintly just outside the band")
        XCTAssertEqual(RadioTuning.strength(station, frequency: 99.0, elapsedMs: 10_000), 0)
    }

    func testSilentOffAirAndFadesAtTheEdges() {
        XCTAssertEqual(RadioTuning.strength(station, frequency: 95.0, elapsedMs: 20_000), 0)
        XCTAssertLessThan(RadioTuning.strength(station, frequency: 95.0, elapsedMs: 5_500), 0.5)
        XCTAssertLessThan(RadioTuning.strength(station, frequency: 95.0, elapsedMs: 14_500), 0.5)
    }

    func testLockableOnlyInsideTheBandOnAir() {
        XCTAssertTrue(RadioTuning.isLockable(station, frequency: 95.2, elapsedMs: 10_000))
        XCTAssertFalse(RadioTuning.isLockable(station, frequency: 95.3, elapsedMs: 10_000))
        XCTAssertFalse(RadioTuning.isLockable(station, frequency: 95.0, elapsedMs: 20_000))
        XCTAssertTrue(RadioTuning.isLockable(station, frequency: 102.3, elapsedMs: 30_000))
    }
}
