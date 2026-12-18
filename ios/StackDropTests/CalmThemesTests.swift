import XCTest
@testable import StackDrop

/** Checks every calm theme against the eye-comfort rules. */
final class CalmThemesTests: XCTestCase {

    private let themes = CalmThemes.all

    private func tokens(_ t: Theme) -> [Int] {
        [t.skyTop, t.skyMid, t.skyBottom, t.ground, t.accent, t.accent2, t.text, t.textDim, t.panel, t.danger]
    }

    func testEightThemesWithFreeDuskFirstAndOnePremium() {
        XCTAssertEqual(themes.count, 8)
        XCTAssertEqual(themes[0].id, "dusk")
        XCTAssertEqual(themes[0].cost, 0)
        XCTAssertTrue(themes.allSatisfy { $0.family == .CALM })
        XCTAssertEqual(themes.filter { $0.premiumOnly }.map { $0.id }, ["gilded"])
    }

    func testNoPureBlackOrWhite() {
        for t in themes {
            for c in tokens(t) {
                let rgb = c & 0xFFFFFF
                XCTAssertTrue(rgb != 0x000000, "\(t.id) uses pure black")
                XCTAssertTrue(rgb != 0xFFFFFF, "\(t.id) uses pure white")
            }
        }
    }

    func testTextIsReadableOnPanelsAndSky() {
        for t in themes {
            XCTAssertTrue(ColorMath.contrast(t.text, t.panel) >= 4.5, "\(t.id) text on panel")
            XCTAssertTrue(ColorMath.contrast(t.textDim, t.panel) >= 4.5, "\(t.id) dim text on panel")
            XCTAssertTrue(ColorMath.contrast(t.text, t.skyTop) >= 4.5, "\(t.id) text on sky")
            XCTAssertTrue(ColorMath.contrast(t.textDim, t.skyTop) >= 4.5, "\(t.id) dim text on sky")
        }
    }

    func testLightThemesUseDarkText() {
        for t in themes {
            let darkText = ColorMath.luminance(t.text) < ColorMath.luminance(t.skyTop)
            XCTAssertEqual(darkText, t.light, "\(t.id) text vs sky")
        }
    }

    func testBlockColorsStayInComfortRange() {
        for t in themes {
            XCTAssertTrue((Float(0.22)...Float(0.45)).contains(t.sat), "\(t.id) saturation")
            XCTAssertTrue((Float(0.72)...Float(0.92)).contains(t.value), "\(t.id) value")
            XCTAssertTrue((Float(0.72)...Float(0.92)).contains(t.value - t.valueWave), "\(t.id) darker layer")
            XCTAssertTrue(t.hueRange <= 25, "\(t.id) hue band")
        }
    }

    func testNeighbouringLayersDifferBySixToNinePercent() {
        for t in themes {
            for level in 0...60 {
                let a = ColorMath.lightness(CalmThemes.blockColor(t, level))
                let b = ColorMath.lightness(CalmThemes.blockColor(t, level + 1))
                let d = abs(a - b)
                XCTAssertTrue((Float(0.055)...Float(0.095)).contains(d), "\(t.id) level \(level) differs by \(d)")
            }
        }
    }

    func testFeedbackIsScaledDown() {
        for t in themes {
            XCTAssertTrue((Float(0.15)...Float(0.25)).contains(t.glow))
            XCTAssertFalse(t.scanlines)
            XCTAssertEqual(t.vignette, 0.35, accuracy: 0)
            XCTAssertEqual(t.shake, 0.5, accuracy: 0)
            XCTAssertEqual(t.particles, 0.6, accuracy: 0)
        }
    }
}
