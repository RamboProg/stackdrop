import Foundation

/**
 * Every [LENGTH] perfect drops in a row earn a streak: [STACKS] free pieces fall onto the top one
 * after another, each a little quicker than the last, and the run earns [GEMS] extra gems. Play waits
 * while they fall. This class only keeps time and counts; the mode places the pieces and plays the
 * effects.
 */
final class StreakBonus {

    /** Streaks finished this run. */
    private(set) var count = 0

    /** Pieces still to land in the current streak. */
    private(set) var remaining = 0

    var active: Bool { remaining > 0 }

    /** Gems the finished streaks add to the run. */
    var gems: Int { count * StreakBonus.GEMS }

    /** Index of the falling piece within the streak. */
    var piece: Int { StreakBonus.STACKS - remaining }

    /** How far the falling piece has come: 0 at the top, 1 on landing. Speeds up like a real fall. */
    var fall: Float {
        if !active || delay > 0 { return 0 }
        let t = (elapsed / StreakBonus.fallTime(piece)).coerceIn(0, 1)
        return t * t
    }

    private var elapsed: Float = 0
    private var delay: Float = 0

    init() {}

    func reset() {
        count = 0
        cancel()
    }

    /** Stops the current streak without paying it out. */
    func cancel() {
        remaining = 0
        elapsed = 0
        delay = 0
    }

    func start() {
        remaining = StreakBonus.STACKS
        elapsed = 0
        delay = StreakBonus.LEAD_IN
    }

    /** Advances the falling piece. Returns the index of the piece that landed this frame, or -1. */
    @discardableResult
    func update(_ dt: Float) -> Int {
        if !active { return -1 }
        if delay > 0 {
            delay -= dt
            return -1
        }
        elapsed += dt
        let i = piece
        if elapsed < StreakBonus.fallTime(i) { return -1 }
        elapsed = 0
        remaining -= 1
        if remaining == 0 { count += 1 }
        return i
    }

    static let LENGTH = 5
    static let STACKS = 5
    static let GEMS = 5

    /** Pause after the streak's own perfect drop, so its sound and buzz finish first. */
    static let LEAD_IN: Float = 0.22

    /** Whether this perfect drop, the [combo]th in a row, completes a streak. */
    static func completes(_ combo: Int) -> Bool { combo > 0 && combo % LENGTH == 0 }

    /** The first piece takes the longest to fall; each next one lands a little sooner. */
    static func fallTime(_ piece: Int) -> Float { max(0.07, 0.16 - Float(piece) * 0.02) }
}
