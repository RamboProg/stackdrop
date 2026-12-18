import CoreGraphics

/** Android `android.graphics.Path`, backed by a `CGMutablePath`. Angles are degrees, clockwise on screen. */
final class Path {
    enum Direction { case CW, CCW }
    enum FillType { case WINDING, EVEN_ODD }

    private(set) var cg = CGMutablePath()
    var fillType: FillType = .WINDING

    init() {}

    init(_ src: Path) {
        cg = src.cg.mutableCopy() ?? CGMutablePath()
        fillType = src.fillType
    }

    func reset() {
        cg = CGMutablePath()
        fillType = .WINDING
    }

    /** Android `rewind()`: same as reset here. */
    func rewind() { reset() }

    func isEmpty() -> Bool { cg.isEmpty }

    func moveTo(_ x: Float, _ y: Float) { cg.move(to: CGPoint(x: CGFloat(x), y: CGFloat(y))) }

    func rMoveTo(_ dx: Float, _ dy: Float) {
        let p = cg.isEmpty ? .zero : cg.currentPoint
        cg.move(to: CGPoint(x: p.x + CGFloat(dx), y: p.y + CGFloat(dy)))
    }

    func lineTo(_ x: Float, _ y: Float) {
        ensureStart()
        cg.addLine(to: CGPoint(x: CGFloat(x), y: CGFloat(y)))
    }

    func rLineTo(_ dx: Float, _ dy: Float) {
        ensureStart()
        let p = cg.currentPoint
        cg.addLine(to: CGPoint(x: p.x + CGFloat(dx), y: p.y + CGFloat(dy)))
    }

    func quadTo(_ x1: Float, _ y1: Float, _ x2: Float, _ y2: Float) {
        ensureStart()
        cg.addQuadCurve(to: CGPoint(x: CGFloat(x2), y: CGFloat(y2)), control: CGPoint(x: CGFloat(x1), y: CGFloat(y1)))
    }

    func cubicTo(_ x1: Float, _ y1: Float, _ x2: Float, _ y2: Float, _ x3: Float, _ y3: Float) {
        ensureStart()
        cg.addCurve(
            to: CGPoint(x: CGFloat(x3), y: CGFloat(y3)),
            control1: CGPoint(x: CGFloat(x1), y: CGFloat(y1)),
            control2: CGPoint(x: CGFloat(x2), y: CGFloat(y2))
        )
    }

    func close() { if !cg.isEmpty { cg.closeSubpath() } }

    func addRect(_ l: Float, _ t: Float, _ r: Float, _ b: Float, _ dir: Direction = .CW) {
        cg.addRect(CGRect(x: CGFloat(min(l, r)), y: CGFloat(min(t, b)), width: CGFloat(abs(r - l)), height: CGFloat(abs(b - t))))
    }

    func addRect(_ rect: RectF, _ dir: Direction = .CW) { addRect(rect.left, rect.top, rect.right, rect.bottom, dir) }

    func addCircle(_ cx: Float, _ cy: Float, _ r: Float, _ dir: Direction = .CW) {
        guard r > 0 else { return }
        cg.addEllipse(in: CGRect(x: CGFloat(cx - r), y: CGFloat(cy - r), width: CGFloat(2 * r), height: CGFloat(2 * r)))
    }

    func addOval(_ rect: RectF, _ dir: Direction = .CW) { cg.addEllipse(in: rect.cg) }

    func addRoundRect(_ rect: RectF, _ rx: Float, _ ry: Float, _ dir: Direction = .CW) {
        cg.addPath(Path.roundRect(rect, rx, ry))
    }

    /** Android `addArc(oval, startAngle, sweepAngle)`: starts a new contour. */
    func addArc(_ oval: RectF, _ startAngle: Float, _ sweepAngle: Float) {
        cg.addPath(Path.arc(oval, startAngle, sweepAngle, startNew: true))
    }

    /** Android `arcTo(oval, start, sweep, forceMoveTo)`. */
    func arcTo(_ oval: RectF, _ startAngle: Float, _ sweepAngle: Float, _ forceMoveTo: Bool = false) {
        let arc = Path.arc(oval, startAngle, sweepAngle, startNew: forceMoveTo || cg.isEmpty)
        if forceMoveTo || cg.isEmpty {
            cg.addPath(arc)
        } else {
            // Continue the current contour: line to the arc's first point, then follow it.
            let start = Path.point(on: oval, angle: startAngle)
            let target = cg
            target.addLine(to: start)
            arc.applyWithBlock { el in
                let e = el.pointee
                switch e.type {
                case .moveToPoint: break
                case .addLineToPoint: target.addLine(to: e.points[0])
                case .addQuadCurveToPoint: target.addQuadCurve(to: e.points[1], control: e.points[0])
                case .addCurveToPoint: target.addCurve(to: e.points[2], control1: e.points[0], control2: e.points[1])
                case .closeSubpath: target.closeSubpath()
                @unknown default: break
                }
            }
        }
    }

    func addPath(_ src: Path) { cg.addPath(src.cg) }

    func addPath(_ src: Path, _ dx: Float, _ dy: Float) {
        cg.addPath(src.cg, transform: CGAffineTransform(translationX: CGFloat(dx), y: CGFloat(dy)))
    }

    func offset(_ dx: Float, _ dy: Float) {
        let t = CGAffineTransform(translationX: CGFloat(dx), y: CGFloat(dy))
        let moved = CGMutablePath()
        moved.addPath(cg, transform: t)
        cg = moved
    }

    func computeBounds(_ out: RectF, _ exact: Bool = true) {
        let b = cg.isEmpty ? .zero : cg.boundingBoxOfPath
        out.set(Float(b.minX), Float(b.minY), Float(b.maxX), Float(b.maxY))
    }

    private func ensureStart() { if cg.isEmpty { cg.move(to: .zero) } }

    // MARK: Shared geometry

    static func point(on oval: RectF, angle: Float) -> CGPoint {
        let a = CGFloat(angle) * .pi / 180
        return CGPoint(
            x: CGFloat(oval.centerX()) + CGFloat(oval.width() / 2) * cos(a),
            y: CGFloat(oval.centerY()) + CGFloat(oval.height() / 2) * sin(a)
        )
    }

    /**
     * An arc of the ellipse in [oval]. In the y-down coordinate system an increasing angle runs
     * clockwise on screen, matching Android.
     */
    static func arc(_ oval: RectF, _ startAngle: Float, _ sweepAngle: Float, startNew: Bool) -> CGMutablePath {
        let p = CGMutablePath()
        let rx = CGFloat(oval.width() / 2)
        let ry = CGFloat(oval.height() / 2)
        guard rx > 0, ry > 0 else { return p }
        let sweep = CGFloat(max(-360, min(360, sweepAngle))) * .pi / 180
        let start = CGFloat(startAngle) * .pi / 180
        // Unit circle arc, scaled into the oval.
        let t = CGAffineTransform(translationX: CGFloat(oval.centerX()), y: CGFloat(oval.centerY())).scaledBy(x: rx, y: ry)
        p.move(to: CGPoint(x: cos(start), y: sin(start)), transform: t)
        p.addRelativeArc(center: .zero, radius: 1, startAngle: start, delta: sweep, transform: t)
        return p
    }

    static func roundRect(_ rect: RectF, _ rx: Float, _ ry: Float) -> CGPath {
        let r = rect.cg.standardized
        let cw = max(0, min(CGFloat(rx), r.width / 2))
        let ch = max(0, min(CGFloat(ry), r.height / 2))
        if cw <= 0 || ch <= 0 { return CGPath(rect: r, transform: nil) }
        return CGPath(roundedRect: r, cornerWidth: cw, cornerHeight: ch, transform: nil)
    }
}
