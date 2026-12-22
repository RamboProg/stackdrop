import Foundation

/**
 * Slow ambient motion behind the tower: stars, fog, bubbles, aurora, petals or motes. Positions are
 * a pure function of time over a fixed seeded array, so nothing is allocated per frame. Every motion
 * and brightness change stays below 0.5 Hz.
 */
final class AmbientLayer {

    private var px = [Float](repeating: 0, count: AmbientLayer.MAX)
    private var py = [Float](repeating: 0, count: AmbientLayer.MAX)
    private var size = [Float](repeating: 0, count: AmbientLayer.MAX)
    private var phase = [Float](repeating: 0, count: AmbientLayer.MAX)
    private var speed = [Float](repeating: 0, count: AmbientLayer.MAX)
    private var count = 0

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1
    private var builtFor: Theme? = nil
    private var band: Bitmap? = nil

    private let paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private let ring: Paint = {
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.style = .STROKE
        return p
    }()
    private let bitmapPaint = Paint(Paint.FILTER_BITMAP_FLAG)
    private let oval = RectF()

    init() {}

    func resize(_ width: Int, _ height: Int) {
        w = Float(width)
        h = Float(height)
        u = w / 100
        builtFor = nil
    }

    /** Layers that sit behind the scenery silhouettes. */
    func drawBack(_ canvas: Canvas, _ theme: Theme, _ rise: Float, _ time: Float, _ reduced: Bool) {
        if w == 0 { return }
        if builtFor !== theme { build(theme) }
        let n = visible(reduced)
        switch theme.ambient {
        case .STARS:
            stars(canvas, theme, rise, time, n, 0.45)
        case .AURORA:
            ribbons(canvas, rise, time)
            stars(canvas, theme, rise, time, n, 0.4)
        default:
            break
        }
    }

    /** Layers that drift in front of the scenery but still behind the tower. */
    func drawFront(_ canvas: Canvas, _ theme: Theme, _ rise: Float, _ time: Float, _ reduced: Bool) {
        if w == 0 { return }
        if builtFor !== theme { build(theme) }
        let n = visible(reduced)
        switch theme.ambient {
        case .FOG: fog(canvas, rise, time)
        case .BUBBLES: bubbles(canvas, theme, time, n)
        case .PETALS: petals(canvas, theme, time, n)
        case .MOTES: motes(canvas, theme, time, n)
        default: break
        }
    }

    private func visible(_ reduced: Bool) -> Int { reduced ? count / 2 : count }

    private func stars(_ canvas: Canvas, _ theme: Theme, _ rise: Float, _ time: Float, _ n: Int, _ band: Float) {
        let tau = AmbientLayer.TAU
        paint.color = theme.text
        for i in 0..<n {
            let wave: Float = sin(time * tau * 0.2 + phase[i])
            let twinkle: Float = 0.5 + 0.5 * wave
            paint.alpha = (70 + 60 * twinkle).toInt()
            let cy: Float = py[i] * h * band + rise * 0.05
            let r: Float = u * (0.15 + 0.2 * size[i])
            canvas.drawCircle(px[i] * w, cy, r, paint)
        }
    }

    private func ribbons(_ canvas: Canvas, _ rise: Float, _ time: Float) {
        guard let bmp = band else { return }
        let tau = AmbientLayer.TAU
        for k in 0...1 {
            let fk = Float(k)
            let drift: Float = sin(time * tau * 0.05 + fk * 2.1)
            let pulse: Float = sin(time * tau * 0.05 + fk)
            bitmapPaint.alpha = (255 * (0.75 + 0.25 * pulse)).toInt()
            let left: Float = -w * 0.15 + drift * w * 0.08
            let top: Float = h * (0.08 + 0.12 * fk) + rise * 0.05
            canvas.drawBitmap(bmp, left, top, bitmapPaint)
        }
    }

    private func fog(_ canvas: Canvas, _ rise: Float, _ time: Float) {
        guard let bmp = band else { return }
        bitmapPaint.alpha = 255
        for k in 0...1 {
            let fk = Float(k)
            let offset: Float = (time * 0.02 * w * (1 - 0.3 * fk)) % w
            let y: Float = h * (0.58 + 0.12 * fk) + rise * (0.12 + 0.08 * fk)
            if y > h { continue }
            canvas.drawBitmap(bmp, offset - w, y, bitmapPaint)
            canvas.drawBitmap(bmp, offset, y, bitmapPaint)
        }
    }

    private func bubbles(_ canvas: Canvas, _ theme: Theme, _ time: Float, _ n: Int) {
        let tau = AmbientLayer.TAU
        let color = ColorMath.mix(theme.text, theme.accent, 0.5)
        ring.color = color
        ring.strokeWidth = max(1, u * 0.15)
        paint.color = color
        let loop: Float = h * 1.1
        for i in 0..<n {
            let travel: Float = py[i] * loop + time * (0.02 + 0.03 * speed[i]) * h
            let y: Float = h - travel % loop + h * 0.05
            let x: Float = px[i] * w + sin(time * tau * 0.25 + phase[i]) * u * 0.8
            let r: Float = u * (0.35 + 0.5 * size[i])
            ring.alpha = 70
            canvas.drawCircle(x, y, r, ring)
            paint.alpha = 60
            canvas.drawCircle(x - r * 0.35, y - r * 0.35, r * 0.2, paint)
        }
    }

    private func petals(_ canvas: Canvas, _ theme: Theme, _ time: Float, _ n: Int) {
        let tau = AmbientLayer.TAU
        paint.color = ColorMath.mix(theme.accent2, AmbientLayer.SOFT_WHITE, 0.35)
        paint.alpha = 190
        let loop: Float = h * 1.15
        for i in 0..<n {
            let travel: Float = py[i] * loop + time * (0.03 + 0.03 * speed[i]) * h
            let y: Float = travel % loop - h * 0.1
            let sway: Float = sin(time * tau * (0.2 + 0.1 * size[i]) + phase[i])
            let x: Float = px[i] * w + sway * u * 3
            let s: Float = 0.7 + 0.6 * size[i]
            let spin: Float = i % 2 == 0 ? 1 : -1
            canvas.save()
            let degrees: Float = phase[i] * 57 + spin * time * (20 + 20 * speed[i])
            canvas.rotate(degrees, x, y)
            oval.set(x - u * s, y - u * 0.55 * s, x + u * s, y + u * 0.55 * s)
            canvas.drawOval(oval, paint)
            canvas.restore()
        }
    }

    private func motes(_ canvas: Canvas, _ theme: Theme, _ time: Float, _ n: Int) {
        let tau = AmbientLayer.TAU
        paint.color = theme.textDim
        for i in 0..<n {
            let travel: Float = py[i] * h + time * (0.01 + 0.01 * speed[i]) * h
            let y: Float = h - travel % h
            let x: Float = px[i] * w + sin(time * tau * 0.15 + phase[i]) * u * 2
            paint.alpha = (40 + 50 * size[i]).toInt()
            canvas.drawCircle(x, y, u * (0.2 + 0.25 * size[i]), paint)
        }
    }

    private func build(_ theme: Theme) {
        builtFor = theme
        band?.recycle()
        band = nil
        switch theme.ambient {
        case .STARS: count = 16
        case .BUBBLES: count = 20
        case .AURORA: count = 14
        case .PETALS: count = 24
        case .MOTES: count = 16
        case .FOG, .NONE: count = 0
        }
        let rnd = KRandom(ambientOrdinal(theme.ambient) * 17 + 3)
        for i in 0..<count {
            px[i] = rnd.nextFloat()
            py[i] = rnd.nextFloat()
            size[i] = rnd.nextFloat()
            phase[i] = rnd.nextFloat() * AmbientLayer.TAU
            speed[i] = rnd.nextFloat()
        }
        switch theme.ambient {
        case .FOG: band = fogBand(theme, rnd)
        case .AURORA: band = ribbon(theme)
        default: band = nil
        }
    }

    /** A horizontally seamless strip of soft fog blobs. */
    private func fogBand(_ theme: Theme, _ rnd: KRandom) -> Bitmap {
        let bw = w.toInt().coerceAtLeast(1)
        let bh = (h * 0.14).toInt().coerceAtLeast(1)
        let bmp = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888)
        let c = Canvas(bmp)
        let color = ColorMath.mix(theme.skyTop, AmbientLayer.SOFT_WHITE, 0.5)
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        let cy = Float(bh) / 2
        let r = Float(bh) / 2
        for _ in 0..<6 {
            let cx = rnd.nextFloat() * Float(bw)
            for dx in [-Float(bw), Float(0), Float(bw)] {
                let x = cx + dx
                p.shader = RadialGradient(
                    x, cy, r,
                    ColorMath.withAlpha(color, 70), ColorMath.withAlpha(color, 0),
                    Shader.TileMode.CLAMP
                )
                c.save()
                c.scale(3, 1, x, cy)
                c.drawCircle(x, cy, r, p)
                c.restore()
            }
        }
        return bmp
    }

    /** One wavy aurora curtain, wider than the screen so its slow sideways drift never shows an edge. */
    private func ribbon(_ theme: Theme) -> Bitmap {
        let tau = AmbientLayer.TAU
        let bw = (w * 1.3).toInt().coerceAtLeast(1)
        let bh = (h * 0.22).toInt().coerceAtLeast(1)
        let bmp = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888)
        let path = Path()
        let steps = 40
        let fsteps = Float(steps)
        let fbh = Float(bh)
        for i in 0...steps {
            // Kotlin `bw * i / steps.toFloat()`: integer product first, then a float division.
            let x: Float = Float(bw * i) / fsteps
            let wave: Float = sin(Float(i) / fsteps * tau * 1.5)
            let y: Float = fbh * (0.3 + 0.15 * wave)
            if i == 0 { path.moveTo(x, y) } else { path.lineTo(x, y) }
        }
        for i in stride(from: steps, through: 0, by: -1) {
            let x: Float = Float(bw * i) / fsteps
            let wave: Float = sin(Float(i) / fsteps * tau * 1.5 + 0.6)
            let y: Float = fbh * (0.65 + 0.15 * wave)
            path.lineTo(x, y)
        }
        path.close()
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.shader = LinearGradient(
            0, 0, 0, fbh,
            [ColorMath.withAlpha(theme.accent, 0), ColorMath.withAlpha(theme.accent, 35), ColorMath.withAlpha(theme.accent2, 0)],
            [0, 0.45, 1],
            Shader.TileMode.CLAMP
        )
        Canvas(bmp).drawPath(path, p)
        return bmp
    }

    private static let MAX = 40
    private static let TAU: Float = 6.2831855
    private static let SOFT_WHITE = 0xFFF8F4EE
}

/**
 * Kotlin `Ambient.ordinal`, spelled out so the seed never depends on how `Ambient` is declared.
 * Must follow the declaration order in Palette.kt: STARS, NONE, FOG, BUBBLES, AURORA, PETALS, MOTES.
 */
private func ambientOrdinal(_ a: Ambient) -> Int {
    switch a {
    case .STARS: return 0
    case .NONE: return 1
    case .FOG: return 2
    case .BUBBLES: return 3
    case .AURORA: return 4
    case .PETALS: return 5
    case .MOTES: return 6
    }
}
