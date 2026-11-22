import XCTest
@testable import PathAtlas

final class StorageCleanupServiceTests: XCTestCase {
    func testProtectsPathAtlasStorage() throws {
        let root = try PathAtlasStoragePaths.storageDirectory()
        let context = StorageCleanupContext(
            pathAtlasStorageRoot: PathUtilities.normalizedPath(root.path),
            backupDestinationPaths: [],
            backupJobActive: false
        )
        let url = root.appendingPathComponent("workspace.json")
        XCTAssertEqual(
            StorageCleanupService.protectionReason(for: url, context: context),
            .pathAtlasData
        )
    }

    func testRejectsBackupJobActive() {
        let context = StorageCleanupContext(pathAtlasStorageRoot: "/tmp/x", backupDestinationPaths: [], backupJobActive: true)
        let item = sampleItem(path: "/tmp/safe.txt")
        let errors = StorageCleanupService.validateSelections(items: [item], context: context)
        XCTAssertEqual(errors, [.backupJobActive])
    }

    func testRejectsBackupDestinationTree() {
        let dest = "/Volumes/Archive"
        let context = StorageCleanupContext(pathAtlasStorageRoot: "/tmp/pa", backupDestinationPaths: [dest], backupJobActive: false)
        let url = URL(fileURLWithPath: "\(dest)/folder/file.txt")
        XCTAssertEqual(StorageCleanupService.protectionReason(for: url, context: context), .backupDestination)
    }

    func testRejectsSystemPrefix() {
        let context = StorageCleanupContext(pathAtlasStorageRoot: "/tmp/pa", backupDestinationPaths: [], backupJobActive: false)
        let url = URL(fileURLWithPath: "/System/Library/File.txt")
        XCTAssertEqual(StorageCleanupService.protectionReason(for: url, context: context), .systemLocation)
    }

    func testMoveToTrashOnTempFile() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasTrashTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("deleteme.txt")
        try Data("x".utf8).write(to: file)
        let item = sampleItem(path: file.path, logical: 1)
        let context = StorageCleanupContext(
            pathAtlasStorageRoot: "/nonexistent/pathatlas-\(UUID().uuidString)",
            backupDestinationPaths: [],
            backupJobActive: false
        )
        let result = StorageCleanupService.moveToTrash(items: [item], context: context)
        guard case .completed(let outcome) = result else {
            XCTFail("expected success \(String(describing: result))")
            return
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(outcome.moved.count, 1)
    }

    func testMixedSelectionBlocksEntireBatch() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasMixed-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = dir.appendingPathComponent("PathAtlasData", isDirectory: true)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        let safe = dir.appendingPathComponent("safe.txt")
        try Data("ok".utf8).write(to: safe)
        let context = StorageCleanupContext(
            pathAtlasStorageRoot: PathUtilities.normalizedPath(storage.path),
            backupDestinationPaths: [],
            backupJobActive: false
        )
        let protectedPath = storage.appendingPathComponent("workspace.json").path
        try Data("{}".utf8).write(to: URL(fileURLWithPath: protectedPath))
        let protected = sampleItem(path: protectedPath)
        let allowed = sampleItem(path: safe.path)
        let result = StorageCleanupService.moveToTrash(items: [allowed, protected], context: context)
        guard case .blocked(let errors) = result else {
            XCTFail("expected blocked batch")
            return
        }
        XCTAssertFalse(errors.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: safe.path))
    }

    func testCleanupDoesNotTouchIsolatedStorageMarker() throws {
        let isolated = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasIsolation-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: isolated, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: isolated) }
        let workspace = isolated.appendingPathComponent("workspace.json")
        try Data("{}".utf8).write(to: workspace)
        let context = StorageCleanupContext(
            pathAtlasStorageRoot: PathUtilities.normalizedPath(isolated.path),
            backupDestinationPaths: [],
            backupJobActive: false
        )
        let item = sampleItem(path: workspace.path)
        let validation = StorageCleanupService.validateSelections(items: [item], context: context)
        XCTAssertFalse(validation.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: workspace.path))
    }

    private func sampleItem(path: String, logical: Int64 = 10) -> StorageIndexedItem {
        StorageIndexedItem(
            node: IndexedNodeRow(
                id: 1,
                rootID: UUID(),
                parentID: nil,
                name: (path as NSString).lastPathComponent,
                relativePath: (path as NSString).lastPathComponent,
                absolutePath: path,
                kind: .file,
                fileExtension: "txt",
                logicalSize: logical,
                allocatedSize: logical,
                modificationDate: nil,
                directChildCount: 0,
                subtreeFileCount: 0,
                subtreeDirectoryCount: 0,
                subtreeLogicalSize: 0,
                subtreeAllocatedSize: 0
            )
        )
    }
}