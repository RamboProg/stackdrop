import Foundation

/**
 * Calm landscapes: a soft three-stop sky and three silhouette layers pre-rendered on resize or theme
 * change, drawn with parallax against the camera rise.
 */
final class CalmScenery {

    private var w = 0
    private var h = 0
    private var builtFor: Theme? = nil

    private var layers = [Bitmap?](repeating: nil, count: CalmScenery.LAYERS)
    private let layerFill: [Paint] = (0..<CalmScenery.LAYERS).map { _ in Paint() }
    private var sun: Bitmap? = nil

    private let skyPaint = Paint()
    private let bitmapPaint = Paint(Paint.FILTER_BITMAP_FLAG)
    private let rayPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private let linePaint: Paint = {
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.style = .STROKE
        return p
    }()
    private let ray = Path()

    init() {}

    func resize(_ width: Int, _ height: Int) {
        w = width
        h = height
        builtFor = nil
    }

    /** How far the camera has climbed, in px, recovered from the horizon line the modes pass in. */
    func riseFor(_ horizon: Float) -> Float {
        (horizon - Float(h) * CalmScenery.BASE_HORIZON) / CalmScenery.HORIZON_RATE
    }

    /** Sky, plus the sun disc or light rays some sceneries have. */
    func drawSky(_ canvas: Canvas, _ theme: Theme, _ rise: Float, _ time: Float) {
        if w == 0 { return }
        if builtFor !== theme { build(theme) }
        let fw = Float(w)
        let fh = Float(h)
        canvas.drawRect(0, 0, fw, fh, skyPaint)
        switch theme.scenery {
        case .HILLS:
            if let it = sun {
                let left: Float = fw * 0.62 - Float(it.width) / 2
                let top: Float = fh * 0.6 + rise * 0.04 - Float(it.height) / 2
                canvas.drawBitmap(it, left, top, bitmapPaint)
            }
        case .LAGOON:
            drawRays(canvas, fw, fh, time)
        default:
            break
        }
    }

    func drawLayers(_ canvas: Canvas, _ theme: Theme, _ rise: Float) {
        if w == 0 { return }
        if builtFor !== theme { build(theme) }
        let fw = Float(w)
        let fh = Float(h)
        if theme.scenery == .SLATE {
            let y: Float = fh * CalmScenery.LAYER_BOTTOM[1] + rise * CalmScenery.PARALLAX[1]
            if y < fh {
                canvas.drawRect(0, y, fw, fh, layerFill[CalmScenery.LAYERS - 1])
                canvas.drawLine(0, y, fw, y, linePaint)
            }
            return
        }
        for i in 0..<CalmScenery.LAYERS {
            guard let bmp = layers[i] else { continue }
            let bottom: Float = fh * CalmScenery.LAYER_BOTTOM[i] + rise * CalmScenery.PARALLAX[i]
            let bh = Float(bmp.height)
            if bottom - bh > fh { continue }
            canvas.drawBitmap(bmp, 0, bottom - bh, bitmapPaint)
            // Solid fill under each layer so a faster near layer never uncovers the sky.
            if bottom < fh { canvas.drawRect(0, bottom - 1, fw, fh, layerFill[i]) }
        }
    }

    private func drawRays(_ canvas: Canvas, _ fw: Float, _ fh: Float, _ time: Float) {
        let sway: Float = sin(time * CalmScenery.TAU * CalmScenery.RAY_HZ) * 4
        for k in CalmScenery.RAY_X.indices {
            canvas.save()
            canvas.translate(fw * CalmScenery.RAY_X[k], -fh * 0.05)
            let degrees: Float = CalmScenery.RAY_ANGLE[k] + sway * (0.6 + 0.2 * Float(k))
            canvas.rotate(degrees)
            canvas.drawPath(ray, rayPaint)
            canvas.restore()
        }
    }

    private func build(_ theme: Theme) {
        builtFor = theme
        let fw = Float(w)
        let fh = Float(h)
        skyPaint.shader = LinearGradient(
            0, 0, 0, fh,
            [theme.skyTop, theme.skyMid, theme.skyBottom], [0, 0.5, 1],
            Shader.TileMode.CLAMP
        )

        for i in 0..<CalmScenery.LAYERS {
            layers[i]?.recycle()
            layers[i] = nil
            layerFill[i].color = ColorMath.mix(theme.skyBottom, theme.ground, CalmScenery.LAYER_DEPTH[i])
        }
        sun?.recycle()
        sun = nil

        switch theme.scenery {
        case .HILLS:
            sun = buildSun(theme, fw)
        case .LAGOON:
            buildRay(theme, fw, fh)
        case .SLATE:
            linePaint.color = ColorMath.withAlpha(theme.textDim, 60)
            linePaint.strokeWidth = max(1, fw * 0.0015)
            return
        default:
            break
        }
        for i in 0..<CalmScenery.LAYERS { layers[i] = buildLayer(theme, i, fw, fh) }
    }

    private func buildLayer(_ theme: Theme, _ i: Int, _ fw: Float, _ fh: Float) -> Bitmap {
        let bh = (fh * CalmScenery.LAYER_HEIGHT[i]).toInt().coerceAtLeast(1)
        let bmp = Bitmap.createBitmap(w, bh, Bitmap.Config.ARGB_8888)
        let c = Canvas(bmp)
        let rnd = KRandom(CalmScenery.SEED + i * 13 + sceneryOrdinal(theme.scenery) * 31)
        let color = layerFill[i].color
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = color
        let hh = Float(bh)
        let fi = Float(i)
        switch theme.scenery {
        case .HILLS:
            c.drawPath(ridge(fw, hh, 0.45 + 0.1 * fi, 0.22, 1.2 + 0.5 * fi, rnd), p)
        case .FOREST_MIST:
            c.drawPath(ridge(fw, hh, 0.8, 0.06, 1.5, rnd), p)
            pines(c, fw, hh, i, rnd, p)
        case .LAGOON:
            c.drawPath(ridge(fw, hh, 0.62 + 0.06 * fi, 0.14, 2 + fi, rnd), p)
            if i > 0 { kelp(c, fw, hh, rnd, color) }
        case .AURORA_PEAKS:
            peaks(c, fw, hh, i, rnd, p, ColorMath.mix(color, theme.text, 0.4 - 0.1 * fi))
        case .PETALS_GARDEN:
            c.drawPath(ridge(fw, hh, 0.78, 0.08, 1.3, rnd), p)
            canopies(c, fw, hh, i, rnd, p)
        case .DUNES:
            if i == 0 { haze(c, fw, hh, theme) }
            c.drawPath(ridge(fw, hh, 0.5 + 0.08 * fi, 0.2, 0.9 + 0.4 * fi, rnd), p)
        case .SYNTH_GRID, .SLATE:
            break
        }
        return bmp
    }

    /** Smooth hill line from two sine waves, filled down to the bottom edge. */
    private func ridge(_ width: Float, _ hh: Float, _ base: Float, _ amp: Float, _ waves: Float, _ rnd: KRandom) -> Path {
        let tau = CalmScenery.TAU
        let p1 = rnd.nextFloat() * tau
        let p2 = rnd.nextFloat() * tau
        let path = Path()
        path.moveTo(0, hh)
        var px: Float = 0
        var py: Float = 0
        let samples = CalmScenery.SAMPLES
        for i in 0...samples {
            let t: Float = Float(i) / Float(samples)
            let x: Float = width * t
            let s1: Float = sin(t * waves * tau + p1)
            let s2: Float = sin(t * waves * 2.3 * tau + p2)
            let y: Float = hh * (base - amp * (0.65 * s1 + 0.35 * s2))
            if i == 0 { path.lineTo(x, y) } else { path.quadTo(px, py, (px + x) / 2, (py + y) / 2) }
            px = x
            py = y
        }
        path.lineTo(px, py)
        path.lineTo(width, hh)
        path.close()
        return path
    }

    private func pines(_ c: Canvas, _ width: Float, _ hh: Float, _ layer: Int, _ rnd: KRandom, _ p: Paint) {
        let path = Path()
        let bottom: Float = hh * 0.86
        let fl = Float(layer)
        var x: Float = -rnd.nextFloat() * width * 0.04
        while x < width + width * 0.04 {
            let tall: Float = hh * (0.4 + rnd.nextFloat() * 0.4) * (0.7 + 0.15 * fl)
            let ph: Float = min(hh * 0.95, tall)
            let pw: Float = ph * 0.38
            path.reset()
            for k in 0..<3 {
                let fk = Float(k)
                let apex: Float = bottom - ph + ph * 0.25 * fk
                let base: Float = apex + ph * 0.45
                let half: Float = pw * (0.3 + 0.18 * fk)
                path.moveTo(x, apex)
                path.lineTo(x + half, base)
                path.lineTo(x - half, base)
                path.close()
            }
            c.drawPath(path, p)
            c.drawRect(x - pw * 0.05, bottom - ph * 0.1, x + pw * 0.05, hh, p)
            x += pw * (0.6 + rnd.nextFloat() * 0.9)
        }
    }

    private func kelp(_ c: Canvas, _ width: Float, _ hh: Float, _ rnd: KRandom, _ color: Int) {
        let stroke = Paint(Paint.ANTI_ALIAS_FLAG)
        stroke.style = .STROKE
        stroke.strokeCap = .ROUND
        stroke.strokeWidth = width * 0.006
        stroke.color = color
        let path = Path()
        for _ in 0..<10 {
            let x: Float = rnd.nextFloat() * width
            let top: Float = hh * (0.2 + rnd.nextFloat() * 0.35)
            let bend: Float = width * (rnd.nextFloat() - 0.5) * 0.05
            path.reset()
            path.moveTo(x, hh)
            path.quadTo(x + bend, (hh + top) / 2, x - bend * 0.5, top)
            c.drawPath(path, stroke)
        }
    }

    private func peaks(_ c: Canvas, _ width: Float, _ hh: Float, _ layer: Int, _ rnd: KRandom, _ p: Paint, _ snowColor: Int) {
        let n = 5 + layer * 2
        let count = n * 2 + 1
        let fl = Float(layer)
        var xs = [Float](repeating: 0, count: count)
        var ys = [Float](repeating: 0, count: count)
        let step: Float = width * 1.1 / Float(count - 1)
        for i in 0..<count {
            xs[i] = -width * 0.05 + Float(i) * step + (rnd.nextFloat() - 0.5) * step * 0.5
            if i % 2 == 1 {
                ys[i] = hh * (0.12 + rnd.nextFloat() * 0.3 + 0.08 * fl)
            } else {
                ys[i] = hh * (0.55 + rnd.nextFloat() * 0.2)
            }
        }
        let path = Path()
        path.moveTo(xs[0], hh)
        for i in 0..<count { path.lineTo(xs[i], ys[i]) }
        path.lineTo(xs[count - 1], hh)
        path.close()
        c.drawPath(path, p)

        let snow = Paint(Paint.ANTI_ALIAS_FLAG)
        snow.color = snowColor
        for i in stride(from: 1, to: count - 1, by: 2) {
            let f: Float = 0.28
            let lx: Float = xs[i] + (xs[i - 1] - xs[i]) * f
            let ly: Float = ys[i] + (ys[i - 1] - ys[i]) * f
            let rx: Float = xs[i] + (xs[i + 1] - xs[i]) * f
            let ry: Float = ys[i] + (ys[i + 1] - ys[i]) * f
            path.reset()
            path.moveTo(xs[i], ys[i])
            path.lineTo(rx, ry)
            path.lineTo(xs[i] + (rx - xs[i]) * 0.3, min(ly, ry) * 0.9 + ys[i] * 0.1)
            path.lineTo(xs[i] - (xs[i] - lx) * 0.2, max(ly, ry) * 0.85 + ys[i] * 0.15)
            path.lineTo(lx, ly)
            path.close()
            c.drawPath(path, snow)
        }
    }

    private func canopies(_ c: Canvas, _ width: Float, _ hh: Float, _ layer: Int, _ rnd: KRandom, _ p: Paint) {
        let u: Float = width / 100
        let base: Float = hh * 0.8
        let fl = Float(layer)
        var x: Float = rnd.nextFloat() * u * 6
        while x < width + u * 4 {
            let r: Float = u * (4 + rnd.nextFloat() * 3) * (0.8 + 0.25 * fl)
            let trunk: Float = r * 1.1
            c.drawRect(x - r * 0.12, base - trunk, x + r * 0.12, hh, p)
            c.drawCircle(x, base - trunk - r * 0.4, r, p)
            c.drawCircle(x - r * 0.7, base - trunk + r * 0.1, r * 0.7, p)
            c.drawCircle(x + r * 0.7, base - trunk + r * 0.1, r * 0.75, p)
            x += r * (2.6 + rnd.nextFloat() * 2)
        }
    }

    /** A faint light band above the far dunes. */
    private func haze(_ c: Canvas, _ width: Float, _ hh: Float, _ theme: Theme) {
        let light = ColorMath.mix(theme.skyBottom, CalmScenery.SOFT_WHITE, 0.4)
        let p = Paint()
        p.shader = LinearGradient(
            0, 0, 0, hh * 0.75,
            [ColorMath.withAlpha(light, 0), ColorMath.withAlpha(light, 80), ColorMath.withAlpha(light, 0)],
            [0, 0.75, 1],
            Shader.TileMode.CLAMP
        )
        c.drawRect(0, 0, width, hh * 0.75, p)
    }

    /** Large faint sun disc, no stripes. */
    private func buildSun(_ theme: Theme, _ fw: Float) -> Bitmap {
        let r: Float = fw * 0.24
        let size = (r * 2).toInt().coerceAtLeast(2)
        let c = Float(size) / 2
        let bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.shader = RadialGradient(
            c, c, c,
            [ColorMath.withAlpha(theme.accent, 70), ColorMath.withAlpha(theme.accent, 45), ColorMath.withAlpha(theme.accent, 0)],
            [0, 0.7, 1],
            Shader.TileMode.CLAMP
        )
        Canvas(bmp).drawCircle(c, c, c, p)
        return bmp
    }

    private func buildRay(_ theme: Theme, _ fw: Float, _ fh: Float) {
        let len: Float = fh * 0.7
        ray.reset()
        ray.moveTo(-fw * 0.03, 0)
        ray.lineTo(fw * 0.03, 0)
        ray.lineTo(fw * 0.12, len)
        ray.lineTo(-fw * 0.12, len)
        ray.close()
        let light = ColorMath.mix(theme.accent, CalmScenery.SOFT_WHITE, 0.5)
        rayPaint.shader = LinearGradient(
            0, 0, 0, len,
            ColorMath.withAlpha(light, 20), ColorMath.withAlpha(light, 0),
            Shader.TileMode.CLAMP
        )
    }

    private static let LAYERS = 3
    private static let SAMPLES = 24
    private static let SEED = 41
    private static let TAU: Float = 6.2831855
    private static let RAY_HZ: Float = 0.1
    /** Matches how Backdrop's horizon follows the camera, so the rise can be recovered from it. */
    private static let BASE_HORIZON: Float = 0.73
    private static let HORIZON_RATE: Float = 0.45
    private static let SOFT_WHITE = 0xFFF8F4EE
    private static let LAYER_HEIGHT: [Float] = [0.30, 0.24, 0.18]
    private static let LAYER_BOTTOM: [Float] = [0.80, 0.83, 0.87]
    private static let LAYER_DEPTH: [Float] = [0.35, 0.62, 0.88]
    private static let PARALLAX: [Float] = [0.08, 0.18, 0.32]
    private static let RAY_X: [Float] = [0.18, 0.42, 0.63, 0.85]
    private static let RAY_ANGLE: [Float] = [-12, -4, 5, 13]
}

/**
 * Kotlin `Scenery.ordinal`, spelled out so the seed never depends on how `Scenery` is declared.
 * Must follow the declaration order in Palette.kt:
 * SYNTH_GRID, HILLS, FOREST_MIST, LAGOON, AURORA_PEAKS, PETALS_GARDEN, DUNES, SLATE.
 */
private func sceneryOrdinal(_ s: Scenery) -> Int {
    switch s {
    case .SYNTH_GRID: return 0
    case .HILLS: return 1
    case .FOREST_MIST: return 2
    case .LAGOON: return 3
    case .AURORA_PEAKS: return 4
    case .PETALS_GARDEN: return 5
    case .DUNES: return 6
    case .SLATE: return 7
    }
}
