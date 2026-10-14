import XCTest
@testable import PathAtlas

final class IndexNavigationPlannerTests: XCTestCase {
    func testExpansionAncestorIDsForNestedTarget() {
        let root = IndexedNodeRow(
            id: 1, rootID: UUID(), parentID: nil, name: "Root", relativePath: "", absolutePath: "/root",
            kind: .directory, fileExtension: nil, logicalSize: 0, allocatedSize: 0, modificationDate: nil,
            directChildCount: 1, subtreeFileCount: 1, subtreeDirectoryCount: 1,
            subtreeLogicalSize: 0, subtreeAllocatedSize: 0
        )
        let child = IndexedNodeRow(
            id: 2, rootID: UUID(), parentID: 1, name: "Modules", relativePath: "Modules", absolutePath: "/root/Modules",
            kind: .directory, fileExtension: nil, logicalSize: 0, allocatedSize: 0, modificationDate: nil,
            directChildCount: 1, subtreeFileCount: 1, subtreeDirectoryCount: 0,
            subtreeLogicalSize: 0, subtreeAllocatedSize: 0
        )
        let file = IndexedNodeRow(
            id: 3, rootID: UUID(), parentID: 2, name: "a.psm1", relativePath: "Modules/a.psm1", absolutePath: "/root/Modules/a.psm1",
            kind: .file, fileExtension: "psm1", logicalSize: 10, allocatedSize: 10, modificationDate: nil,
            directChildCount: 0, subtreeFileCount: 0, subtreeDirectoryCount: 0,
            subtreeLogicalSize: 0, subtreeAllocatedSize: 0
        )
        let chain = [root, child, file]
        XCTAssertEqual(IndexNavigationPlanner.expansionAncestorIDs(in: chain, targetID: 3), [1, 2])
        XCTAssertEqual(IndexNavigationPlanner.expansionAncestorIDs(in: chain, targetID: 2), [1])
    }

    func testRootIDForAbsolutePathUsesMostSpecificRoot() {
        let outer = UUID()
        let inner = UUID()
        let roots = [
            (id: outer, path: "/Users/test/Documents"),
            (id: inner, path: "/Users/test/Documents/PowerShell")
        ]
        let modulesPath = "/Users/test/Documents/PowerShell/Modules/mod.psm1"
        XCTAssertEqual(IndexNavigationPlanner.rootID(forAbsolutePath: modulesPath, roots: roots), inner)
    }
}
