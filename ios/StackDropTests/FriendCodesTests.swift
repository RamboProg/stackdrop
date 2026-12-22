import XCTest
@testable import StackDrop

final class FriendCodesTests: XCTestCase {

    func testMatchesTheServerNormalization() {
        // Same cases as backend/functions/test/codes.test.ts.
        XCTAssertEqual(FriendCodes.normalize("k7q2-m9xd"), "K7Q2M9XD")
        XCTAssertEqual(FriendCodes.normalize(" K7Q2 M9XD "), "K7Q2M9XD")
        XCTAssertEqual(FriendCodes.normalize("O0IL-1234"), "00111234")
        XCTAssertNil(FriendCodes.normalize("K7Q2-M9X"))
        XCTAssertNil(FriendCodes.normalize("K7Q2-M9XU"))
    }
}
