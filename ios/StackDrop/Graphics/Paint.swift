import Foundation
import CoreGraphics
import CoreText

/**
 * Android `Paint`. Same semantics where the game relies on them:
 * - setting [color] also sets [alpha]; setting [alpha] keeps the RGB;
 * - [alpha] also fades a [shader];
 * - a stroke width of 0 is a 1 px hairline;
 * - `Paint()` has no anti-aliasing, `Paint(Paint.ANTI_ALIAS_FLAG)` does.
 */
final class Paint {
    static let ANTI_ALIAS_FLAG = 1
    static let FILTER_BITMAP_FLAG = 2
    static let DITHER_FLAG = 4

    enum Style { case FILL, STROKE, FILL_AND_STROKE }
    enum Cap { case BUTT, ROUND, SQUARE }
    enum Join { case MITER, ROUND, BEVEL }
    enum Align { case LEFT, CENTER, RIGHT }

    /** Android `Paint.FontMetrics`: [ascent] and [top] are negative (above the baseline). */
    final class FontMetrics {
        var top: Float = 0
        var ascent: Float = 0
        var descent: Float = 0
        var bottom: Float = 0
        var leading: Float = 0
    }

    var color: Int = Color.BLACK

    var alpha: Int {
        get { Color.alpha(color) }
        set { color = (color & 0x00FF_FFFF) | ((newValue & 0xFF) << 24) }
    }

    var style: Style = .FILL
    var strokeWidth: Float = 0
    var strokeCap: Cap = .BUTT
    var strokeJoin: Join = .MITER
    var strokeMiter: Float = 4
    var shader: Shader?
    var xfermode: PorterDuffXfermode?
    var isAntiAlias = false
    var isFilterBitmap = false
    var isDither = false

    var textSize: Float = 12
    var textAlign: Align = .LEFT
    var typeface: Typeface?

    /** In ems, like Android. */
    var letterSpacing: Float = 0
    var isFakeBoldText = false

    private(set) var shadowRadius: Float = 0
    private(set) var shadowDx: Float = 0
    private(set) var shadowDy: Float = 0
    private(set) var shadowColor: Int = 0

    var flags: Int {
        get { (isAntiAlias ? Paint.ANTI_ALIAS_FLAG : 0) | (isFilterBitmap ? Paint.FILTER_BITMAP_FLAG : 0) | (isDither ? Paint.DITHER_FLAG : 0) }
        set {
            isAntiAlias = newValue & Paint.ANTI_ALIAS_FLAG != 0
            isFilterBitmap = newValue & Paint.FILTER_BITMAP_FLAG != 0
            isDither = newValue & Paint.DITHER_FLAG != 0
        }
    }

    init() {}

    init(_ flags: Int) { self.flags = flags }

    init(_ other: Paint) { set(other) }

    func set(_ o: Paint) {
        color = o.color
        style = o.style
        strokeWidth = o.strokeWidth
        strokeCap = o.strokeCap
        strokeJoin = o.strokeJoin
        strokeMiter = o.strokeMiter
        shader = o.shader
        xfermode = o.xfermode
        isAntiAlias = o.isAntiAlias
        isFilterBitmap = o.isFilterBitmap
        isDither = o.isDither
        textSize = o.textSize
        textAlign = o.textAlign
        typeface = o.typeface
        letterSpacing = o.letterSpacing
        isFakeBoldText = o.isFakeBoldText
        shadowRadius = o.shadowRadius
        shadowDx = o.shadowDx
        shadowDy = o.shadowDy
        shadowColor = o.shadowColor
    }

    func reset() { set(Paint()) }

    func setARGB(_ a: Int, _ r: Int, _ g: Int, _ b: Int) { color = Color.argb(a, r, g, b) }

    func setShadowLayer(_ radius: Float, _ dx: Float, _ dy: Float, _ shadowColor: Int) {
        shadowRadius = radius
        shadowDx = dx
        shadowDy = dy
        self.shadowColor = shadowColor
    }

    func clearShadowLayer() { shadowRadius = 0 }

    // MARK: Text

    var ctFont: CTFont { (typeface ?? Typeface.DEFAULT).font(textSize) }

    /** A laid-out line of [text] in this paint's font, spacing and (context-supplied) color. */
    func line(_ text: String) -> CTLine {
        var attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        if letterSpacing != 0 {
            attrs[NSAttributedString.Key(kCTKernAttributeName as String)] = CGFloat(letterSpacing * textSize)
        }
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    }

    func measureText(_ text: String) -> Float {
        if text.isEmpty { return 0 }
        return Float(CTLineGetTypographicBounds(line(text), nil, nil, nil))
    }

    func measureText(_ text: String, _ start: Int, _ end: Int) -> Float {
        let chars = Array(text)
        let s = max(0, min(start, chars.count))
        let e = max(s, min(end, chars.count))
        return measureText(String(chars[s..<e]))
    }

    func getFontMetrics(_ m: FontMetrics) {
        let f = ctFont
        m.ascent = -Float(CTFontGetAscent(f))
        m.descent = Float(CTFontGetDescent(f))
        m.top = m.ascent * 1.1
        m.bottom = m.descent * 1.1
        m.leading = Float(CTFontGetLeading(f))
    }

    var fontMetrics: FontMetrics {
        let m = FontMetrics()
        getFontMetrics(m)
        return m
    }

    func ascent() -> Float { -Float(CTFontGetAscent(ctFont)) }

    func descent() -> Float { Float(CTFontGetDescent(ctFont)) }

    // MARK: Core Graphics state

    var cgCap: CGLineCap {
        switch strokeCap {
        case .BUTT: return .butt
        case .ROUND: return .round
        case .SQUARE: return .square
        }
    }

    var cgJoin: CGLineJoin {
        switch strokeJoin {
        case .MITER: return .miter
        case .ROUND: return .round
        case .BEVEL: return .bevel
        }
    }
}
