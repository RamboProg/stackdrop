import Foundation

/** Tells taps from vertical drags, and keeps a released drag gliding with gentle friction. */
final class DragTracker {

    /** Travel in px below which a press still counts as a tap; also the speed (px/s) where a glide stops. */
    var slop: Float = 0

    private var startX: Float = 0
    private var startY: Float = 0
    private var lastY: Float = 0
    private var active = false
    private var dragging = false
    private var pending: Float = 0
    private var velocity: Float = 0

    /** This press caught a gliding list; it only stops the glide and is not a tap. */
    private var caughtGlide = false

    init() {}

    func down(_ x: Float, _ y: Float) {
        startX = x
        startY = y
        lastY = y
        active = true
        dragging = false
        caughtGlide = abs(velocity) > slop
        pending = 0
        velocity = 0
    }

    /** Returns the vertical scroll in px caused by this move, or 0 while it is still a tap. */
    func move(_ x: Float, _ y: Float) -> Float {
        if !active { return 0 }
        if !dragging && hypot(x - startX, y - startY) >= slop { dragging = true }
        let dy = y - lastY
        lastY = y
        if !dragging { return 0 }
        pending += dy
        return dy
    }

    /** Returns true when the press ended as a tap. */
    func up() -> Bool {
        if !active { return false }
        active = false
        return !dragging && !caughtGlide
    }

    func cancel() {
        active = false
        dragging = false
        pending = 0
        velocity = 0
    }

    /** Returns the glide scroll in px for this step. */
    func update(_ dt: Float) -> Float {
        if active {
            if dragging && dt > 0 { velocity += (pending / dt - velocity) * DragTracker.SMOOTHING }
            pending = 0
            return 0
        }
        if abs(velocity) <= slop {
            velocity = 0
            return 0
        }
        velocity *= exp(-DragTracker.FRICTION * dt)
        return velocity * dt
    }

    private static let FRICTION: Float = 4
    private static let SMOOTHING: Float = 0.5
}
