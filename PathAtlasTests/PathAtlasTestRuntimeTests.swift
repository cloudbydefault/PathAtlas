import XCTest
@testable import PathAtlas

final class PathAtlasTestRuntimeTests: XCTestCase {
    func testUnitTestHostDetectedUnderXCTest() {
        XCTAssertNotNil(ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"])
        XCTAssertTrue(PathAtlasTestRuntime.isUnitTestHost)
    }
}
