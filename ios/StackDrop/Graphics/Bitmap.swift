import CoreGraphics

/**
 * Android `Bitmap` (ARGB_8888 only): an offscreen RGBA buffer with its own `CGContext`, set up
 * y-down like an Android canvas. Draw into it with `Canvas(bitmap)`.
 */
final class Bitmap {
    enum Config { case ARGB_8888 }

    let width: Int
    let height: Int
    let context: CGContext
    private var cached: CGImage?
    private(set) var isRecycled = false

    private init?(_ width: Int, _ height: Int) {
        let w = max(1, width)
        let h = max(1, height)
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: sharedColorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        self.width = w
        self.height = h
        context = ctx
        // y-down, origin top-left, like Android.
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
    }

    /**
     * Android `Bitmap.createBitmap(w, h, config)`. Allocation only fails when memory runs out;
     * like Android's OutOfMemoryError that is fatal.
     */
    static func createBitmap(_ width: Int, _ height: Int, _ config: Config) -> Bitmap {
        guard let b = Bitmap(width, height) else { fatalError("Bitmap \(width)x\(height) could not be allocated") }
        return b
    }

    /** The current pixels as an image; cached until something draws into the bitmap again. */
    func image() -> CGImage? {
        if let c = cached { return c }
        cached = context.makeImage()
        return cached
    }

    /** Called by Canvas after every draw into this bitmap. */
    func invalidate() { cached = nil }

    /** Android `setPixel`: [color] is 0xAARRGGBB, unpremultiplied. */
    func setPixel(_ x: Int, _ y: Int, _ color: Int) {
        guard x >= 0, y >= 0, x < width, y < height, let data = context.data else { return }
        let p = data.assumingMemoryBound(to: UInt8.self)
        let i = y * context.bytesPerRow + x * 4
        let a = Color.alpha(color)
        p[i] = UInt8(Color.red(color) * a / 255)
        p[i + 1] = UInt8(Color.green(color) * a / 255)
        p[i + 2] = UInt8(Color.blue(color) * a / 255)
        p[i + 3] = UInt8(a)
        invalidate()
    }

    /** Android `getPixel`: unpremultiplied 0xAARRGGBB. */
    func getPixel(_ x: Int, _ y: Int) -> Int {
        guard x >= 0, y >= 0, x < width, y < height, let data = context.data else { return 0 }
        let p = data.assumingMemoryBound(to: UInt8.self)
        let i = y * context.bytesPerRow + x * 4
        let a = Int(p[i + 3])
        if a == 0 { return 0 }
        return Color.argb(a, Int(p[i]) * 255 / a, Int(p[i + 1]) * 255 / a, Int(p[i + 2]) * 255 / a)
    }

    /** Android `eraseColor`. */
    func eraseColor(_ color: Int) {
        context.saveGState()
        context.setBlendMode(.copy)
        context.setFillColor(Color.cg(color))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.restoreGState()
        invalidate()
    }

    /** Memory is freed when the last reference goes; this only drops the cached image. */
    func recycle() {
        isRecycled = true
        cached = nil
    }
}
