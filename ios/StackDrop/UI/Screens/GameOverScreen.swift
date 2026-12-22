import Foundation

final class GameOverScreen: Screen {

    private let game: Game
    private let neon: Neon
    private let widgets: Widgets

    private let menuButton = RectF()
    private let retryButton = RectF()
    private let nameButton = RectF()
    private let doubleButton = RectF()

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1

    init(_ game: Game, _ neon: Neon, _ widgets: Widgets) {
        self.game = game
        self.neon = neon
        self.widgets = widgets
    }

    func resize(_ w: Float, _ h: Float, _ u: Float) {
        self.w = w
        self.h = h
        self.u = u
        let over = h * 0.76
        retryButton.set(u * 22, over, u * 78, over + u * 13)
        menuButton.set(u * 32, over + u * 16, u * 68, over + u * 26)
        nameButton.set(u * 22, over - u * 13, u * 78, over - u * 3)
        let gemsY = headTop() + u * 43
        doubleButton.set(u * 64, gemsY - u * 6, u * 94, gemsY + u * 2)
    }

    /**
     * Baseline of the headline. iOS: the Dynamic Island is taller than Android's camera cutouts,
     * so the results move down when the headline (cap height about 0.75 of its size) would reach into it.
     */
    private func headTop() -> Float { max(h * 0.09, widgets.topInset + u * 9.5 * 0.8) }

    /** A guest's new best can join the leaderboard once they pick a name. */
    private func offerName() -> Bool { game.newBest && game.profile == nil && game.onlineAvailable }

    func onTap(_ x: Float, _ y: Float) -> Bool {
        if game.stateTime < Game.RESTART_DELAY { return true }
        if game.canDoubleGems && widgets.hit(doubleButton, x, y) {
            game.press(doubleButton)
            game.watchForDoubleGems()
        } else if offerName() && widgets.hit(nameButton, x, y) {
            game.press(nameButton)
            game.editName()
        } else if widgets.hit(menuButton, x, y) {
            game.press(menuButton)
            game.leaveGameOver()
        } else if !retryButton.contains(x, y) && widgets.near(x, y, u * Widgets.NEAR_MISS, doubleButton, nameButton, menuButton) {
            // Just missed a button: not a request to play again.
        } else {
            game.press(retryButton)
            game.startMode(game.mode)
        }
        return true
    }

    func onBack() -> Bool {
        game.leaveGameOver()
        return true
    }

    func draw(_ canvas: Canvas) {
        let accent = Palette.accent(game.theme)
        let accent2 = Palette.accent2(game.theme)
        let t = game.stateTime
        let pulse: Float = game.reduceMotion ? 0.5 : 0.5 + 0.5 * sin(t * 5)
        let mode = game.mode
        let top = headTop()

        let best = game.save.best(mode.id)
        let headline: String
        if game.newBest {
            headline = "AMAZING"
        } else if (1...3).contains(best - mode.score) {
            headline = "SO CLOSE"
        } else {
            headline = "NICE RUN"
        }
        let text = neon.textColor
        let still = game.reduceMotion
        neon.chroma(canvas, headline, w / 2, top, u * 9.5, still ? 0 : game.time, accent)
        neon.text(canvas, mode.endReason, w / 2, top + u * 6.5, u * 3.8, text, alpha: 170)
        neon.glowText(canvas, "\(mode.score)", w / 2, top + u * 25, u * 18, text, glow: accent)

        if game.newBest {
            let breathe: Float = still ? 1 : 1 + 0.06 * pulse
            neon.glowText(canvas, "NEW BEST!", w / 2, top + u * 34, u * 7 * breathe, text, glow: Neon.GOLD)
        } else {
            neon.text(canvas, "BEST \(best)", w / 2, top + u * 33, u * 5, text, alpha: 200)
        }

        let gems = "+\(game.gemsEarned)"
        let tw = neon.measure(gems, u * 6)
        neon.glowText(canvas, gems, w / 2 - u * 2.5, top + u * 43, u * 6, text, glow: Neon.GEM)
        neon.gem(canvas, w / 2 - u * 2.5 + tw / 2 + u * 4, top + u * 41, u * 2.6)
        if game.premium { neon.text(canvas, "PREMIUM ×2", w / 2, top + u * 46.5, u * 2.8, Neon.GOLD, alpha: 220) }

        if mode.bestCombo > 1 {
            neon.text(canvas, "BEST COMBO x\(mode.bestCombo)", w / 2, top + u * 50, u * 4, text, alpha: 180)
        }
        if let line = game.rankLine { neon.glowText(canvas, line, w / 2, top + u * 57, u * 4.6, text, glow: accent2) }
        if let line = game.passedLine { neon.glowText(canvas, line, w / 2, top + u * 64, u * 4.2, text, glow: accent) }

        if t > Game.RESTART_DELAY {
            if game.canDoubleGems { widgets.pill(canvas, doubleButton, "▶ 2× GEMS", accent2) }
            if offerName() { widgets.pill(canvas, nameButton, "PUT MY NAME UP", accent) }
            widgets.pill(canvas, retryButton, "RETRY", accent2, highlight: true, breathe: 1 + 0.04 * pulse)
            widgets.pill(canvas, menuButton, "MENU", accent)
        }
        widgets.gems(canvas, game.save.gems)
    }
}
