import Foundation

/**
 * The GrabStacks studio splash that opens the game (Claude Design "GrabStacks Splash", concept D):
 * blocks drop into a G and a claw sets its last piece, the studio name settles underneath, then the
 * studio slides out left while the Stack Drop logo and title slide in. It is drawn over the menu and
 * fades into it. Times are seconds from launch; positions are in the design's 1080×1920 stage,
 * scaled to fit the screen, and the logo art uses the 108-unit icon grid.
 */
final class StudioSplash {

    private(set) var active = true

    private var t: Float = 0

    private let font: Typeface
    private let fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private let text: Paint
    private let metrics = Paint.FontMetrics()
    private let path = Path()

    // Results of landing(); fields rather than a returned object so drawing allocates nothing.
    private var landY: Float = 0
    private var landSquash: Float = 1

    /** Android took the AssetManager to load the font; on iOS the font comes from the app bundle. */
    init() {
        font = StudioSplash.loadFont()
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.typeface = font
        text = p
    }

    func update(_ dt: Float) {
        if !active { return }
        t += dt
        if t >= StudioSplash.END + StudioSplash.FADE { active = false }
    }

    /** A tap or Back jumps to the finished title, which then fades into the menu. */
    func skip() {
        if t < StudioSplash.END { t = StudioSplash.END }
    }

    /** Ends at once, for Reduce motion. */
    func finish() {
        active = false
    }

    func render(_ canvas: Canvas, _ width: Float, _ height: Float) {
        if !active || width <= 0 { return }
        let end = StudioSplash.END
        let alpha: Float = t > end ? 1 - (t - end) / StudioSplash.FADE : 1
        let saved: Int
        if alpha < 1 {
            saved = canvas.saveLayerAlpha(0, 0, width, height, (255 * alpha.coerceIn(0, 1)).toInt())
        } else {
            saved = canvas.save()
        }
        canvas.drawColor(StudioSplash.NAVY)
        let stageW = StudioSplash.STAGE_W
        let stageH = StudioSplash.STAGE_H
        let s: Float = min(width / stageW, height / stageH)
        canvas.translate((width - stageW * s) / 2, (height - stageH * s) / 2)
        canvas.scale(s, s)
        drawStudio(canvas)
        drawTitle(canvas)
        canvas.restoreToCount(saved)
    }

    // ── Studio: the G mark and the GRABSTACKS STUDIO wordmark ──────────────────────────────────

    private func drawStudio(_ canvas: Canvas) {
        let handoff = StudioSplash.HANDOFF
        canvas.save()
        canvas.translate(drop(0, -StudioSplash.STAGE_W * 1.1, handoff, handoff + 0.4), 0)

        canvas.save()
        let breathe = enter(0.97, 1.02, StudioSplash.BUILD, handoff)
        canvas.scale(breathe, breathe, 540, 920)
        canvas.translate(-160, 80)
        let grid: Float = Float(1400) / Float(108)
        canvas.scale(grid, grid)
        canvas.translate(54, 52)
        canvas.scale(0.78, 0.78)
        canvas.translate(-55.25, -55.25)
        drawG(canvas)
        canvas.restore()

        drawWordmark(canvas)
        canvas.restore()
    }

    private func drawG(_ canvas: Canvas) {
        let build = StudioSplash.BUILD
        var clawY: Float = 0
        var clawOpen: Float = 0
        for i in 0..<StudioSplash.G_PIECES {
            if i == StudioSplash.TAB {
                // The claw lowers the last piece into the G's notch and lets go.
                let down = enter(-120, -8, build + 0.2, build + 0.56)
                let release: Float = build + 0.58
                clawOpen = enter(0, 1, release, release + 0.1)
                let up = enter(0, -130, release + 0.12, release + 0.5)
                let held = t < release
                landing(release, 0.1, 8)
                drawGBlock(canvas, i, held ? down : landY, held ? 1 : landSquash)
                let hang: Float = held ? down : -8 + up
                clawY = hang + StudioSplash.GY + StudioSplash.G_Y[i] - 2
            } else {
                landing(build + Float(StudioSplash.G_DROP[i]) * 0.1, 0.24, 110)
                drawGBlock(canvas, i, landY, landSquash)
            }
        }
        let p = StudioSplash.TAB
        let half: Float = StudioSplash.G_W[p] / 2
        drawClaw(canvas, StudioSplash.GX + StudioSplash.G_X[p] + half, half + 1.5, clawY, clawOpen, 12)
    }

    /** A flat block of the G with a thin iso-style shade under and to the right of it. */
    private func drawGBlock(_ canvas: Canvas, _ i: Int, _ dy: Float, _ squash: Float) {
        let x: Float = StudioSplash.GX + StudioSplash.G_X[i]
        let y: Float = StudioSplash.GY + StudioSplash.G_Y[i]
        let w: Float = StudioSplash.G_W[i]
        let h: Float = StudioSplash.G_H[i]
        let d: Float = 2.5
        let c = StudioSplash.G_COLOR[i]
        canvas.save()
        canvas.translate(0, dy)
        canvas.scale(1, squash, x, y + h)
        quad(canvas, StudioSplash.SLAB_LEFT[c], x, y + h, x + d, y + h + d, x + w + d, y + h + d, x + w, y + h)
        quad(canvas, StudioSplash.SLAB_RIGHT[c], x + w, y, x + w + d, y + d, x + w + d, y + h + d, x + w, y + h)
        fill.color = StudioSplash.SLAB_TOP[c]
        canvas.drawRect(x, y, x + w, y + h, fill)
        canvas.restore()
    }

    /** Cable, hub, crossbar and two prongs; [y] is the crossbar's top, [open] 0..1. */
    private func drawClaw(_ canvas: Canvas, _ cx: Float, _ half: Float, _ y: Float, _ open: Float, _ len: Float) {
        let angle: Float = 8 + open * 26
        fill.color = StudioSplash.DIM
        canvas.save()
        canvas.translate(0, y)
        canvas.drawRect(cx - 0.6, -300, cx + 0.6, 0, fill)
        canvas.drawRoundRect(cx - 4, -3, cx + 4, 0.4, 1, 1, fill)
        canvas.drawRoundRect(cx - half - 1, 0, cx + half + 1, 2, 1, 1, fill)
        canvas.save()
        canvas.rotate(angle, cx - half, 1)
        canvas.drawRoundRect(cx - half - 0.9, 0, cx - half + 0.9, len, 0.9, 0.9, fill)
        canvas.restore()
        canvas.save()
        canvas.rotate(-angle, cx + half, 1)
        canvas.drawRoundRect(cx + half - 0.9, 0, cx + half + 0.9, len, 0.9, 0.9, fill)
        canvas.restore()
        canvas.restore()
    }

    private func drawWordmark(_ canvas: Canvas) {
        let start: Float = StudioSplash.WORDMARK - 0.15
        let nameAlpha = enter(0, 1, start, start + 0.3)
        let rise = enter(30, 0, start, start + 0.35)
        let track = enter(0.3, 0.08, start, start + 0.5)
        let studioAlpha = enter(0, 1, start + 0.15, start + 0.45)
        let cx: Float = StudioSplash.STAGE_W / 2

        // "Grab" in cream and "Stacks" in pink, centred together as one word.
        text.textAlign = .LEFT
        text.textSize = 120
        text.letterSpacing = track * 0.5
        let baselineY = baseline(1210 + rise, 120)
        let grab = text.measureText(StudioSplash.GRAB)
        let left: Float = cx - (grab + text.measureText(StudioSplash.STACKS)) / 2
        text.color = withAlpha(StudioSplash.CREAM, nameAlpha)
        canvas.drawText(StudioSplash.GRAB, left, baselineY, text)
        text.color = withAlpha(StudioSplash.SLAB_TOP[StudioSplash.PINK], nameAlpha)
        canvas.drawText(StudioSplash.STACKS, left + grab, baselineY, text)

        text.textAlign = .CENTER
        text.textSize = 34
        text.letterSpacing = 0.5
        text.color = withAlpha(StudioSplash.MUTED, studioAlpha)
        canvas.drawText(StudioSplash.STUDIO, cx, baseline(1352 + rise, 34), text)
    }

    // ── Hand-off: the Stack Drop logo and title ────────────────────────────────────────────────

    private func drawTitle(_ canvas: Canvas) {
        let handoff = StudioSplash.HANDOFF
        if t < handoff { return }
        drawGameLogo(canvas)

        let u = StudioSplash.U
        let stageW = StudioSplash.STAGE_W
        let titleBase = StudioSplash.TITLE_BASE
        let size: Float = u * 14
        text.textAlign = .CENTER
        text.textSize = size
        text.letterSpacing = 0.02
        text.color = StudioSplash.CREAM
        text.setShadowLayer(size * 0.1, 0, size * 0.02, StudioSplash.TITLE_GLOW)
        let slide = enter(stageW * 1.1, 0, handoff + 0.08, handoff + 0.48)
        canvas.drawText(StudioSplash.TITLE, stageW / 2 + slide, baseline(titleBase - size * 0.74, size), text)
        text.clearShadowLayer()

        text.textSize = u * 3.6
        text.letterSpacing = 0.3
        text.color = withAlpha(StudioSplash.MUTED, enter(0, 1, handoff + 0.5, handoff + 0.8))
        canvas.drawText(StudioSplash.TAGLINE, stageW / 2, baseline(titleBase + u * 5, u * 3.6), text)
    }

    /** The app logo: a staggered tower whose top slab lands and chips off its overhang. */
    private func drawGameLogo(_ canvas: Canvas) {
        let handoff = StudioSplash.HANDOFF
        let slide = enter(StudioSplash.STAGE_W * 1.1, 0, handoff, handoff + 0.4)
        landing(handoff + 0.4, 0.18, 30)
        let topY = landY
        let cut: Float = handoff + 0.58
        let chipX = enter(-9, 0, cut, cut + 0.35)
        let chipY: Float = enter(3.5, 0, cut, cut + 0.35) + topY
        let chipTurn = enter(0, 24, cut, cut + 0.35)
        let settle = pop(0.96, 1, cut, cut + 0.3)

        canvas.save()
        canvas.translate(slide, 0)
        canvas.scale(settle, settle, 540, 716)
        canvas.translate(160, 260)
        let grid: Float = Float(760) / Float(108)
        canvas.scale(grid, grid)
        for i in StudioSplash.TOWER_X.indices {
            isoSlab(canvas, StudioSplash.TOWER_COLOR[i], StudioSplash.TOWER_X[i], StudioSplash.TOWER_Y[i], 17, 0, 0, 0)
        }
        isoSlab(canvas, StudioSplash.PINK, 53, 34, 17, 0, topY, 0)
        isoSlab(canvas, StudioSplash.PINK, 80, 36, 5, chipX, chipY, chipTurn)
        canvas.restore()
    }

    private func isoSlab(_ canvas: Canvas, _ c: Int, _ cx: Float, _ y0: Float, _ hw: Float, _ x: Float, _ y: Float, _ turn: Float) {
        let hh: Float = hw * 0.575
        let th: Float = 5
        let top = StudioSplash.SLAB_TOP[c]
        let right = StudioSplash.SLAB_RIGHT[c]
        let left = StudioSplash.SLAB_LEFT[c]
        canvas.save()
        canvas.translate(x, y)
        canvas.rotate(turn, cx, y0 + hh)
        quad(canvas, top, cx, y0, cx + hw, y0 + hh, cx, y0 + 2 * hh, cx - hw, y0 + hh)
        quad(canvas, right, cx + hw, y0 + hh, cx, y0 + 2 * hh, cx, y0 + 2 * hh + th, cx + hw, y0 + hh + th)
        quad(canvas, left, cx - hw, y0 + hh, cx, y0 + 2 * hh, cx, y0 + 2 * hh + th, cx - hw, y0 + hh + th)
        canvas.restore()
    }

    // ── Helpers ────────────────────────────────────────────────────────────────────────────────

    private func quad(
        _ canvas: Canvas, _ color: Int,
        _ x1: Float, _ y1: Float, _ x2: Float, _ y2: Float, _ x3: Float, _ y3: Float, _ x4: Float, _ y4: Float
    ) {
        path.reset()
        path.moveTo(x1, y1)
        path.lineTo(x2, y2)
        path.lineTo(x3, y3)
        path.lineTo(x4, y4)
        path.close()
        fill.color = color
        canvas.drawPath(path, fill)
    }

    /** Baseline of a single line of [size] text whose line box (line-height 1) starts at [top]. */
    private func baseline(_ top: Float, _ size: Float) -> Float {
        text.textSize = size
        text.getFontMetrics(metrics)
        let lineHeight: Float = metrics.descent - metrics.ascent
        return top + (size - lineHeight) / 2 - metrics.ascent
    }

    /** Falls [height] units with ease-in, then squashes and springs back. Sets landY and landSquash. */
    private func landing(_ start: Float, _ duration: Float, _ height: Float) {
        landY = drop(-height, 0, start, start + duration)
        landSquash = t < start + duration ? 1 : pop(0.82, 1, start + duration, start + duration + 0.16)
    }

    private func progress(_ start: Float, _ end: Float) -> Float { ((t - start) / (end - start)).coerceIn(0, 1) }

    /** easeOutCubic. */
    private func enter(_ from: Float, _ to: Float, _ start: Float, _ end: Float) -> Float {
        let p: Float = progress(start, end) - 1
        return from + (to - from) * (p * p * p + 1)
    }

    /** easeInQuad. */
    private func drop(_ from: Float, _ to: Float, _ start: Float, _ end: Float) -> Float {
        let p: Float = progress(start, end)
        return from + (to - from) * p * p
    }

    /** easeOutBack. */
    private func pop(_ from: Float, _ to: Float, _ start: Float, _ end: Float) -> Float {
        let p: Float = progress(start, end) - 1
        let cubic: Float = StudioSplash.BACK_C3 * p.pow(3)
        let square: Float = StudioSplash.BACK_C1 * p.pow(2)
        return from + (to - from) * (1 + cubic + square)
    }

    private func withAlpha(_ color: Int, _ alpha: Float) -> Int {
        ((255 * alpha.coerceIn(0, 1)).toInt() << 24) | (color & 0xFFFFFF)
    }

    /**
     * The bundled Fredoka variable font at weight 500 (Android `setFontVariationSettings("'wght' 500")`).
     * A missing or unreadable font file must not stop the game from starting.
     */
    private static func loadFont() -> Typeface {
        if let face = Typeface.createFromAsset(FONT_FILE, weight: 500) { return face }
        Log.w("StudioSplash", "Using the default font: \(FONT_FILE) could not be loaded")
        return Typeface.DEFAULT_BOLD
    }

    private static let STAGE_W: Float = 1080
    private static let STAGE_H: Float = 1920
    private static let U: Float = STAGE_W / 100

    // Scene starts from the design's OM_SCENES (Build 0.75s, Wordmark 0.75s, Handoff 1.1s).
    private static let BUILD: Float = 0
    private static let WORDMARK: Float = 0.75
    private static let HANDOFF: Float = 1.5
    private static let END: Float = 2.6
    private static let FADE: Float = 0.4

    private static let BACK_C1: Float = 1.70158
    private static let BACK_C3: Float = BACK_C1 + 1

    /** Bundled at Resources/Fonts/Fredoka.ttf (Android kept it at assets/fonts/Fredoka.ttf). */
    private static let FONT_FILE = "Fredoka.ttf"
    private static let GRAB = "Grab"
    private static let STACKS = "Stacks"
    private static let STUDIO = "STUDIO"
    private static let TITLE = "Stack Drop"
    private static let TAGLINE = "ARCADE TOWERS"
    private static let TITLE_BASE: Float = 1150

    private static let NAVY = 0xFF1E2140
    private static let DIM = 0xFFB8B4CC
    private static let CREAM = 0xFFF6EFE8
    private static let MUTED = 0xFFC9BFC8
    private static let TITLE_GLOW = 0x38F7A0CF

    // Slab colours from the launcher icon: cyan (bottom), violet (middle), pink (top).
    private static let CYAN = 0
    private static let VIOLET = 1
    private static let PINK = 2
    private static let SLAB_TOP = [0xFF7FD3F5, 0xFFA99BF7, 0xFFF7A0CF]
    private static let SLAB_RIGHT = [0xFF4FA8CC, 0xFF7C6CD6, 0xFFD46BA6]
    private static let SLAB_LEFT = [0xFF3B7F9C, 0xFF5E51A3, 0xFFA1507E]

    // The G: top bar, left column, bottom bar, right stub, and the tab the claw places.
    private static let GX: Float = 30
    private static let GY: Float = 26
    private static let G_PIECES = 5
    private static let TAB = 4
    private static let G_X: [Float] = [0, 0, 0, 34, 22]
    private static let G_Y: [Float] = [0, 14, 42, 28, 28]
    private static let G_W: [Float] = [48, 14, 48, 14, 12]
    private static let G_H: [Float] = [14, 28, 14, 14, 9]
    private static let G_COLOR = [PINK, VIOLET, CYAN, VIOLET, PINK]
    /** Landing order: bottom bar first, then the column, the stub and the top bar. */
    private static let G_DROP = [3, 1, 0, 2, 0]

    // The game logo's tower, bottom slab first.
    private static let TOWER_X: [Float] = [52, 55, 52, 55]
    private static let TOWER_Y: [Float] = [62, 57, 52, 47]
    private static let TOWER_COLOR = [CYAN, VIOLET, CYAN, VIOLET]
}
