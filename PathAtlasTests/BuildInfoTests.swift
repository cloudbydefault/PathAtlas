import XCTest
@testable import PathAtlas

final class BuildInfoTests: XCTestCase {
    func testBuildIdentifierIsPopulated() {
        XCTAssertFalse(BuildInfo.buildIdentifier.isEmpty)
        XCTAssertNotEqual(BuildInfo.buildIdentifier, "unknown@unknown")
        XCTAssertFalse(BuildInfo.marketingVersion.isEmpty)
    }
}
