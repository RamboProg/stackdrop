import XCTest
@testable import StackDrop

final class DragTrackerTests: XCTestCase {

    private let drag = DragTracker()

    override func setUp() {
        super.setUp()
        drag.slop = 20
    }

    func testSmallMovementStillCountsAsTap() {
        drag.down(100, 100)
        XCTAssertEqual(drag.move(105, 110), 0, accuracy: 0)
        XCTAssertTrue(drag.up())
    }

    func testMovementPastSlopScrollsAndIsNotATap() {
        drag.down(100, 100)
        _ = drag.move(100, 110)
        XCTAssertEqual(drag.move(100, 140), 30, accuracy: 0.001)
        XCTAssertEqual(drag.move(100, 130), -10, accuracy: 0.001)
        XCTAssertFalse(drag.up())
    }

    func testReleasedDragGlidesAndSlowsDown() {
        drag.down(0, 0)
        _ = drag.move(0, 30)
        _ = drag.update(DragTrackerTests.STEP)
        _ = drag.move(0, 60)
        _ = drag.update(DragTrackerTests.STEP)
        _ = drag.up()

        let first = drag.update(DragTrackerTests.STEP)
        let later = drag.update(DragTrackerTests.STEP)
        XCTAssertTrue(first > 0)
        XCTAssertTrue(later >= 0 && later <= first)
    }

    func testGlideStopsEventually() {
        drag.down(0, 0)
        _ = drag.move(0, 50)
        _ = drag.update(DragTrackerTests.STEP)
        _ = drag.up()
        for _ in 0..<(60 * 10) { _ = drag.update(DragTrackerTests.STEP) }
        XCTAssertEqual(drag.update(DragTrackerTests.STEP), 0, accuracy: 0)
    }

    func testNewPressStopsGlide() {
        drag.down(0, 0)
        _ = drag.move(0, 50)
        _ = drag.update(DragTrackerTests.STEP)
        _ = drag.up()
        drag.down(0, 0)
        XCTAssertEqual(drag.update(DragTrackerTests.STEP), 0, accuracy: 0)
    }

    func testPressThatCatchesAGlideIsNotATap() {
        drag.down(0, 0)
        _ = drag.move(0, 50)
        _ = drag.update(DragTrackerTests.STEP)
        _ = drag.up()
        drag.down(0, 0)
        XCTAssertFalse(drag.up())
        // Once still, the next press is a tap again.
        drag.down(0, 0)
        XCTAssertTrue(drag.up())
    }

    func testCancelledPressIsNeitherTapNorGlide() {
        drag.down(0, 0)
        drag.cancel()
        XCTAssertFalse(drag.up())
        XCTAssertEqual(drag.update(DragTrackerTests.STEP), 0, accuracy: 0)
    }

    private static let STEP: Float = 1 / 60
}
