import XCTest
@testable import TuneTown

final class RhythmLaneMappingTests: XCTestCase {
    func testAssistAddsNeighbourOnlyNearALaneEdge() {
        XCTAssertEqual(RhythmLaneAssist.lanes(for: 0.5), [0])
        XCTAssertEqual(RhythmLaneAssist.lanes(for: 0.8), [0, 1])
        XCTAssertEqual(RhythmLaneAssist.lanes(for: 1.1), [1, 0])
        XCTAssertEqual(RhythmLaneAssist.lanes(for: 2.95), [2, 3])
        XCTAssertEqual(RhythmLaneAssist.lanes(for: 3.2), [3, 2])
        // Outer edges have no neighbour.
        XCTAssertEqual(RhythmLaneAssist.lanes(for: 0.0), [0])
        XCTAssertEqual(RhythmLaneAssist.lanes(for: 3.9999), [3])
    }

    func testEdgesFollowTheHighwayWidthAtEachHeight() {
        // Narrower at the top than at the bottom, like the perspective highway.
        let edges = RhythmLaneEdges(rows: [
            .init(y: 0.5, left: 0.2, right: 0.8),
            .init(y: 1.0, left: 0.0, right: 1.0),
        ])
        // At y = 0.75 the highway spans 0.1...0.9, so x = 0.3 is a quarter across.
        XCTAssertEqual(edges.lanePosition(x: 0.3, y: 0.75), 1.0, accuracy: 0.0001)
        // The same x at the bottom is in lane 1 instead of on its edge.
        XCTAssertEqual(edges.lanePosition(x: 0.3, y: 1.0), 1.2, accuracy: 0.0001)
        // Outside the highway clamps to the outer lanes.
        XCTAssertEqual(edges.lanePosition(x: 0.0, y: 0.5), 0)
        XCTAssertGreaterThan(edges.lanePosition(x: 1.0, y: 0.5), 3.99)
    }

    func testPerfectLineFallbackMatchesPreviousMapping() {
        let fraction: CGFloat = 0.8970855845842105
        let edges = RhythmLaneEdges(perfectWidthFraction: Float(fraction))
        for x in stride(from: 0.0, through: 1.0, by: 0.05) {
            let previous = PortraitRhythmTouchGeometry.normalizedX(CGFloat(x) * 390, width: 390, perfectWidthFraction: fraction)
            XCTAssertEqual(edges.lanePosition(x: Float(x), y: 0.3) / 4, min(previous, 0.999_975), accuracy: 0.0001)
        }
    }
}
