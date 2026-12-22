import Foundation

final class PlayingScreen: Screen {

    private let game: Game

    /** Unowned: the Hud owns this screen, so a strong reference back would be a retain cycle. */
    private unowned let hud: Hud
    private let neon: Neon
    private let widgets: Widgets

    private let keepGoing = RectF()
    private let noThanks = RectF()
    private let ring = RectF()
    private let ringPath = Path()
    private let play = Path()
    private let veil = Paint()
    private let scoreText = NumberText()

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1

    init(_ game: Game, _ hud: Hud, _ neon: Neon, _ widgets: Widgets) {
        self.game = game
        self.hud = hud
        self.neon = neon
        self.widgets = widgets
    }

    func resize(_ w: Float, _ h: Float, _ u: Float) {
        self.w = w
        self.h = h
        self.u = u
        let cy = h * 0.42
        let r = u * 13
        ring.set(w / 2 - r, cy - r, w / 2 + r, cy + r)
        keepGoing.set(u * 20, h * 0.55, u * 80, h * 0.55 + u * 12)
        noThanks.set(u * 30, h * 0.55 + u * 16, u * 70, h * 0.55 + u * 26)
        play.reset()
        let s = u * 4.5
        play.moveTo(w / 2 - s * 0.6, cy - s)
        play.lineTo(w / 2 + s, cy)
        play.lineTo(w / 2 - s * 0.6, cy + s)
        play.close()
    }

    func onTap(_ x: Float, _ y: Float) -> Bool {
        if game.paused {
            // Only the two buttons count, so a tap meant for the game doesn't quit by accident.
            if keepGoing.contains(x, y) {
                game.press(keepGoing)
                game.resumeRun()
            } else if noThanks.contains(x, y) {
                game.press(noThanks)
                game.quitRun()
            }
            return true
        }
        if game.reviveOffered {
            if keepGoing.contains(x, y) || ring.contains(x, y) {
                game.press(keepGoing)
                game.acceptRevive()
            } else if noThanks.contains(x, y) {
                game.press(noThanks)
                game.declineRevive()
            }
            return true
        }
        if !game.mode.isOver { game.mode.onTap() }
        return true
    }

    /**
     * Back (the left-edge swipe on iOS) pauses a run (a stray swipe never ends it), resumes a paused
     * one, and declines the second-chance offer.
     */
    func onBack() -> Bool {
        if game.paused {
            game.resumeRun()
        } else if game.reviveOffered {
            game.declineRevive()
        } else {
            game.pauseRun()
        }
        return true
    }

    func draw(_ canvas: Canvas) {
        let accent = Palette.accent(game.theme)
        let accent2 = Palette.accent2(game.theme)
        let still = game.reduceMotion
        let scorePop: Float = still ? 0 : hud.scorePop
        // iOS: the Dynamic Island is taller than Android's camera cutouts, so the score's baseline
        // moves down when the digits (cap height about 0.75 of the size) would reach into it.
        let scoreY = max(h * 0.11, widgets.topInset + u * 15 * 0.8)
        neon.glowText(canvas, scoreText.of(game.mode.score), w / 2, scoreY, u * 15 * (1 + 0.25 * scorePop),
                      neon.textColor, glow: accent)

        let comboTime = hud.comboTime
        if comboTime > 0 {
            let alpha = (255 * min(1, comboTime / 0.4)).toInt()
            let pop: Float = still ? 1 : 1 + 0.35 * max(0, comboTime - (Hud.COMBO_TIME - 0.2)) / 0.2
            neon.glowText(canvas, hud.comboLabel, w / 2, h * 0.215, u * 6 * pop, neon.textColor, glow: accent2, alpha: alpha)
        }
        game.mode.drawHud(canvas, neon, u, w, h)
        widgets.gems(canvas, game.save.gems)
        if game.reviveOffered { drawSecondChance(canvas, accent, accent2) }
        if game.paused { drawPaused(canvas, accent, accent2) }
    }

    private func drawPaused(_ canvas: Canvas, _ accent: Int, _ accent2: Int) {
        veil.color = game.theme.panel
        veil.alpha = 170
        canvas.drawRect(0, 0, w, h, veil)
        neon.glowText(canvas, "Paused", w / 2, ring.centerY(), u * 9, neon.textColor, glow: accent)
        widgets.pill(canvas, keepGoing, "RESUME", accent2, highlight: true)
        widgets.pill(canvas, noThanks, "End run", accent, dim: true)
    }

    /** "Keep going?" with a soft ring that empties over five seconds. */
    private func drawSecondChance(_ canvas: Canvas, _ accent: Int, _ accent2: Int) {
        veil.color = game.theme.panel
        veil.alpha = 150
        canvas.drawRect(0, 0, w, h, veil)
        neon.glowText(canvas, "Keep going?", w / 2, ring.top - u * 8, u * 8, neon.textColor, glow: accent)

        neon.roundRect(canvas, ring, ring.width() / 2, accent, u * 0.35, alpha: 70)
        ringPath.reset()
        ringPath.addArc(ring, -90, 360 * game.reviveProgress)
        neon.path(canvas, ringPath, accent2, u * 0.7, alpha: 230)
        neon.path(canvas, play, accent2, u * 0.5, alpha: 255)

        widgets.pill(canvas, keepGoing, "▶  WATCH AD", accent2, highlight: true)
        widgets.pill(canvas, noThanks, "No thanks", accent, dim: true)
    }
}
