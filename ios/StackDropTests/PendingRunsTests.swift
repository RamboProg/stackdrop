import XCTest
@testable import StackDrop

final class PendingRunsTests: XCTestCase {

    private func run(_ mode: String, _ id: String, _ score: Int) -> PendingRun {
        PendingRun(
            modeId: mode,
            runId: id,
            stats: RunStats(score: score, durationMs: 60_000, drops: score + 2, perfects: 1, bestCombo: 1, revived: false)
        )
    }

    func testKeepsOnlyTheBestRunPerMode() {
        var q = PendingRuns.add([], run("tower", "a", 10))
        q = PendingRuns.add(q, run("tower", "b", 25))
        q = PendingRuns.add(q, run("tower", "c", 12))
        q = PendingRuns.add(q, run("stack", "d", 40))
        XCTAssertEqual(q.map { $0.runId }, ["d", "b"])
    }

    func testATieKeepsTheNewestRun() {
        let q = PendingRuns.add([run("stack", "old", 7)], run("stack", "new", 7))
        XCTAssertEqual(q.map { $0.runId }, ["new"])
    }

    func testNeverHoldsMoreThanFive() {
        var q: [PendingRun] = []
        for i in 0..<8 { q = PendingRuns.add(q, run("mode\(i)", "r\(i)", i)) }
        XCTAssertEqual(q.count, PendingRuns.MAX)
        XCTAssertEqual(q.first?.runId, "r7")
    }

    func testRoundTripsThroughStorage() {
        let q = [
            run("tower", "8f2c-1a7e", 25),
            run("stack", "x-y-z", 40).copy(
                stats: RunStats(score: 40, durationMs: 9, drops: 41, perfects: 2, bestCombo: 2, revived: true)
            ),
        ]
        XCTAssertEqual(PendingRuns.decode(PendingRuns.encode(q)), q)
        XCTAssertEqual(PendingRuns.decode(""), [PendingRun]())
        XCTAssertEqual(PendingRuns.decode("broken|line"), [PendingRun]())
    }
}
