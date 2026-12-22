import XCTest
@testable import StackDrop

final class ColorMathTests: XCTestCase {

    func testHsvPrimaries() {
        XCTAssertEqual(ColorMath.hsv(0, 1, 1), 0xFFFF0000)
        XCTAssertEqual(ColorMath.hsv(120, 1, 1), 0xFF00FF00)
        XCTAssertEqual(ColorMath.hsv(240, 1, 1), 0xFF0000FF)
    }

    func testHsvWrapsHueAndRounds() {
        XCTAssertEqual(ColorMath.hsv(370, 0.5, 0.8), ColorMath.hsv(10, 0.5, 0.8))
        XCTAssertEqual(ColorMath.hsv(-10, 0.5, 0.8), ColorMath.hsv(350, 0.5, 0.8))
        XCTAssertEqual(ColorMath.hsv(0, 0, 0.5), 0xFF808080)
        XCTAssertEqual(ColorMath.hsv(240, 0.5, 1), 0xFF8080FF)
    }

    func testContrastExtremes() {
        XCTAssertEqual(ColorMath.contrast(0xFF000000, 0xFFFFFFFF), 21.0, accuracy: 0.01)
        XCTAssertEqual(ColorMath.contrast(0xFF336699, 0xFF336699), 1.0, accuracy: 0.0001)
    }

    func testMixAndAlpha() {
        XCTAssertEqual(ColorMath.mix(0xFF000000, 0xFFFFFFFF, 0.5), 0xFF808080)
        XCTAssertEqual(ColorMath.withAlpha(0xFF123456, 0x40), 0x40123456)
    }
}
