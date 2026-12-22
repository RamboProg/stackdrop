import CoreGraphics

/**
 * Android `RectF`. A class (reference type) like on Android, because the Kotlin code keeps rects
 * as fields and mutates them with `set` while other objects hold on to them.
 */
final class RectF: Equatable {
    var left: Float
    var top: Float
    var right: Float
    var bottom: Float

    init() {
        left = 0
        top = 0
        right = 0
        bottom = 0
    }

    init(_ left: Float, _ top: Float, _ right: Float, _ bottom: Float) {
        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom
    }

    convenience init(_ r: RectF) { self.init(r.left, r.top, r.right, r.bottom) }

    func set(_ left: Float, _ top: Float, _ right: Float, _ bottom: Float) {
        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom
    }

    func set(_ r: RectF) { set(r.left, r.top, r.right, r.bottom) }

    func setEmpty() { set(0, 0, 0, 0) }

    func width() -> Float { right - left }
    func height() -> Float { bottom - top }
    func centerX() -> Float { (left + right) * 0.5 }
    func centerY() -> Float { (top + bottom) * 0.5 }
    func isEmpty() -> Bool { left >= right || top >= bottom }

    /** Android semantics: left/top inclusive, right/bottom exclusive, false for an empty rect. */
    func contains(_ x: Float, _ y: Float) -> Bool {
        left < right && top < bottom && x >= left && x < right && y >= top && y < bottom
    }

    func contains(_ r: RectF) -> Bool {
        left < right && top < bottom && left <= r.left && top <= r.top && right >= r.right && bottom >= r.bottom
    }

    func offset(_ dx: Float, _ dy: Float) {
        left += dx
        right += dx
        top += dy
        bottom += dy
    }

    func offsetTo(_ x: Float, _ y: Float) {
        right += x - left
        bottom += y - top
        left = x
        top = y
    }

    func inset(_ dx: Float, _ dy: Float) {
        left += dx
        top += dy
        right -= dx
        bottom -= dy
    }

    func intersects(_ l: Float, _ t: Float, _ r: Float, _ b: Float) -> Bool {
        left < r && l < right && top < b && t < bottom
    }

    func union(_ r: RectF) {
        if r.left >= r.right || r.top >= r.bottom { return }
        if left < right && top < bottom {
            left = min(left, r.left)
            top = min(top, r.top)
            right = max(right, r.right)
            bottom = max(bottom, r.bottom)
        } else {
            set(r)
        }
    }

    func union(_ x: Float, _ y: Float) {
        if x < left { left = x } else if x > right { right = x }
        if y < top { top = y } else if y > bottom { bottom = y }
    }

    var cg: CGRect {
        CGRect(x: CGFloat(left), y: CGFloat(top), width: CGFloat(right - left), height: CGFloat(bottom - top))
    }

    static func == (a: RectF, b: RectF) -> Bool {
        a.left == b.left && a.top == b.top && a.right == b.right && a.bottom == b.bottom
    }
}
