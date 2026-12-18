import Foundation

/**
 * The game clock: fixed 1/60 s updates, with at most [MAX_FRAME] of real time caught up per frame.
 *
 * On Android this was a render thread that also locked and drew the surface. On iOS there is no
 * thread: GameView's CADisplayLink calls [tick] once per screen refresh on the main thread, then
 * asks UIKit to redraw, and `draw(_:)` calls `game.render`. So updates and rendering still
 * alternate exactly as in the Android loop, just driven by the display instead of a busy loop.
 */
final class GameLoop {

    private let game: Game
    private var running = false
    private var last = 0
    private var accumulator = 0.0

    init(_ game: Game) {
        self.game = game
    }

    /** Starts (or restarts) the clock from now, so time spent stopped is not caught up. */
    func start() {
        running = true
        last = nanoTime()
        accumulator = 0.0
    }

    /** Runs every fixed update owed since the previous tick. Does nothing once stopped. */
    func tick() {
        if !running { return }
        let now = nanoTime()
        accumulator += min(Double(now - last) / 1_000_000_000.0, GameLoop.MAX_FRAME)
        last = now

        while accumulator >= GameLoop.STEP {
            game.update(GameLoop.STEP.toFloat())
            accumulator -= GameLoop.STEP
        }
    }

    /** No thread to join on iOS: the next tick simply does nothing. */
    func stopLoop() {
        running = false
    }

    private static let STEP = 1.0 / 60.0
    private static let MAX_FRAME = 0.25
}
