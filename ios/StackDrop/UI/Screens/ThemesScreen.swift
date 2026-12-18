import Foundation

/** CALM | NEON tabs over a scrollable list; tapping a locked theme previews it live behind the list. Port of `ThemesScreen.kt`. */
final class ThemesScreen: Screen {

    private let game: Game
    private let neon: Neon
    private let widgets: Widgets

    let tapsOnUp = true

    private let backCentered = RectF()
    private let backLeft = RectF()
    private let freeGemsButton = RectF()
    private let tabRects = [RectF(), RectF()]
    private let row = RectF()
    private let swatch = RectF()
    private let fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private var hints: [String: String] = [:]

    private var family = Family.CALM
    private var scroll: Float = 0

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1
    private var rowH: Float = 0
    private var gap: Float = 0
    private var listTop: Float = 0
    private var listBottom: Float = 0

    init(_ game: Game, _ neon: Neon, _ widgets: Widgets) {
        self.game = game
        self.neon = neon
        self.widgets = widgets
        for t in Palette.themes {
            if let m = t.milestone { hints[t.id] = ThemeRules.milestoneHint(m) }
        }
    }

    func resize(_ w: Float, _ h: Float, _ u: Float) {
        self.w = w
        self.h = h
        self.u = u
        rowH = min(h * 0.082, u * 15)
        gap = u * 1.6
        listTop = h * 0.2
        listBottom = h * 0.84

        let tabTop = h * 0.135
        tabRects[0].set(u * 20, tabTop, u * 49, tabTop + u * 7.5)
        tabRects[1].set(u * 51, tabTop, u * 80, tabTop + u * 7.5)

        let bottom = h * 0.88
        backCentered.set(u * 30, bottom, u * 70, bottom + u * 11)
        backLeft.set(u * 8, bottom, u * 48, bottom + u * 11)
        freeGemsButton.set(u * 52, bottom, u * 92, bottom + u * 11)
        scroll = scroll.coerceIn(0, maxScroll())
    }

    /** BACK moves aside for the "▶ +25" rewarded pill whenever a free-gems ad is available. */
    private var backButton: RectF { game.canGetFreeGems ? backLeft : backCentered }

    func onEnter() {
        family = .CALM
        scroll = 0
    }

    func onDrag(_ dy: Float) {
        scroll = (scroll - dy).coerceIn(0, maxScroll())
    }

    func onTap(_ x: Float, _ y: Float) -> Bool {
        if game.canGetFreeGems && freeGemsButton.contains(x, y) {
            game.press(freeGemsButton)
            game.watchForFreeGems()
            return true
        }
        let back = backButton
        if back.contains(x, y) {
            game.press(back)
            game.closeThemes()
            return true
        }
        for i in tabRects.indices {
            if !tabRects[i].contains(x, y) { continue }
            let f: Family = i == 0 ? .CALM : .NEON
            if f != family {
                family = f
                scroll = 0
                game.press(tabRects[i])
                game.click()
            }
            return true
        }
        if y < listTop || y > listBottom || x < u * 7 || x > u * 93 { return true }
        let pos = y - listTop + scroll
        let index = (pos / (rowH + gap)).toInt()
        let list = Palette.of(family)
        if index >= 0 && index < list.count && pos - Float(index) * (rowH + gap) <= rowH { game.selectTheme(list[index]) }
        return true
    }

    func onBack() -> Bool {
        game.closeThemes()
        return true
    }

    func draw(_ canvas: Canvas) {
        let theme = game.theme
        // A light veil keeps rows readable while the previewed theme stays visible behind them.
        fill.color = theme.panel
        fill.alpha = ThemesScreen.VEIL
        canvas.drawRect(0, 0, w, h, fill)

        let accent = Palette.accent(theme)
        neon.glowText(canvas, "THEMES", w / 2, h * 0.11, u * 10, neon.textColor, glow: accent)
        widgets.gems(canvas, game.save.gems)
        widgets.tabs(canvas, tabRects, ThemesScreen.TAB_LABELS, family == .CALM ? 0 : 1, accent)

        let list = Palette.of(family)
        canvas.save()
        canvas.clipRect(0, listTop - u * 1.5, w, listBottom + u * 1.5)
        for i in list.indices {
            let top = listTop + Float(i) * (rowH + gap) - scroll
            if top + rowH < listTop - u || top > listBottom + u { continue }
            row.set(u * 7, top, u * 93, top + rowH)
            drawRow(canvas, list[i])
        }
        canvas.restore()

        widgets.pill(canvas, backButton, "BACK", accent)
        if game.canGetFreeGems { widgets.pill(canvas, freeGemsButton, "▶ +25", Palette.accent2(theme), highlight: true) }
    }

    private func drawRow(_ canvas: Canvas, _ t: Theme) {
        let current = game.theme
        let shown = t.id == current.id
        let previewing = shown && game.previewing
        let inUse = shown && !previewing
        let owned = game.save.isUnlocked(t.id)
        let freeToday = !owned && game.freeToday?.id == t.id
        let text = neon.textColor
        let radius = u * 3

        neon.panel(canvas, row, radius, 140)
        neon.roundRect(canvas, row, radius, t.accent, u * 0.35, alpha: shown ? 255 : 90, fillAlpha: shown ? 30 : 0)

        let size = row.height() * 0.28
        var sx = row.left + u * 3.5
        let sy = row.centerY() - size / 2
        for k in 0..<5 {
            swatch.set(sx, sy, sx + size, sy + size)
            neon.roundRect(canvas, swatch, u * 0.8, Palette.blockColor(t, k * 3), u * 0.25, alpha: 230, fillAlpha: 150)
            sx += size + u * 1
        }

        let nameX = sx + u * 2
        neon.glowText(canvas, t.name, nameX, row.centerY() + u * 0.2, u * 4.8, text, glow: t.accent, align: .LEFT)
        if previewing {
            widgets.chip(canvas, "PREVIEW", nameX, row.centerY() + u * 3.4, current.accent2)
        } else {
            neon.text(canvas, t.mood, nameX, row.centerY() + u * 4.4, u * 3, current.textDim, alpha: 230, align: .LEFT)
        }

        let right = row.right - u * 4
        if inUse {
            neon.text(canvas, "IN USE", right, row.centerY() + u * 1.4, u * 3.6, text, alpha: 200, align: .RIGHT)
        } else if owned {
            neon.text(canvas, "OWNED", right, row.centerY() + u * 1.4, u * 3.6, text, alpha: 170, align: .RIGHT)
        } else if freeToday {
            widgets.chip(canvas, "FREE TODAY", right, row.centerY(), current.accent2, alignRight: true)
        } else if t.premiumOnly {
            widgets.chip(canvas, "PREMIUM", right, row.centerY(), ThemesScreen.PREMIUM_GOLD, alignRight: true)
        } else {
            drawPrice(canvas, t, right)
        }
    }

    private func drawPrice(_ canvas: Canvas, _ t: Theme, _ right: Float) {
        let affordable = game.save.gems >= t.cost
        let hint = hints[t.id]
        let y = hint != nil ? row.centerY() - u * 0.6 : row.centerY() + u * 1.6
        let a = affordable ? 255 : 150
        neon.text(canvas, "\(t.cost)", right - u * 6, y, u * 4.4, affordable ? Neon.GOLD : neon.textColor, alpha: a,
                  align: .RIGHT)
        neon.gem(canvas, right - u * 2.5, y - u * 1.5, u * 2, alpha: a)
        if let hint = hint {
            neon.text(canvas, hint, right, row.centerY() + u * 4.2, u * 2.7, game.theme.textDim, alpha: 220, align: .RIGHT)
        }
    }

    private func maxScroll() -> Float {
        let n = Palette.of(family).count
        return max(0, Float(n) * (rowH + gap) - gap - (listBottom - listTop))
    }

    private static let VEIL = 120
    private static let PREMIUM_GOLD = 0xFFE9C46A
    private static let TAB_LABELS = ["CALM", "NEON"]
}
