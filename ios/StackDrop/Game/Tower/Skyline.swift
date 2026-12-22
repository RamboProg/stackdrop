import Foundation

/** Two pre-rendered layers of neon city silhouettes sitting on the horizon. */
final class Skyline {

    private var w = 0
    private var h = 0
    private var far: Bitmap? = nil
    private var near: Bitmap? = nil
    private var builtFor: Theme? = nil
    private let paint = Paint(Paint.FILTER_BITMAP_FLAG)

    init() {}

    func resize(_ width: Int, _ height: Int) {
        w = width
        h = height
        builtFor = nil
    }

    func draw(_ canvas: Canvas, _ theme: Theme, _ horizon: Float) {
        if w == 0 { return }
        if builtFor !== theme || far == nil || near == nil {
            // Rebuilt on every theme change; free the old pair now rather than waiting for the last reference to go.
            far?.recycle()
            near?.recycle()
            far = build(theme, (Float(h) * 0.2).toInt(), 11, 0.55)
            near = build(theme, (Float(h) * 0.28).toInt(), 23, 1)
            builtFor = theme
        }
        guard let f = far else { return }
        guard let n = near else { return }
        if horizon - Float(n.height) > Float(h) { return }
        canvas.drawBitmap(f, 0, horizon - Float(f.height) + 1, paint)
        canvas.drawBitmap(n, 0, horizon - Float(n.height) + Float(h) * 0.012, paint)
    }

    private func build(_ theme: Theme, _ height: Int, _ seed: Int, _ bright: Float) -> Bitmap {
        let bmp = Bitmap.createBitmap(w, height.coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        let c = Canvas(bmp)
        let rnd = KRandom(seed)
        let u = Float(w) / 100
        if theme.calm {
            drawCalm(c, theme, height, rnd, u, bright)
            return bmp
        }
        let body = Palette.hsv(theme.bgHue, theme.bgSat * 0.8, 0.05 + 0.06 * bright)
        let edge = Palette.accent(theme)
        let lit = Palette.accent2(theme)
        let fill = Paint(Paint.ANTI_ALIAS_FLAG)
        let stroke = Paint(Paint.ANTI_ALIAS_FLAG)
        stroke.style = Paint.Style.STROKE
        stroke.strokeWidth = u * 0.25

        let heightF = Float(height)
        var x = -rnd.nextFloat() * u * 3
        while x < Float(w) {
            let bw = u * (5 + rnd.nextFloat() * 9)
            let bh = heightF * (0.3 + rnd.nextFloat() * 0.62)
            let top = heightF - bh

            fill.color = body
            c.drawRect(x, top, x + bw, heightF, fill)

            stroke.color = edge
            stroke.alpha = (130 * bright).toInt()
            c.drawLine(x, top, x + bw, top, stroke)
            stroke.alpha = (50 * bright).toInt()
            c.drawLine(x, top, x, heightF, stroke)
            c.drawLine(x + bw, top, x + bw, heightF, stroke)

            fill.color = lit
            var wy = top + u * 1.6
            while wy < heightF - u * 1.5 {
                var wx = x + u * 1.1
                while wx < x + bw - u * 1.6 {
                    if rnd.nextFloat() < 0.3 {
                        fill.alpha = (Float(90 + rnd.nextInt(140)) * bright).toInt()
                        c.drawRect(wx, wy, wx + u * 0.75, wy + u, fill)
                    }
                    wx += u * 1.7
                }
                wy += u * 2.3
            }

            if rnd.nextFloat() < 0.3 && top > u * 4 {
                stroke.alpha = (140 * bright).toInt()
                c.drawLine(x + bw / 2, top, x + bw / 2, top - u * 3, stroke)
                fill.color = Skyline.BEACON
                fill.alpha = (255 * bright).toInt()
                c.drawCircle(x + bw / 2, top - u * 3, u * 0.45, fill)
            }

            x += bw + u * (0.2 + rnd.nextFloat() * 1.4)
        }
        return bmp
    }

    /** Flat silhouettes tinted between the sky and the ground, with a few warm windows on dark skies. */
    private func drawCalm(_ c: Canvas, _ theme: Theme, _ height: Int, _ rnd: KRandom, _ u: Float, _ bright: Float) {
        let body = ColorMath.mix(theme.skyBottom, theme.ground, 0.3 + 0.4 * bright)
        let fill = Paint(Paint.ANTI_ALIAS_FLAG)
        let heightF = Float(height)
        var x = -rnd.nextFloat() * u * 3
        while x < Float(w) {
            let bw = u * (5 + rnd.nextFloat() * 9)
            let bh = heightF * (0.3 + rnd.nextFloat() * 0.62)
            let top = heightF - bh
            fill.color = body
            c.drawRect(x, top, x + bw, heightF, fill)

            if !theme.light {
                fill.color = Skyline.CALM_WINDOW
                var wy = top + u * 1.6
                while wy < heightF - u * 1.5 {
                    var wx = x + u * 1.1
                    while wx < x + bw - u * 1.6 {
                        if rnd.nextFloat() < 0.18 {
                            fill.alpha = (Float(40 + rnd.nextInt(40)) * bright).toInt()
                            c.drawRect(wx, wy, wx + u * 0.75, wy + u, fill)
                        }
                        wx += u * 1.7
                    }
                    wy += u * 2.3
                }
            }
            x += bw + u * (0.2 + rnd.nextFloat() * 1.4)
        }
    }

    private static let BEACON = 0xFFFF4060
    private static let CALM_WINDOW = 0xFFFFE3A3
}
