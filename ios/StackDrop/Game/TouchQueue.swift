import Foundation

/**
 * Receives one queued touch: a [TouchQueue] action code and its position in game px.
 * Kotlin's `fun interface TouchSink` becomes a closure type, so `queue.drain { a, x, y in ... }`
 * reads the same as the Kotlin lambda call.
 */
typealias TouchSink = (Int, Float, Float) -> Void

/**
 * Fixed-size touch buffer filled by the view and drained by the game update without allocating.
 * Consecutive moves are merged, and the oldest event is dropped if the game falls behind.
 *
 * On iOS both sides run on the main thread, but the buffer keeps its lock so it stays safe if
 * that ever changes, exactly like the synchronized Android version.
 */
final class TouchQueue {

    private var actions = [Int](repeating: 0, count: TouchQueue.CAPACITY)
    private var xs = [Float](repeating: 0, count: TouchQueue.CAPACITY)
    private var ys = [Float](repeating: 0, count: TouchQueue.CAPACITY)
    private var head = 0
    private var size = 0
    private let lock = NSLock()

    func push(_ action: Int, _ x: Float, _ y: Float) {
        lock.lock()
        defer { lock.unlock() }
        if action == TouchQueue.MOVE && size > 0 {
            let last = (head + size - 1) % TouchQueue.CAPACITY
            if actions[last] == TouchQueue.MOVE {
                xs[last] = x
                ys[last] = y
                return
            }
        }
        if size == TouchQueue.CAPACITY {
            head = (head + 1) % TouchQueue.CAPACITY
            size -= 1
        }
        let i = (head + size) % TouchQueue.CAPACITY
        actions[i] = action
        xs[i] = x
        ys[i] = y
        size += 1
    }

    func drain(_ sink: TouchSink) {
        while true {
            lock.lock()
            if size == 0 {
                lock.unlock()
                return
            }
            let action = actions[head]
            let x = xs[head]
            let y = ys[head]
            head = (head + 1) % TouchQueue.CAPACITY
            size -= 1
            lock.unlock()
            // Outside the lock, so the sink may push new touches without deadlocking.
            sink(action, x, y)
        }
    }

    static let DOWN = 0
    static let MOVE = 1
    static let UP = 2
    static let CANCEL = 3

    /** A second finger touching down: a tap during play, ignored by scrolling lists. */
    static let EXTRA_DOWN = 4
    private static let CAPACITY = 64
}
