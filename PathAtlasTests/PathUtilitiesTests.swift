import XCTest
@testable import PathAtlas

final class PathUtilitiesTests: XCTestCase {
    func testNormalizedPathRemovesTrailingSlash() {
        XCTAssertEqual(PathUtilities.normalizedPath("/Users/test/"), "/Users/test")
        XCTAssertEqual(PathUtilities.normalizedPath("/"), "/")
    }

    func testPathContainment() {
        XCTAssertTrue(PathUtilities.path("/Users/test/docs", isContainedIn: "/Users/test"))
        XCTAssertTrue(PathUtilities.path("/Users/test", isContainedIn: "/Users/test"))
        XCTAssertFalse(PathUtilities.path("/Users/tester", isContainedIn: "/Users/test"))
        XCTAssertFalse(PathUtilities.path("/Users/test", isContainedIn: "/Users/test/docs"))
    }

    func testFileExtension() {
        XCTAssertEqual(PathUtilities.fileExtension(for: "/a/b/file.PDF"), "pdf")
        XCTAssertNil(PathUtilities.fileExtension(for: "/a/b/README"))
    }
}
