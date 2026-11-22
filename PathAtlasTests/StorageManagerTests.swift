import XCTest
@testable import PathAtlas

final class StorageManagerTests: XCTestCase {
    func testVolumeUnindexedEstimate() {
        let vol = StorageVolumeBreakdown(
            mountPath: "/Volumes/Data",
            volumeName: "Data",
            capacity: VolumeCapacityInfo(volumeName: "Data", totalBytes: 1_000, availableBytes: 400, isReadable: true),
            indexedLogicalBytes: 300,
            indexedAllocatedBytes: 320,
            indexedFileCount: 10,
            analyzedFolderCount: 1,
            lastScannedAt: Date(),
            allScansComplete: true
        )
        XCTAssertEqual(vol.unindexedUsedEstimate, 300) // used 600 - indexed 300
    }

    func testDashboardBuilderDisclaimers() async throws {
        let fixture = try await buildIndexedFixture()
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let record = WorkspaceRootRecord(
            id: fixture.rootID,
            displayName: "Root",
            bookmarkData: Data(),
            isFileRoot: false
        )
        let rootState = WorkspaceRootState(
            record: record,
            resolvedPath: fixture.rootURL.path,
            availability: .available,
            scanPhase: .completed,
            inventory: fixture.inventory
        )
        let store = TempIndexStore(databases: [fixture.rootID: fixture.database])
        var statsMinimal = WorkspaceAggregateStats()
        statsMinimal.totalFiles = fixture.inventory.fileCount
        statsMinimal.totalLogicalBytes = fixture.inventory.logicalByteTotal
        statsMinimal.totalAllocatedBytes = fixture.inventory.allocatedByteTotal
        let snap = try await StorageDashboardBuilder.build(
            roots: [rootState],
            readyIDs: [fixture.rootID],
            workspaceStats: statsMinimal,
            indexStore: store
        )
        XCTAssertFalse(snap.disclaimers.isEmpty)
        XCTAssertGreaterThan(snap.largestFiles.count, 0)
        XCTAssertNotNil(snap.largestFilesMeta.partialExplanation)
    }

    func testApplicationPackageQuery() async throws {
        let fixture = try await buildIndexedFixture(app: true)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let apps = try await fixture.database.largestApplicationPackages(limit: 5)
        XCTAssertFalse(apps.isEmpty)
        XCTAssertTrue(apps.allSatisfy { $0.name.hasSuffix(".app") })
    }

    func testPathUtilitiesRelativePath() {
        XCTAssertEqual(PathUtilities.relativePath(from: "/Users/x/Projects", to: "/Users/x/Projects/a/b.txt"), "a/b.txt")
    }

    private func buildIndexedFixture(app: Bool = false) async throws -> (
        rootID: UUID,
        database: SQLiteIndexDatabase,
        rootURL: URL,
        inventory: RootInventory,
        temp: URL
    ) {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasStorageTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let rootURL = temp.appendingPathComponent("Root", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: rootURL.appendingPathComponent("big.bin").path, contents: Data(count: 4096))
        if app {
            let appBundle = rootURL.appendingPathComponent("Sample.app", isDirectory: true)
            try FileManager.default.createDirectory(at: appBundle, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: appBundle.appendingPathComponent("Contents").path, contents: Data(count: 100))
        }
        let dbURL = temp.appendingPathComponent("index.sqlite")
        let database = SQLiteIndexDatabase(dbURL: dbURL, rootID: rootID)
        _ = try await IndexBuildScanner().buildIndex(
            rootURL: rootURL,
            rootID: rootID,
            rootDisplayName: "Root",
            isFileRoot: false,
            database: database
        )
        let inventory = try await database.inventorySummary()
        return (rootID, database, rootURL, inventory, temp)
    }
}