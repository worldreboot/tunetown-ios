import XCTest
@testable import TuneTown

final class SoundcheckShareTests: XCTestCase {
    private let stages = [1000, 3000, 5000, 10000]

    private func guess(_ stage: Int, skipped: Bool = false, correct: Bool = false) -> SoundcheckGuess {
        SoundcheckGuess(stage: stage, skipped: skipped, correct: correct, title: nil, artistName: nil)
    }

    func testWinShowsMissesSkipsAndTheWinningClipLength() {
        let text = SoundcheckShare.text(
            date: "2026-12-05",
            guesses: [guess(0), guess(1, skipped: true), guess(2, correct: true)],
            stagesMs: stages,
            solvedStage: 2
        )
        XCTAssertEqual(text, "Soundcheck 2026-12-05 🟥⬜🟩⬛ (5s)")
    }

    func testLossIsMarkedX() {
        let text = SoundcheckShare.text(
            date: "2026-12-05",
            guesses: [guess(0), guess(1), guess(2), guess(3, skipped: true)],
            stagesMs: stages,
            solvedStage: nil
        )
        XCTAssertEqual(text, "Soundcheck 2026-12-05 🟥🟥🟥⬜ (X)")
    }

    func testSecondsLabels() {
        XCTAssertEqual(SoundcheckShare.seconds(1000), "1s")
        XCTAssertEqual(SoundcheckShare.seconds(10000), "10s")
        XCTAssertEqual(SoundcheckShare.seconds(1500), "1.5s")
    }
}
