import XCTest
@testable import StackDrop

/** Port of `InterstitialPacingTest.kt`. */
final class InterstitialPacingTests: XCTestCase {

    private var now = 0
    private let minute = 60_000
    private let low = 9
    private let good = 10

    override func setUp() {
        super.setUp()
        now = 0
    }

    private func pacing() -> InterstitialPacing {
        InterstitialPacing { [unowned self] in self.now }
    }

    private func ended(_ p: InterstitialPacing, _ score: Int, mode: String = "stack", skippedBest: Bool = false) {
        p.onRunEnded(mode, score, skippedBest)
    }

    private func pickAll(_ p: InterstitialPacing, totalRuns: Int = 20) -> BetweenRunsAd {
        p.pick(totalRuns, true, true)
    }

    /** Starts the next run the way the game does: shows whatever was picked, then moves past the gap. */
    @discardableResult
    private func nextRun(_ p: InterstitialPacing) -> BetweenRunsAd {
        let ad = pickAll(p)
        if ad != .NONE { p.onFullScreenShown(true) }
        p.onRunStarted()
        now += 2 * minute
        return ad
    }

    func testNothingOwedBeforeAnyRunEnds() {
        XCTAssertEqual(pickAll(pacing()), BetweenRunsAd.NONE)
    }

    func testAFailedRunOwesAnAd() {
        let p = pacing()
        ended(p, low)
        XCTAssertEqual(pickAll(p), BetweenRunsAd.NORMAL)
    }

    func testFiveSuccessesInARowOweAnAdAndFourDoNot() {
        let p = pacing()
        for _ in 0..<4 {
            ended(p, good)
            XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
        }
        ended(p, good)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NORMAL)
        for _ in 0..<4 {
            ended(p, good)
            XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
        }
        ended(p, good)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NORMAL)
    }

    func testStreaksAreCountedPerMode() {
        let p = pacing()
        for _ in 0..<4 { ended(p, good, mode: "stack") }
        for _ in 0..<4 { ended(p, good, mode: "tower") }
        XCTAssertEqual(pickAll(p), BetweenRunsAd.NONE)
        ended(p, good, mode: "tower")
        XCTAssertEqual(pickAll(p), BetweenRunsAd.NORMAL)
    }

    func testAFailureResetsOnlyItsOwnMode() {
        let p = pacing()
        for _ in 0..<4 { ended(p, good, mode: "stack") }
        for _ in 0..<4 { ended(p, good, mode: "tower") }
        ended(p, low, mode: "stack")
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NORMAL)

        ended(p, good, mode: "stack")
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
        ended(p, good, mode: "tower")
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NORMAL)
    }

    func testNewPlayersSeeNoneUntilEightRuns() {
        let p = pacing()
        ended(p, low)
        XCTAssertEqual(pickAll(p, totalRuns: 7), BetweenRunsAd.NONE)
        XCTAssertEqual(pickAll(p, totalRuns: 8), BetweenRunsAd.NORMAL)
    }

    func testAnOwedAdWaitsForTheSixtySecondGap() {
        let p = pacing()
        ended(p, low)
        p.onFullScreenShown(true)
        p.onRunStarted()
        ended(p, low)
        now += minute - 1
        XCTAssertEqual(pickAll(p), BetweenRunsAd.NONE)
        now += 1
        XCTAssertEqual(pickAll(p), BetweenRunsAd.NORMAL)
    }

    func testARewardedAdSparesTheNextInterstitialOnly() {
        let p = pacing()
        ended(p, low)
        p.onFullScreenShown(false)
        XCTAssertEqual(pickAll(p), BetweenRunsAd.NONE)
        p.onRunStarted()
        XCTAssertEqual(pickAll(p), BetweenRunsAd.NORMAL)
    }

    func testRemoveAdsTurnsThemOff() {
        let p = pacing()
        p.enabled = false
        ended(p, low)
        XCTAssertEqual(pickAll(p), BetweenRunsAd.NONE)
    }

    func testNeverWithoutALoadedAd() {
        let p = pacing()
        ended(p, low)
        XCTAssertEqual(p.pick(20, false, true), BetweenRunsAd.NONE)
        XCTAssertEqual(p.pick(20, true, false), BetweenRunsAd.NORMAL)
    }

    func testSkippingOnANewBestShowsTheHighValueAdThenThreeFailedRunsAreFree() {
        let p = pacing()
        ended(p, good, skippedBest: true)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.HIGH_VALUE)
        for _ in 0..<3 {
            ended(p, low)
            XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
        }
        ended(p, low)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NORMAL)
    }

    func testTheHighValueAdFallsBackToTheNormalOne() {
        let p = pacing()
        ended(p, good, skippedBest: true)
        XCTAssertEqual(p.pick(20, true, false), BetweenRunsAd.NORMAL)
    }

    func testGraceStartsEvenWhenTheHighValueAdCannotShow() {
        let p = pacing()
        ended(p, good, skippedBest: true)
        p.onFullScreenShown(false)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
        for _ in 0..<3 {
            ended(p, low)
            XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
        }
        ended(p, low)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NORMAL)
    }

    func testGraceClearsAnAdThatWasStillOwed() {
        let p = pacing()
        ended(p, low)
        p.onFullScreenShown(false)
        ended(p, good, skippedBest: true)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
    }

    func testSuccessfulRunsDoNotUseUpGrace() {
        let p = pacing()
        ended(p, good, skippedBest: true)
        nextRun(p)
        for _ in 0..<2 {
            ended(p, good)
            nextRun(p)
        }
        for _ in 0..<3 {
            ended(p, low)
            XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
        }
        ended(p, low)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NORMAL)
    }

    func testTheStreakAdStillShowsDuringGrace() {
        let p = pacing()
        // The skipped run scored well too, so it is the first of the five.
        ended(p, good, skippedBest: true)
        nextRun(p)
        for _ in 0..<3 {
            ended(p, good)
            XCTAssertEqual(nextRun(p), BetweenRunsAd.NONE)
        }
        ended(p, good)
        XCTAssertEqual(nextRun(p), BetweenRunsAd.NORMAL)
    }
}
