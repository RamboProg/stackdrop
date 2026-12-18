import Foundation

/**
 * Port of `SettingsScreen.kt`. iOS addition: a "Restore purchases" row right after Premium, shown
 * only while premium is not active (App Store review requires a restore control).
 */
final class SettingsScreen: Screen {

    private enum Row: CaseIterable {
        case PREMIUM
        /** iOS only: asks the App Store to restore premium. */
        case RESTORE_PURCHASES
        case SOUND
        case VIBRATION
        case REDUCE_MOTION
        case PRIVACY_OPTIONS
        case PRIVACY_POLICY
        case DATA_DELETION
        case VERSION

        var label: String {
            switch self {
            case .PREMIUM: return "Premium"
            case .RESTORE_PURCHASES: return "Restore purchases"
            case .SOUND: return "Sound"
            case .VIBRATION: return "Vibration"
            case .REDUCE_MOTION: return "Reduce motion"
            case .PRIVACY_OPTIONS: return "Privacy options"
            case .PRIVACY_POLICY: return "Privacy policy"
            case .DATA_DELETION: return "Delete my data"
            case .VERSION: return "Version"
            }
        }
    }

    private let game: Game
    private let neon: Neon
    private let widgets: Widgets

    private let allRows = Row.allCases
    private let withoutOptions = Row.allCases.filter { $0 != .PRIVACY_OPTIONS }

    /**
     * Privacy options appear only where the consent rules require them. iOS: Restore purchases
     * appears only while premium is not active.
     */
    private var rows: [Row] {
        let base = game.privacyOptionsRequired ? allRows : withoutOptions
        return game.premium ? base.filter { $0 != .RESTORE_PURCHASES } : base
    }
    private let rects: [RectF] = Row.allCases.map { _ in RectF() }
    private let backButton = RectF()
    private let segment = RectF()
    private let veil = Paint()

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
        let gap = u * 2
        let top = h * 0.2
        let row = h * 0.88
        // Rows shrink on short screens (tablets, split screen) so the last one never reaches BACK.
        let fit = (row - gap * 2 - top - gap * Float(rects.count - 1)) / Float(rects.count)
        let rowH = min(h * 0.07, u * 12.5, fit)
        var y = top
        for r in rects {
            r.set(u * 7, y, u * 93, y + rowH)
            y += rowH + gap
        }
        backButton.set(u * 30, row, u * 70, row + u * 11)
    }

    func onTap(_ x: Float, _ y: Float) -> Bool {
        if backButton.contains(x, y) {
            game.press(backButton)
            game.backToMenu()
            return true
        }
        let visible = rows
        let i = rects.firstIndex { $0.contains(x, y) } ?? -1
        if i < 0 || i >= visible.count { return true }
        let row = visible[i]
        if row == .VERSION { return true }
        if row == .VIBRATION { widgets.press(rects[i]) } else { game.press(rects[i]) }
        switch row {
        case .PREMIUM: game.buyPremium()
        case .RESTORE_PURCHASES: game.restorePurchases()
        case .SOUND: tapSound(rects[i], x)
        case .VIBRATION: game.toggleVibration()
        case .REDUCE_MOTION: game.toggleReduceMotion()
        case .PRIVACY_OPTIONS: game.showPrivacyOptions()
        case .PRIVACY_POLICY: game.bridge.openUrl(Links.PRIVACY_POLICY)
        case .DATA_DELETION: game.bridge.openUrl(Links.ACCOUNT_DELETION)
        case .VERSION: break
        }
        return true
    }

    func onBack() -> Bool {
        game.backToMenu()
        return true
    }

    func draw(_ canvas: Canvas) {
        let accent = Palette.accent(game.theme)
        veil.color = game.theme.panel
        veil.alpha = SettingsScreen.VEIL
        canvas.drawRect(0, 0, w, h, veil)
        neon.glowText(canvas, "SETTINGS", w / 2, h * 0.11, u * 10, neon.textColor, glow: accent)

        let radius = u * 3
        for (i, row) in rows.enumerated() {
            let r = rects[i]
            canvas.save()
            let s = widgets.pressScale(r)
            canvas.scale(s, s, r.centerX(), r.centerY())
            neon.panel(canvas, r, radius, 150)
            neon.roundRect(canvas, r, radius, accent, u * 0.3, alpha: 90)

            let baseline = r.centerY() + u * 1.6
            if row == .PREMIUM {
                // What premium includes, under its name.
                neon.text(canvas, row.label, r.left + u * 5, r.centerY() - u * 0.2, u * 4.6, neon.textColor, alpha: 235,
                          align: .LEFT)
                neon.text(canvas, SettingsScreen.PREMIUM_PERKS, r.left + u * 5, r.centerY() + u * 3.6, u * 2.8,
                          game.theme.textDim, alpha: 230, align: .LEFT)
            } else {
                neon.text(canvas, row.label, r.left + u * 5, baseline, u * 4.6, neon.textColor, alpha: 235, align: .LEFT)
            }
            let value: String
            switch row {
            case .PREMIUM: value = game.premium ? "ACTIVE" : (game.premiumPrice ?? "GET")
            case .RESTORE_PURCHASES: value = SettingsScreen.RESTORE
            case .SOUND: value = ""
            case .VIBRATION: value = onOff(game.save.vibrationOn)
            case .REDUCE_MOTION: value = onOff(game.reduceMotion)
            case .PRIVACY_OPTIONS, .PRIVACY_POLICY, .DATA_DELETION: value = "OPEN"
            case .VERSION: value = SettingsScreen.VERSION_NAME
            }
            let on = value == SettingsScreen.ON || value == "OPEN" || value == SettingsScreen.RESTORE || row == .PREMIUM
            if row == .SOUND {
                drawVolume(canvas, r, accent)
            } else if row == .VERSION {
                neon.text(canvas, value, r.right - u * 5, baseline, u * 4, neon.textColor, alpha: 170, align: .RIGHT)
            } else {
                neon.glowText(canvas, value, r.right - u * 5, baseline, u * 4, on ? accent : neon.textColor, glow: accent,
                              alpha: on ? 255 : 150, align: .RIGHT)
            }
            canvas.restore()
        }

        widgets.pill(canvas, backButton, "BACK", accent)
    }

    private func onOff(_ v: Bool) -> String { v ? SettingsScreen.ON : SettingsScreen.OFF }

    /** Tapping a bar picks that step; tapping the quietest one again, or the label, mutes. */
    private func tapSound(_ r: RectF, _ x: Float) {
        let left = volumeLeft(r)
        if x < left - u * 2 {
            game.toggleSound()
            return
        }
        let step = ((x - left) / (SettingsScreen.SEGMENT_W + SettingsScreen.SEGMENT_GAP) / u).toInt()
            .coerceIn(0, SoundManager.MAX_LEVEL - 1) + 1
        let level = game.save.soundLevel
        game.setSoundLevel(step == 1 && level == 1 ? 0 : step)
    }

    /** Rising bars, one per volume step, filled up to the current step; OFF beside them when muted. */
    private func drawVolume(_ canvas: Canvas, _ r: RectF, _ accent: Int) {
        let level = game.save.soundLevel
        let left = volumeLeft(r)
        let tallest = r.height() * 0.46
        let bottom = r.centerY() + tallest / 2
        for i in 0..<SoundManager.MAX_LEVEL {
            let x = left + Float(i) * (SettingsScreen.SEGMENT_W + SettingsScreen.SEGMENT_GAP) * u
            let h = tallest * (0.4 + 0.6 * Float(i) / Float(SoundManager.MAX_LEVEL - 1))
            segment.set(x, bottom - h, x + SettingsScreen.SEGMENT_W * u, bottom)
            if i < level {
                neon.roundRect(canvas, segment, u * 0.8, accent, u * 0.3, alpha: 255, fillAlpha: 230)
            } else {
                neon.roundRect(canvas, segment, u * 0.8, game.theme.textDim, u * 0.3, alpha: 130)
            }
        }
        if level == 0 {
            neon.text(canvas, SettingsScreen.OFF, left - u * 3, r.centerY() + u * 1.6, u * 4, neon.textColor, alpha: 150,
                      align: .RIGHT)
        }
    }

    private func volumeLeft(_ r: RectF) -> Float {
        let n = SoundManager.MAX_LEVEL
        return r.right - u * 5 - (Float(n) * SettingsScreen.SEGMENT_W + Float(n - 1) * SettingsScreen.SEGMENT_GAP) * u
    }

    private static let VEIL = 170
    private static let PREMIUM_PERKS = "No ads · 2× gems · Gilded theme"
    private static let ON = "ON"
    private static let OFF = "OFF"
    /** iOS: the value shown on the Restore purchases row. */
    private static let RESTORE = "RESTORE"
    /** Volume bar sizes, in u. */
    private static let SEGMENT_W: Float = 4.2
    private static let SEGMENT_GAP: Float = 1.6

    /**
     * Android's `BuildConfig.VERSION_NAME`: the bundle's marketing version (MARKETING_VERSION in the
     * xcconfig). Read here because the Phase 0 `BuildConfig` has no VERSION_NAME.
     */
    private static let VERSION_NAME =
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? ""
}
