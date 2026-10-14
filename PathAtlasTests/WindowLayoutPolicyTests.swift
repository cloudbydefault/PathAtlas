import XCTest
@testable import PathAtlas

final class WindowLayoutPolicyTests: XCTestCase {
    func testMinimumWindowFitsThreeColumnLayout() {
        let columns =
            WindowLayoutPolicy.sidebarMinWidth
            + WindowLayoutPolicy.explorerTreeMinWidth
            + WindowLayoutPolicy.explorerTableMinWidth
        XCTAssertLessThanOrEqual(columns, WindowLayoutPolicy.contentMinWidth + 120,
                                 "Default min window width should cover sidebar + explorer split without forcing fullscreen")
    }

    func testExplorerTreeMaxDoesNotExceedReasonableShare() {
        XCTAssertLessThanOrEqual(WindowLayoutPolicy.explorerTreeMaxWidth, 400)
    }

    func testAutoHideInspectorThresholdAboveMinimumWindow() {
        XCTAssertGreaterThan(WindowLayoutPolicy.autoHideInspectorBelowWidth, WindowLayoutPolicy.contentMinWidth)
    }
}
