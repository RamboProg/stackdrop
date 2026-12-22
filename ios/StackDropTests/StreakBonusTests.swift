import XCTest
@testable import StackDrop

final class StreakBonusTests: XCTestCase {

    /** Runs the streak frame by frame and returns the pieces in the order they landed. */
    private func play(_ streak: StreakBonus, dt: Float = 1 / 60) -> [Int] {
        var landed: [Int] = []
        var frames = 0
        while streak.active && frames < 10_000 {
            frames += 1
            let i = streak.update(dt)
            if i >= 0 { landed.append(i) }
        }
        return landed
    }

    func testEveryFifthPerfectInARowCompletesAStreak() {
        let streaks = (0...16).filter { StreakBonus.completes($0) }
        XCTAssertEqual(streaks, [5, 10, 15])
    }

    func testAllFivePiecesLandInOrderThenTheStreakPays() {
        let streak = StreakBonus()
        streak.start()
        XCTAssertTrue(streak.active)
        XCTAssertEqual(streak.gems, 0)

        XCTAssertEqual(play(streak), [0, 1, 2, 3, 4])
        XCTAssertFalse(streak.active)
        XCTAssertEqual(streak.count, 1)
        XCTAssertEqual(streak.gems, StreakBonus.GEMS)
    }

    func testNothingLandsDuringTheLeadIn() {
        let streak = StreakBonus()
        streak.start()
        XCTAssertEqual(streak.update(StreakBonus.LEAD_IN * 0.9), -1)
        XCTAssertEqual(streak.fall, 0, accuracy: 0)
        XCTAssertEqual(streak.remaining, StreakBonus.STACKS)
    }

    func testPiecesFallFasterAndTheWholeStreakStaysShort() {
        for i in 1..<StreakBonus.STACKS {
            XCTAssertTrue(StreakBonus.fallTime(i) < StreakBonus.fallTime(i - 1))
        }
        let total = Double(StreakBonus.LEAD_IN)
            + (0..<StreakBonus.STACKS).reduce(0.0) { $0 + Double(StreakBonus.fallTime($1)) }
        XCTAssertTrue(total < 1.0, "streak takes \(total)s")
    }

    func testFallEasesInFromTopToLanding() {
        let streak = StreakBonus()
        streak.start()
        streak.update(StreakBonus.LEAD_IN + 0.01)
        streak.update(StreakBonus.fallTime(0) * 0.5)
        XCTAssertEqual(streak.fall, 0.25, accuracy: 0.05)
    }

    func testCancelledStreakPaysNothingAndResetClearsTheRun() {
        let streak = StreakBonus()
        streak.start()
        _ = play(streak)
        streak.start()
        streak.cancel()
        XCTAssertFalse(streak.active)
        XCTAssertEqual(streak.count, 1)

        streak.reset()
        XCTAssertEqual(streak.count, 0)
        XCTAssertEqual(streak.gems, 0)
    }
}
