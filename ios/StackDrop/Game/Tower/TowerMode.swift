import Foundation

/**
 * Side-view crane mode. A module swings on a rope; tap to release it onto the tower.
 * Off-center drops shift the tower's center of mass, which makes it lean. Dropping the
 * next modules on the opposite side counterweights it; letting it lean too far collapses it.
 */
final class TowerMode: GameMode {

    /** A placed module in tower-local coordinates: [x] is its center, [y] its bottom. */
    private final class Floor {
        var x: Float
        let y: Float
        let color: Int
        let windows: Int
        let lobby: Bool

        /** Visual offset from where it actually sits, easing to zero so snaps never pop. */
        var settle: Float = 0

        /** Seconds before [settle] starts easing; staggers the straightening wave up the tower. */
        var hold: Float = 0

        init(_ x: Float, _ y: Float, _ color: Int, _ windows: Int, _ lobby: Bool) {
            self.x = x
            self.y = y
            self.color = color
            self.windows = windows
            self.lobby = lobby
        }
    }

    /**
     * A loose module with its center at [x], [y] and its [rotation] in degrees: one that slipped off
     * the top, which [fades] away, or one broken off in a collapse, which stays where it lands.
     */
    private final class Tumble {
        var x: Float
        var y: Float
        var vx: Float
        var vy: Float
        var spin: Float
        let color: Int
        let windows: Int
        let fades: Bool
        var rotation: Float
        var age: Float = 0
        var landed = false

        init(
            _ x: Float, _ y: Float, _ vx: Float, _ vy: Float,
            _ spin: Float, _ color: Int, _ windows: Int, _ fades: Bool, rotation: Float = 0
        ) {
            self.x = x
            self.y = y
            self.vx = vx
            self.vy = vy
            self.spin = spin
            self.color = color
            self.windows = windows
            self.fades = fades
            self.rotation = rotation
        }
    }

    /** How far the part above [floor] hangs past its edge; 1.0 tips it. [floor] -1 is the street. */
    private final class Overhang {
        let ratio: Float
        let floor: Int

        init(_ ratio: Float, _ floor: Int) {
            self.ratio = ratio
            self.floor = floor
        }
    }

    private enum Hook { case LOWERING, READY, FALLING, EMPTY }

    private let host: ModeHost

    let id = "tower"
    let title = "TOWER"

    private(set) var score = 0
    private(set) var bestCombo = 0
    private(set) var isOver = false
    private(set) var endReason = ""
    var gemsEarned: Int { perfects + score / 10 + streak.gems }
    var isFinished: Bool { isOver && overTime > (collapsing ? TowerMode.COLLAPSE_TIME : TowerMode.OVER_TIME) }
    var runStats: RunStats {
        RunStats(
            score: score, durationMs: (playTime * 1000).toInt(), drops: drops,
            perfects: perfects, bestCombo: bestCombo, revived: revived
        )
    }

    private var floors: [Floor] = []
    private var tumbles: [Tumble] = []
    private let camera = Camera()
    private let particles = Particles()
    private let skyline = Skyline()
    private let streak = StreakBonus()
    private let fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private let rect = RectF()

    private var theme: Theme = Palette.themes[0]
    /** Calm window light, with its alpha baked in. */
    private var windowLit = TowerMode.WARM_WINDOW

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1
    private var scale: Float = 1
    private var sc: Float = 1
    private var anchorY: Float = 0
    private var pivotScreenY: Float = 0
    private var rope: Float = 6
    private var camMin: Float = 0

    private var hook = Hook.LOWERING
    private var hookTime: Float = 0
    private var phase: Float = 0
    private var amp: Float = 0.3
    private var omega: Float = 2

    private var fx: Float = 0
    private var fy: Float = 0
    private var fvx: Float = 0
    private var fvy: Float = 0
    private var nextColor = Color.WHITE
    private var nextWindows = 0
    /** Where the free streak floor on its way down will land. */
    private var bonusX: Float = 0

    /** Static lean and sway are fractions of the capped top shift, so tall towers never whip around. */
    private var lean: Float = 0
    private var leanTarget: Float = 0
    private var shownTop: Float = 0
    private var sway: Float = 0
    private var swayV: Float = 0
    private var balance: Float = 0
    private var shownBalance: Float = 0

    private var collapsing = false
    /** The toppling part has broken into loose modules. */
    private var broken = false
    /** The floor the top part tips over (-1: the whole tower tips over the street), and the edge it pivots on. */
    private var hinge = -1
    private var hingeX: Float = 0
    private var hingeY: Float = 0
    /** Floors that broke loose, kept so a second chance can put them back. */
    private var toppled: [Floor] = []
    private var impactGap: Float = 0
    /** Counts down from the last streak floor landing to the tower straightening. */
    private var straightenIn: Float = 0
    private var collapseAngle: Float = 0
    private var collapseV: Float = 0
    private var collapseDir: Float = 1

    private var lives = TowerMode.LIVES
    private var combo = 0
    private var perfects = 0
    private var drops = 0
    private var playTime: Float = 0
    private var revived = false
    private var overTime: Float = 0
    private var clock: Float = 0
    private var damageFlash: Float = 0

    init(_ host: ModeHost) {
        self.host = host
    }

    func resize(_ width: Int, _ height: Int) {
        w = Float(width)
        h = Float(height)
        u = w / 100
        scale = w * 0.26 / TowerMode.W
        anchorY = h * 0.64
        pivotScreenY = h * 0.25
        rope = max(3, (anchorY - pivotScreenY) / scale - TowerMode.H - TowerMode.HOOK_GAP - 4.5)
        camMin = h * 0.2 / scale
        skyline.resize(width, height)
        updateDifficulty()
        if floors.isEmpty && !isOver {
            camera.targetY = camMin
            camera.snap()
        }
    }

    func reset(_ theme: Theme) {
        self.theme = theme
        particles.calm = theme.calm
        windowLit = theme.light
            ? ColorMath.withAlpha(ColorMath.mix(theme.skyTop, TowerMode.GLASS_TINT, 0.35), 90)
            : ColorMath.withAlpha(TowerMode.WARM_WINDOW, 130)
        floors.removeAll()
        tumbles.removeAll()
        particles.clear()
        streak.reset()
        score = 0
        bestCombo = 0
        combo = 0
        perfects = 0
        drops = 0
        playTime = 0
        revived = false
        lives = TowerMode.LIVES
        isOver = false
        endReason = ""
        overTime = 0
        collapsing = false
        broken = false
        toppled.removeAll()
        impactGap = 0
        straightenIn = 0
        collapseAngle = 0
        collapseV = 0
        lean = 0
        leanTarget = 0
        shownTop = 0
        sway = 0
        swayV = 0
        balance = 0
        shownBalance = 0
        damageFlash = 0

        camera.targetX = 0
        camera.targetY = camMin
        camera.targetZoom = 1
        camera.snap()
        updateDifficulty()
        spawn()
    }

    // MARK: - Update

    func update(_ dt: Float) {
        sc = scale * camera.zoom
        clock += dt
        phase += omega * dt
        hookTime += dt
        if hook == .LOWERING && hookTime >= TowerMode.LOWER_TIME { hook = .READY }
        if hook == .FALLING { updateFalling(dt) }
        if streak.active && !isOver { updateStreak(dt) }

        if collapsing {
            if !broken {
                collapseV += collapseDir * (1.5 + abs(collapseAngle) * 7) * dt
                collapseAngle += collapseV * dt
                if abs(collapseAngle) >= TowerMode.BREAK_ANGLE { breakApart() }
            }
        } else {
            lean += (leanTarget - lean) * (1 - exp(-2.5 * dt))
            swayV += (-TowerMode.SWAY_K * sway - TowerMode.SWAY_D * swayV) * dt
            sway = (sway + swayV * dt).coerceIn(-TowerMode.MAX_SWAY, TowerMode.MAX_SWAY)
        }
        shownBalance += (balance - shownBalance) * (1 - exp(-6 * dt))
        shownTop += (Float(floors.count) * TowerMode.H - shownTop) * (1 - exp(-6 * dt))
        let settleDecay = exp(-10 * dt)
        for f in floors {
            if f.hold > 0 { f.hold -= dt } else { f.settle *= settleDecay }
        }
        if straightenIn > 0 {
            straightenIn -= dt
            if straightenIn <= 0 { straighten() }
        }

        impactGap = max(0, impactGap - dt)
        var i = 0
        while i < tumbles.count {
            let t = tumbles[i]
            t.age += dt
            fall(t, dt)
            if t.fades && t.age > 3 {
                tumbles.remove(at: i)
            } else {
                i += 1
            }
        }

        particles.update(dt, w)
        camera.update(dt)
        if isOver { overTime += dt } else { playTime += dt }
        damageFlash = max(0, damageFlash - dt * 2.2)
    }

    func onTap() {
        if isOver || hook != .READY { return }
        let theta = amp * sin(phase)
        let dTheta = amp * omega * cos(phase)
        fx = camera.x + rope * sin(theta)
        fy = pivotY() - rope * cos(theta) - TowerMode.HOOK_GAP - TowerMode.H
        fvx = rope * dTheta * cos(theta) * TowerMode.MOMENTUM
        fvy = rope * dTheta * sin(theta) * TowerMode.MOMENTUM
        hook = .FALLING
        drops += 1
        host.sound.play(SoundManager.RELEASE, rate: 1, volume: 0.7)
    }

    private func updateFalling(_ dt: Float) {
        fvy -= TowerMode.GRAVITY * dt
        fx += fvx * dt
        fy += fvy * dt

        let topY = Float(floors.count) * TowerMode.H
        if fy <= topY { land(fx - shiftAt(topY + TowerMode.H / 2), topY) }
    }

    private func land(_ lx: Float, _ topY: Float) {
        let support = floors.last?.x ?? 0
        let offset = lx - support
        if abs(offset) >= TowerMode.FALL_OFF {
            fallOff(offset)
            return
        }

        let perfect = abs(offset) <= TowerMode.PERFECT_TOLERANCE
        // A perfect drop also nudges toward the side that rebalances the tower.
        let assist: Float = perfect
            ? -balance.signF * min(TowerMode.ASSIST, abs(balance) * TowerMode.ASSIST * 1.5)
            : 0
        let x = perfect ? support + assist : lx
        let placed = Floor(x, topY, nextColor, nextWindows, floors.isEmpty)
        placed.settle = lx - x
        floors.append(placed)
        score = floors.count

        let px = sx(lx + shiftAt(topY + TowerMode.H / 2))
        let py = sy(topY)
        let glow = Palette.lighten(nextColor, 0.4)

        if perfect {
            combo += 1
            perfects += 1
            bestCombo = max(bestCombo, combo)
            swayV *= 0.3
            sway *= 0.5
            host.sound.play(SoundManager.PERFECT, rate: perfectPitch(combo))
            host.haptics.perfect(combo)
            let label = combo == 1 ? "PERFECT" : "PERFECT x\(combo)"
            let shown: String
            if StreakBonus.completes(combo) {
                shown = "\(label)  STREAK!"
            } else if abs(assist) > 0.05 {
                shown = "\(label)  +BALANCE"
            } else {
                shown = label
            }
            host.hud.showCombo(shown)
            if theme.calm {
                particles.ring(px, py, glow, w * 0.12)
                particles.screenMotes(px, py, glow, host.particles(theme, 6), w * 0.08)
            } else {
                particles.flares(px, py, glow, 18 + min(combo, 6) * 2, w * 0.5)
            }
        } else {
            combo = 0
            swayV += offset / TowerMode.W * TowerMode.SWAY_KICK + fvx * 0.01
            host.sound.play(SoundManager.DROP, rate: 0.8, volume: 0.8)
            host.haptics.land()
            if theme.calm {
                particles.screenMotes(px, py, glow, host.particles(theme, 5), w * 0.1)
            } else {
                particles.flares(px, py, glow, 12, w * 0.4)
            }
            camera.shake(w * 0.003 * host.shakeScale(theme), 0.1)
        }
        host.hud.onScore()

        balance = stability()
        let r = min(1, abs(balance))
        leanTarget = balance.signF * r.pow(Float(1.5))

        if abs(balance) > 1 {
            collapse()
            return
        }
        if abs(balance) > TowerMode.DANGER {
            host.sound.play(SoundManager.WARN, rate: 1, volume: 0.5)
            host.haptics.warn()
        }

        follow(x, topY + TowerMode.H)
        if perfect && StreakBonus.completes(combo) {
            streak.start()
            nextBonus()
        } else {
            spawn()
        }
    }

    private func follow(_ x: Float, _ newTop: Float) {
        camera.targetY = max(camMin, newTop)
        camera.targetX = x + leanTarget * shiftScale(newTop)
        updateDifficulty()
    }

    /** The crane waits empty while the streak's free floors drop straight onto the tower. */
    private func nextBonus() {
        hook = .EMPTY
        pickLook()
        bonusX = floors.last?.x ?? 0
    }

    private func updateStreak(_ dt: Float) {
        let landed = streak.update(dt)
        if landed < 0 { return }
        let topY = Float(floors.count) * TowerMode.H
        floors.append(Floor(bonusX, topY, nextColor, nextWindows, floors.isEmpty))
        score = floors.count
        host.hud.onScore()
        let last = !streak.active
        host.streakLanded(landed)

        let px = sx(bonusX + shiftAt(topY + TowerMode.H / 2))
        let py = sy(topY)
        let glow = Palette.lighten(nextColor, 0.4)
        if theme.calm {
            particles.ring(px, py, glow, w * (last ? 0.2 : 0.1))
            particles.screenMotes(px, py, glow, host.particles(theme, last ? 14 : 4), w * 0.08)
        } else {
            particles.flares(px, py, glow, last ? 40 : 12, w * (last ? 0.6 : 0.35))
        }

        // Free floors never topple the tower; the streak ends by straightening it anyway.
        balance = stability()
        leanTarget = balance.signF * min(1, abs(balance)).pow(Float(1.5))
        follow(bonusX, topY + TowerMode.H)
        if last { straightenIn = TowerMode.STRAIGHTEN_DELAY } else { nextBonus() }
    }

    /**
     * The streak's payoff: every floor slides back over the foundation, bottom to top, so the tower
     * stands perfectly balanced again.
     */
    private func straighten() {
        let step = min(TowerMode.WAVE_STEP, TowerMode.WAVE_TIME / Float(max(1, floors.count)))
        for (i, f) in floors.enumerated() {
            f.settle += f.x
            f.x = 0
            f.hold = Float(i) * step
        }
        balance = 0
        leanTarget = 0
        swayV *= 0.3
        host.streakDone()
        host.hud.showCombo("BALANCED!  +\(StreakBonus.GEMS) GEMS")
        let top = Float(floors.count) * TowerMode.H
        let glow = Palette.lighten(Palette.accent(theme), 0.3)
        if theme.calm {
            particles.ring(sx(0), sy(top), glow, w * 0.25)
            particles.screenMotes(sx(0), sy(top), glow, host.particles(theme, 16), w * 0.12)
        } else {
            particles.flares(sx(0), sy(top), glow, 40, w * 0.6)
        }
        camera.shake(w * 0.004 * host.shakeScale(theme), 0.15)
        follow(0, top)
        spawn()
    }

    private func fallOff(_ offset: Float) {
        let dir: Float = offset >= 0 ? 1 : -1
        tumbles.append(
            Tumble(fx, fy + TowerMode.H / 2, dir * 5 + fvx * 0.5, 4, dir * 220, nextColor, nextWindows, true)
        )
        lives -= 1
        combo = 0
        damageFlash = 1
        host.sound.play(SoundManager.FAIL, rate: 1.1, volume: 0.45)
        host.haptics.soft()
        host.hud.showCombo(lives > 0 ? "Slipped off" : "Last one slipped")
        camera.shake(w * 0.005 * host.shakeScale(theme), 0.15)
        if lives <= 0 {
            endRun("All modules used")
        } else {
            spawn()
        }
    }

    /**
     * The part above the weakest floor starts to tip over that floor's edge as one piece; once it
     * has swung far enough it breaks apart (see [breakApart]).
     */
    private func collapse() {
        collapsing = true
        broken = false
        collapseDir = balance >= 0 ? 1 : -1
        collapseV = collapseDir * 0.2
        collapseAngle = 0
        hinge = worstOverhang().floor
        hingeY = Float(hinge + 1) * TowerMode.H
        hingeX = hinge >= 0
            ? floors[hinge].x + collapseDir * TowerMode.W * 0.5
            : collapseDir * TowerMode.W * TowerMode.FOUNDATION_HALF
        host.sound.play(SoundManager.FAIL, rate: 0.8, volume: 0.55)
        host.haptics.soft()
        camera.shake(w * 0.01 * host.shakeScale(theme), 0.3)
        endRun("The tower tipped over")
    }

    private func endRun(_ reason: String) {
        hook = .EMPTY
        streak.cancel()
        isOver = true
        endReason = reason
        overTime = 0
        let top = Float(floors.count) * TowerMode.H
        camera.targetZoom = (h * 0.5 / ((top + TowerMode.H * 3) * scale)).coerceIn(TowerMode.MIN_ZOOM, 1)
        camera.targetY = max(top * 0.5, camMin * camera.targetZoom)
        camera.targetX = 0
    }

    /** The toppling floors come loose, each keeping the speed and spin the swing gave it. */
    private func breakApart() {
        broken = true
        let c = cos(collapseAngle)
        let s = sin(collapseAngle)
        let px = hingeX + shiftAt(hingeY)
        let swing = toDegrees(collapseAngle.toDouble()).toFloat()
        let spin = toDegrees(collapseV.toDouble()).toFloat()
        toppled.removeAll()
        while floors.count > hinge + 1 {
            let f = floors.removeLast()
            toppled.append(f)
            let mid = f.y + TowerMode.H / 2
            let dx = f.x + f.settle + shiftAt(mid) - px
            let dy = mid - hingeY
            // Turned clockwise by the swing angle about the hinge; velocity is the swing's omega x r.
            let rx = dx * c + dy * s
            let ry = -dx * s + dy * c
            let tilt = toDegrees(atan(slopeAt(mid)).toDouble()).toFloat()
            // Arguments are evaluated left to right, so the random draws happen in Kotlin's order.
            tumbles.append(
                Tumble(
                    px + rx, hingeY + ry,
                    collapseV * ry + (KRandom.nextFloat() - 0.5) * 4,
                    -collapseV * rx + KRandom.nextFloat() * 3,
                    spin * (0.4 + KRandom.nextFloat() * 1.2), f.color, f.windows,
                    false, rotation: tilt + swing
                )
            )
        }
        host.sound.play(SoundManager.SLICE, rate: 0.6, volume: 0.6)
        host.haptics.soft()
        camera.shake(w * 0.008 * host.shakeScale(theme), 0.2)
    }

    /** Gravity, then the street: a loose module bounces a little, slides to a stop and tips onto a flat side. */
    private func fall(_ t: Tumble, _ dt: Float) {
        t.vy -= TowerMode.GRAVITY * dt
        t.x += t.vx * dt
        t.y += t.vy * dt
        t.rotation += t.spin * dt
        let a = toRadians(t.rotation.toDouble()).toFloat()
        let reach = abs(TowerMode.W / 2 * sin(a)) + abs(TowerMode.H / 2 * cos(a))
        if t.y - reach >= 0 { return }
        t.y = reach
        if !t.fades && t.vy < -TowerMode.IMPACT_SPEED { impact(t) }
        t.vy = t.vy < -TowerMode.IMPACT_SPEED ? -t.vy * TowerMode.BOUNCE : 0
        t.landed = true
        let grip = exp(-TowerMode.GROUND_GRIP * dt)
        t.vx *= grip
        t.spin *= grip
        // Java's Math.round(float) rounds half up, which is what the Compat roundToInt does.
        let flat = Float((t.rotation / 90).roundToInt()) * 90
        t.rotation += (flat - t.rotation) * (1 - exp(-6 * dt))
    }

    /** A collapsed module hits the street: a low thud and a knock, spaced out so a pile-up rumbles. */
    private func impact(_ t: Tumble) {
        let strength = min(1, -t.vy / 30)
        if !t.landed {
            let px = sx(t.x)
            let py = sy(0)
            particles.screenMotes(px, py, Palette.lighten(t.color, 0.3), host.particles(theme, 4), w * 0.06)
        }
        if impactGap > 0 { return }
        impactGap = TowerMode.IMPACT_GAP
        host.sound.play(SoundManager.DROP, rate: 0.55 + KRandom.nextFloat() * 0.2, volume: 0.3 + 0.5 * strength)
        host.haptics.land()
        camera.shake(w * 0.004 * strength * host.shakeScale(theme), 0.12)
    }

    func canRevive() -> Bool { isOver && !revived }

    /**
     * After a collapse, the top two floors come off (more if the rest would still be about to tip)
     * and the tower stands straight again. After the last slip, one life comes back.
     */
    func revive() {
        if !canRevive() { return }
        if collapsing {
            for f in toppled.reversed() {
                f.settle = 0
                floors.append(f)
            }
            toppled.removeAll()
            tumbles.removeAll { !$0.fades }
            for _ in 0..<min(2, floors.count) { floors.removeLast() }
            while !floors.isEmpty && abs(stability()) > TowerMode.DANGER { floors.removeLast() }
            collapsing = false
            broken = false
            collapseAngle = 0
            collapseV = 0
        } else {
            lives = 1
        }
        score = floors.count
        balance = stability()
        leanTarget = balance.signF * min(1, abs(balance)).pow(Float(1.5))
        lean = leanTarget
        sway = 0
        swayV = 0
        combo = 0
        damageFlash = 0
        isOver = false
        endReason = ""
        overTime = 0
        revived = true

        let top = Float(floors.count) * TowerMode.H
        camera.targetZoom = 1
        camera.targetY = max(camMin, top)
        camera.targetX = (floors.last?.x ?? 0) + leanTarget * shiftScale(top)
        updateDifficulty()
        spawn()
    }

    private func spawn() {
        hook = .LOWERING
        hookTime = 0
        pickLook()
    }

    private func pickLook() {
        nextColor = Palette.blockColor(theme, floors.count + 1)
        var bits = 0
        for i in 0..<6 { if KRandom.nextFloat() < 0.6 { bits = bits | (1 << i) } }
        nextWindows = bits
    }

    private func updateDifficulty() {
        let sweep = TowerMode.W * min(1.05, 0.42 + Float(score) * 0.022)
        amp = asin(min(0.9, sweep / rope))
        omega = min(3.3, 1.9 + Float(score) * 0.04)
    }

    /**
     * Worst signed overhang ratio in the tower. For every floor, the combined center of mass of
     * everything above it must stay within half its width; 1.0 means it is about to tip.
     */
    private func stability() -> Float { worstOverhang().ratio }

    private func worstOverhang() -> Overhang {
        var sum: Float = 0
        var count = 0
        var worst: Float = 0
        var at = -1
        for i in floors.indices.reversed() {
            if count > 0 {
                let r = (sum / Float(count) - floors[i].x) / (TowerMode.W * 0.5)
                if abs(r) > abs(worst) {
                    worst = r
                    at = i
                }
            }
            sum += floors[i].x
            count += 1
        }
        if count > 0 {
            let r = (sum / Float(count)) / (TowerMode.W * TowerMode.FOUNDATION_HALF)
            if abs(r) > abs(worst) {
                worst = r
                at = -1
            }
        }
        return Overhang(worst, at)
    }

    private func bend() -> Float {
        lean + sway + sin(clock * 1.3) * TowerMode.WOBBLE * Float(min(score, 20)) / 20
    }

    private func shiftScale(_ top: Float) -> Float { TowerMode.MAX_SHIFT * min(1, top / TowerMode.BEND_HEIGHT) }

    /** Sideways offset of the tower at height [y]: a smooth curve that is largest at the top. */
    private func shiftAt(_ y: Float) -> Float {
        let top = max(shownTop, TowerMode.H)
        let t = y / top
        return bend() * shiftScale(top) * t * t
    }

    private func slopeAt(_ y: Float) -> Float {
        let top = max(shownTop, TowerMode.H)
        return bend() * shiftScale(top) * 2 * y / (top * top)
    }

    private func pivotY() -> Float { camera.y + (anchorY - pivotScreenY) / (scale * camera.zoom) }

    private func ropeLength() -> Float {
        if hook != .LOWERING { return rope }
        let t = (hookTime / TowerMode.LOWER_TIME).coerceIn(0, 1)
        return rope * (1 - (1 - t).pow(3))
    }

    private func sx(_ x: Float) -> Float { w / 2 + (x - camera.x) * sc + camera.shakeX }

    private func sy(_ y: Float) -> Float { anchorY - (y - camera.y) * sc + camera.shakeY }

    // MARK: - Render

    func render(_ canvas: Canvas, _ time: Float) {
        if w == 0 { return }
        sc = scale * camera.zoom
        let horizon = h * 0.72 + (camera.y - camMin) * sc * 0.5
        let drift = (Palette.hueAt(theme, score) - theme.baseHue) * 0.3
        host.backdrop.draw(canvas, theme, drift, horizon, time)
        skyline.draw(canvas, theme, horizon)
        drawStreet(canvas)

        let fh = TowerMode.H * sc
        // Before it breaks apart, the toppling part turns about its hinge as one piece.
        let toppling = collapsing && !broken ? hinge + 1 : floors.count
        canvas.save()
        for i in floors.indices {
            let f = floors[i]
            if i == toppling {
                canvas.rotate(toDegrees(collapseAngle.toDouble()).toFloat(), sx(hingeX + shiftAt(hingeY)), sy(hingeY))
            }
            let bottom = sy(f.y)
            if !collapsing && (bottom < -fh * 2 || bottom - fh > h + fh * 2) { continue }
            let mid = f.y + TowerMode.H / 2
            let cx = sx(f.x + f.settle + shiftAt(mid))
            let tilt = toDegrees(atan(slopeAt(mid)).toDouble()).toFloat()
            canvas.save()
            canvas.rotate(tilt, cx, bottom - fh / 2)
            drawFloor(canvas, cx, bottom, f.color, f.windows, f.lobby, 255)
            canvas.restore()
        }
        canvas.restore()

        for t in tumbles {
            let px = sx(t.x)
            let py = sy(t.y)
            let alpha = t.fades ? (255 * (1 - t.age / 3)).toInt().coerceIn(0, 255) : 255
            canvas.save()
            canvas.rotate(t.rotation, px, py)
            drawFloor(canvas, px, py + fh / 2, t.color, t.windows, false, alpha)
            canvas.restore()
        }

        if hook == .FALLING && !isOver {
            drawFloor(canvas, sx(fx), sy(fy), nextColor, nextWindows, floors.isEmpty, 255, moving: true)
        }
        if streak.active && !isOver {
            let top = Float(floors.count) * TowerMode.H
            let y = top + (1 - streak.fall) * TowerMode.BONUS_DROP
            drawFloor(
                canvas, sx(bonusX + shiftAt(top + TowerMode.H / 2)), sy(y), nextColor, nextWindows, false, 255,
                moving: true
            )
        }

        drawCrane(canvas)
        particles.drawScreen(canvas)

        if damageFlash > 0 {
            fill.color = theme.calm ? theme.danger : Neon.RED
            fill.alpha = (Float(theme.calm ? TowerMode.CALM_FLASH : TowerMode.NEON_FLASH) * damageFlash).toInt()
            canvas.drawRect(0, 0, w, h, fill)
        }
    }

    private func drawStreet(_ canvas: Canvas) {
        let street = sy(0)
        if street > h + 10 { return }
        let accent = Palette.accent(theme)
        let neon = host.neon

        fill.color = theme.calm ? theme.ground : Palette.hsv(theme.bgHue, theme.bgSat, 0.03)
        fill.alpha = 255
        canvas.drawRect(0, street, w, h, fill)
        neon.line(canvas, 0, street, w, street, accent, u * 0.4, alpha: theme.calm ? 160 : 220)

        let dashY = street + (h - street).coerceAtMost(u * 14) * 0.5
        var x = (-camera.x * sc) % (u * 12) - u * 12
        while x < w {
            neon.line(canvas, x, dashY, x + u * 5, dashY, accent, u * 0.25, alpha: theme.calm ? 70 : 90)
            x += u * 12
        }

        rect.set(sx(-TowerMode.W * 0.65), street, sx(TowerMode.W * 0.65), sy(-0.4))
        neon.roundRect(canvas, rect, u, Palette.accent2(theme), u * 0.3, alpha: 200, fillAlpha: 40)
    }

    private func drawFloor(
        _ canvas: Canvas, _ cx: Float, _ bottom: Float, _ color: Int, _ windows: Int, _ lobby: Bool, _ alpha: Int,
        moving: Bool = false
    ) {
        let fw = TowerMode.W * sc
        let fh = TowerMode.H * sc
        rect.set(cx - fw / 2, bottom - fh, cx + fw / 2, bottom)
        if theme.calm {
            drawCalmFloor(canvas, bottom, color, windows, lobby, alpha, moving)
            return
        }

        fill.color = Palette.shade(color, 0.18)
        fill.alpha = alpha
        canvas.drawRect(rect, fill)

        let padX = fw * 0.1
        let gapX = fw * 0.08
        let padTop = fh * 0.2
        let padBottom = fh * 0.12
        let gapY = fh * 0.12
        let ww = (fw - padX * 2 - gapX * 2) / 3
        let wh = (fh - padTop - padBottom - gapY) / 2
        let bleed = fw * 0.015
        let left0 = rect.left
        let top0 = rect.top
        for r in 0...1 {
            for c in 0...2 {
                let left = left0 + padX + Float(c) * (ww + gapX)
                let top = top0 + padTop + Float(r) * (wh + gapY)
                if lobby && r == 1 && c == 1 {
                    fill.color = Palette.lighten(color, 0.3)
                    fill.alpha = (Float(alpha) * 0.85).toInt()
                    canvas.drawRect(left, top - wh * 0.3, left + ww, bottom, fill)
                    continue
                }
                let lit = (windows & (1 << (r * 3 + c))) != 0
                if lit {
                    fill.color = color
                    fill.alpha = (Float(alpha) * 0.35).toInt()
                    canvas.drawRect(left - bleed, top - bleed, left + ww + bleed, top + wh + bleed, fill)
                    fill.color = Palette.lighten(color, 0.6)
                    fill.alpha = alpha
                } else {
                    fill.color = Palette.shade(color, 0.4)
                    fill.alpha = (Float(alpha) * 0.6).toInt()
                }
                canvas.drawRect(left, top, left + ww, top + wh, fill)
            }
        }

        host.neon.roundRect(canvas, rect, fw * 0.03, color, max(2, sc * 0.09), alpha: alpha)
        let roof = top0 + fh * 0.09
        host.neon.line(canvas, rect.left, roof, rect.right, roof, color, max(1, sc * 0.04), alpha: (Float(alpha) * 0.6).toInt())
    }

    /** Matte floor in the block color with soft window light and a hairline top edge. */
    private func drawCalmFloor(
        _ canvas: Canvas, _ bottom: Float, _ color: Int, _ windows: Int, _ lobby: Bool, _ alpha: Int, _ moving: Bool
    ) {
        let fw = rect.width()
        let fh = rect.height()
        fill.color = color
        fill.alpha = alpha
        canvas.drawRect(rect, fill)

        let padX = fw * 0.1
        let gapX = fw * 0.08
        let padTop = fh * 0.2
        let padBottom = fh * 0.12
        let gapY = fh * 0.12
        let ww = (fw - padX * 2 - gapX * 2) / 3
        let wh = (fh - padTop - padBottom - gapY) / 2
        for r in 0...1 {
            for c in 0...2 {
                let left = rect.left + padX + Float(c) * (ww + gapX)
                let top = rect.top + padTop + Float(r) * (wh + gapY)
                if lobby && r == 1 && c == 1 {
                    fill.color = Palette.shade(color, 0.72)
                    fill.alpha = (Float(alpha) * 0.9).toInt()
                    canvas.drawRect(left, top - wh * 0.3, left + ww, bottom, fill)
                    continue
                }
                if (windows & (1 << (r * 3 + c))) != 0 {
                    fill.color = windowLit
                    fill.alpha = Color.alpha(windowLit) * alpha / 255
                } else {
                    fill.color = Palette.shade(color, 0.86)
                    fill.alpha = (Float(alpha) * 0.6).toInt()
                }
                canvas.drawRect(left, top, left + ww, top + wh, fill)
            }
        }

        fill.color = Palette.lighten(color, moving ? 0.25 : 0.2)
        fill.alpha = alpha * (moving ? 140 : 120) / 255
        canvas.drawRect(rect.left, rect.top, rect.right, rect.top + max(1, sc * 0.03), fill)
    }

    private func drawCrane(_ canvas: Canvas) {
        let neon = host.neon
        let calm = theme.calm
        // Calm themes draw the crane as thin, quiet lines in the dim text color.
        let accent = calm ? theme.textDim : Palette.accent(theme)
        let accent2 = calm ? theme.textDim : Palette.accent2(theme)
        let ropeColor = calm ? theme.textDim : Palette.lighten(accent2, 0.5)
        let a: Float = calm ? 0.8 : 1
        let thin: Float = calm ? 0.7 : 1
        let top = pivotScreenY - u * 5
        let bottom = pivotScreenY - u * 1.2

        neon.line(canvas, 0, top, w, top, accent, u * 0.4 * thin, alpha: (210 * a).toInt())
        neon.line(canvas, 0, bottom, w, bottom, accent, u * 0.4 * thin, alpha: (210 * a).toInt())
        let step = u * 7
        let offset = ((camera.x * sc) % step + step) % step
        var x = -offset
        while x < w + step {
            neon.line(canvas, x, bottom, x + step / 2, top, accent, u * 0.22 * thin, alpha: (130 * a).toInt())
            neon.line(canvas, x + step / 2, top, x + step, bottom, accent, u * 0.22 * thin, alpha: (130 * a).toInt())
            x += step
        }

        let px = w / 2 + camera.shakeX
        rect.set(px - u * 5, bottom - u * 0.5, px + u * 5, bottom + u * 2.5)
        neon.roundRect(canvas, rect, u, accent2, u * 0.35 * thin, alpha: (255 * a).toInt(), fillAlpha: (90 * a).toInt())
        let ropeTop = rect.bottom

        if isOver || hook == .FALLING || hook == .EMPTY {
            let hookY = ropeTop + u * 4
            neon.line(canvas, px, ropeTop, px, hookY, ropeColor, u * 0.22 * thin, alpha: (200 * a).toInt())
            neon.dot(canvas, px, hookY, u * 0.8, accent2, alpha: (255 * a).toInt())
            return
        }

        let len = ropeLength()
        let theta = amp * sin(phase)
        let hx = camera.x + len * sin(theta)
        let hy = pivotY() - len * cos(theta)
        let hsx = sx(hx)
        let hsy = sy(hy)
        neon.line(canvas, px, ropeTop, hsx, hsy, ropeColor, u * 0.22 * thin, alpha: (220 * a).toInt())

        let moduleTop = sy(hy - TowerMode.HOOK_GAP)
        let half = TowerMode.W * sc / 2
        neon.line(canvas, hsx, hsy, hsx - half * 0.8, moduleTop, accent2, u * 0.15 * thin, alpha: (160 * a).toInt())
        neon.line(canvas, hsx, hsy, hsx + half * 0.8, moduleTop, accent2, u * 0.15 * thin, alpha: (160 * a).toInt())
        neon.dot(canvas, hsx, hsy, u * 0.8, accent2, alpha: (255 * a).toInt())
        drawFloor(
            canvas, hsx, sy(hy - TowerMode.HOOK_GAP - TowerMode.H), nextColor, nextWindows, floors.isEmpty, 255,
            moving: true
        )
    }

    func drawHud(_ canvas: Canvas, _ neon: Neon, _ u: Float, _ width: Float, _ height: Float) {
        let calm = theme.calm
        let heartColor = calm ? theme.danger : Neon.RED
        let lostColor = calm ? theme.textDim : Color.GRAY
        for i in 0..<TowerMode.LIVES {
            let alive = i < lives
            neon.heart(
                canvas, u * 7 + Float(i) * u * 8, height * 0.06 - u * 1.2, u * 2.6,
                alive ? heartColor : lostColor, alive
            )
        }

        let y = height * 0.155
        let cx = width / 2
        let half = u * 24
        let accent = Palette.accent(theme)
        let warn = calm ? theme.danger : Neon.AMBER
        neon.line(canvas, cx - half, y, cx + half, y, accent, u * 0.3, alpha: 110)
        neon.line(canvas, cx - half, y, cx - half * 0.72, y, warn, u * 0.4, alpha: 170)
        neon.line(canvas, cx + half * 0.72, y, cx + half, y, warn, u * 0.4, alpha: 170)
        neon.line(canvas, cx, y - u * 1.4, cx, y + u * 1.4, neon.textColor, u * 0.25, alpha: 160)

        let b = (shownBalance + sway * 0.25).coerceIn(-1.15, 1.15)
        let danger = min(1, abs(b))
        let color = calm ? ColorMath.mix(accent, theme.danger, danger) : Palette.hsv(140 - 100 * danger, 0.75, 1)
        let pulse: Float = danger > TowerMode.DANGER ? 0.75 + 0.25 * sin(clock * 6) : 1
        neon.dot(canvas, cx + b * half, y, u * 1.5, color, alpha: (255 * pulse).toInt())
        if danger > TowerMode.DANGER {
            let side = b > 0 ? "LEANING RIGHT" : "LEANING LEFT"
            neon.glowText(canvas, side, cx, y + u * 5, u * 3.2, neon.textColor, glow: warn, alpha: (255 * pulse).toInt())
        } else {
            neon.text(canvas, "BALANCE", cx, y + u * 5, u * 3.2, neon.textColor, alpha: 160)
        }
    }

    // MARK: - Constants

    private static let W: Float = 4
    private static let H: Float = 2.6
    private static let HOOK_GAP: Float = 0.4
    private static let GRAVITY: Float = 38
    /** Share of the swing velocity a released module keeps; full momentum is too hard to aim. */
    private static let MOMENTUM: Float = 0.55
    private static let LOWER_TIME: Float = 0.45
    private static let PERFECT_TOLERANCE: Float = 0.28
    /** Past half a module of overhang the module tips off the tower. */
    private static let FALL_OFF: Float = W * 0.5
    private static let FOUNDATION_HALF: Float = 0.6
    /** Most the top can ever shift sideways, however tall the tower is. */
    private static let MAX_SHIFT: Float = W * 0.6
    /** Height at which the full lean is reached; shorter towers lean proportionally less. */
    private static let BEND_HEIGHT: Float = H * 8
    private static let MAX_SWAY: Float = 0.35
    private static let SWAY_K: Float = 10
    private static let SWAY_D: Float = 2.6
    private static let SWAY_KICK: Float = 0.9
    private static let WOBBLE: Float = 0.04
    private static let ASSIST: Float = W * 0.12
    /** Height a free streak floor falls from. */
    private static let BONUS_DROP: Float = H * 2.5
    private static let DANGER: Float = 0.7
    private static let LIVES = 3
    private static let OVER_TIME: Float = 1.3
    private static let COLLAPSE_TIME: Float = 2.8
    /** Swing angle, in radians, at which a toppling part breaks into loose modules. */
    private static let BREAK_ANGLE: Float = 0.45
    /** Share of its landing speed a loose module bounces back with. */
    private static let BOUNCE: Float = 0.25
    /** Below this landing speed a module stops bouncing and rests. */
    private static let IMPACT_SPEED: Float = 4
    /** How quickly a module on the street stops sliding and spinning. */
    private static let GROUND_GRIP: Float = 5
    /** Shortest time between two impact sounds and knocks. */
    private static let IMPACT_GAP: Float = 0.07
    /** Pause between the last streak floor landing and the tower straightening. */
    private static let STRAIGHTEN_DELAY: Float = 0.15
    /** Delay between neighbouring floors as the straightening wave climbs. */
    private static let WAVE_STEP: Float = 0.03
    /** Longest the straightening wave takes to reach the top, however tall the tower. */
    private static let WAVE_TIME: Float = 0.6
    private static let MIN_ZOOM: Float = 0.15
    private static let NEON_FLASH = 28
    private static let CALM_FLASH = 18
    private static let WARM_WINDOW = 0xFFFFE3A3
    private static let GLASS_TINT = 0xFFF4F8FA
}
