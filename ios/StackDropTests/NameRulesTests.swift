import XCTest
@testable import StackDrop

final class NameRulesTests: XCTestCase {

    /** Kotlin `Regex.matches(input)`: the whole input must match. */
    private func matches(_ re: NSRegularExpression, _ s: String) -> Bool {
        let range = NSRange(s.startIndex..<s.endIndex, in: s)
        guard let m = re.firstMatch(in: s, options: [.anchored], range: range) else { return false }
        return m.range.length == range.length
    }

    func testAcceptsTheSameNamesAsTheServer() {
        XCTAssertNil(NameRules.problem("Mo_92"))
        XCTAssertNil(NameRules.problem("  Ali B  "))
        XCTAssertNil(NameRules.problem(String(repeating: "A", count: 16)))
    }

    func testRejectsBadShapes() {
        XCTAssertNotNil(NameRules.problem("Mo"))
        XCTAssertNotNil(NameRules.problem(String(repeating: "A", count: 17)))
        XCTAssertNotNil(NameRules.problem("Mo-92"))
        XCTAssertNotNil(NameRules.problem("Mo  92"))
        XCTAssertNotNil(NameRules.problem("__ab__"))
    }

    func testPromptFilterAllowsOnlyNameCharacters() {
        XCTAssertTrue(matches(NameRules.ALLOWED_CHAR, "a"))
        XCTAssertTrue(matches(NameRules.ALLOWED_CHAR, "_"))
        XCTAssertTrue(matches(NameRules.ALLOWED_CHAR, " "))
        XCTAssertTrue(!matches(NameRules.ALLOWED_CHAR, "-"))
    }

    func testGoogleNamesAreFittedToTheRules() {
        XCTAssertEqual(NameRules.fromDisplayName("Mohamed Ismail"), "Mohamed Ismail")
        XCTAssertEqual(NameRules.fromDisplayName("José Müller"), "Jose Muller")
        XCTAssertEqual(NameRules.fromDisplayName("O'Brien"), "OBrien")
        XCTAssertEqual(NameRules.fromDisplayName("  Anne - Marie "), "Anne Marie")
        // Cut at the last word break that fits; one long word is cut hard.
        XCTAssertEqual(NameRules.fromDisplayName("Alexandra Konstantinova"), "Alexandra")
        XCTAssertEqual(NameRules.fromDisplayName(String(repeating: "A", count: 20)), String(repeating: "A", count: 16))
        XCTAssertEqual(NameRules.fromDisplayName("Bo Konstantinova Smith"), "Bo Konstantinova")
    }

    func testUnusableGoogleNamesGiveNothing() {
        XCTAssertNil(NameRules.fromDisplayName(nil))
        XCTAssertNil(NameRules.fromDisplayName("Li"))
        XCTAssertNil(NameRules.fromDisplayName("محمد"))
        XCTAssertNil(NameRules.fromDisplayName("__ab__"))
    }

    func testTakenNamesOfferSuggestions() {
        XCTAssertEqual(NameRules.message("taken", ["Mo_921", "Mo_92x"]), "Taken. Try Mo_921 or Mo_92x")
        XCTAssertEqual(NameRules.message("taken", []), "That name is taken")
    }
}
