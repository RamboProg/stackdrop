import CoreText
import Foundation
import UIKit

/**
 * Android `Typeface`. Holds a font descriptor; [font] makes a CTFont at a given size, cached.
 * - `Typeface.DEFAULT` / `DEFAULT_BOLD` / `create(DEFAULT, BOLD)` use the system font (SF Pro).
 * - `Typeface.createFromAsset(file, weight:)` loads a bundled font file such as Fredoka.ttf,
 *   with an optional variable-font weight (Android `setFontVariationSettings("'wght' 500")`).
 */
final class Typeface {
    static let NORMAL = 0
    static let BOLD = 1
    static let ITALIC = 2
    static let BOLD_ITALIC = 3

    static let DEFAULT = Typeface(systemWeight: .regular)
    static let DEFAULT_BOLD = Typeface(systemWeight: .bold)

    private let make: (CGFloat) -> CTFont
    private var cache: [CGFloat: CTFont] = [:]

    private init(make: @escaping (CGFloat) -> CTFont) { self.make = make }

    private convenience init(systemWeight: UIFont.Weight) {
        self.init { size in UIFont.systemFont(ofSize: size, weight: systemWeight) as CTFont }
    }

    /** Android `Typeface.create(family, style)`; only bold matters for the game. */
    static func create(_ family: Typeface, _ style: Int) -> Typeface {
        style == BOLD || style == BOLD_ITALIC ? DEFAULT_BOLD : family
    }

    /**
     * A font file in the app bundle (copied from the Android `assets/fonts/`). Returns nil when it
     * can't be read, so callers can fall back to `DEFAULT_BOLD` like the Kotlin code.
     */
    static func createFromAsset(_ file: String, weight: Int? = nil) -> Typeface? {
        let name = (file as NSString).lastPathComponent
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        guard let url = Bundle.main.url(forResource: base, withExtension: ext),
              let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              var desc = descs.first else { return nil }
        if let w = weight {
            let wght = 0x7767_6874 // 'wght'
            desc = CTFontDescriptorCreateCopyWithAttributes(
                desc, [kCTFontVariationAttribute: [wght: w]] as CFDictionary
            )
        }
        let d = desc
        return Typeface { size in CTFontCreateWithFontDescriptor(d, size, nil) }
    }

    func font(_ size: Float) -> CTFont {
        let s = CGFloat(max(size, 0.01))
        if let f = cache[s] { return f }
        let f = make(s)
        // Text sizes animate, so keep the cache from growing without bound.
        if cache.count > 64 { cache.removeAll(keepingCapacity: true) }
        cache[s] = f
        return f
    }
}
