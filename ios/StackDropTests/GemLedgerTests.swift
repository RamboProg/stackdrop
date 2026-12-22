import XCTest
@testable import StackDrop

final class GemLedgerTests: XCTestCase {

    func testBalanceIsEarnedMinusSpentAcrossDevices() {
        let ledger = ["a": GemCount(earned: 100, spent: 30), "b": GemCount(earned: 20, spent: 0)]
        XCTAssertEqual(GemLedger.total(ledger), 90)
    }

    func testBalanceNeverGoesNegative() {
        XCTAssertEqual(GemLedger.total(["a": GemCount(earned: 10, spent: 0), "b": GemCount(earned: 0, spent: 40)]), 0)
    }

    func testAddRecordsEarningAndSpendingSeparately() {
        let earned = GemLedger.add([:], "a", 25)
        let spent = GemLedger.add(earned, "a", -10)
        XCTAssertEqual(spent["a"], GemCount(earned: 25, spent: 10))
        XCTAssertEqual(GemLedger.total(spent), 15)
    }

    func testMergeKeepsTheLargerCountPerDevice() {
        let a = ["x": GemCount(earned: 50, spent: 10), "y": GemCount(earned: 5, spent: 0)]
        let b = ["x": GemCount(earned: 40, spent: 20), "z": GemCount(earned: 7, spent: 1)]
        let merged = GemLedger.merge(a, b)
        XCTAssertEqual(
            merged,
            ["x": GemCount(earned: 50, spent: 20), "y": GemCount(earned: 5, spent: 0), "z": GemCount(earned: 7, spent: 1)]
        )
        XCTAssertEqual(GemLedger.merge(merged, a), merged)
    }

    func testEncodingRoundTripsAndSkipsJunk() {
        let ledger = ["legacy": GemCount(earned: 300, spent: 0), "abc123": GemCount(earned: 12, spent: 4)]
        XCTAssertEqual(GemLedger.decode(GemLedger.encode(ledger)), ledger)
        XCTAssertEqual(GemLedger.decode("ok:1:2;bad;x:y:z;:3:4"), ["ok": GemCount(earned: 1, spent: 2)])
        XCTAssertEqual(GemLedger.decode(""), [String: GemCount]())
    }
}
