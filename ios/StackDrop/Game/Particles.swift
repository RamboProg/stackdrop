import Foundation

final class Particles {

    private final class Spark {
        var x: Float
        var y: Float
        var z: Float
        let vx: Float
        var vy: Float
        let vz: Float
        var life: Float
        let maxLife: Float
        let size: Float
        let color: Int
        let gravity: Float

        init(
            _ x: Float, _ y: Float, _ z: Float,
            _ vx: Float, _ vy: Float, _ vz: Float,
            _ life: Float, _ maxLife: Float, _ size: Float, _ color: Int,
            _ gravity: Float
        ) {
            self.x = x
            self.y = y
            self.z = z
            self.vx = vx
            self.vy = vy
            self.vz = vz
            self.life = life
            self.maxLife = maxLife
            self.size = size
            self.color = color
            self.gravity = gravity
        }
    }

    private final class Ripple {
        let x: Float
        let z: Float
        let w: Float
        let d: Float
        let y: Float
        var age: Float
        let color: Int

        init(_ x: Float, _ z: Float, _ w: Float, _ d: Float, _ y: Float, _ age: Float, _ color: Int) {
            self.x = x
            self.z = z
            self.w = w
            self.d = d
            self.y = y
            self.age = age
            self.color = color
        }
    }

    /** Screen-space spark, used by the side-view tower mode. [gravity] is in screen widths per s². */
    private final class Flare {
        var x: Float
        var y: Float
        let vx: Float
        var vy: Float
        var life: Float
        let maxLife: Float
        let size: Float
        let color: Int
        let gravity: Float

        init(
            _ x: Float, _ y: Float, _ vx: Float, _ vy: Float,
            _ life: Float, _ maxLife: Float, _ size: Float, _ color: Int,
            _ gravity: Float
        ) {
            self.x = x
            self.y = y
            self.vx = vx
            self.vy = vy
            self.life = life
            self.maxLife = maxLife
            self.size = size
            self.color = color
            self.gravity = gravity
        }
    }

    /** Screen-space expanding ring, the calm perfect-hit cue in the tower mode. */
    private final class Ring {
        let x: Float
        let y: Float
        let radius: Float
        var age: Float
        let color: Int

        init(_ x: Float, _ y: Float, _ radius: Float, _ age: Float, _ color: Int) {
            self.x = x
            self.y = y
            self.radius = radius
            self.age = age
            self.color = color
        }
    }

    private final class Confetti {
        var x: Float
        var y: Float
        var vx: Float
        var vy: Float
        var rotation: Float
        let spin: Float
        var life: Float
        let size: Float
        let color: Int

        init(
            x: Float, y: Float, vx: Float, vy: Float,
            rotation: Float, spin: Float, life: Float,
            size: Float, color: Int
        ) {
            self.x = x
            self.y = y
            self.vx = vx
            self.vy = vy
            self.rotation = rotation
            self.spin = spin
            self.life = life
            self.size = size
            self.color = color
        }
    }

    /** Softer halos and rings for calm themes. */
    var calm = false

    private var sparks: [Spark] = []
    private var ripples: [Ripple] = []
    // The flare and confetti lists are named apart from the flares() and confetti() methods so
    // Swift never has to choose between a property and a method with the same base name.
    private var flarePool: [Flare] = []
    private var rings: [Ring] = []
    private var confettiPool: [Confetti] = []
    private let paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private let ringPaint: Paint = {
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.style = .STROKE
        return p
    }()

    init() {}

    func ripple(_ b: Block, _ rings: Int, _ color: Int) {
        for i in 0..<max(0, rings) {
            ripples.append(Ripple(b.x, b.z, b.w, b.d, b.y + b.h, -Float(i) * Particles.RING_DELAY, color))
        }
    }

    func burst(_ b: Block, _ count: Int, _ color: Int) {
        let cx = b.x + b.w / 2
        let cz = b.z + b.d / 2
        for _ in 0..<max(0, count) {
            let t = KRandom.nextFloat()
            let px: Float
            let pz: Float
            switch KRandom.nextInt(4) {
            case 0:
                px = b.x + t * b.w
                pz = b.z
            case 1:
                px = b.x + b.w
                pz = b.z + t * b.d
            case 2:
                px = b.x + t * b.w
                pz = b.z + b.d
            default:
                px = b.x
                pz = b.z + t * b.d
            }
            let dx = px - cx
            let dz = pz - cz
            let len = max(Float(0.01), hypot(dx, dz))
            let speed: Float = 3 + KRandom.nextFloat() * 5
            let life: Float = 0.5 + KRandom.nextFloat() * 0.4
            // Typed locals, drawn in Kotlin's argument order, keep Swift's type checker fast.
            let vy: Float = 4 + KRandom.nextFloat() * 6
            let size: Float = 0.1 + KRandom.nextFloat() * 0.15
            sparks.append(Spark(px, b.y + b.h, pz, dx / len * speed, vy, dz / len * speed, life, life, size, color, Particles.SPARK_GRAVITY))
        }
    }

    /** A few slow motes drifting up from the top of [b]. */
    func motes(_ b: Block, _ count: Int, _ color: Int) {
        for _ in 0..<max(0, count) {
            let life: Float = 1.1 + KRandom.nextFloat() * 0.6
            // Typed locals, drawn in Kotlin's argument order, keep Swift's type checker fast.
            let x: Float = b.x + KRandom.nextFloat() * b.w
            let z: Float = b.z + KRandom.nextFloat() * b.d
            let vx: Float = (KRandom.nextFloat() - 0.5) * 1.2
            let vy: Float = 1.2 + KRandom.nextFloat()
            let vz: Float = (KRandom.nextFloat() - 0.5) * 1.2
            let size: Float = 0.08 + KRandom.nextFloat() * 0.06
            sparks.append(Spark(x, b.y + b.h, z, vx, vy, vz, life, life, size, color, Particles.MOTE_GRAVITY))
        }
    }

    /** Upward fan of glowing sparks at a screen position. [speed] is in px/s. */
    func flares(_ x: Float, _ y: Float, _ color: Int, _ count: Int, _ speed: Float) {
        for _ in 0..<max(0, count) {
            let a: Double = PI + KRandom.nextDouble() * PI
            let s: Float = speed * (0.35 + KRandom.nextFloat() * 0.65)
            let life: Float = 0.4 + KRandom.nextFloat() * 0.45
            let vx: Float = (cos(a) * Double(s)).toFloat()
            let vy: Float = (sin(a) * Double(s)).toFloat()
            let size: Float = speed * (0.006 + KRandom.nextFloat() * 0.008)
            flarePool.append(Flare(x, y, vx, vy, life, life, size, color, Particles.FLARE_GRAVITY))
        }
    }

    /** Slow screen-space motes that float up and fade. [spread] is in px. */
    func screenMotes(_ x: Float, _ y: Float, _ color: Int, _ count: Int, _ spread: Float) {
        for _ in 0..<max(0, count) {
            let life: Float = 1 + KRandom.nextFloat() * 0.5
            let px: Float = x + (KRandom.nextFloat() - 0.5) * spread
            let vx: Float = (KRandom.nextFloat() - 0.5) * spread * 0.3
            let vy: Float = -spread * (0.3 + KRandom.nextFloat() * 0.3)
            let size: Float = spread * (0.03 + KRandom.nextFloat() * 0.02)
            flarePool.append(Flare(px, y, vx, vy, life, life, size, color, Particles.MOTE_FLOAT))
        }
    }

    func ring(_ x: Float, _ y: Float, _ color: Int, _ radius: Float) {
        rings.append(Ring(x, y, radius, 0, color))
    }

    /** Confetti in [colors] if given, otherwise in random bright hues. */
    func confetti(_ screenWidth: Float, _ count: Int, colors: [Int]? = nil) {
        for _ in 0..<max(0, count) {
            // Drawn in the order of Kotlin's named arguments, so the random sequence matches.
            let x: Float = KRandom.nextFloat() * screenWidth
            let y: Float = -KRandom.nextFloat() * screenWidth * 0.4
            let vx: Float = (KRandom.nextFloat() - 0.5) * screenWidth * 0.3
            let vy: Float = KRandom.nextFloat() * screenWidth * 0.2
            let rotation: Float = KRandom.nextFloat() * 360
            let spin: Float = (KRandom.nextFloat() - 0.5) * 720
            let size: Float = screenWidth * (0.012 + KRandom.nextFloat() * 0.012)
            let color: Int
            if let colors = colors {
                color = colors[KRandom.nextInt(colors.count)]
            } else {
                color = Palette.hsv(KRandom.nextFloat() * 360, 0.7, 1)
            }
            confettiPool.append(
                Confetti(
                    x: x,
                    y: y,
                    vx: vx,
                    vy: vy,
                    rotation: rotation,
                    spin: spin,
                    life: Particles.CONFETTI_LIFE,
                    size: size,
                    color: color
                )
            )
        }
    }

    func clear() {
        sparks.removeAll()
        ripples.removeAll()
        flarePool.removeAll()
        rings.removeAll()
        confettiPool.removeAll()
    }

    func update(_ dt: Float, _ screenWidth: Float) {
        var i = 0
        while i < sparks.count {
            let p = sparks[i]
            p.life -= dt
            if p.life <= 0 { sparks.remove(at: i); continue }
            p.vy -= p.gravity * dt
            p.x += p.vx * dt
            p.y += p.vy * dt
            p.z += p.vz * dt
            i += 1
        }

        i = 0
        while i < ripples.count {
            let p = ripples[i]
            p.age += dt
            if p.age > Particles.RIPPLE_TIME { ripples.remove(at: i); continue }
            i += 1
        }

        i = 0
        while i < flarePool.count {
            let p = flarePool[i]
            p.life -= dt
            if p.life <= 0 { flarePool.remove(at: i); continue }
            p.vy += screenWidth * p.gravity * dt
            p.x += p.vx * dt
            p.y += p.vy * dt
            i += 1
        }

        i = 0
        while i < rings.count {
            let p = rings[i]
            p.age += dt
            if p.age > Particles.RING_TIME { rings.remove(at: i); continue }
            i += 1
        }

        let gravity = screenWidth * 0.6
        i = 0
        while i < confettiPool.count {
            let p = confettiPool[i]
            p.life -= dt
            if p.life <= 0 { confettiPool.remove(at: i); continue }
            p.vy += gravity * dt
            p.vx *= 1 - 1.2 * dt
            p.vy *= 1 - 1.2 * dt
            p.x += p.vx * dt
            p.y += p.vy * dt
            p.rotation += p.spin * dt
            i += 1
        }
    }

    func drawWorld(_ canvas: Canvas, _ iso: IsoRenderer) {
        let ringAlpha: Float = calm ? 140 : 240
        for p in ripples {
            if p.age < 0 { continue }
            let t = p.age / Particles.RIPPLE_TIME
            let e = 0.3 + t * 2.8
            let alpha = ((1 - t) * ringAlpha).toInt()
            let width = iso.scale * 0.18 * (1 - t) + 1
            iso.strokeRect(canvas, p.x - e, p.z - e, p.w + e * 2, p.d + e * 2, p.y, p.color, alpha, width)
        }

        for p in sparks {
            let a = (255 * p.life / p.maxLife).toInt().coerceIn(0, 255)
            glowDot(canvas, iso.sx(p.x, p.z), iso.sy(p.x, p.y, p.z), p.size * iso.scale, p.color, a)
        }
    }

    func drawScreen(_ canvas: Canvas) {
        for p in rings {
            let t = p.age / Particles.RING_TIME
            ringPaint.color = p.color
            ringPaint.alpha = ((1 - t) * 120).toInt()
            ringPaint.strokeWidth = p.radius * 0.06 * (1 - t) + 1
            canvas.drawCircle(p.x, p.y, p.radius * (0.2 + 0.8 * t), ringPaint)
        }
        for p in flarePool {
            let a = (255 * p.life / p.maxLife).toInt().coerceIn(0, 255)
            glowDot(canvas, p.x, p.y, p.size, p.color, a)
        }
        for p in confettiPool {
            paint.color = p.color
            paint.alpha = (255 * (p.life / 0.6).coerceAtMost(1)).toInt()
            canvas.save()
            canvas.rotate(p.rotation, p.x, p.y)
            canvas.drawRect(p.x - p.size / 2, p.y - p.size * 0.3, p.x + p.size / 2, p.y + p.size * 0.3, paint)
            canvas.restore()
        }
    }

    private func glowDot(_ canvas: Canvas, _ x: Float, _ y: Float, _ r: Float, _ color: Int, _ alpha: Int) {
        paint.color = color
        paint.alpha = calm ? alpha / 10 : alpha / 4
        canvas.drawCircle(x, y, r * 2.5, paint)
        paint.color = calm ? color : Palette.lighten(color, 0.6)
        paint.alpha = alpha
        canvas.drawCircle(x, y, r, paint)
    }

    private static let RIPPLE_TIME: Float = 0.6
    private static let RING_DELAY: Float = 0.12
    private static let RING_TIME: Float = 0.8
    private static let CONFETTI_LIFE: Float = 3
    private static let SPARK_GRAVITY: Float = 20
    private static let MOTE_GRAVITY: Float = 0.4
    private static let FLARE_GRAVITY: Float = 1.4
    private static let MOTE_FLOAT: Float = 0.05
}
