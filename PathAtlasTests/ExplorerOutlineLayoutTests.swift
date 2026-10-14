import AppKit
import XCTest
@testable import PathAtlas

@MainActor
final class ExplorerOutlineLayoutTests: XCTestCase {
    func testDocumentHeightUsesRowContentNotViewport() {
        let outline = NSOutlineView()
        outline.rowHeight = 22
        outline.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("c")))
        XCTAssertEqual(ExplorerOutlineLayout.documentHeight(for: outline), 22, accuracy: 0.1)
    }

    func testExplorerBrowserUsesNonSplitStackLayout() {
        let path = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("PathAtlas/Views/Explorer/ExplorerBrowserView.swift")
        let source = (try? String(contentsOf: path)) ?? ""
        XCTAssertFalse(source.contains("HSplitView"), "Explorer must not embed HSplitView inside the inspector split window")
    }
}
