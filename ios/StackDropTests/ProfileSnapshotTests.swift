import XCTest
@testable import StackDrop

final class ProfileSnapshotTests: XCTestCase {

    func testFriendCodeDisplaysWithADash() {
        let p = ProfileSnapshot(uid: "uid", name: "Mo", avatar: 3, friendCode: "K7Q2M9XD", bests: [:])
        XCTAssertEqual(p.displayCode, "K7Q2-M9XD")
    }
}
