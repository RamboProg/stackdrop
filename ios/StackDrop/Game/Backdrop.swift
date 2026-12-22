import Foundation

/**
 * Scenery shared by both modes. Neon themes get the synthwave sky, stars, striped sun, scrolling grid
 * and CRT overlay; calm themes get a soft landscape with slow ambient motion.
 */
final class Backdrop {

    /** Freezes ambient motion and halves it, for the Reduce motion setting. */
    var reduceMotion = false

    private let calm = CalmScenery()
    private let ambient = AmbientLayer()

    private var w: Float = 0
    private var h: Float = 0

    private let skyPaint = Paint()
    private let floorPaint = Paint()
    private let paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private let line: Paint = {
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.style = .STROKE
        p.strokeCap = .ROUND
        return p
    }()
    private let bitmapPaint = Paint(Paint.FILTER_BITMAP_FLAG)
    private let scanPaint = Paint()
    private let vignettePaint = Paint()

    private var skyTheme: Theme?
    private var skyDrift = Float.nan
    private var sun: Bitmap?
    private var sunTheme: Theme?
    private var sunRadius: Float = 0

    private var starX = [Float](repeating: 0, count: Backdrop.STARS)
    private var starY = [Float](repeating: 0, count: Backdrop.STARS)
    private var starSize = [Float](repeating: 0, count: Backdrop.STARS)
    private var starPhase = [Float](repeating: 0, count: Backdrop.STARS)

    init() {}

    func resize(_ width: Int, _ height: Int) {
        w = Float(width)
        h = Float(height)
        sunRadius = w * 0.27

        let rnd = KRandom(7)
        for i in 0..<Backdrop.STARS {
            starX[i] = rnd.nextFloat() * w
            starY[i] = rnd.nextFloat()
            starSize[i] = w * (0.0015 + rnd.nextFloat() * 0.003)
            starPhase[i] = rnd.nextFloat() * 6.28
        }

        let scan = Bitmap.createBitmap(1, Backdrop.SCAN_PERIOD, Bitmap.Config.ARGB_8888)
        scan.setPixel(0, Backdrop.SCAN_PERIOD - 1, Color.argb(40, 0, 0, 0))
        scanPaint.shader = BitmapShader(scan, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT)

        vignettePaint.shader = RadialGradient(
            w / 2, h * 0.45, hypot(w, h) * 0.62,
            [Color.TRANSPARENT, Color.TRANSPARENT, Color.argb(175, 0, 0, 0)],
            [0, 0.55, 1],
            Shader.TileMode.CLAMP
        )

        skyTheme = nil
        sunTheme = nil
        calm.resize(width, height)
        ambient.resize(width, height)
    }

    /** [horizon] is the screen y of the grid horizon; it slides down as the camera climbs. */
    func draw(_ canvas: Canvas, _ theme: Theme, _ drift: Float, _ horizon: Float, _ time: Float) {
        if w == 0 { return }
        let t: Float = reduceMotion ? 0 : time
        if theme.scenery != .SYNTH_GRID {
            let rise = calm.riseFor(horizon)
            calm.drawSky(canvas, theme, rise, t)
            ambient.drawBack(canvas, theme, rise, t, reduceMotion)
            calm.drawLayers(canvas, theme, rise)
            ambient.drawFront(canvas, theme, rise, t, reduceMotion)
            return
        }
        if skyTheme !== theme || skyDrift.isNaN || abs(skyDrift - drift) > 0.5 {
            skyPaint.shader = LinearGradient(
                0, 0, 0, h,
                Palette.bgTop(theme, drift), Palette.bgBottom(theme, drift),
                Shader.TileMode.CLAMP
            )
            floorPaint.color = Palette.hsv(theme.bgHue + drift, theme.bgSat, 0.035)
            skyTheme = theme
            skyDrift = drift
        }
        canvas.drawRect(0, 0, w, h, skyPaint)
        drawStars(canvas, horizon, t)
        drawSun(canvas, theme, horizon)
        if horizon < h { drawGrid(canvas, theme, horizon, t) }
    }

    func drawOverlay(_ canvas: Canvas, _ theme: Theme) {
        if w == 0 { return }
        if theme.scanlines { canvas.drawRect(0, 0, w, h, scanPaint) }
        vignettePaint.alpha = (255 * theme.vignette).toInt().coerceIn(0, 255)
        canvas.drawRect(0, 0, w, h, vignettePaint)
    }

    private func drawStars(_ canvas: Canvas, _ horizon: Float, _ time: Float) {
        let band = h * 1.4
        let shift = (horizon - h * 0.72) * 0.15
        paint.color = Color.WHITE
        for i in 0..<Backdrop.STARS {
            let y = ((starY[i] * band + shift) % band + band) % band - h * 0.2
            if y > horizon - h * 0.02 { continue }
            let twinkle = 0.55 + 0.45 * sin(time * 1.7 + starPhase[i])
            paint.alpha = (200 * twinkle).toInt()
            canvas.drawCircle(starX[i], y, starSize[i], paint)
        }
    }

    private func drawSun(_ canvas: Canvas, _ theme: Theme, _ horizon: Float) {
        let cy = horizon - sunRadius * 0.42
        let bmp = sunBitmap(theme)
        if cy - Float(bmp.height) / 2 > h { return }
        canvas.save()
        canvas.clipRect(0, 0, w, horizon)
        canvas.drawBitmap(bmp, w / 2 - Float(bmp.width) / 2, cy - Float(bmp.height) / 2, bitmapPaint)
        canvas.restore()
    }

    private func sunBitmap(_ theme: Theme) -> Bitmap {
        if let cached = sun, sunTheme === theme { return cached }

        let r = sunRadius
        let size = (r * 3.2).toInt().coerceAtLeast(2)
        let c = Float(size) / 2
        let bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        let cv = Canvas(bmp)
        let a1 = Palette.accent(theme)
        let a2 = Palette.accent2(theme)
        let p = Paint(Paint.ANTI_ALIAS_FLAG)

        p.shader = RadialGradient(
            c, c, c,
            [Palette.withAlpha(a1, 110), Palette.withAlpha(a1, 35), Color.TRANSPARENT],
            [0.3, 0.6, 1],
            Shader.TileMode.CLAMP
        )
        cv.drawCircle(c, c, c, p)
        p.shader = LinearGradient(0, c - r, 0, c + r, a2, a1, Shader.TileMode.CLAMP)
        cv.drawCircle(c, c, r, p)

        p.shader = nil
        p.xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
        cv.save()
        let clip = Path()
        clip.addCircle(c, c, r, Path.Direction.CW)
        cv.clipPath(clip)
        for k in 0..<7 {
            let y = c + r * (0.05 + Float(k) * 0.14)
            let thickness = r * (0.015 + Float(k) * 0.016)
            cv.drawRect(c - r, y, c + r, y + thickness, p)
        }
        cv.restore()

        sun?.recycle()
        sun = bmp
        sunTheme = theme
        return bmp
    }

    private func drawGrid(_ canvas: Canvas, _ theme: Theme, _ horizon: Float, _ time: Float) {
        let accent = Palette.accent(theme)
        canvas.drawRect(0, horizon, w, h, floorPaint)

        let depth = h - horizon
        let spread = depth / (h * 0.28)
        let cx = w / 2
        line.color = accent
        line.strokeWidth = w * 0.003
        line.alpha = 70
        for i in -12...12 {
            let top = cx + Float(i) * w * 0.018
            canvas.drawLine(top, horizon, top + Float(i) * w * 0.11 * spread, h, line)
        }

        let phase = (time * 0.45) % 1
        for k in 0..<10 {
            let t = (Float(k) + phase) / 10
            let y = horizon + depth * t * t
            let a = 30 + 170 * t
            let width = w * 0.0035 * (0.5 + t)
            line.strokeWidth = width * 3
            line.alpha = (a * 0.25).toInt()
            canvas.drawLine(0, y, w, y, line)
            line.strokeWidth = width
            line.alpha = a.toInt()
            canvas.drawLine(0, y, w, y, line)
        }

        line.strokeWidth = w * 0.012
        line.alpha = 70
        canvas.drawLine(0, horizon, w, horizon, line)
        line.color = Palette.lighten(accent, 0.6)
        line.strokeWidth = w * 0.003
        line.alpha = 230
        canvas.drawLine(0, horizon, w, horizon, line)
    }

    private static let STARS = 90
    private static let SCAN_PERIOD = 5
}
