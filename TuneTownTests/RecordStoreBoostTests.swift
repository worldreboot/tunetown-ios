import XCTest
@testable import TuneTown

/// The odds sheet's album-set boost must match the server's: rare and epic weights scaled, then
/// renormalised (the same numbers 190_bounties_sets.test.sql checks for get_crate_odds).
final class RecordStoreBoostTests: XCTestCase {
    private let base = [
        CrateRarityOdds(rarity: "common", chance: 0.70),
        CrateRarityOdds(rarity: "rare", chance: 0.25),
        CrateRarityOdds(rarity: "epic", chance: 0.05),
    ]

    func testNoBoostLeavesOddsAlone() {
        let odds = RecordStoreBoost.apply(0, to: base)
        XCTAssertEqual(odds.map(\.chance), base.map(\.chance))
    }

    func testFivePercentBoost() {
        let odds = Dictionary(uniqueKeysWithValues: RecordStoreBoost.apply(5, to: base).map { ($0.rarity, $0.chance) })
        XCTAssertEqual(odds["common"]!, 70 / 101.5, accuracy: 0.0001)
        XCTAssertEqual(odds["rare"]!, 26.25 / 101.5, accuracy: 0.0001)
        XCTAssertEqual(odds["epic"]!, 5.25 / 101.5, accuracy: 0.0001)
    }

    func testBoostedOddsStillSumToOne() {
        let total = RecordStoreBoost.apply(20, to: base).reduce(0) { $0 + $1.chance }
        XCTAssertEqual(total, 1, accuracy: 0.0001)
    }
}
