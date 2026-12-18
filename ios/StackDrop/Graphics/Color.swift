import CoreGraphics
import Foundation

/**
 * Android `android.graphics.Color`. Colors are plain `Int`s holding 0xAARRGGBB. Unlike Kotlin's
 * 32-bit Int they are never negative here, so `0xFF0E0C18` needs no `.toInt()`.
 */
enum Color {
    static let BLACK = 0xFF000000
    static let DKGRAY = 0xFF444444
    static let GRAY = 0xFF888888
    static let LTGRAY = 0xFFCCCCCC
    static let WHITE = 0xFFFFFFFF
    static let RED = 0xFFFF0000
    static let GREEN = 0xFF00FF00
    static let BLUE = 0xFF0000FF
    static let YELLOW = 0xFFFFFF00
    static let CYAN = 0xFF00FFFF
    static let MAGENTA = 0xFFFF00FF
    static let TRANSPARENT = 0

    static func alpha(_ c: Int) -> Int { (c >> 24) & 0xFF }
    static func red(_ c: Int) -> Int { (c >> 16) & 0xFF }
    static func green(_ c: Int) -> Int { (c >> 8) & 0xFF }
    static func blue(_ c: Int) -> Int { c & 0xFF }

    static func argb(_ a: Int, _ r: Int, _ g: Int, _ b: Int) -> Int {
        ((a & 0xFF) << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF)
    }

    static func rgb(_ r: Int, _ g: Int, _ b: Int) -> Int { argb(255, r, g, b) }

    /** Android `Color.HSVToColor(hsv)`: hsv = [hue 0..360, sat 0..1, value 0..1]. */
    static func HSVToColor(_ hsv: [Float]) -> Int { HSVToColor(255, hsv) }

    static func HSVToColor(_ alpha: Int, _ hsv: [Float]) -> Int {
        // Same integer rounding as Skia's SkHSVToColor, which Android uses.
        let hue = ((hsv[0] % 360) + 360) % 360
        let s = hsv[1].coerceIn(0, 1)
        let v = hsv[2].coerceIn(0, 1)
        let vb = round255(v)
        if s <= 0 { return argb(alpha, vb, vb, vb) }
        let hx = hue / 60
        let w = floor(hx)
        let f = hx - w
        let p = round255((1 - s) * v)
        let q = round255((1 - s * f) * v)
        let t = round255((1 - s * (1 - f)) * v)
        switch w.toInt() % 6 {
        case 0: return argb(alpha, vb, t, p)
        case 1: return argb(alpha, q, vb, p)
        case 2: return argb(alpha, p, vb, t)
        case 3: return argb(alpha, p, q, vb)
        case 4: return argb(alpha, t, p, vb)
        default: return argb(alpha, vb, p, q)
        }
    }

    /** Android `Color.colorToHSV(color, hsv)`. */
    static func colorToHSV(_ color: Int, _ hsv: inout [Float]) {
        let r = Float(red(color)) / 255
        let g = Float(green(color)) / 255
        let b = Float(blue(color)) / 255
        let mx = max(r, max(g, b))
        let mn = min(r, min(g, b))
        let d = mx - mn
        var h: Float = 0
        if d > 0 {
            if mx == r { h = 60 * (((g - b) / d) % 6) }
            else if mx == g { h = 60 * ((b - r) / d + 2) }
            else { h = 60 * ((r - g) / d + 4) }
        }
        if h < 0 { h += 360 }
        if hsv.count < 3 { hsv = [0, 0, 0] }
        hsv[0] = h
        hsv[1] = mx == 0 ? 0 : d / mx
        hsv[2] = mx
    }

    private static func round255(_ x: Float) -> Int { (x * 255 + 0.5).toInt().coerceIn(0, 255) }

    /** Straight conversion to a device RGB CGColor. */
    static func cg(_ c: Int) -> CGColor {
        CGColor(
            srgbRed: CGFloat(red(c)) / 255, green: CGFloat(green(c)) / 255,
            blue: CGFloat(blue(c)) / 255, alpha: CGFloat(alpha(c)) / 255
        )
    }

    /** [c] with its alpha multiplied by [mul] (0..1). */
    static func cg(_ c: Int, alphaMul mul: CGFloat) -> CGColor {
        CGColor(
            srgbRed: CGFloat(red(c)) / 255, green: CGFloat(green(c)) / 255,
            blue: CGFloat(blue(c)) / 255, alpha: CGFloat(alpha(c)) / 255 * mul
        )
    }
}

/** sRGB space shared by every bitmap and gradient. */
let sharedColorSpace: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
