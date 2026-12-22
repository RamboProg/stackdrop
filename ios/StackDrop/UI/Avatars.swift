import Foundation

/**
 * The 12 preset avatars, drawn procedurally: a small isometric stack or crane glyph on a soft circle
 * in calm palette colors. No images are downloaded and Google photos are never shown.
 */
final class Avatars {

    private let fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private let stroke: Paint = {
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.style = .STROKE
        p.strokeCap = .ROUND
        return p
    }()
    private let path = Path()

    init() {}

    func draw(_ canvas: Canvas, _ index: Int, _ cx: Float, _ cy: Float, _ r: Float, alpha: Int = 255) {
        // Math.floorMod: never negative, whatever the sign of [index].
        let i = ((index % Avatars.COUNT) + Avatars.COUNT) % Avatars.COUNT
        let bg = Avatars.COLORS[i]
        fill.color = bg
        fill.alpha = alpha
        canvas.drawCircle(cx, cy, r, fill)
        let ink = Palette.shade(bg, 0.42)
        let variant = i / 2
        if i % 2 == 0 {
            stack(canvas, cx, cy, r, ink, variant, alpha)
        } else {
            crane(canvas, cx, cy, r, ink, variant, alpha)
        }
    }

    /** One to three slabs; the last three variants nudge the top slab sideways. */
    private func stack(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ r: Float, _ ink: Int, _ variant: Int, _ alpha: Int) {
        let slabs = 1 + variant % 3
        let s = r * 0.42
        let h = r * 0.2
        let base = cy + r * 0.05 + Float(slabs - 1) * h * 0.5
        for k in 0..<slabs {
            let shift: Float = variant >= 3 && k == slabs - 1 ? s * 0.3 : 0
            box(canvas, cx + shift, base - Float(k) * h, s, h, ink, alpha)
        }
    }

    /** An isometric slab whose top face is centered on ([cx], [top]). */
    private func box(_ canvas: Canvas, _ cx: Float, _ top: Float, _ s: Float, _ h: Float, _ ink: Int, _ alpha: Int) {
        let half = s * 0.5
        face(canvas, cx - s, top, cx, top + half, cx, top + half + h, cx - s, top + h, ink, alpha)
        face(canvas, cx, top + half, cx + s, top, cx + s, top + h, cx, top + half + h, Palette.shade(ink, 0.8), alpha)
        face(canvas, cx - s, top, cx, top - half, cx + s, top, cx, top + half, Palette.lighten(ink, 0.3), alpha)
    }

    private func face(
        _ canvas: Canvas,
        _ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ x2: Float, _ y2: Float, _ x3: Float, _ y3: Float,
        _ color: Int, _ alpha: Int
    ) {
        path.reset()
        path.moveTo(x0, y0)
        path.lineTo(x1, y1)
        path.lineTo(x2, y2)
        path.lineTo(x3, y3)
        path.close()
        fill.color = color
        fill.alpha = alpha
        canvas.drawPath(path, fill)
    }

    /** Mast, jib and a hanging module; variants flip the jib and vary the load size. */
    private func crane(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ r: Float, _ ink: Int, _ variant: Int, _ alpha: Int) {
        let dir: Float = variant % 2 == 0 ? 1 : -1
        let load = r * (0.16 + 0.05 * Float(variant % 3))
        stroke.color = ink
        stroke.alpha = alpha
        stroke.strokeWidth = r * 0.09
        let mastX = cx - dir * r * 0.32
        canvas.drawLine(mastX, cy + r * 0.55, mastX, cy - r * 0.5, stroke)
        canvas.drawLine(mastX - dir * r * 0.15, cy - r * 0.45, mastX + dir * r * 0.8, cy - r * 0.45, stroke)
        let hookX = mastX + dir * r * 0.55
        stroke.strokeWidth = r * 0.05
        canvas.drawLine(hookX, cy - r * 0.45, hookX, cy - r * 0.05, stroke)
        fill.color = Palette.lighten(ink, 0.2)
        fill.alpha = alpha
        canvas.drawRect(hookX - load, cy - r * 0.05, hookX + load, cy - r * 0.05 + load * 1.3, fill)
    }

    static let COUNT = 12

    /**
     * Same hash as the backend (codes.ts), so guests keep their avatar after choosing a name.
     * Kotlin's `Char.code` is a UTF-16 code unit, so the sum runs over `utf16`.
     */
    static func defaultFor(_ uid: String?) -> Int {
        guard let uid = uid, !uid.isEmpty else { return 0 }
        return uid.utf16.reduce(0) { $0 + Int($1) } % COUNT
    }

    private static let COLORS: [Int] = [
        0xFFF2C9A6, 0xFF9FE3C9, 0xFF8FD3C8, 0xFFB9A8F0, 0xFFE7A9B5, 0xFFE3A765,
        0xFFA9B8CC, 0xFFC9D8D2, 0xFFE8A0A8, 0xFF8FB3A0, 0xFFF0C987, 0xFFD98C9C,
    ]
}
