import XCTest
@testable import PathAtlas

@MainActor
final class ExplorerNavigationStateTests: XCTestCase {
    func testHistoryAvailabilityFlags() {
        var state = ExplorerNavigationState()
        XCTAssertFalse(state.canGoBack)
        XCTAssertFalse(state.canGoForward)

        state.backStack = [ExplorerNavigationTarget(rootID: UUID(), nodeID: 42)]
        state.forwardStack = [ExplorerNavigationTarget(rootID: UUID(), nodeID: 99)]
        XCTAssertTrue(state.canGoBack)
        XCTAssertTrue(state.canGoForward)
    }
}
