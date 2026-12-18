import XCTest
@testable import StackDrop

final class ThemeRulesTests: XCTestCase {

    private let themes = CalmThemes.all

    private func id(_ id: String) -> Theme { themes.first { $0.id == id }! }

    func testFreeThemeRotatesDailyThroughLockedThemes() {
        let none: (Theme) -> Bool = { _ in false }
        XCTAssertEqual(ThemeRules.freeToday(themes, 0, none)?.id, "mist")
        XCTAssertEqual(ThemeRules.freeToday(themes, 1, none)?.id, "lagoon")
        XCTAssertEqual(ThemeRules.freeToday(themes, 6, none)?.id, "mist")
    }

    func testFreeThemeSkipsOwnedAndFreeThemes() {
        let free = ThemeRules.freeToday(themes, 0) { $0.id == "mist" }
        XCTAssertEqual(free?.id, "lagoon")
    }

    func testNoFreeThemeWhenEverythingIsOwned() {
        XCTAssertNil(ThemeRules.freeToday(themes, 3) { _ in true })
    }

    func testMilestoneUnlocksOnlyWhenCrossed() {
        XCTAssertEqual(ThemeRules.newlyReached(themes, "tower", 20, 25), [id("aurora")])
        XCTAssertEqual(ThemeRules.newlyReached(themes, "tower", 25, 30), [Theme]())
        XCTAssertEqual(ThemeRules.newlyReached(themes, "tower", 10, 24), [Theme]())
        XCTAssertEqual(ThemeRules.newlyReached(themes, "stack", 39, 40), [id("lagoon")])
        XCTAssertEqual(ThemeRules.newlyReached(themes, "stack", 0, 30), [Theme]())
    }

    func testPremiumThemesFollowThePurchaseOnly() {
        let gilded = id("gilded")
        XCTAssertEqual(ThemeRules.isUnlocked(gilded, false, 0, false), false)
        // Gems or a stray unlock record never open it; only premium does.
        XCTAssertEqual(ThemeRules.isUnlocked(gilded, true, 0, false), false)
        XCTAssertEqual(ThemeRules.isUnlocked(gilded, false, 0, true), true)
    }

    func testOtherThemesUnlockByPriceOrMilestone() {
        XCTAssertEqual(ThemeRules.isUnlocked(id("dusk"), false, 0, false), true)
        XCTAssertEqual(ThemeRules.isUnlocked(id("mist"), false, 0, false), false)
        XCTAssertEqual(ThemeRules.isUnlocked(id("mist"), true, 0, false), true)
        XCTAssertEqual(ThemeRules.isUnlocked(id("aurora"), false, 24, false), false)
        XCTAssertEqual(ThemeRules.isUnlocked(id("aurora"), false, 25, false), true)
    }

    func testFreeThemeIsNeverThePremiumOne() {
        for day in 0...20 {
            let free = ThemeRules.freeToday(themes, day) { _ in false }
            XCTAssertEqual(free?.premiumOnly, false)
        }
    }

    func testMilestoneHintNamesTheMode() {
        XCTAssertEqual(ThemeRules.milestoneHint(Milestone(modeId: "tower", score: 25)), "or reach 25 in Tower")
    }
}
