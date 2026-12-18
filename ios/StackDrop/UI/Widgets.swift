import Foundation

/** Canvas widgets shared by every screen, plus the single press animation they all use. */
final class Widgets {

    private let neon: Neon

    private let icon = Path()
    private let box = RectF()
    private let bannerRect = RectF()

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1

    private var pressed: RectF?
    private var pressTime: Float = 0

    /** Height of a camera cutout (notch or Dynamic Island) at the top of the screen, in px; corner controls sit below it. */
    var topInset: Float = 0

    /** The y of the top row of controls (gem counter, gear), kept clear of a cutout. */
    func topRowY() -> Float { max(h * 0.06, topInset + u * 4.5) }

    /** The smallest comfortable touch target, 48 points. */
    private let minTouch: Float = 48 * DisplayMetrics.density

    init(_ neon: Neon) {
        self.neon = neon
    }

    func resize(_ w: Float, _ h: Float, _ u: Float) {
        self.w = w
        self.h = h
        self.u = u
    }

    /**
     * Hit test for a small control with free space around it: [r] counts as at least a 48pt square
     * around its centre. Neighbouring controls must not be closer than that, or the first one tested wins.
     */
    func hit(_ r: RectF, _ x: Float, _ y: Float) -> Bool {
        let halfW = max(r.width(), minTouch) / 2
        let halfH = max(r.height(), minTouch) / 2
        return abs(x - r.centerX()) <= halfW && abs(y - r.centerY()) <= halfH
    }

    /** True when ([x], [y]) is on, or within [margin] of, any of [rects]: a near miss, not a tap on the background. */
    func near(_ x: Float, _ y: Float, _ margin: Float, _ rects: RectF...) -> Bool {
        rects.contains { r in
            x >= r.left - margin && x <= r.right + margin && y >= r.top - margin && y <= r.bottom + margin
        }
    }

    func press(_ r: RectF) {
        pressed = r
        pressTime = Widgets.PRESS_TIME
    }

    func update(_ dt: Float) {
        pressTime = max(0, pressTime - dt)
    }

    func pressScale(_ r: RectF) -> Float {
        if pressed !== r || pressTime <= 0 { return 1 }
        let t = pressTime / Widgets.PRESS_TIME
        return 1 - 0.08 * sin(t * Float(PI))
    }

    func pill(
        _ canvas: Canvas, _ r: RectF, _ title: String, _ color: Int,
        highlight: Bool = false, dim: Bool = false, breathe: Float = 1, slashed: Bool = false
    ) {
        canvas.save()
        let s = pressScale(r) * breathe
        canvas.scale(s, s, r.centerX(), r.centerY())
        let radius = r.height() / 2
        neon.panel(canvas, r, radius, 160)

        var size = u * 4.4
        let room = r.width() - u * 4
        let tw = neon.measure(title, size)
        if tw > room { size *= room / tw }
        let baseline = r.centerY() + size * 0.36

        if highlight {
            neon.roundRect(canvas, r, radius, color, u * 0.45, alpha: 255, fillAlpha: 210)
            neon.text(canvas, title, r.centerX(), baseline, size, Widgets.DARK)
        } else {
            neon.roundRect(canvas, r, radius, color, u * 0.4, alpha: dim ? 110 : 230)
            neon.glowText(canvas, title, r.centerX(), baseline, size, neon.textColor, glow: color, alpha: dim ? 150 : 255)
        }
        if slashed {
            let half = neon.measure(title, size) / 2 + u
            neon.line(canvas, r.centerX() - half, r.centerY() + size * 0.1, r.centerX() + half, r.centerY() - size * 0.25,
                      color, u * 0.25, alpha: 170)
        }
        canvas.restore()
    }

    func stackIcon(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ s: Float, _ color: Int) {
        for k in 0..<3 {
            let y = cy + s * 0.5 - Float(k) * s * 0.42
            let dx: Float = k == 2 ? s * 0.25 : 0
            icon.reset()
            icon.moveTo(cx - s + dx, y)
            icon.lineTo(cx + dx, y - s * 0.5)
            icon.lineTo(cx + s + dx, y)
            icon.lineTo(cx + dx, y + s * 0.5)
            icon.close()
            neon.path(canvas, icon, color, u * 0.35, alpha: 230)
        }
    }

    func craneIcon(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ s: Float, _ color: Int) {
        let beam = cy - s * 0.95
        neon.line(canvas, cx - s * 1.3, beam, cx + s * 1.3, beam, color, u * 0.35, alpha: 230)
        neon.line(canvas, cx + s * 0.15, beam, cx + s * 0.35, cy - s * 0.15, color, u * 0.25, alpha: 200)
        box.set(cx - s * 0.2, cy - s * 0.15, cx + s * 0.9, cy + s * 0.45)
        neon.roundRect(canvas, box, u * 0.5, color, u * 0.3, alpha: 230, fillAlpha: 50)
        box.set(cx - s * 0.75, cy + s * 0.5, cx + s * 0.35, cy + s * 1.1)
        neon.roundRect(canvas, box, u * 0.5, color, u * 0.3, alpha: 160)
    }

    /** Gem counter in the top-right corner, moved left by [inset] to make room for other buttons. */
    private let gemText = NumberText()

    func gems(_ canvas: Canvas, _ count: Int, inset: Float = 0) {
        let y = topRowY()
        neon.gem(canvas, w - u * 7 - inset, y - u * 1.6, u * 2.6)
        neon.glowText(canvas, gemText.of(count), w - u * 11.5 - inset, y, u * 5, neon.textColor, glow: Neon.GEM,
                      align: .RIGHT)
    }

    /** Settings gear centered in [r]. */
    func gear(_ canvas: Canvas, _ r: RectF, _ color: Int) {
        canvas.save()
        let s = pressScale(r)
        canvas.scale(s, s, r.centerX(), r.centerY())
        let cx = r.centerX()
        let cy = r.centerY()
        let outer = r.width() * 0.36
        let inner = r.width() * 0.24
        box.set(cx - inner, cy - inner, cx + inner, cy + inner)
        neon.roundRect(canvas, box, inner, color, u * 0.4, alpha: 230)
        box.set(cx - inner * 0.35, cy - inner * 0.35, cx + inner * 0.35, cy + inner * 0.35)
        neon.roundRect(canvas, box, inner, color, u * 0.3, alpha: 200)
        for k in 0..<8 {
            let a = Float(k) * Float(PI / 4)
            let ca = cos(a)
            let sa = sin(a)
            neon.line(canvas, cx + ca * inner, cy + sa * inner, cx + ca * outer, cy + sa * outer, color, u * 0.55, alpha: 230)
        }
        canvas.restore()
    }

    /** Small capsule label; [x] is its left edge, or its right edge when [alignRight]. */
    func chip(_ canvas: Canvas, _ label: String, _ x: Float, _ cy: Float, _ color: Int, alignRight: Bool = false) {
        let size = u * 2.6
        let tw = neon.measure(label, size)
        let left = alignRight ? x - tw - u * 3.6 : x
        box.set(left, cy - u * 2.3, left + tw + u * 3.6, cy + u * 2.3)
        neon.roundRect(canvas, box, box.height() / 2, color, u * 0.25, alpha: 220, fillAlpha: 200)
        neon.text(canvas, label, box.centerX(), cy + size * 0.36, size, Widgets.DARK)
    }

    /** A soft loading arc turning about once a second. */
    func spinner(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ r: Float, _ color: Int, _ time: Float) {
        box.set(cx - r, cy - r, cx + r, cy + r)
        icon.reset()
        icon.addArc(box, (time * 360) % 360, 270)
        neon.path(canvas, icon, color, u * 0.5, alpha: 200)
    }

    /** Segmented tabs; the selected one is filled. */
    func tabs(_ canvas: Canvas, _ rects: [RectF], _ labels: [String], _ selected: Int, _ color: Int) {
        for i in rects.indices {
            pill(canvas, rects[i], labels[i], color, highlight: i == selected, dim: i != selected)
        }
    }

    /** Centered message capsule; [fade] runs from 0 (gone) to 1 (fully shown). */
    func banner(_ canvas: Canvas, _ message: String, _ fade: Float, _ accent: Int) {
        let a = min(1, fade)
        var size = u * 4.6
        var tw = neon.measure(message, size)
        let room = w - u * 16
        if tw > room {
            size *= room / tw
            tw = room
        }
        let cy = h * 0.53
        bannerRect.set(w / 2 - tw / 2 - u * 6, cy - u * 6, w / 2 + tw / 2 + u * 6, cy + u * 6)
        neon.panel(canvas, bannerRect, u * 6, (200 * a).toInt())
        neon.roundRect(canvas, bannerRect, u * 6, accent, u * 0.35, alpha: (230 * a).toInt())
        neon.glowText(canvas, message, w / 2, cy + size * 0.36, size, neon.textColor, glow: accent, alpha: (255 * a).toInt())
    }

    /** How close (in layout units) a tap must land to a control to count as a near miss. */
    static let NEAR_MISS: Float = 3
    private static let PRESS_TIME: Float = 0.18
    private static let DARK = 0xFF14121F
}
