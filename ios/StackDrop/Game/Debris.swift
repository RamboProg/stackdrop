import Foundation

final class Debris {
    private let block: Block
    private let vx: Float
    private let vz: Float

    private var vy: Float = 0
    private var rotation: Float = 0
    private var age: Float = 0

    // On screen, +x pieces fall to the right and +z pieces fall to the left.
    private let spin: Float

    var alive: Bool { age < Debris.LIFETIME }
    var depth: Float { block.x + block.w / 2 + block.z + block.d / 2 }

    init(_ block: Block, _ vx: Float, _ vz: Float) {
        self.block = block
        self.vx = vx
        self.vz = vz
        self.spin = (vx > 0 || vz < 0 ? Float(1) : Float(-1)) * (50 + KRandom.nextFloat() * 80)
    }

    func update(_ dt: Float) {
        age += dt
        vy -= Debris.GRAVITY * dt
        block.x += vx * dt
        block.z += vz * dt
        block.y += vy * dt
        rotation += spin * dt
    }

    func draw(_ canvas: Canvas, _ iso: IsoRenderer) {
        let cx = block.x + block.w / 2
        let cz = block.z + block.d / 2
        let px = iso.sx(cx, cz)
        let py = iso.sy(cx, block.y + block.h / 2, cz)
        let alpha = (255 * (1 - age / Debris.LIFETIME)).toInt().coerceIn(0, 255)
        canvas.save()
        canvas.rotate(rotation, px, py)
        iso.drawBlock(canvas, block, alpha: alpha)
        canvas.restore()
    }

    private static let GRAVITY: Float = 40
    private static let LIFETIME: Float = 2
}
