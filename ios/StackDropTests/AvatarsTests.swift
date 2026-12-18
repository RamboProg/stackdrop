import XCTest
@testable import StackDrop

final class AvatarsTests: XCTestCase {

    func testDefaultMatchesTheBackendHash() {
        // Same case as codes.test.ts: 97 + 98 + 99 = 294, 294 % 12 = 6.
        XCTAssertEqual(Avatars.defaultFor("abc"), 6)
    }

    func testDefaultIsAlwaysAValidIndex() {
        XCTAssertEqual(Avatars.defaultFor(nil), 0)
        for uid in ["x", "kQ9zP2mL7wR4tY8uI1oE", "AAAAAAAAAAAAAAAAAAAAAAAAAAAA"] {
            XCTAssertTrue((0..<Avatars.COUNT).contains(Avatars.defaultFor(uid)))
        }
    }
}
