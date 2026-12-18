import CoreGraphics

/**
 * Android `Shader` and its subclasses. A shader fills whatever shape is clipped when [draw] runs;
 * its coordinates are in the canvas's coordinates at draw time, as on Android. Only CLAMP tiling
 * is implemented for gradients (the only mode the game uses); BitmapShader always repeats.
 */
class Shader {
    enum TileMode { case CLAMP, REPEAT, MIRROR }

    /** Fills the current clip of [ctx]. */
    func draw(_ ctx: CGContext) {}
}

final class LinearGradient: Shader {
    private let x0: CGFloat, y0: CGFloat, x1: CGFloat, y1: CGFloat
    private let gradient: CGGradient?

    init(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ color0: Int, _ color1: Int, _ tile: TileMode) {
        self.x0 = CGFloat(x0)
        self.y0 = CGFloat(y0)
        self.x1 = CGFloat(x1)
        self.y1 = CGFloat(y1)
        gradient = makeGradient([color0, color1], nil)
    }

    init(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ colors: [Int], _ positions: [Float]?, _ tile: TileMode) {
        self.x0 = CGFloat(x0)
        self.y0 = CGFloat(y0)
        self.x1 = CGFloat(x1)
        self.y1 = CGFloat(y1)
        gradient = makeGradient(colors, positions)
    }

    override func draw(_ ctx: CGContext) {
        guard let g = gradient else { return }
        ctx.drawLinearGradient(
            g, start: CGPoint(x: x0, y: y0), end: CGPoint(x: x1, y: y1),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
}

final class RadialGradient: Shader {
    private let cx: CGFloat, cy: CGFloat, r: CGFloat
    private let gradient: CGGradient?

    init(_ cx: Float, _ cy: Float, _ radius: Float, _ color0: Int, _ color1: Int, _ tile: TileMode) {
        self.cx = CGFloat(cx)
        self.cy = CGFloat(cy)
        r = CGFloat(max(radius, 0.0001))
        gradient = makeGradient([color0, color1], nil)
    }

    init(_ cx: Float, _ cy: Float, _ radius: Float, _ colors: [Int], _ positions: [Float]?, _ tile: TileMode) {
        self.cx = CGFloat(cx)
        self.cy = CGFloat(cy)
        r = CGFloat(max(radius, 0.0001))
        gradient = makeGradient(colors, positions)
    }

    override func draw(_ ctx: CGContext) {
        guard let g = gradient else { return }
        let c = CGPoint(x: cx, y: cy)
        ctx.drawRadialGradient(
            g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
}

/** Android `BitmapShader`; tiles the bitmap from the canvas origin. */
final class BitmapShader: Shader {
    private let bitmap: Bitmap

    init(_ bitmap: Bitmap, _ tileX: TileMode, _ tileY: TileMode) {
        self.bitmap = bitmap
    }

    override func draw(_ ctx: CGContext) {
        guard let img = bitmap.image() else { return }
        // Tiles come out vertically flipped in our y-down contexts. The game only tiles the
        // scanline strip, where a flip just shifts the repeating pattern, so it is left as is.
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: bitmap.width, height: bitmap.height), byTiling: true)
    }
}

private func makeGradient(_ colors: [Int], _ positions: [Float]?) -> CGGradient? {
    let cgColors = colors.map { Color.cg($0) } as CFArray
    if let p = positions, p.count == colors.count {
        let locs = p.map { CGFloat($0) }
        return CGGradient(colorsSpace: sharedColorSpace, colors: cgColors, locations: locs)
    }
    return CGGradient(colorsSpace: sharedColorSpace, colors: cgColors, locations: nil)
}

/** Android `PorterDuff.Mode` and `PorterDuffXfermode`. */
enum PorterDuff {
    enum Mode { case CLEAR, SRC, DST, SRC_OVER, DST_OVER, SRC_IN, DST_IN, SRC_OUT, DST_OUT, SRC_ATOP, DST_ATOP, XOR, ADD, MULTIPLY, SCREEN, OVERLAY, DARKEN, LIGHTEN }
}

final class PorterDuffXfermode {
    let mode: PorterDuff.Mode

    init(_ mode: PorterDuff.Mode) { self.mode = mode }

    var blendMode: CGBlendMode {
        switch mode {
        case .CLEAR: return .clear
        case .SRC: return .copy
        case .DST: return .normal
        case .SRC_OVER: return .normal
        case .DST_OVER: return .destinationOver
        case .SRC_IN: return .sourceIn
        case .DST_IN: return .destinationIn
        case .SRC_OUT: return .sourceOut
        case .DST_OUT: return .destinationOut
        case .SRC_ATOP: return .sourceAtop
        case .DST_ATOP: return .destinationAtop
        case .XOR: return .xor
        case .ADD: return .plusLighter
        case .MULTIPLY: return .multiply
        case .SCREEN: return .screen
        case .OVERLAY: return .overlay
        case .DARKEN: return .darken
        case .LIGHTEN: return .lighten
        }
    }
}
