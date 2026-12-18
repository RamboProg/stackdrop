import XCTest
@testable import StackDrop

final class LeaderboardLogicTests: XCTestCase {

    private func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Int {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        let date = c.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
        return (date.timeIntervalSince1970 * 1000.0).rounded().toInt()
    }

    func testWeekIdsMatchTheServer() {
        // Same cases as backend/functions/test/week.test.ts.
        XCTAssertEqual(IsoWeek.id(utc(2026, 10, 18, 23, 59)), "2026-W42")
        XCTAssertEqual(IsoWeek.id(utc(2026, 10, 19)), "2026-W43")
        XCTAssertEqual(IsoWeek.id(utc(2026, 1, 1, 12)), "2026-W01")
        XCTAssertEqual(IsoWeek.id(utc(2025, 12, 29)), "2026-W01")
        XCTAssertEqual(IsoWeek.id(utc(2024, 12, 30)), "2025-W01")
        XCTAssertEqual(IsoWeek.id(utc(2021, 1, 3)), "2020-W53")
    }

    func testResetCountsDownToMondayMidnightUtc() {
        XCTAssertEqual(IsoWeek.msUntilReset(utc(2026, 10, 19)), 7 * 86_400_000)
        XCTAssertEqual(IsoWeek.msUntilReset(utc(2026, 10, 18, 23, 59)), 60_000)
        XCTAssertEqual(IsoWeek.countdown((3 * 24 + 4) * 3_600_000 + 59_000), "3d 4h")
        XCTAssertEqual(IsoWeek.countdown((5 * 60 + 12) * 60_000), "5h 12m")
        XCTAssertEqual(IsoWeek.countdown(5_000), "1m")
    }

    func testBoardIds() {
        XCTAssertEqual(Boards.id("tower", false, 0), "tower_all")
        XCTAssertEqual(Boards.id("stack", true, utc(2026, 10, 20)), "stack_2026-W43")
    }

    func testEqualScoresShareARank() {
        XCTAssertEqual(Boards.ranks([90, 70, 70, 60, 10]), [1, 2, 2, 4, 5])
        XCTAssertEqual(Boards.ranks([]), [])
    }

    func testBoardsSurviveTheDiskCache() {
        let entries = [
            BoardEntry(uid: "u1", name: "Mo_92", avatar: 3, score: 41, rank: 1),
            BoardEntry(uid: "u2", name: "Ali B", avatar: 0, score: 41, rank: 1),
        ]
        let board = BoardSnapshot(id: "tower_all", entries: entries, myRank: 128, myScore: 34,
                                  fetchedAtMs: 1234, fromCache: false, offline: false)
        let boardFromCache = BoardSnapshot(id: "tower_all", entries: entries, myRank: 128, myScore: 34,
                                           fetchedAtMs: 1234, fromCache: true, offline: false)
        XCTAssertEqual(BoardCodec.decode(BoardCodec.encode(board)), boardFromCache)
        let empty = BoardSnapshot(id: "tower_all", entries: [], myRank: nil, myScore: nil,
                                  fetchedAtMs: 1234, fromCache: false, offline: false)
        let emptyFromCache = BoardSnapshot(id: "tower_all", entries: [], myRank: nil, myScore: nil,
                                           fetchedAtMs: 1234, fromCache: true, offline: false)
        XCTAssertEqual(BoardCodec.decode(BoardCodec.encode(empty)), emptyFromCache)
        XCTAssertNil(BoardCodec.decode("garbage"))
    }
}
