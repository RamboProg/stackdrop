import Foundation

/** Axis-aligned box in world units: x/z are the min corner on the ground plane, y is the bottom. */
final class Block {
    var x: Float
    var z: Float
    var w: Float
    var d: Float
    var y: Float
    var h: Float
    var color: Int

    init(_ x: Float, _ z: Float, _ w: Float, _ d: Float, _ y: Float, _ h: Float, _ color: Int) {
        self.x = x
        self.z = z
        self.w = w
        self.d = d
        self.y = y
        self.h = h
        self.color = color
    }

    convenience init(x: Float, z: Float, w: Float, d: Float, y: Float, h: Float, color: Int) {
        self.init(x, z, w, d, y, h, color)
    }
}
