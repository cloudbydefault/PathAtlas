import SQLite3
import XCTest
@testable import PathAtlas

final class IndexSnapshotTests: XCTestCase {
    private var snapshotStore: IndexSnapshotStore!

    override func setUp() {
        super.setUp()
        snapshotStore = IndexSnapshotStore()
    }

    func testRetentionOverflowIDs() {
        let ids = (0..<5).map { _ in UUID() }
        let overflow = IndexSnapshotRetention.overflowSnapshotIDs(
            sortedNewestFirst: ids,
            retentionLimit: 2
        )
        XCTAssertEqual(overflow.count, 3)
        XCTAssertEqual(overflow, Array(ids.suffix(3)))
    }

    func testMissingLiveDatabaseDoesNotCreateSnapshot() async throws {
        let rootID = UUID()
        do {
            _ = try await snapshotStore.createSnapshot(
                rootID: rootID,
                liveDatabaseURL: URL(fileURLWithPath: "/no/such/index.sqlite"),
                inventory: RootInventory(),
                indexBuildToken: "x",
                sourceScannedAt: nil
            )
            XCTFail("Expected snapshot creation to fail")
        } catch {
            XCTAssertTrue(error is IndexSnapshotError)
        }
    }

    func testRepeatedSnapshotCreation() async throws {
        let fixture = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("a.txt").path, contents: Data("a".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let liveURL = fixture.temp.appendingPathComponent("index.sqlite")
        for index in 0..<5 {
            try await fixture.database.close()
            let record = try await snapshotStore.createSnapshot(
                rootID: fixture.rootID,
                liveDatabaseURL: liveURL,
                inventory: RootInventory(fileCount: 1, directoryCount: 1),
                indexBuildToken: "token-\(index)",
                sourceScannedAt: Date()
            )
            let snapshotDB = try await snapshotStore.openSnapshotDatabase(rootID: fixture.rootID, snapshotID: record.id)
            let nodeCount = try await snapshotDB.nodeCount()
            XCTAssertGreaterThan(nodeCount, 0)
        }
        let manifest = try await snapshotStore.manifest(for: fixture.rootID)
        XCTAssertEqual(manifest.completeSnapshots.count, 5)
    }

    func testBackupFinalizationWithDirectAPI() throws {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasBackupDirect-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        let source = temp.appendingPathComponent("source.sqlite")
        let dest = temp.appendingPathComponent("dest.sqlite")

        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(source.path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE t(x); INSERT INTO t VALUES(1);", nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)

        for _ in 0..<10 {
            try SQLiteDatabaseBackup.backup(from: source, to: dest)
            var verify: OpaquePointer?
            XCTAssertEqual(sqlite3_open_v2(dest.path, &verify, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
            var count = 0
            var stmt: OpaquePointer?
            sqlite3_prepare_v2(verify, "SELECT COUNT(*) FROM t;", -1, &stmt, nil)
            sqlite3_step(stmt)
            count = Int(sqlite3_column_int(stmt, 0))
            sqlite3_finalize(stmt)
            sqlite3_close(verify)
            XCTAssertEqual(count, 1)
        }
    }

    func testConcurrentReadDuringBackup() async throws {
        let fixture = try await buildIndexedFixture { root in
            for index in 0..<50 {
                FileManager.default.createFile(
                    atPath: root.appendingPathComponent("file\(index).txt").path,
                    contents: Data("x".utf8)
                )
            }
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let liveURL = fixture.temp.appendingPathComponent("index.sqlite")
        try await fixture.database.close()

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try SQLiteDatabaseBackup.backup(
                    from: liveURL,
                    to: fixture.temp.appendingPathComponent("concurrent-copy.sqlite")
                )
            }
            group.addTask {
                var db: OpaquePointer?
                guard sqlite3_open_v2(liveURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
                      let db else { return }
                defer { sqlite3_close(db) }
                for _ in 0..<20 {
                    var stmt: OpaquePointer?
                    if sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM nodes;", -1, &stmt, nil) == SQLITE_OK {
                        _ = sqlite3_step(stmt)
                        sqlite3_finalize(stmt)
                    }
                }
            }
            try await group.waitForAll()
        }
    }

    func testRescanThenSnapshot() async throws {
        let fixture = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("v1.txt").path, contents: Data("1".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let liveURL = fixture.temp.appendingPathComponent("index.sqlite")
        try await fixture.database.close()
        let first = try await snapshotStore.createSnapshot(
            rootID: fixture.rootID,
            liveDatabaseURL: liveURL,
            inventory: RootInventory(fileCount: 1, directoryCount: 1),
            indexBuildToken: "t1",
            sourceScannedAt: Date()
        )

        FileManager.default.createFile(atPath: fixture.rootURL.appendingPathComponent("v2.txt").path, contents: Data("2".utf8))
        _ = try await IndexBuildScanner().buildIndex(
            rootURL: fixture.rootURL,
            rootID: fixture.rootID,
            rootDisplayName: "Root",
            isFileRoot: false,
            database: fixture.database
        )
        try await fixture.database.setIndexBuildToken("t2")
        try await fixture.database.close()

        let second = try await snapshotStore.createSnapshot(
            rootID: fixture.rootID,
            liveDatabaseURL: liveURL,
            inventory: RootInventory(fileCount: 2, directoryCount: 1),
            indexBuildToken: "t2",
            sourceScannedAt: Date()
        )

        let firstDB = try await snapshotStore.openSnapshotDatabase(rootID: fixture.rootID, snapshotID: first.id)
        let secondDB = try await snapshotStore.openSnapshotDatabase(rootID: fixture.rootID, snapshotID: second.id)
        let firstCount = try await firstDB.nodeCount()
        let secondCount = try await secondDB.nodeCount()
        XCTAssertLessThan(firstCount, secondCount)
    }

    func testCompareSnapshotsDetectsAddedFile() async throws {
        let fixture = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("only-old.txt").path, contents: Data("1".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let liveURL = fixture.temp.appendingPathComponent("index.sqlite")
        try await fixture.database.close()
        let older = try await snapshotStore.createSnapshot(
            rootID: fixture.rootID,
            liveDatabaseURL: liveURL,
            inventory: RootInventory(fileCount: 1, directoryCount: 1),
            indexBuildToken: "t1",
            sourceScannedAt: Date()
        )

        FileManager.default.createFile(atPath: fixture.rootURL.appendingPathComponent("added.txt").path, contents: Data("2".utf8))
        _ = try await IndexBuildScanner().buildIndex(
            rootURL: fixture.rootURL,
            rootID: fixture.rootID,
            rootDisplayName: "Root",
            isFileRoot: false,
            database: fixture.database
        )
        try await fixture.database.setIndexBuildToken("t2")
        try await fixture.database.close()
        let newer = try await snapshotStore.createSnapshot(
            rootID: fixture.rootID,
            liveDatabaseURL: liveURL,
            inventory: RootInventory(fileCount: 2, directoryCount: 1),
            indexBuildToken: "t2",
            sourceScannedAt: Date()
        )

        func comparisonSide(for record: IndexSnapshotRecord) async throws -> DirectoryComparisonSide {
            let db = try await snapshotStore.openSnapshotDatabase(rootID: fixture.rootID, snapshotID: record.id)
            guard let nodeID = try await db.rootNodeID() else {
                XCTFail("Snapshot missing root node")
                throw IndexSnapshotError.snapshotMissing(record.id)
            }
            return DirectoryComparisonSide(
                rootID: fixture.rootID,
                nodeID: nodeID,
                rootDisplayName: "Root",
                folderDisplayName: "Root",
                anchorRelativePath: "",
                indexBuildToken: record.indexBuildToken,
                scanPhaseSummary: "Snapshot",
                availabilitySummary: "Historical",
                indexIsComplete: true,
                snapshotID: record.id,
                sourceDisplayName: record.displayTitle
            )
        }

        let result = try await DirectoryComparisonService.shared.compare(
            request: DirectoryComparisonRequest(
                sideA: try await comparisonSide(for: older),
                sideB: try await comparisonSide(for: newer)
            ),
            liveLookup: TempIndexStore(databases: [fixture.rootID: fixture.database]),
            snapshotStore: snapshotStore,
            useCache: false
        )
        XCTAssertEqual(result.summary.onlyInB, 1)
    }

    func testWALModeDatabaseBackup() async throws {
        let fixture = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("wal.txt").path, contents: Data("wal".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let liveURL = fixture.temp.appendingPathComponent("index.sqlite")
        try await fixture.database.close()

        var walDB: OpaquePointer?
        let walFlags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        XCTAssertEqual(sqlite3_open_v2(liveURL.path, &walDB, walFlags, nil), SQLITE_OK)
        defer { if walDB != nil { sqlite3_close(walDB) } }
        XCTAssertEqual(sqlite3_busy_timeout(walDB, 5_000), SQLITE_OK)
        XCTAssertEqual(
            sqlite3_exec(walDB, "PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;", nil, nil, nil),
            SQLITE_OK
        )
        _ = sqlite3_wal_checkpoint_v2(walDB, nil, SQLITE_CHECKPOINT_FULL, nil, nil)

        let dest = fixture.temp.appendingPathComponent("wal-backup.sqlite")
        try SQLiteDatabaseBackup.backup(from: liveURL, to: dest)

        sqlite3_close(walDB)
        walDB = nil

        try await snapshotStore.createSnapshot(
            rootID: fixture.rootID,
            liveDatabaseURL: liveURL,
            inventory: RootInventory(fileCount: 1, directoryCount: 1),
            indexBuildToken: "wal",
            sourceScannedAt: Date()
        )
    }

    func testInterruptedSnapshotDoesNotPublishManifestEntry() async throws {
        let rootID = UUID()

        do {
            _ = try await snapshotStore.createSnapshot(
                rootID: rootID,
                liveDatabaseURL: URL(fileURLWithPath: "/no/such/path.sqlite"),
                inventory: RootInventory(),
                indexBuildToken: "bad",
                sourceScannedAt: nil
            )
            XCTFail("Expected snapshot creation to fail")
        } catch {
            XCTAssertTrue(error is IndexSnapshotError)
        }

        let manifest = try await snapshotStore.manifest(for: rootID)
        XCTAssertTrue(manifest.completeSnapshots.isEmpty)
    }

    func testSnapshotIntegrityAfterReload() async throws {
        let fixture = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("persist.txt").path, contents: Data("p".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let liveURL = fixture.temp.appendingPathComponent("index.sqlite")
        try await fixture.database.close()
        let record = try await snapshotStore.createSnapshot(
            rootID: fixture.rootID,
            liveDatabaseURL: liveURL,
            inventory: RootInventory(fileCount: 1, directoryCount: 1),
            indexBuildToken: "persist",
            sourceScannedAt: Date()
        )

        let reloadedStore = IndexSnapshotStore()
        let manifest = try await reloadedStore.manifest(for: fixture.rootID)
        XCTAssertEqual(manifest.completeSnapshots.count, 1)
        let db = try await reloadedStore.openSnapshotDatabase(rootID: fixture.rootID, snapshotID: record.id)
        let nodeCount = try await db.nodeCount()
        XCTAssertGreaterThan(nodeCount, 0)
    }

    private func buildIndexedFixture(
        layout: (_ root: URL) throws -> Void
    ) async throws -> (rootID: UUID, database: SQLiteIndexDatabase, rootNodeID: Int64, temp: URL, rootURL: URL) {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasSnapshotCase-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let rootURL = temp.appendingPathComponent("Root", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try layout(rootURL)

        let dbURL = temp.appendingPathComponent("index.sqlite")
        let database = SQLiteIndexDatabase(dbURL: dbURL, rootID: rootID)
        let build = try await IndexBuildScanner().buildIndex(
            rootURL: rootURL,
            rootID: rootID,
            rootDisplayName: "Root",
            isFileRoot: false,
            database: database
        )
        try await database.setIndexBuildToken("test-token")
        return (rootID, database, build.rootNodeID, temp, rootURL)
    }
}
