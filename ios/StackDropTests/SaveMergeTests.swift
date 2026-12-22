import XCTest
@testable import StackDrop

final class SaveMergeTests: XCTestCase {

    private let base = SaveSnapshot(
        rev: 10,
        ledger: ["a": GemCount(earned: 150, spent: 50)],
        unlockedThemes: ["mist"],
        selectedTheme: "mist",
        bests: ["stack": 20, "tower": 5],
        streak: 3,
        lastDaily: 2000,
        gamesPlayed: 40,
        settings: SaveSnapshot.Settings(sound: true, vibration: true, reduceMotion: false)
    )

    /** Kotlin `map + (key to value)`. */
    private func plus(_ ledger: [String: GemCount], _ key: String, _ value: GemCount) -> [String: GemCount] {
        var out = ledger
        out[key] = value
        return out
    }

    func testProgressIsCombined() {
        let local = base.copy(unlockedThemes: ["mist"], bests: ["stack": 30, "tower": 5], gamesPlayed: 50)
        let remote = base.copy(unlockedThemes: ["dune"], bests: ["stack": 25, "tower": 12], gamesPlayed: 45)
        let merged = SaveMerge.merge(local, remote)
        XCTAssertEqual(merged.bests, ["stack": 30, "tower": 12])
        XCTAssertEqual(merged.unlockedThemes, ["mist", "dune"])
        XCTAssertEqual(merged.gamesPlayed, 50)
    }

    func testNewerRevWinsThemeAndSettings() {
        let local = base.copy(rev: 5, selectedTheme: "dusk")
        let remote = base.copy(rev: 12, selectedTheme: "dune", settings: base.settings.copy(sound: false))
        let merged = SaveMerge.merge(local, remote)
        XCTAssertEqual(merged.selectedTheme, "dune")
        XCTAssertEqual(merged.settings.sound, false)
    }

    func testLocalWinsTies() {
        let local = base.copy(settings: base.settings.copy(reduceMotion: true))
        let merged = SaveMerge.merge(local, base)
        XCTAssertEqual(merged.settings.reduceMotion, true)
    }

    func testLatestDailyClaimWinsWithItsStreak() {
        // The phone with more edits claimed earlier; the later claim must still win.
        let local = base.copy(rev: 50, streak: 6, lastDaily: 2000)
        let remote = base.copy(rev: 11, streak: 1, lastDaily: 2005)
        let merged = SaveMerge.merge(local, remote)
        XCTAssertEqual(merged.lastDaily, 2005)
        XCTAssertEqual(merged.streak, 1)
    }

    func testGemsEarnedOnBothPhonesAddUp() {
        let local = base.copy(rev: 50, ledger: plus(base.ledger, "b", GemCount(earned: 30, spent: 0)))
        let remote = base.copy(ledger: ["a": GemCount(earned: 4150, spent: 50)])
        // 4100 from phone a (whatever its rev) plus 30 from phone b.
        XCTAssertEqual(SaveMerge.merge(local, remote).gems, 4130)
    }

    func testThemeBoughtOnAnotherPhoneIsPaidFor() {
        // Phone b spent 80 on a theme while phone a earned 50.
        let local = base.copy(
            ledger: plus(base.ledger, "b", GemCount(earned: 0, spent: 80)),
            unlockedThemes: ["mist", "dune"]
        )
        let remote = base.copy(ledger: ["a": GemCount(earned: 200, spent: 50)])
        let merged = SaveMerge.merge(local, remote)
        XCTAssertEqual(merged.unlockedThemes, ["mist", "dune"])
        XCTAssertEqual(merged.gems, 70)
    }

    func testIdenticalSavesKeepTheirRev() {
        XCTAssertEqual(SaveMerge.merge(base, base), base)
    }

    func testCloudCopyThatAlreadyHasEverythingIsReturnedAsIs() {
        let local = base.copy(rev: 4, ledger: ["a": GemCount(earned: 10, spent: 0)], bests: ["stack": 1, "tower": 0])
        XCTAssertEqual(SaveMerge.merge(local, base), base)
    }

    func testResultTheCloudLacksGetsANewerRev() {
        let local = base.copy(ledger: ["a": GemCount(earned: 170, spent: 50)])
        let merged = SaveMerge.merge(local, base)
        XCTAssertEqual(merged.rev, 11)
        XCTAssertEqual(merged.gems, 120)
    }

    func testMergingAgainChangesNothing() {
        let local = base.copy(rev: 3, ledger: ["b": GemCount(earned: 5, spent: 0)], bests: ["stack": 99, "tower": 0])
        let once = SaveMerge.merge(local, base)
        XCTAssertEqual(SaveMerge.merge(once, once), once)
        XCTAssertEqual(SaveMerge.merge(base, once), once)
        XCTAssertEqual(SaveMerge.merge(once, base).gems, once.gems)
    }
}
