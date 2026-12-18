import Foundation

/**
 * Avatar, name, friend code, bests, account status, and account deletion. Port of `ProfileScreen.kt`.
 *
 * iOS addition: while the player is a guest, the account panel offers "Sign in with Apple" above the
 * Google button, equally sized and equally prominent (App Store rule 4.8 and the HIG).
 */
final class ProfileScreen: Screen {

    private let game: Game
    private let neon: Neon
    private let widgets: Widgets
    private let avatars: Avatars

    private let avatarRect = RectF()
    private let nameRect = RectF()
    private let choosePill = RectF()
    private let copyButton = RectF()
    private let shareButton = RectF()
    private let accountPanel = RectF()
    private let accountButton = RectF()
    /** iOS: Sign in with Apple, shown above the Google button while the player is a guest. */
    private let appleButton = RectF()
    private let deleteButton = RectF()
    private let backButton = RectF()
    private let gArc = RectF()
    private let veil = Paint()
    private let gPaint: Paint = {
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.style = .STROKE
        p.strokeCap = .BUTT
        return p
    }()
    private let applePaint: Paint = {
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.style = .FILL
        return p
    }()
    private let applePath = Path()

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1
    private var avatarY: Float = 0
    private var avatarR: Float = 0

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
        avatarY = h * 0.19
        avatarR = u * 11
        avatarRect.set(w / 2 - avatarR, avatarY - avatarR, w / 2 + avatarR, avatarY + avatarR)
        let nameY = h * 0.3
        // Starts below the avatar's "TAP TO CHANGE" label, so tapping the label never opens rename.
        let nameTop = max(nameY - u * 7, avatarY + avatarR + u * 5.5)
        nameRect.set(u * 10, nameTop, u * 90, max(nameY + u * 4, nameTop + u * 8))
        choosePill.set(u * 22, nameRect.top, u * 78, nameRect.bottom)
        let codeY = h * 0.385
        copyButton.set(u * 20, codeY + u * 9, u * 48, codeY + u * 18)
        shareButton.set(u * 52, codeY + u * 9, u * 80, codeY + u * 18)
        layoutAccount(guestButtons())
        let row = h * 0.88
        backButton.set(u * 30, row, u * 70, row + u * 11)
    }

    /** iOS: true while the account panel shows the two sign-in buttons. */
    private func guestButtons() -> Bool {
        game.onlineAvailable && game.account.anonymous
    }

    /**
     * Lays out the account panel and DELETE ACCOUNT. Signed in or offline this is exactly the
     * Android layout. iOS: a guest gets a taller panel with Sign in with Apple above Google, lifted
     * on short screens so DELETE ACCOUNT still fits above BACK. Rerun before each draw and tap,
     * because the account can change while the screen is open.
     */
    private func layoutAccount(_ guest: Bool) {
        let row = h * 0.88
        if guest {
            let panelTop = min(h * 0.61, row - u * 12 - u * ProfileScreen.GUEST_PANEL_H)
            accountPanel.set(u * 7, panelTop, u * 93, panelTop + u * ProfileScreen.GUEST_PANEL_H)
            appleButton.set(u * 12, panelTop + u * 14, u * 88, panelTop + u * 24)
            // 13u between button centres keeps the two 48 pt touch areas apart.
            accountButton.set(u * 12, panelTop + u * 27, u * 88, panelTop + u * 37)
        } else {
            let panelTop = h * 0.61
            accountPanel.set(u * 7, panelTop, u * 93, panelTop + u * 27)
            accountButton.set(u * 12, panelTop + u * 14, u * 88, panelTop + u * 24)
            appleButton.setEmpty()
        }
        // Below the account panel, and above BACK, even on short screens.
        let deleteY = min(max(h * 0.8, accountPanel.bottom + u * 2), row - u * 10)
        deleteButton.set(u * 28, deleteY, u * 72, deleteY + u * 8)
    }

    func onTap(_ x: Float, _ y: Float) -> Bool {
        layoutAccount(guestButtons())
        let hasProfile = game.profile != nil
        let online = game.onlineAvailable
        let guest = game.account.anonymous
        if backButton.contains(x, y) {
            game.press(backButton)
            game.backToMenu()
        } else if avatarRect.contains(x, y) {
            game.press(avatarRect)
            game.cycleAvatar()
        } else if nameRect.contains(x, y) && online {
            game.press(hasProfile ? nameRect : choosePill)
            game.editName()
        } else if hasProfile && widgets.hit(copyButton, x, y) {
            game.press(copyButton)
            game.copyFriendCode()
        } else if hasProfile && widgets.hit(shareButton, x, y) {
            game.press(shareButton)
            game.shareFriendCode()
        } else if online && guest && widgets.hit(appleButton, x, y) {
            // iOS: Sign in with Apple, offered first.
            game.press(appleButton)
            game.signInWithApple()
        } else if online && (guest ? widgets.hit(accountButton, x, y) : accountButton.contains(x, y)) {
            game.press(accountButton)
            if guest { game.signInWithGoogle() } else { game.signOut() }
        } else if online && game.account.uid != nil && widgets.hit(deleteButton, x, y) {
            game.press(deleteButton)
            game.deleteAccount()
        }
        return true
    }

    func onBack() -> Bool {
        game.backToMenu()
        return true
    }

    func draw(_ canvas: Canvas) {
        layoutAccount(guestButtons())
        let theme = game.theme
        let accent = Palette.accent(theme)
        let accent2 = Palette.accent2(theme)
        let text = neon.textColor
        let dim = theme.textDim
        let profile = game.profile
        let online = game.onlineAvailable

        // Veil so the idle game scene behind never runs through the text.
        veil.color = theme.panel
        veil.alpha = ProfileScreen.VEIL
        canvas.drawRect(0, 0, w, h, veil)

        neon.glowText(canvas, "PROFILE", w / 2, h * 0.085, u * 8, text, glow: accent)

        canvas.save()
        let s = widgets.pressScale(avatarRect)
        canvas.scale(s, s, avatarRect.centerX(), avatarRect.centerY())
        avatars.draw(canvas, game.avatar, w / 2, avatarY, avatarR)
        canvas.restore()
        neon.text(canvas, "TAP TO CHANGE", w / 2, avatarY + avatarR + u * 4, u * 2.8, dim, alpha: 200)

        let nameY = nameRect.bottom - u * 4
        if game.nameBusy {
            neon.text(canvas, "Saving…", w / 2, nameY, u * 5, dim, alpha: 230)
        } else if let profile = profile {
            neon.glowText(canvas, profile.name, w / 2, nameY, neon.fit(profile.name, u * 7, w - u * 16), text, glow: accent)
            neon.text(canvas, "tap to edit", w / 2, nameY + u * 4, u * 2.8, dim, alpha: 200)
        } else if online {
            widgets.pill(canvas, choosePill, "CHOOSE A NAME", accent2, highlight: true)
        } else {
            neon.glowText(canvas, "Guest", w / 2, nameY, u * 7, text, glow: accent)
        }

        let codeY = h * 0.385
        if let profile = profile {
            neon.text(canvas, "FRIEND CODE", w / 2, codeY, u * 3, dim, alpha: 220)
            neon.glowText(canvas, profile.displayCode, w / 2, codeY + u * 6.5, u * 6, text, glow: accent2)
            widgets.pill(canvas, copyButton, "COPY", accent)
            widgets.pill(canvas, shareButton, "SHARE", accent)
        } else if online {
            neon.text(canvas, "Choose a name to get a friend code", w / 2, codeY + u * 4, u * 3.2, dim, alpha: 220)
        }

        let bestsY = h * 0.565
        neon.text(canvas, "STACK  \(game.save.best("stack"))", w * 0.3, bestsY, u * 4.4, text, alpha: 230)
        neon.text(canvas, "TOWER  \(game.save.best("tower"))", w * 0.7, bestsY, u * 4.4, text, alpha: 230)

        drawAccount(canvas, accent, accent2, text, dim, online)

        if online && game.account.uid != nil {
            let danger = theme.danger
            canvas.save()
            let ds = widgets.pressScale(deleteButton)
            canvas.scale(ds, ds, deleteButton.centerX(), deleteButton.centerY())
            neon.roundRect(canvas, deleteButton, deleteButton.height() / 2, danger, u * 0.3, alpha: 110)
            neon.text(canvas, "DELETE ACCOUNT", deleteButton.centerX(), deleteButton.centerY() + u * 1.1, u * 3.2,
                      danger, alpha: 190)
            canvas.restore()
        }

        widgets.pill(canvas, backButton, "BACK", accent)
        widgets.gems(canvas, game.save.gems)
    }

    private func drawAccount(_ canvas: Canvas, _ accent: Int, _ accent2: Int, _ text: Int, _ dim: Int, _ online: Bool) {
        let r = accountPanel
        neon.panel(canvas, r, u * 3, 150)
        neon.roundRect(canvas, r, u * 3, accent, u * 0.3, alpha: 80)
        let left = r.left + u * 5
        if !online {
            neon.text(canvas, "Offline", left, r.top + u * 6.5, u * 4.2, text, alpha: 235, align: .LEFT)
            neon.text(canvas, "Online features are not available", left, r.top + u * 11, u * 3, dim, alpha: 220,
                      align: .LEFT)
            return
        }
        let account = game.account
        if account.anonymous {
            neon.text(canvas, "Guest account", left, r.top + u * 6.5, u * 4.2, text, alpha: 235, align: .LEFT)
            neon.text(canvas, "Progress is only on this phone", left, r.top + u * 11, u * 3, dim, alpha: 220, align: .LEFT)
            // iOS: Sign in with Apple first, the same size as the Google button.
            drawAppleButton(canvas)
            widgets.pill(canvas, accountButton, "    SIGN IN WITH GOOGLE", accent2, highlight: true)
            googleMark(canvas, accountButton.left + u * 7, accountButton.centerY(), u * 2.6)
        } else {
            // iOS: the account may be Apple or Google, and the snapshot does not say which.
            neon.text(canvas, "Signed in", left, r.top + u * 6.5, u * 4.2, text, alpha: 235, align: .LEFT)
            neon.text(canvas, account.email ?? "", left, r.top + u * 11, u * 3, dim, alpha: 200, align: .LEFT)
            widgets.pill(canvas, accountButton, "SIGN OUT", accent)
        }
    }

    /**
     * iOS: a "Sign in with Apple" pill in Apple's own styles, black on light themes and white on
     * dark ones, with the apple glyph before the label. Presses scale it like the other pills.
     */
    private func drawAppleButton(_ canvas: Canvas) {
        let r = appleButton
        let light = game.theme.light
        let fill = light ? ProfileScreen.APPLE_BLACK : Color.WHITE
        let ink = light ? Color.WHITE : ProfileScreen.APPLE_BLACK
        canvas.save()
        let s = widgets.pressScale(r)
        canvas.scale(s, s, r.centerX(), r.centerY())
        let radius = r.height() / 2
        applePaint.color = fill
        canvas.drawRoundRect(r, radius, radius, applePaint)

        let glyphR = r.height() * 0.2
        let glyphW = glyphR * 1.65
        let gap = u * 1.6
        var size = u * 4.4
        let room = r.width() - u * 8 - glyphW - gap
        let measured = neon.measure(ProfileScreen.APPLE_LABEL, size)
        if measured > room && measured > 0 { size *= room / measured }
        let tw = neon.measure(ProfileScreen.APPLE_LABEL, size)
        let start = r.centerX() - (glyphW + gap + tw) / 2
        appleMark(canvas, start + glyphW / 2, r.centerY(), glyphR, ink)
        neon.text(canvas, ProfileScreen.APPLE_LABEL, start + glyphW + gap, r.centerY() + size * 0.36, size, ink,
                  align: .LEFT)
        canvas.restore()
    }

    /**
     * A simple drawn apple: two lobes with a bite on the right and a leaf on top, about 1.65 [r]
     * wide and 2.1 [r] tall around ([cx], [cy]). For strict branding compliance replace it with the
     * glyph from Apple's Sign in with Apple resources.
     */
    private func appleMark(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ r: Float, _ color: Int) {
        // The shape spans -1.12 r to 0.95 r vertically; shift it so it sits centred on cy.
        let x0 = cx + r * 0.025
        let y0 = cy + r * 0.085
        func px(_ v: Float) -> Float { x0 + v * r }
        func py(_ v: Float) -> Float { y0 + v * r }
        let p = applePath
        p.reset()
        // Body, clockwise from the notch at the top.
        p.moveTo(px(0), py(-0.55))
        p.cubicTo(px(0.25), py(-0.75), px(0.62), py(-0.68), px(0.74), py(-0.4))
        // The bite.
        p.quadTo(px(0.42), py(-0.12), px(0.8), py(0.22))
        p.cubicTo(px(0.7), py(0.6), px(0.45), py(0.95), px(0.25), py(0.9))
        p.quadTo(px(0), py(0.82), px(-0.25), py(0.9))
        p.cubicTo(px(-0.5), py(0.95), px(-0.85), py(0.5), px(-0.85), py(0))
        p.cubicTo(px(-0.85), py(-0.55), px(-0.35), py(-0.8), px(0), py(-0.55))
        p.close()
        // Leaf.
        p.moveTo(px(0.02), py(-0.68))
        p.cubicTo(px(0), py(-0.95), px(0.25), py(-1.1), px(0.4), py(-1.12))
        p.cubicTo(px(0.42), py(-0.85), px(0.2), py(-0.68), px(0.02), py(-0.68))
        p.close()
        applePaint.color = color
        canvas.drawPath(p, applePaint)
    }

    /**
     * A drawn approximation of Google's four-color "G". For strict branding compliance replace it
     * with the official asset from Google's sign-in branding guidelines.
     */
    private func googleMark(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ r: Float) {
        gPaint.strokeWidth = r * 0.42
        gArc.set(cx - r, cy - r, cx + r, cy + r)
        gPaint.color = ProfileScreen.G_RED
        canvas.drawArc(gArc, 200, 110, false, gPaint)
        gPaint.color = ProfileScreen.G_YELLOW
        canvas.drawArc(gArc, 150, 50, false, gPaint)
        gPaint.color = ProfileScreen.G_GREEN
        canvas.drawArc(gArc, 40, 110, false, gPaint)
        gPaint.color = ProfileScreen.G_BLUE
        canvas.drawArc(gArc, -20, 60, false, gPaint)
        canvas.drawLine(cx, cy, cx + r * 1.2, cy, gPaint)
    }

    private static let VEIL = 170
    private static let G_BLUE = 0xFF4285F4
    private static let G_RED = 0xFFEA4335
    private static let G_YELLOW = 0xFFFBBC05
    private static let G_GREEN = 0xFF34A853
    /** iOS: Sign in with Apple. */
    private static let APPLE_LABEL = "Sign in with Apple"
    private static let APPLE_BLACK = 0xFF000000
    /** iOS: height of the guest account panel with both sign-in buttons, in u. */
    private static let GUEST_PANEL_H: Float = 40
}
