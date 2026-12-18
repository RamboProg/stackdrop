import Foundation

final class StackMode: GameMode {

    let id = "stack"
    let title = "STACK"
    let endReason = "Just missed the stack"

    private(set) var score = 0
    private(set) var bestCombo = 0
    private(set) var isOver = false
    var gemsEarned: Int { perfects + score / 10 + streak.gems }
    var isFinished: Bool { isOver && overTime > StackMode.FALL_TIME }
    var runStats: RunStats {
        RunStats(
            score: score,
            durationMs: (playTime * 1000).toInt(),
            drops: drops,
            perfects: perfects,
            bestCombo: bestCombo,
            revived: revived
        )
    }

    private let host: ModeHost

    private let iso = IsoRenderer()
    private let camera = Camera()
    private let particles = Particles()
    private let streak = StreakBonus()

    private var tower: [Block] = []
    private var debris: [Debris] = []
    private var moving: Block?
    /** The free streak piece on its way down. */
    private var bonus: Block?
    private var axisX = false
    private var direction: Float = 1
    private var speed: Float = StackMode.START_SPEED
    private var theme: Theme = Palette.themes[0]

    private var combo = 0
    private var perfects = 0
    private var drops = 0
    private var playTime: Float = 0
    private var revived = false
    private var overTime: Float = 0
    private var drift: Float = 0

    private var width = 0
    private var height = 0
    private var baseScale: Float = 1

    init(_ host: ModeHost) {
        self.host = host
    }

    func resize(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
        baseScale = Float(width) * 0.6 / (StackMode.BASE * 2 * IsoRenderer.COS30)
    }

    func reset(_ theme: Theme) {
        self.theme = theme
        iso.calm = theme.calm
        particles.calm = theme.calm
        tower.removeAll()
        debris.removeAll()
        particles.clear()
        streak.reset()
        bonus = nil
        score = 0
        combo = 0
        bestCombo = 0
        perfects = 0
        drops = 0
        playTime = 0
        revived = false
        overTime = 0
        isOver = false
        speed = StackMode.START_SPEED
        axisX = false

        tower.append(
            Block(
                -StackMode.BASE / 2, -StackMode.BASE / 2, StackMode.BASE, StackMode.BASE,
                -StackMode.PEDESTAL_H, StackMode.PEDESTAL_H, Palette.blockColor(theme, 0)
            )
        )
        spawnNext()

        camera.targetY = StackMode.SLAB_H
        camera.targetZoom = 1
        camera.snap()
        drift = 0
    }

    func update(_ dt: Float) {
        if isOver {
            overTime += dt
        } else {
            playTime += dt
            if streak.active { updateStreak(dt) } else { moveSlab(dt) }
        }

        var i = 0
        while i < debris.count {
            let d = debris[i]
            d.update(dt)
            if !d.alive { debris.remove(at: i) } else { i += 1 }
        }

        particles.update(dt, width.toFloat())
        camera.update(dt)

        let target = (Palette.hueAt(theme, score) - theme.baseHue) * 0.3
        drift += (target - drift) * (1 - exp(-3 * dt))
    }

    func onTap() {
        if !isOver && !streak.active { drop() }
    }

    func canRevive() -> Bool { isOver && !revived }

    /** A fresh slab at the width of the last placed one; the missed slab keeps falling away. */
    func revive() {
        if !canRevive() { return }
        isOver = false
        overTime = 0
        revived = true
        combo = 0
        let top = tower[tower.count - 1]
        camera.targetZoom = 1
        camera.targetY = top.y + top.h + StackMode.SLAB_H
        spawnNext()
    }

    private func moveSlab(_ dt: Float) {
        guard let b = moving else { return }
        let top = tower[tower.count - 1]
        var offset = axisX ? b.x - top.x : b.z - top.z
        offset += direction * speed * dt
        if offset > StackMode.RANGE {
            offset = StackMode.RANGE
            direction = -1
        } else if offset < -StackMode.RANGE {
            offset = -StackMode.RANGE
            direction = 1
        }
        if axisX { b.x = top.x + offset } else { b.z = top.z + offset }
    }

    private func spawnNext() {
        let top = tower[tower.count - 1]
        axisX = !axisX
        direction = 1
        let b = Block(top.x, top.z, top.w, top.d, top.y + top.h, StackMode.SLAB_H, Palette.blockColor(theme, score + 1))
        if axisX { b.x = top.x - StackMode.RANGE } else { b.z = top.z - StackMode.RANGE }
        moving = b
    }

    private func drop() {
        guard let b = moving else { return }
        drops += 1
        let top = tower[tower.count - 1]
        let delta = axisX ? b.x - top.x : b.z - top.z
        let size = axisX ? top.w : top.d

        if abs(delta) <= StackMode.PERFECT_TOLERANCE {
            if axisX { b.x = top.x } else { b.z = top.z }
            combo += 1
            perfects += 1
            bestCombo = max(bestCombo, combo)
            let grew = combo >= StackMode.GROW_COMBO && grow(b)
            let streaking = StreakBonus.completes(combo)
            if streaking { streak.start() }

            host.sound.play(SoundManager.PERFECT, rate: perfectPitch(combo))
            if grew { host.sound.play(SoundManager.UNLOCK, rate: 1.2, volume: 0.6) }
            host.haptics.perfect(combo)
            let glow = Palette.lighten(b.color, 0.4)
            if theme.calm {
                particles.ripple(b, 1, glow)
                particles.motes(b, host.particles(theme, 6), glow)
            } else {
                particles.ripple(b, 1 + min(combo, 3), glow)
                particles.burst(b, host.particles(theme, 14 + min(combo, 10) * 2), glow)
            }

            let label = combo == 1 ? "PERFECT" : "PERFECT x\(combo)"
            let text: String
            if streaking {
                text = "\(label)  STREAK!"
            } else if grew {
                text = "\(label)  GROW!"
            } else {
                text = label
            }
            host.hud.showCombo(text)
            place(b)
            return
        }

        let overlap = size - abs(delta)
        if overlap <= 0 {
            miss(b, delta)
            return
        }

        combo = 0
        let cut = abs(delta)
        if axisX {
            let newX = max(b.x, top.x)
            let piece = delta > 0
                ? Block(newX + overlap, b.z, cut, b.d, b.y, b.h, b.color)
                : Block(b.x, b.z, cut, b.d, b.y, b.h, b.color)
            b.x = newX
            b.w = overlap
            debris.append(Debris(piece, delta.signF * StackMode.DEBRIS_PUSH, 0))
        } else {
            let newZ = max(b.z, top.z)
            let piece = delta > 0
                ? Block(b.x, newZ + overlap, b.w, cut, b.y, b.h, b.color)
                : Block(b.x, b.z, b.w, cut, b.y, b.h, b.color)
            b.z = newZ
            b.d = overlap
            debris.append(Debris(piece, 0, delta.signF * StackMode.DEBRIS_PUSH))
        }

        host.sound.play(SoundManager.DROP, rate: 1, volume: 0.8)
        let sliceRate: Float = 0.9 + cut / size * 0.4
        host.sound.play(SoundManager.SLICE, rate: sliceRate, volume: 0.6)
        host.haptics.land()
        camera.shake(Float(width) * 0.003 * host.shakeScale(theme), 0.1)
        place(b)
    }

    private func grow(_ b: Block) -> Bool {
        var grew = false
        if b.w < StackMode.BASE {
            let g = min(StackMode.GROW_AMOUNT, StackMode.BASE - b.w)
            b.x -= g / 2
            b.w += g
            grew = true
        }
        if b.d < StackMode.BASE {
            let g = min(StackMode.GROW_AMOUNT, StackMode.BASE - b.d)
            b.z -= g / 2
            b.d += g
            grew = true
        }
        return grew
    }

    private func place(_ b: Block) {
        tower.append(b)
        moving = nil
        score += 1
        speed = min(StackMode.MAX_SPEED, StackMode.START_SPEED + Float(score) * StackMode.SPEED_STEP)
        camera.targetY = b.y + b.h + StackMode.SLAB_H
        host.hud.onScore()
        if streak.active { bonus = bonusPiece() } else { spawnNext() }
    }

    /** A free piece exactly on top of the last one, starting [BONUS_DROP] above it. */
    private func bonusPiece() -> Block {
        let top = tower[tower.count - 1]
        return Block(
            top.x, top.z, top.w, top.d, top.y + top.h + StackMode.BONUS_DROP,
            StackMode.SLAB_H, Palette.blockColor(theme, score + 1)
        )
    }

    private func updateStreak(_ dt: Float) {
        guard let b = bonus else { return }
        let landed = streak.update(dt)
        let top = tower[tower.count - 1]
        let rest = top.y + top.h
        if landed < 0 {
            b.y = rest + (1 - streak.fall) * StackMode.BONUS_DROP
            return
        }
        b.y = rest
        bonus = nil
        let last = !streak.active
        host.streakLanded(landed)
        if last { host.streakDone() }
        let glow = Palette.lighten(b.color, 0.4)
        if theme.calm {
            particles.ripple(b, last ? 3 : 1, glow)
            particles.motes(b, host.particles(theme, last ? 14 : 4), glow)
        } else {
            particles.ripple(b, last ? 4 : 2, glow)
            particles.burst(b, host.particles(theme, last ? 36 : 10), glow)
        }
        if last {
            host.hud.showCombo("+\(StreakBonus.STACKS) STACKS  +\(StreakBonus.GEMS) GEMS")
            camera.shake(Float(width) * 0.005 * host.shakeScale(theme), 0.15)
        }
        place(b)
    }

    private func miss(_ b: Block, _ delta: Float) {
        moving = nil
        combo = 0
        if axisX {
            debris.append(Debris(b, delta.signF * StackMode.DEBRIS_PUSH, 0))
        } else {
            debris.append(Debris(b, 0, delta.signF * StackMode.DEBRIS_PUSH))
        }

        host.sound.play(SoundManager.FAIL, rate: 1, volume: 0.5)
        host.haptics.soft()
        camera.shake(Float(width) * 0.008 * host.shakeScale(theme), 0.2)

        let last = tower[tower.count - 1]
        let towerTop = last.y + last.h
        let towerPx = (towerTop + StackMode.BASE * 1.2) * baseScale
        camera.targetZoom = (Float(height) * 0.5 / towerPx).coerceIn(StackMode.MIN_ZOOM, 1)
        camera.targetY = towerTop * 0.5
        isOver = true
        overTime = 0
    }

    func render(_ canvas: Canvas, _ time: Float) {
        if width == 0 { return }
        let rise = (camera.y - StackMode.SLAB_H) * baseScale * camera.zoom
        host.backdrop.draw(canvas, theme, drift, Float(height) * 0.74 + rise * 0.45, time)

        iso.cx = Float(width) / 2 + camera.shakeX
        iso.cy = Float(height) * 0.45 + camera.shakeY
        iso.camY = camera.y
        iso.scale = baseScale * camera.zoom

        let top = tower[tower.count - 1]
        let depthRef = top.x + top.w / 2 + top.z + top.d / 2

        for d in debris where d.depth < depthRef { d.draw(canvas, iso) }
        for i in tower.indices {
            let b = tower[i]
            if iso.isVisible(b, height) { iso.drawBlock(canvas, b, above: tower.getOrNull(i + 1)) }
        }
        if let m = moving { iso.drawBlock(canvas, m, moving: true) }
        if let p = bonus { iso.drawBlock(canvas, p, moving: true) }
        particles.drawWorld(canvas, iso)
        for d in debris where d.depth >= depthRef { d.draw(canvas, iso) }
        particles.drawScreen(canvas)
    }

    func drawHud(_ canvas: Canvas, _ neon: Neon, _ u: Float, _ width: Float, _ height: Float) {}

    private static let BASE: Float = 10
    private static let SLAB_H: Float = 1
    private static let PEDESTAL_H: Float = 60
    private static let RANGE: Float = 14
    private static let PERFECT_TOLERANCE: Float = 0.28
    private static let START_SPEED: Float = 11
    private static let SPEED_STEP: Float = 0.3
    private static let MAX_SPEED: Float = 24
    private static let GROW_COMBO = 8
    private static let GROW_AMOUNT: Float = 0.7
    private static let DEBRIS_PUSH: Float = 3
    /** Height in slabs a free streak piece falls from. */
    private static let BONUS_DROP: Float = 3
    private static let FALL_TIME: Float = 1.1
    private static let MIN_ZOOM: Float = 0.08
}
