import XCTest
@testable import PathAtlas

@MainActor
final class ExplorerUnavailableRootTests: XCTestCase {
    func testMissingBookmarkMarksScanFailedNotActive() async throws {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasMissingRoot-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        setenv("PATHATLAS_STORAGE_ROOT", temp.path, 1)
        defer { unsetenv("PATHATLAS_STORAGE_ROOT") }

        let record = WorkspaceRootRecord(
            displayName: "Broken",
            bookmarkData: Data("not-a-valid-bookmark".utf8),
            isFileRoot: false
        )
        let persistence = WorkspacePersistence()
        try persistence.save(WorkspaceSnapshot(roots: [record]))

        let model = WorkspaceModel()
        try await Task.sleep(for: .milliseconds(300))
        try await Task.sleep(for: .milliseconds(100))

        let root = model.roots.first { $0.record.displayName == "Broken" }
        XCTAssertNotNil(root)
        XCTAssertNotEqual(root?.availability, .available)
        XCTAssertFalse(root?.scanPhase.isActive ?? true)
        if case .failed = root?.scanPhase { } else {
            XCTFail("Expected failed scan phase for missing bookmark, got \(String(describing: root?.scanPhase))")
        }
    }
}
