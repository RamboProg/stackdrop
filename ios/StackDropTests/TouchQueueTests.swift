import XCTest
@testable import StackDrop

final class TouchQueueTests: XCTestCase {

    /** Kotlin's Triple<Int, Float, Float>; tuples aren't Equatable in arrays, so a small struct. */
    private struct Touch: Equatable {
        let action: Int
        let x: Float
        let y: Float

        init(_ action: Int, _ x: Float, _ y: Float) {
            self.action = action
            self.x = x
            self.y = y
        }
    }

    private let queue = TouchQueue()

    private func drainAll() -> [Touch] {
        var out: [Touch] = []
        queue.drain { a, x, y in out.append(Touch(a, x, y)) }
        return out
    }

    func testDrainsInOrder() {
        queue.push(TouchQueue.DOWN, 1, 2)
        queue.push(TouchQueue.UP, 3, 4)
        XCTAssertEqual(drainAll(), [Touch(TouchQueue.DOWN, 1, 2), Touch(TouchQueue.UP, 3, 4)])
        XCTAssertEqual(drainAll(), [])
    }

    func testConsecutiveMovesMergeIntoLatest() {
        queue.push(TouchQueue.DOWN, 0, 0)
        queue.push(TouchQueue.MOVE, 1, 1)
        queue.push(TouchQueue.MOVE, 2, 5)
        queue.push(TouchQueue.UP, 2, 5)
        XCTAssertEqual(
            drainAll(),
            [
                Touch(TouchQueue.DOWN, 0, 0),
                Touch(TouchQueue.MOVE, 2, 5),
                Touch(TouchQueue.UP, 2, 5),
            ]
        )
    }

    func testOverflowDropsOldest() {
        for i in 0..<70 { queue.push(TouchQueue.DOWN, Float(i), 0) }
        let drained = drainAll()
        XCTAssertEqual(drained.count, 64)
        XCTAssertEqual(drained.first?.x ?? -1, 6, accuracy: 0)
        XCTAssertEqual(drained.last?.x ?? -1, 69, accuracy: 0)
    }
}
