import Foundation

final class IsoRenderer {

    var cx: Float = 0
    var cy: Float = 0
    var camY: Float = 0
    var scale: Float = 1

    /** Matte faces and hairline edges instead of neon glass. */
    var calm = false

    private let path = Path()
    private let fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private let stroke: Paint = {
        let p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.style = .STROKE
        p.strokeJoin = .ROUND
        p.strokeCap = .ROUND
        return p
    }()

    init() {}

    func sx(_ x: Float, _ z: Float) -> Float { cx + (x - z) * IsoRenderer.COS30 * scale }

    func sy(_ x: Float, _ y: Float, _ z: Float) -> Float { cy + ((x + z) * IsoRenderer.SIN30 - (y - camY)) * scale }

    func isVisible(_ b: Block, _ screenHeight: Int) -> Bool {
        let top = sy(b.x, b.y + b.h, b.z)
        let bottom = sy(b.x + b.w, b.y, b.z + b.d)
        return top < Float(screenHeight) && bottom > 0
    }

    /**
     * Dark glassy faces with glowing neon edges in the block's color. In calm mode, [above] casts a
     * soft contact shadow on this block and [moving] gets a slightly brighter top edge.
     */
    func drawBlock(_ canvas: Canvas, _ b: Block, alpha: Int = 255, above: Block? = nil, moving: Bool = false) {
        if calm {
            drawMatte(canvas, b, alpha, above, moving)
            return
        }
        let x0 = b.x
        let z0 = b.z
        let y0 = b.y
        let x1 = b.x + b.w
        let z1 = b.z + b.d
        let y1 = b.y + b.h

        face(canvas, Palette.shade(b.color, 0.5), alpha, x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1)
        face(canvas, Palette.shade(b.color, 0.34), alpha, x1, y1, z0, x1, y1, z1, x1, y0, z1, x1, y0, z0)
        face(canvas, Palette.shade(b.color, 0.22), alpha, x0, y1, z1, x1, y1, z1, x1, y0, z1, x0, y0, z1)

        let e = max(1.5, scale * 0.08)
        let core = Palette.lighten(b.color, 0.45)

        rectPath(x0, z0, b.w, b.d, y1)
        glow(canvas, path, b.color, core, e, alpha)

        stroke.color = core
        stroke.strokeWidth = e * 0.8
        stroke.alpha = (Float(alpha) * 0.85).toInt()
        canvas.drawLine(sx(x1, z1), sy(x1, y1, z1), sx(x1, z1), sy(x1, y0, z1), stroke)

        stroke.color = b.color
        stroke.strokeWidth = e * 0.6
        stroke.alpha = (Float(alpha) * 0.5).toInt()
        canvas.drawLine(sx(x0, z1), sy(x0, y1, z1), sx(x0, z1), sy(x0, y0, z1), stroke)
        canvas.drawLine(sx(x1, z0), sy(x1, y1, z0), sx(x1, z0), sy(x1, y0, z0), stroke)
        canvas.drawLine(sx(x0, z1), sy(x0, y0, z1), sx(x1, z1), sy(x1, y0, z1), stroke)
        canvas.drawLine(sx(x1, z1), sy(x1, y0, z1), sx(x1, z0), sy(x1, y0, z0), stroke)
    }

    func strokeRect(_ canvas: Canvas, _ x: Float, _ z: Float, _ w: Float, _ d: Float, _ y: Float, _ color: Int, _ alpha: Int, _ width: Float) {
        rectPath(x, z, w, d, y)
        if calm {
            stroke.color = color
            stroke.strokeWidth = width * 0.6
            stroke.alpha = (Float(alpha) * 0.6).toInt()
            canvas.drawPath(path, stroke)
            return
        }
        glow(canvas, path, color, Palette.lighten(color, 0.5), width, alpha)
    }

    private func drawMatte(_ canvas: Canvas, _ b: Block, _ alpha: Int, _ above: Block?, _ moving: Bool) {
        let x0 = b.x
        let z0 = b.z
        let y0 = b.y
        let x1 = b.x + b.w
        let z1 = b.z + b.d
        let y1 = b.y + b.h

        face(canvas, b.color, alpha, x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1)
        face(canvas, Palette.shade(b.color, 0.70), alpha, x1, y1, z0, x1, y1, z1, x1, y0, z1, x1, y0, z0)
        face(canvas, Palette.shade(b.color, 0.84), alpha, x0, y1, z1, x1, y1, z1, x1, y0, z1, x0, y0, z1)
        if let above = above { contactShadow(canvas, b, above, alpha) }

        rectPath(x0, z0, b.w, b.d, y1)
        stroke.color = Palette.lighten(b.color, moving ? 0.25 : 0.2)
        stroke.strokeWidth = max(1, scale * 0.03)
        stroke.alpha = alpha * (moving ? 140 : 120) / 255
        canvas.drawPath(path, stroke)
    }

    /** Darkens the top of [b]'s visible sides where [above] sits flush with or overhangs them. */
    private func contactShadow(_ canvas: Canvas, _ b: Block, _ above: Block, _ alpha: Int) {
        let y1 = b.y + b.h
        let y0 = y1 - min(b.h, IsoRenderer.SHADOW_DEPTH)
        let a = alpha * IsoRenderer.SHADOW_ALPHA / 255
        let x1 = b.x + b.w
        let z1 = b.z + b.d

        if above.x + above.w >= x1 - IsoRenderer.EDGE {
            let za = max(b.z, above.z)
            let zb = min(z1, above.z + above.d)
            if zb > za { face(canvas, Color.BLACK, a, x1, y1, za, x1, y1, zb, x1, y0, zb, x1, y0, za) }
        }
        if above.z + above.d >= z1 - IsoRenderer.EDGE {
            let xa = max(b.x, above.x)
            let xb = min(x1, above.x + above.w)
            if xb > xa { face(canvas, Color.BLACK, a, xa, y1, z1, xb, y1, z1, xb, y0, z1, xa, y0, z1) }
        }
    }

    private func rectPath(_ x: Float, _ z: Float, _ w: Float, _ d: Float, _ y: Float) {
        path.reset()
        path.moveTo(sx(x, z), sy(x, y, z))
        path.lineTo(sx(x + w, z), sy(x + w, y, z))
        path.lineTo(sx(x + w, z + d), sy(x + w, y, z + d))
        path.lineTo(sx(x, z + d), sy(x, y, z + d))
        path.close()
    }

    private func glow(_ canvas: Canvas, _ p: Path, _ color: Int, _ core: Int, _ width: Float, _ alpha: Int) {
        stroke.color = color
        stroke.strokeWidth = width * 3.5
        stroke.alpha = (Float(alpha) * 0.2).toInt()
        canvas.drawPath(p, stroke)
        stroke.color = core
        stroke.strokeWidth = width
        stroke.alpha = alpha
        canvas.drawPath(p, stroke)
    }

    private func face(
        _ canvas: Canvas, _ color: Int, _ alpha: Int,
        _ ax: Float, _ ay: Float, _ az: Float,
        _ bx: Float, _ by: Float, _ bz: Float,
        _ qx: Float, _ qy: Float, _ qz: Float,
        _ dx: Float, _ dy: Float, _ dz: Float
    ) {
        path.reset()
        path.moveTo(sx(ax, az), sy(ax, ay, az))
        path.lineTo(sx(bx, bz), sy(bx, by, bz))
        path.lineTo(sx(qx, qz), sy(qx, qy, qz))
        path.lineTo(sx(dx, dz), sy(dx, dy, dz))
        path.close()
        fill.color = color
        fill.alpha = alpha
        canvas.drawPath(path, fill)
    }

    static let COS30: Float = Float(cos(PI / 6))
    static let SIN30: Float = 0.5
    private static let SHADOW_DEPTH: Float = 0.35
    private static let SHADOW_ALPHA = 26
    private static let EDGE: Float = 0.01
}
