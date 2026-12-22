import Foundation

/** One playable ruleset. The [Game] shell owns menus, saving and rewards; a mode owns its world. */
protocol GameMode: AnyObject {
    var id: String { get }
    var title: String { get }
    var score: Int { get }
    var bestCombo: Int { get }
    var gemsEarned: Int { get }
    var endReason: String { get }

    /** The run is lost and the ending animation is playing; taps are ignored. */
    var isOver: Bool { get }

    /** The ending animation is done and the game-over screen can appear. */
    var isFinished: Bool { get }

    /** What the leaderboard function needs to judge whether a run is plausible. */
    var runStats: RunStats { get }

    func resize(_ width: Int, _ height: Int)
    func reset(_ theme: Theme)
    func update(_ dt: Float)
    func onTap()

    /** Whether the run that just ended can continue after a rewarded second chance. */
    func canRevive() -> Bool

    /** Undoes the ending so play continues; the run is then marked as revived. */
    func revive()
    func render(_ canvas: Canvas, _ time: Float)
    func drawHud(_ canvas: Canvas, _ neon: Neon, _ u: Float, _ width: Float, _ height: Float)
}

/** [drops] counts every released block, landed or not; [durationMs] is active play time only. */
struct RunStats: Equatable {
    let score: Int
    let durationMs: Int
    let drops: Int
    let perfects: Int
    let bestCombo: Int
    let revived: Bool
}

final class ModeHost {
    let sound: SoundManager
    let haptics: Haptics
    let backdrop: Backdrop
    let neon: Neon
    let hud: Hud

    /** The Reduce motion setting; modes skip camera shake while it is on. */
    var reduceMotion = false

    init(_ sound: SoundManager, _ haptics: Haptics, _ backdrop: Backdrop, _ neon: Neon, _ hud: Hud) {
        self.sound = sound
        self.haptics = haptics
        self.backdrop = backdrop
        self.neon = neon
        self.hud = hud
    }

    func shakeScale(_ theme: Theme) -> Float { reduceMotion ? 0 : theme.shake }

    /** Particle count for this theme, never below one. */
    func particles(_ theme: Theme, _ count: Int) -> Int { max(1, (Float(count) * theme.particles).toInt()) }

    /** A free streak piece landed: a rising note with a soft thud under it, and a firmer tick. */
    func streakLanded(_ index: Int) {
        sound.play(SoundManager.PERFECT, rate: Float(2).pow(STREAK_NOTES[min(index, STREAK_NOTES.lastIndex)] / 12), volume: 0.75)
        sound.play(SoundManager.DROP, rate: 1.3, volume: 0.3)
        haptics.streakPiece(index)
    }

    /** The streak's payoff: a fanfare and one firm hit. */
    func streakDone() {
        sound.play(SoundManager.UNLOCK, rate: 1, volume: 0.9)
        haptics.streakDone()
    }
}

/** Semitones the streak pieces climb through, ending an octave up. */
private let STREAK_NOTES: [Float] = [0, 2, 4, 7, 12]

/** Semitone offsets of a major scale, so consecutive perfects climb a melody. */
private let PERFECT_SCALE: [Float] = [0, 2, 4, 5, 7, 9, 11, 12]

func perfectPitch(_ combo: Int) -> Float {
    Float(2).pow(PERFECT_SCALE[min(combo - 1, PERFECT_SCALE.lastIndex).coerceAtLeast(0)] / 12)
}
