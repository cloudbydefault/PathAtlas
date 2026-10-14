import XCTest
@testable import PathAtlas

final class WorkspacePersistenceTests: XCTestCase {
    func testRoundTripWorkspaceSnapshot() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storeURL = tempDir.appendingPathComponent("workspace.json")
        let persistence = WorkspacePersistence()

        let record = WorkspaceRootRecord(
            displayName: "Fixture",
            bookmarkData: Data("bookmark".utf8),
            isFileRoot: false
        )
        let snapshot = WorkspaceSnapshot(roots: [record])

        try persistence.save(snapshot, to: storeURL)
        let loaded = try persistence.load(from: storeURL)

        XCTAssertEqual(loaded.roots.count, 1)
        XCTAssertEqual(loaded.roots.first?.displayName, "Fixture")
        XCTAssertEqual(loaded.roots.first?.bookmarkData, Data("bookmark".utf8))
    }
}
