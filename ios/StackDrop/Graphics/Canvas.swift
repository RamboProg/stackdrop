import CoreGraphics
import CoreText
import Foundation

/**
 * Android `android.graphics.Canvas` on top of a y-down `CGContext`. Angles are in degrees and
 * positive rotation is clockwise on screen, as on Android.
 *
 * A canvas is made either by GameView for the screen (`Canvas(ctx, width:, height:, ...)`) or
 * for an offscreen bitmap (`Canvas(bitmap)`).
 */
final class Canvas {
    let ctx: CGContext
    private(set) var width: Int
    private(set) var height: Int

    /** Bitmap being drawn into, so its cached image is dropped after each draw. */
    private weak var target: Bitmap?

    /** Device pixels per base-space unit (the screen scale for view contexts, 1 for bitmaps). Core Graphics takes shadow sizes in base space. */
    private let baseScale: CGFloat

    /** True when the context's base space is y-down (UIKit view contexts); bitmaps are y-up. */
    private let baseYDown: Bool

    /** One entry per save(): true when that save opened a transparency layer. */
    private var stack: [Bool] = []

    init(_ ctx: CGContext, width: Int, height: Int, baseScale: CGFloat, baseYDown: Bool) {
        self.ctx = ctx
        self.width = width
        self.height = height
        self.baseScale = baseScale
        self.baseYDown = baseYDown
    }

    /** Android `Canvas(bitmap)`. */
    convenience init(_ bitmap: Bitmap) {
        self.init(bitmap.context, width: bitmap.width, height: bitmap.height, baseScale: 1, baseYDown: false)
        target = bitmap
    }

    // MARK: State

    @discardableResult
    func save() -> Int {
        ctx.saveGState()
        stack.append(false)
        return stack.count
    }

    func restore() {
        guard let layer = stack.popLast() else { return }
        if layer { ctx.endTransparencyLayer() }
        ctx.restoreGState()
    }

    /** Count as Android reports it: 1 with nothing saved. */
    func getSaveCount() -> Int { stack.count + 1 }

    func restoreToCount(_ count: Int) {
        while stack.count + 1 > max(1, count) { restore() }
    }

    @discardableResult
    func saveLayerAlpha(_ l: Float, _ t: Float, _ r: Float, _ b: Float, _ alpha: Int) -> Int {
        ctx.saveGState()
        ctx.setAlpha(CGFloat(alpha.coerceIn(0, 255)) / 255)
        ctx.beginTransparencyLayer(in: CGRect(x: CGFloat(l), y: CGFloat(t), width: CGFloat(r - l), height: CGFloat(b - t)), auxiliaryInfo: nil)
        stack.append(true)
        return stack.count
    }

    @discardableResult
    func saveLayerAlpha(_ bounds: RectF?, _ alpha: Int) -> Int {
        if let b = bounds { return saveLayerAlpha(b.left, b.top, b.right, b.bottom, alpha) }
        return saveLayerAlpha(0, 0, Float(width), Float(height), alpha)
    }

    /** Android `saveLayer(bounds, paint)`: only the paint's alpha is honored. */
    @discardableResult
    func saveLayer(_ bounds: RectF?, _ paint: Paint?) -> Int { saveLayerAlpha(bounds, paint?.alpha ?? 255) }

    func translate(_ dx: Float, _ dy: Float) { ctx.translateBy(x: CGFloat(dx), y: CGFloat(dy)) }

    func scale(_ sx: Float, _ sy: Float) { ctx.scaleBy(x: CGFloat(sx), y: CGFloat(sy)) }

    func scale(_ sx: Float, _ sy: Float, _ px: Float, _ py: Float) {
        translate(px, py)
        scale(sx, sy)
        translate(-px, -py)
    }

    func rotate(_ degrees: Float) { ctx.rotate(by: CGFloat(degrees) * .pi / 180) }

    func rotate(_ degrees: Float, _ px: Float, _ py: Float) {
        translate(px, py)
        rotate(degrees)
        translate(-px, -py)
    }

    func skew(_ sx: Float, _ sy: Float) {
        ctx.concatenate(CGAffineTransform(a: 1, b: CGFloat(sy), c: CGFloat(sx), d: 1, tx: 0, ty: 0))
    }

    @discardableResult
    func clipRect(_ l: Float, _ t: Float, _ r: Float, _ b: Float) -> Bool {
        ctx.clip(to: CGRect(x: CGFloat(l), y: CGFloat(t), width: CGFloat(max(0, r - l)), height: CGFloat(max(0, b - t))))
        return r > l && b > t
    }

    @discardableResult
    func clipRect(_ r: RectF) -> Bool { clipRect(r.left, r.top, r.right, r.bottom) }

    @discardableResult
    func clipPath(_ path: Path) -> Bool {
        ctx.addPath(path.cg)
        ctx.clip(using: path.fillType == .EVEN_ODD ? .evenOdd : .winding)
        return true
    }

    // MARK: Shapes

    func drawColor(_ color: Int) {
        ctx.saveGState()
        ctx.setFillColor(Color.cg(color))
        ctx.fill(ctx.boundingBoxOfClipPath)
        ctx.restoreGState()
        target?.invalidate()
    }

    func drawColor(_ color: Int, _ mode: PorterDuff.Mode) {
        ctx.saveGState()
        ctx.setBlendMode(PorterDuffXfermode(mode).blendMode)
        ctx.setFillColor(Color.cg(color))
        ctx.fill(ctx.boundingBoxOfClipPath)
        ctx.restoreGState()
        target?.invalidate()
    }

    func drawPaint(_ paint: Paint) {
        let box = ctx.boundingBoxOfClipPath
        draw(CGPath(rect: box, transform: nil), paint, forceFill: true)
    }

    func drawRect(_ l: Float, _ t: Float, _ r: Float, _ b: Float, _ paint: Paint) {
        guard r > l, b > t else { return }
        draw(CGPath(rect: CGRect(x: CGFloat(l), y: CGFloat(t), width: CGFloat(r - l), height: CGFloat(b - t)), transform: nil), paint)
    }

    func drawRect(_ r: RectF, _ paint: Paint) { drawRect(r.left, r.top, r.right, r.bottom, paint) }

    func drawRoundRect(_ r: RectF, _ rx: Float, _ ry: Float, _ paint: Paint) {
        guard r.right > r.left, r.bottom > r.top else { return }
        draw(Path.roundRect(r, rx, ry), paint)
    }

    func drawRoundRect(_ l: Float, _ t: Float, _ r: Float, _ b: Float, _ rx: Float, _ ry: Float, _ paint: Paint) {
        drawRoundRect(RectF(l, t, r, b), rx, ry, paint)
    }

    func drawCircle(_ cx: Float, _ cy: Float, _ radius: Float, _ paint: Paint) {
        guard radius > 0 else { return }
        draw(CGPath(ellipseIn: CGRect(x: CGFloat(cx - radius), y: CGFloat(cy - radius), width: CGFloat(radius * 2), height: CGFloat(radius * 2)), transform: nil), paint)
    }

    func drawOval(_ r: RectF, _ paint: Paint) {
        guard r.right > r.left, r.bottom > r.top else { return }
        draw(CGPath(ellipseIn: r.cg, transform: nil), paint)
    }

    func drawOval(_ l: Float, _ t: Float, _ r: Float, _ b: Float, _ paint: Paint) { drawOval(RectF(l, t, r, b), paint) }

    func drawArc(_ oval: RectF, _ startAngle: Float, _ sweepAngle: Float, _ useCenter: Bool, _ paint: Paint) {
        let arc = Path.arc(oval, startAngle, sweepAngle, startNew: true)
        if useCenter {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: CGFloat(oval.centerX()), y: CGFloat(oval.centerY())))
            p.addLine(to: Path.point(on: oval, angle: startAngle))
            arc.applyWithBlock { el in
                let e = el.pointee
                switch e.type {
                case .addLineToPoint: p.addLine(to: e.points[0])
                case .addQuadCurveToPoint: p.addQuadCurve(to: e.points[1], control: e.points[0])
                case .addCurveToPoint: p.addCurve(to: e.points[2], control1: e.points[0], control2: e.points[1])
                default: break
                }
            }
            p.closeSubpath()
            draw(p, paint)
        } else {
            draw(arc, paint)
        }
    }

    /** Lines are always stroked, whatever the paint's style, as on Android. */
    func drawLine(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ paint: Paint) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: CGFloat(x0), y: CGFloat(y0)))
        p.addLine(to: CGPoint(x: CGFloat(x1), y: CGFloat(y1)))
        draw(p, paint, forceStroke: true)
    }

    func drawLines(_ pts: [Float], _ paint: Paint) {
        var i = 0
        while i + 3 < pts.count {
            drawLine(pts[i], pts[i + 1], pts[i + 2], pts[i + 3], paint)
            i += 4
        }
    }

    func drawPoint(_ x: Float, _ y: Float, _ paint: Paint) {
        let w = max(paint.strokeWidth, 1)
        if paint.strokeCap == .ROUND {
            let f = Paint(paint)
            f.style = .FILL
            drawCircle(x, y, w / 2, f)
        } else {
            let f = Paint(paint)
            f.style = .FILL
            drawRect(x - w / 2, y - w / 2, x + w / 2, y + w / 2, f)
        }
    }

    func drawPath(_ path: Path, _ paint: Paint) {
        if path.cg.isEmpty { return }
        draw(path.cg, paint, evenOdd: path.fillType == .EVEN_ODD)
    }

    // MARK: Bitmaps

    func drawBitmap(_ bitmap: Bitmap, _ left: Float, _ top: Float, _ paint: Paint?) {
        drawBitmap(bitmap, nil, RectF(left, top, left + Float(bitmap.width), top + Float(bitmap.height)), paint)
    }

    /** [src] in bitmap pixels; null draws the whole bitmap into [dst]. */
    func drawBitmap(_ bitmap: Bitmap, _ src: RectF?, _ dst: RectF, _ paint: Paint?) {
        guard var img = bitmap.image() else { return }
        if let s = src, let cropped = img.cropping(to: s.cg) { img = cropped }
        ctx.saveGState()
        applyCommon(paint)
        ctx.interpolationQuality = (paint?.isFilterBitmap ?? false) ? .medium : .none
        if let p = paint, p.alpha < 255 { ctx.setAlpha(CGFloat(p.alpha) / 255) }
        // Images draw y-up; flip locally so the bitmap lands upright in this y-down canvas.
        ctx.translateBy(x: CGFloat(dst.left), y: CGFloat(dst.bottom))
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: CGFloat(dst.width()), height: CGFloat(dst.height())))
        ctx.restoreGState()
        target?.invalidate()
    }

    // MARK: Text

    /** [y] is the baseline; [x] is the left, centre or right edge per `paint.textAlign`. */
    func drawText(_ text: String, _ x: Float, _ y: Float, _ paint: Paint) {
        if text.isEmpty { return }
        let line = paint.line(text)
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        var px = CGFloat(x)
        switch paint.textAlign {
        case .LEFT: break
        case .CENTER: px -= w / 2
        case .RIGHT: px -= w
        }
        ctx.saveGState()
        applyCommon(paint)
        ctx.setFillColor(Color.cg(paint.color))
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: px, y: CGFloat(y))
        CTLineDraw(line, ctx)
        ctx.restoreGState()
        target?.invalidate()
    }

    // MARK: Core

    private func applyCommon(_ paint: Paint?) {
        guard let paint = paint else { return }
        ctx.setShouldAntialias(paint.isAntiAlias)
        if let x = paint.xfermode { ctx.setBlendMode(x.blendMode) }
        if paint.shadowRadius > 0 {
            // Android scales the shadow with the canvas matrix; Core Graphics takes it in base space.
            let t = ctx.ctm
            let s = sqrt(abs(t.a * t.d - t.b * t.c)) / max(baseScale, 0.0001)
            let sa = Color.alpha(paint.shadowColor)
            let shadowAlpha = sa == 255 ? paint.alpha : sa
            let color = Color.cg((paint.shadowColor & 0x00FF_FFFF) | (shadowAlpha << 24))
            let dy = CGFloat(paint.shadowDy) * s
            ctx.setShadow(
                offset: CGSize(width: CGFloat(paint.shadowDx) * s, height: baseYDown ? dy : -dy),
                blur: CGFloat(paint.shadowRadius) * 1.15 * s,
                color: color
            )
        }
    }

    private func draw(_ path: CGPath, _ paint: Paint, forceFill: Bool = false, forceStroke: Bool = false, evenOdd: Bool = false) {
        let style: Paint.Style = forceStroke ? .STROKE : (forceFill ? .FILL : paint.style)
        ctx.saveGState()
        applyCommon(paint)
        if style == .FILL || style == .FILL_AND_STROKE { fill(path, paint, evenOdd) }
        if style == .STROKE || style == .FILL_AND_STROKE { stroke(path, paint) }
        ctx.restoreGState()
        target?.invalidate()
    }

    private func fill(_ path: CGPath, _ paint: Paint, _ evenOdd: Bool) {
        let rule: CGPathFillRule = evenOdd ? .evenOdd : .winding
        if let shader = paint.shader {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip(using: rule)
            ctx.setAlpha(CGFloat(paint.alpha) / 255)
            shader.draw(ctx)
            ctx.restoreGState()
        } else {
            ctx.setFillColor(Color.cg(paint.color))
            ctx.addPath(path)
            ctx.fillPath(using: rule)
        }
    }

    private func stroke(_ path: CGPath, _ paint: Paint) {
        let lw = paint.strokeWidth > 0 ? CGFloat(paint.strokeWidth) : 1
        ctx.setLineWidth(lw)
        ctx.setLineCap(paint.cgCap)
        ctx.setLineJoin(paint.cgJoin)
        ctx.setMiterLimit(CGFloat(paint.strokeMiter))
        if let shader = paint.shader {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.replacePathWithStrokedPath()
            ctx.clip()
            ctx.setAlpha(CGFloat(paint.alpha) / 255)
            shader.draw(ctx)
            ctx.restoreGState()
        } else {
            ctx.setStrokeColor(Color.cg(paint.color))
            ctx.addPath(path)
            ctx.strokePath()
        }
    }
}
