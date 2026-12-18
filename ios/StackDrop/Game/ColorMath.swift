import Foundation

/** Color math with no UIKit or Core Graphics dependency, so calm themes and their comfort rules can be unit tested. */
enum ColorMath {

    static func red(_ c: Int) -> Int { (c >> 16) & 0xFF }

    static func green(_ c: Int) -> Int { (c >> 8) & 0xFF }

    static func blue(_ c: Int) -> Int { c & 0xFF }

    static func rgb(_ r: Int, _ g: Int, _ b: Int) -> Int { (0xFF << 24) | (r << 16) | (g << 8) | b }

    static func withAlpha(_ c: Int, _ alpha: Int) -> Int { (c & 0x00FFFFFF) | (alpha.coerceIn(0, 255) << 24) }

    /** Opaque blend from [a] (t = 0) to [b] (t = 1). */
    static func mix(_ a: Int, _ b: Int, _ t: Float) -> Int {
        rgb(lerp(red(a), red(b), t), lerp(green(a), green(b), t), lerp(blue(a), blue(b), t))
    }

    /** Same rounding as Android's Color.HSVToColor, so calm and neon colors agree. */
    static func hsv(_ h: Float, _ s: Float, _ v: Float) -> Int {
        let hue = ((h % 360) + 360) % 360
        let sat = s.coerceIn(0, 1)
        let value = v.coerceIn(0, 1)
        let vb = round(value * 255)
        if sat <= 0 { return rgb(vb, vb, vb) }
        let hx = hue / 60
        let sector = floor(hx)
        let f = hx - sector
        let p = round((1 - sat) * value * 255)
        let q = round((1 - sat * f) * value * 255)
        let t = round((1 - sat * (1 - f)) * value * 255)
        switch sector.toInt() % 6 {
        case 0: return rgb(vb, t, p)
        case 1: return rgb(q, vb, p)
        case 2: return rgb(p, vb, t)
        case 3: return rgb(p, q, vb)
        case 4: return rgb(t, p, vb)
        default: return rgb(vb, p, q)
        }
    }

    /** HSL lightness in 0..1. */
    static func lightness(_ c: Int) -> Float {
        let hi = max(red(c), max(green(c), blue(c)))
        let lo = min(red(c), min(green(c), blue(c)))
        return Float(hi + lo) / 510
    }

    /** WCAG relative luminance. */
    static func luminance(_ c: Int) -> Double {
        0.2126 * channel(red(c)) + 0.7152 * channel(green(c)) + 0.0722 * channel(blue(c))
    }

    /** WCAG contrast ratio, 1..21. */
    static func contrast(_ a: Int, _ b: Int) -> Double {
        let la = luminance(a)
        let lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func channel(_ v: Int) -> Double {
        let s = Double(v) / 255.0
        return s <= 0.04045 ? s / 12.92 : ((s + 0.055) / 1.055).pow(2.4)
    }

    private static func lerp(_ a: Int, _ b: Int, _ t: Float) -> Int {
        (Float(a) + Float(b - a) * t + 0.5).toInt().coerceIn(0, 255)
    }

    private static func round(_ x: Float) -> Int { (x + 0.5).toInt().coerceIn(0, 255) }
}
