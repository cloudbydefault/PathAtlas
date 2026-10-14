import XCTest
@testable import PathAtlas

final class WorkspaceAggregateCalculatorTests: XCTestCase {
    func testPreferredRootSelectsMostSpecificPath() {
        let outer = UUID()
        let inner = UUID()
        let roots = [
            (id: outer, path: "/Users/test/Projects"),
            (id: inner, path: "/Users/test/Projects/App")
        ]
        let file = "/Users/test/Projects/App/Sources/main.swift"
        XCTAssertEqual(WorkspaceAggregateCalculator.preferredRootID(for: file, roots: roots), inner)

        let outerOnly = "/Users/test/Projects/README.md"
        XCTAssertEqual(WorkspaceAggregateCalculator.preferredRootID(for: outerOnly, roots: roots), outer)
    }
}
