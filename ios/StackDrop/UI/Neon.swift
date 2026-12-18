import Foundation

/**
 * Glow drawing primitives shared by the HUD and both game modes. With a calm theme ([glow] < 0.5)
 * strokes become one soft pass plus a crisp line, and panels become frosted glass.
 */
final class Neon {

    var u: Float = 1

    private(set) var glow: Float = 1

    /** Main text color of the active theme. */
    private(set) var textColor: Int = Color.WHITE

    private var panelColor: Int = Color.BLACK
    private var frosted = false
    private var soft: Bool { glow < Neon.SOFT_BELOW }

    private let textPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private let stroke: Paint = {
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.style = .STROKE
        p.strokeCap = .ROUND
        p.strokeJoin = .ROUND
        return p
    }()
    private let fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private let shape = Path()

    init(_ font: Typeface) {
        textPaint.typeface = font
    }

    func applyTheme(_ t: Theme) {
        glow = t.glow
        textColor = t.text
        panelColor = t.panel
        frosted = t.calm
    }

    func line(_ canvas: Canvas, _ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ color: Int, _ width: Float, alpha: Int = 255) {
        for p in 0..<passes() {
            pass(p, color, width, alpha)
            canvas.drawLine(x0, y0, x1, y1, stroke)
        }
    }

    func path(_ canvas: Canvas, _ path: Path, _ color: Int, _ width: Float, alpha: Int = 255) {
        for p in 0..<passes() {
            pass(p, color, width, alpha)
            canvas.drawPath(path, stroke)
        }
    }

    func roundRect(
        _ canvas: Canvas, _ r: RectF, _ radius: Float, _ color: Int, _ width: Float,
        alpha: Int = 255, fillAlpha: Int = 0
    ) {
        let rr = cornerRadius(r, radius)
        if fillAlpha > 0 {
            fill.color = color
            fill.alpha = fillAlpha
            canvas.drawRoundRect(r, rr, rr, fill)
        }
        for p in 0..<passes() {
            pass(p, color, width, alpha)
            canvas.drawRoundRect(r, rr, rr, stroke)
        }
    }

    func dot(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ r: Float, _ color: Int, alpha: Int = 255) {
        if soft {
            fill.color = color
            fill.alpha = (Float(alpha) * 0.15).toInt()
            canvas.drawCircle(cx, cy, r * 1.8, fill)
            fill.alpha = alpha
            canvas.drawCircle(cx, cy, r, fill)
            return
        }
        fill.color = color
        fill.alpha = alpha / 5
        canvas.drawCircle(cx, cy, r * 2.4, fill)
        fill.alpha = alpha / 2
        canvas.drawCircle(cx, cy, r * 1.5, fill)
        fill.color = Palette.lighten(color, 0.6)
        fill.alpha = alpha
        canvas.drawCircle(cx, cy, r, fill)
    }

    /** Backing so text stays readable over busy scenes: dark glass for neon, frosted glass for calm. */
    func panel(_ canvas: Canvas, _ r: RectF, _ radius: Float, _ alpha: Int) {
        if !frosted {
            fill.color = Color.BLACK
            fill.alpha = alpha
            canvas.drawRoundRect(r, radius, radius, fill)
            return
        }
        let rr = cornerRadius(r, radius)
        fill.color = panelColor
        fill.alpha = min(alpha, Neon.FROST_ALPHA)
        canvas.drawRoundRect(r, rr, rr, fill)
        setStroke(textColor, max(1, u * 0.1), min(Neon.FROST_BORDER, Neon.FROST_BORDER * Float(alpha) / Float(Neon.FROST_ALPHA)))
        canvas.drawRoundRect(r, rr, rr, stroke)
    }

    func gem(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ r: Float, alpha: Int = 255) {
        shape.reset()
        shape.moveTo(cx, cy - r)
        shape.lineTo(cx + r * 0.85, cy - r * 0.2)
        shape.lineTo(cx, cy + r)
        shape.lineTo(cx - r * 0.85, cy - r * 0.2)
        shape.close()
        fill.color = Neon.GEM
        fill.alpha = (Float(alpha) * 0.35).toInt()
        canvas.drawPath(shape, fill)
        path(canvas, shape, Neon.GEM, r * 0.16, alpha: alpha)
    }

    func heart(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ r: Float, _ color: Int, _ filled: Bool, alpha: Int = 255) {
        shape.reset()
        shape.moveTo(cx, cy + r * 0.9)
        shape.cubicTo(cx - r * 1.6, cy - r * 0.2, cx - r * 0.6, cy - r * 1.3, cx, cy - r * 0.45)
        shape.cubicTo(cx + r * 0.6, cy - r * 1.3, cx + r * 1.6, cy - r * 0.2, cx, cy + r * 0.9)
        shape.close()
        if filled {
            fill.color = color
            fill.alpha = (Float(alpha) * 0.55).toInt()
            canvas.drawPath(shape, fill)
        }
        path(canvas, shape, color, r * 0.16, alpha: filled ? alpha : alpha / 2)
    }

    /**
     * Kotlin's `glow: Int = color` default can't refer to another parameter in Swift, so [glow] is
     * optional here and nil means [color]. Call sites still write `glow: accent`.
     */
    func glowText(
        _ canvas: Canvas, _ s: String, _ x: Float, _ y: Float, _ size: Float, _ color: Int,
        glow: Int? = nil, alpha: Int = 255, align: Paint.Align = .CENTER
    ) {
        let glowColor = glow ?? color
        let a = alpha.coerceIn(0, 255)
        let ga = (Float(a) * self.glow).toInt().coerceIn(0, 255)
        textPaint.textSize = size
        textPaint.textAlign = align
        textPaint.color = glowColor
        textPaint.alpha = a
        textPaint.setShadowLayer(size * 0.3 * self.glow, 0, 0, Palette.withAlpha(glowColor, ga))
        canvas.drawText(s, x, y, textPaint)
        textPaint.color = color
        textPaint.alpha = a
        textPaint.setShadowLayer(size * 0.08 * self.glow, 0, 0, Palette.withAlpha(glowColor, ga))
        canvas.drawText(s, x, y, textPaint)
        textPaint.clearShadowLayer()
    }

    func text(
        _ canvas: Canvas, _ s: String, _ x: Float, _ y: Float, _ size: Float, _ color: Int,
        alpha: Int = 255, align: Paint.Align = .CENTER
    ) {
        textPaint.textSize = size
        textPaint.textAlign = align
        textPaint.color = color
        textPaint.alpha = alpha.coerceIn(0, 255)
        canvas.drawText(s, x, y, textPaint)
    }

    /** Title text with a cyan/magenta split that occasionally glitches wider; calm themes get a soft glow instead. */
    func chroma(_ canvas: Canvas, _ s: String, _ x: Float, _ y: Float, _ size: Float, _ time: Float, _ glow: Int) {
        if soft {
            glowText(canvas, s, x, y, size, textColor, glow: glow)
            return
        }
        let spike = sin(time * 1.9) * sin(time * 3.7 + 1) > 0.8
        let off: Float = spike ? u * 1.4 : u * 0.35
        let jy: Float = spike ? u * 0.3 : 0
        text(canvas, s, x - off, y - jy, size, Neon.CYAN, alpha: 150)
        text(canvas, s, x + off, y + jy, size, Neon.MAGENTA, alpha: 150)
        glowText(canvas, s, x, y, size, textColor, glow: glow)
    }

    func measure(_ s: String, _ size: Float) -> Float {
        textPaint.textSize = size
        return textPaint.measureText(s)
    }

    /** [size], shrunk just enough for [s] to fit in [maxWidth]; names can be 16 wide capitals. */
    func fit(_ s: String, _ size: Float, _ maxWidth: Float) -> Float {
        let width = measure(s, size)
        return width <= maxWidth || width <= 0 ? size : size * maxWidth / width
    }

    private func passes() -> Int { soft ? 2 : Neon.PASSES }

    private func cornerRadius(_ r: RectF, _ radius: Float) -> Float {
        frosted ? min(radius * Neon.FROST_RADIUS, min(r.width(), r.height()) / 2) : radius
    }

    private func pass(_ p: Int, _ color: Int, _ width: Float, _ alpha: Int) {
        if soft {
            if p == 0 {
                setStroke(color, width * 2, Float(alpha) * 0.4 * glow)
            } else {
                setStroke(color, width, Float(alpha))
            }
            return
        }
        switch p {
        case 0: setStroke(color, width * 4.5, Float(alpha) * 0.07)
        case 1: setStroke(color, width * 2.2, Float(alpha) * 0.22)
        case 2: setStroke(color, width, Float(alpha))
        default: setStroke(Palette.lighten(color, 0.65), width * 0.4, Float(alpha))
        }
    }

    private func setStroke(_ color: Int, _ width: Float, _ alpha: Float) {
        stroke.color = color
        stroke.strokeWidth = width
        stroke.alpha = alpha.toInt().coerceIn(0, 255)
    }

    static let GEM = 0xFF4FE3FF
    static let GOLD = 0xFFFFD54F
    static let RED = 0xFFFF3D6E
    static let AMBER = 0xFFFFB347
    private static let CYAN = 0xFF00F0FF
    private static let MAGENTA = 0xFFFF2BD6
    private static let PASSES = 4
    private static let SOFT_BELOW: Float = 0.5
    private static let FROST_ALPHA = 170
    private static let FROST_BORDER: Float = 60
    private static let FROST_RADIUS: Float = 1.3
}
