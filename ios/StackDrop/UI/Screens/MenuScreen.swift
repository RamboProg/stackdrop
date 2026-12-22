import Foundation

final class MenuScreen: Screen {

    private let game: Game
    private let neon: Neon
    private let widgets: Widgets
    private let avatars: Avatars

    private let themesButton = RectF()
    private let ranksButton = RectF()
    private let friendsButton = RectF()
    private let giftButton = RectF()
    private let settingsButton = RectF()
    private let profileChip = RectF()
    private let modeCards: [RectF] = [RectF(), RectF()]

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1

    init(_ game: Game, _ neon: Neon, _ widgets: Widgets, _ avatars: Avatars) {
        self.game = game
        self.neon = neon
        self.widgets = widgets
        self.avatars = avatars
    }

    func resize(_ w: Float, _ h: Float, _ u: Float) {
        self.w = w
        self.h = h
        self.u = u

        let row = h * 0.88
        let bh = u * 11
        let gapX = u * 2
        let bw = (u * 92 - gapX * 3) / 4
        var bx = u * 4
        for b in [themesButton, ranksButton, friendsButton, giftButton] {
            b.set(bx, row, bx + bw, row + bh)
            bx += bw + gapX
        }

        let gearY = widgets.topRowY() - u * 1.6
        settingsButton.set(w - u * 11, gearY - u * 4.5, w - u * 2, gearY + u * 4.5)
        let chipY = max(h * 0.045, widgets.topInset + u * 4.5)
        profileChip.set(u * 3, chipY - u * 3.5, u * 34, chipY + u * 3.5)

        let cardTop = h * 0.6
        let cardH = u * 28
        modeCards[0].set(u * 6, cardTop, u * 48, cardTop + cardH)
        modeCards[1].set(u * 52, cardTop, u * 94, cardTop + cardH)
    }

    func onTap(_ x: Float, _ y: Float) -> Bool {
        let card = modeCards.firstIndex { $0.contains(x, y) } ?? -1
        if card >= 0 {
            game.press(modeCards[card])
            game.startMode(game.modes[card])
        } else if themesButton.contains(x, y) {
            game.press(themesButton)
            game.openThemes()
        } else if ranksButton.contains(x, y) {
            game.press(ranksButton)
            game.openLeaderboard()
        } else if friendsButton.contains(x, y) {
            game.press(friendsButton)
            game.openFriends()
        } else if widgets.hit(settingsButton, x, y) {
            game.press(settingsButton)
            game.openSettings()
        } else if widgets.hit(profileChip, x, y) {
            game.press(profileChip)
            game.openProfile()
        } else if giftButton.contains(x, y) {
            game.press(giftButton)
            game.claimDaily()
        } else if widgets.near(x, y, u * Widgets.NEAR_MISS, themesButton, ranksButton, friendsButton, giftButton, settingsButton,
                               profileChip, modeCards[0], modeCards[1]) {
            // A tap on the background starts a run, but one that just missed a button doesn't.
        } else {
            game.startMode(game.mode)
        }
        return true
    }

    /** On Android back leaves the app from here; iOS apps never quit themselves, so the bridge call does nothing. */
    func onBack() -> Bool {
        game.bridge.exitToHome()
        return true
    }

    func draw(_ canvas: Canvas) {
        let accent = Palette.accent(game.theme)
        let accent2 = Palette.accent2(game.theme)
        let t = game.time
        let pulse: Float = game.reduceMotion ? 0.5 : 0.5 + 0.5 * sin(t * 4)
        // Reduce motion keeps the title still.
        let titleTime: Float = game.reduceMotion ? 0 : t

        // The title's top stays clear of the gem counter and gear row, however deep the cutout.
        let titleY = max(h * 0.12 + u * 3, widgets.topRowY() + MenuScreen.TITLE_GAP * u)
        neon.chroma(canvas, "STACK", w / 2, titleY, u * 17, titleTime, accent)
        neon.chroma(canvas, "DROP", w / 2, titleY + u * 15, u * 17, titleTime + 0.7, accent)
        neon.text(canvas, "ARCADE TOWERS", w / 2, titleY + u * 22, u * 3.6, neon.textColor, alpha: 150)

        for (i, m) in game.modes.enumerated() {
            drawModeCard(canvas, modeCards[i], m, i, m === game.mode, pulse)
        }

        widgets.pill(canvas, themesButton, "THEMES", accent)
        widgets.pill(canvas, ranksButton, "RANKS", accent)
        widgets.pill(canvas, friendsButton, "FRIENDS", accent)
        if game.hasFriendRequests {
            neon.dot(canvas, friendsButton.right - u * 2, friendsButton.top + u * 1.5, u * 1.1, accent2)
        }
        if game.save.canClaimDaily() {
            widgets.pill(canvas, giftButton, "GIFT!", accent2, highlight: true, breathe: 1 + 0.05 * pulse)
        } else {
            widgets.pill(canvas, giftButton, "DAY \(game.save.streak)", accent, dim: true)
        }
        widgets.gear(canvas, settingsButton, accent)
        widgets.gems(canvas, game.save.gems, inset: u * MenuScreen.GEMS_INSET)
        drawProfileChip(canvas, accent2)
    }

    /** Avatar and name; "Guest" before a name is chosen, with a small dot inviting sign-in. */
    private func drawProfileChip(_ canvas: Canvas, _ accent2: Int) {
        let r = profileChip
        canvas.save()
        let s = widgets.pressScale(r)
        canvas.scale(s, s, r.centerX(), r.centerY())
        neon.panel(canvas, r, r.height() / 2, 130)
        let ar = r.height() * 0.4
        let ax = r.left + r.height() / 2
        avatars.draw(canvas, game.avatar, ax, r.centerY(), ar)
        let name = game.profile?.name ?? "Guest"
        let nameX = ax + ar + u * 1.8
        neon.text(canvas, name, nameX, r.centerY() + u * 1.2, neon.fit(name, u * 3.4, r.right - u * 2 - nameX),
                  neon.textColor, alpha: 230, align: .LEFT)
        if game.onlineAvailable && game.account.anonymous {
            neon.dot(canvas, ax + ar * 0.8, r.centerY() - ar * 0.8, u * 0.7, accent2)
        }
        canvas.restore()
    }

    private func drawModeCard(_ canvas: Canvas, _ r: RectF, _ mode: GameMode, _ index: Int, _ selected: Bool, _ pulse: Float) {
        let accent = Palette.accent(game.theme)
        let accent2 = Palette.accent2(game.theme)
        canvas.save()
        let s = widgets.pressScale(r) * (selected ? 1 + 0.015 * pulse : 1)
        canvas.scale(s, s, r.centerX(), r.centerY())

        let radius = u * 4
        neon.panel(canvas, r, radius, 150)
        neon.roundRect(
            canvas, r, radius, selected ? accent : accent2, u * 0.45,
            alpha: selected ? (190 + 65 * pulse).toInt() : 110,
            fillAlpha: selected ? 35 : 0
        )

        let iconY = r.top + r.height() * 0.36
        if index == 0 {
            widgets.stackIcon(canvas, r.centerX(), iconY, u * 6, accent2)
        } else {
            widgets.craneIcon(canvas, r.centerX(), iconY, u * 6, accent2)
        }

        neon.glowText(canvas, mode.title, r.centerX(), r.top + r.height() * 0.73, u * 6.5, neon.textColor, glow: accent)
        neon.text(canvas, "BEST \(game.save.best(mode.id))", r.centerX(), r.top + r.height() * 0.89, u * 3.6,
                  neon.textColor, alpha: 170)
        canvas.restore()
    }

    /** From the top row of controls down to the title's baseline: the title's cap height plus air. */
    private static let TITLE_GAP: Float = 19
    /** How far left of the screen edge the gem counter sits, leaving room beside the gear. */
    private static let GEMS_INSET: Float = 15
}
