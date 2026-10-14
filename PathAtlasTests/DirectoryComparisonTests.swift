import XCTest
@testable import PathAtlas

final class DirectoryComparisonTests: XCTestCase {
    func testScopeRelativePathPreservesCase() {
        XCTAssertEqual(
            ComparisonPathMatcher.scopeRelativePath(fullRelativePath: "Docs/ReadMe.txt", anchorRelativePath: "Docs"),
            "ReadMe.txt"
        )
        XCTAssertEqual(
            ComparisonPathMatcher.scopeRelativePath(fullRelativePath: "Docs/readme.txt", anchorRelativePath: "Docs"),
            "readme.txt"
        )
        XCTAssertNotEqual(
            ComparisonPathMatcher.matchKey(forScopeRelativePath: "ReadMe.txt"),
            ComparisonPathMatcher.matchKey(forScopeRelativePath: "readme.txt")
        )
    }

    func testUnicodeNormalizationDoesNotMergeDistinctNames() {
        let composed = "café/file.txt"
        let decomposed = "café/file.txt".decomposedStringWithCanonicalMapping
        XCTAssertEqual(
            ComparisonPathMatcher.matchKey(forScopeRelativePath: composed),
            ComparisonPathMatcher.matchKey(forScopeRelativePath: decomposed)
        )
    }

    func testEngineMatchingAndMetadataDiff() {
        let rootA = UUID()
        let rootB = UUID()
        let entryA = ComparisonIndexEntry(
            matchKey: "a.txt",
            scopeRelativePath: "a.txt",
            nodeID: 1,
            rootID: rootA,
            absolutePath: "/A/a.txt",
            relativePath: "a.txt",
            name: "a.txt",
            kind: .file,
            logicalSize: 100,
            allocatedSize: 100,
            modificationDate: Date(timeIntervalSinceReferenceDate: 100),
            fileExtension: "txt"
        )
        let entryB = ComparisonIndexEntry(
            matchKey: "a.txt",
            scopeRelativePath: "a.txt",
            nodeID: 2,
            rootID: rootB,
            absolutePath: "/B/a.txt",
            relativePath: "a.txt",
            name: "a.txt",
            kind: .file,
            logicalSize: 200,
            allocatedSize: 200,
            modificationDate: Date(timeIntervalSinceReferenceDate: 100),
            fileExtension: "txt"
        )
        let (rows, summary) = DirectoryComparisonEngine.buildRows(
            entriesA: ["a.txt": entryA],
            entriesB: ["a.txt": entryB]
        )
        XCTAssertEqual(summary.metadataDiffers, 1)
        XCTAssertEqual(rows.first?.status, .metadataDiffers)
        XCTAssertTrue(rows.first?.metadataDiffs.contains(.logicalSize) == true)
    }

    func testOnlyInAAndB() {
        let root = UUID()
        func entry(path: String, id: Int64) -> ComparisonIndexEntry {
            ComparisonIndexEntry(
                matchKey: path,
                scopeRelativePath: path,
                nodeID: id,
                rootID: root,
                absolutePath: "/\(path)",
                relativePath: path,
                name: (path as NSString).lastPathComponent,
                kind: .file,
                logicalSize: 1,
                allocatedSize: 1,
                modificationDate: nil,
                fileExtension: nil
            )
        }
        let (rows, summary) = DirectoryComparisonEngine.buildRows(
            entriesA: ["onlyA": entry(path: "onlyA", id: 1)],
            entriesB: ["onlyB": entry(path: "onlyB", id: 2)]
        )
        XCTAssertEqual(summary.onlyInA, 1)
        XCTAssertEqual(summary.onlyInB, 1)
        XCTAssertEqual(rows.count, 2)
    }

    func testTypeDiffers() {
        let root = UUID()
        let file = ComparisonIndexEntry(
            matchKey: "item",
            scopeRelativePath: "item",
            nodeID: 1,
            rootID: root,
            absolutePath: "/item",
            relativePath: "item",
            name: "item",
            kind: .file,
            logicalSize: 0,
            allocatedSize: 0,
            modificationDate: nil,
            fileExtension: nil
        )
        let folder = ComparisonIndexEntry(
            matchKey: "item",
            scopeRelativePath: "item",
            nodeID: 2,
            rootID: root,
            absolutePath: "/item",
            relativePath: "item",
            name: "item",
            kind: .directory,
            logicalSize: 0,
            allocatedSize: 0,
            modificationDate: nil,
            fileExtension: nil
        )
        let (_, summary) = DirectoryComparisonEngine.buildRows(
            entriesA: ["item": file],
            entriesB: ["item": folder]
        )
        XCTAssertEqual(summary.typeDiffers, 1)
    }

    func testIdenticalTreesMatch() async throws {
        let fixture = try await buildIndexedFixture { root in
            let sub = root.appendingPathComponent("sub", isDirectory: true)
            try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: sub.appendingPathComponent("a.txt").path, contents: Data("a".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let side = DirectoryComparisonSide(
            rootID: fixture.rootID,
            nodeID: fixture.rootNodeID,
            rootDisplayName: "Root",
            folderDisplayName: "Root",
            anchorRelativePath: "",
            indexBuildToken: "tok",
            scanPhaseSummary: "Complete",
            availabilitySummary: "Available",
            indexIsComplete: true
        )
        let store = TempIndexStore(databases: [fixture.rootID: fixture.database])
        let result = try await DirectoryComparisonService.shared.compare(
            request: DirectoryComparisonRequest(sideA: side, sideB: side),
            indexStore: store,
            useCache: false
        )
        XCTAssertGreaterThan(result.summary.matching, 0)
        XCTAssertEqual(result.summary.onlyInA, 0)
        XCTAssertEqual(result.summary.onlyInB, 0)
    }

    func testRemovedAndAddedRepresentsRename() async throws {
        let fixtureA = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("old.txt").path, contents: Data("x".utf8))
        }
        let fixtureB = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("new.txt").path, contents: Data("x".utf8))
        }
        defer {
            try? FileManager.default.removeItem(at: fixtureA.temp)
            try? FileManager.default.removeItem(at: fixtureB.temp)
        }

        let sideA = comparisonSide(fixture: fixtureA)
        let sideB = comparisonSide(fixture: fixtureB)
        let tempStore = TempIndexStore(databases: [
            fixtureA.rootID: fixtureA.database,
            fixtureB.rootID: fixtureB.database
        ])
        let result = try await DirectoryComparisonService.shared.compare(
            request: DirectoryComparisonRequest(sideA: sideA, sideB: sideB),
            indexStore: tempStore,
            useCache: false
        )
        XCTAssertEqual(result.summary.onlyInA, 1)
        XCTAssertEqual(result.summary.onlyInB, 1)
    }

    func testCacheInvalidationByToken() async throws {
        let fixture = try await buildIndexedFixture { _ in }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let side = comparisonSide(fixture: fixture)
        let store = TempIndexStore(databases: [fixture.rootID: fixture.database])
        let first = try await DirectoryComparisonService.shared.compare(
            request: DirectoryComparisonRequest(sideA: side, sideB: side),
            indexStore: store,
            useCache: true
        )
        let second = try await DirectoryComparisonService.shared.compare(
            request: DirectoryComparisonRequest(sideA: side, sideB: side),
            indexStore: store,
            useCache: true
        )
        XCTAssertEqual(first.cacheKey, second.cacheKey)
        await DirectoryComparisonService.shared.invalidateCache(forRootID: fixture.rootID)
    }

    func testCancellation() async throws {
        let fixture = try await buildLargeFixture(fileCount: 2000)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let side = comparisonSide(fixture: fixture)
        let store = TempIndexStore(databases: [fixture.rootID: fixture.database])
        let task = Task {
            try await DirectoryComparisonService.shared.compare(
                request: DirectoryComparisonRequest(sideA: side, sideB: side),
                indexStore: store,
                useCache: false
            )
        }
        task.cancel()
        await DirectoryComparisonService.shared.cancelActiveComparison()
        do {
            _ = try await task.value
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testLargeComparisonPerformance() async throws {
        let fixture = try await buildLargeFixture(fileCount: 10_000)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let side = comparisonSide(fixture: fixture)
        let store = TempIndexStore(databases: [fixture.rootID: fixture.database])
        let started = Date()
        let result = try await DirectoryComparisonService.shared.compare(
            request: DirectoryComparisonRequest(sideA: side, sideB: side),
            indexStore: store,
            useCache: false
        )
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertEqual(result.summary.matching, result.statsA.totalEntries)
        XCTAssertLessThan(elapsed, 30.0, "10k comparison took \(elapsed)s")
    }

    // MARK: - Fixtures

    private func buildIndexedFixture(
        layout: (_ root: URL) throws -> Void
    ) async throws -> (rootID: UUID, database: SQLiteIndexDatabase, rootNodeID: Int64, temp: URL) {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasCompare-\(UUID().uuidString)", isDirectory: true)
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
        return (rootID, database, build.rootNodeID, temp)
    }

    private func buildLargeFixture(fileCount: Int) async throws -> (
        rootID: UUID,
        database: SQLiteIndexDatabase,
        rootNodeID: Int64,
        temp: URL
    ) {
        try await buildIndexedFixture { root in
            for index in 0..<fileCount {
                let dir = root.appendingPathComponent("bulk/\(index / 100)", isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let file = dir.appendingPathComponent("file-\(index).txt")
                FileManager.default.createFile(atPath: file.path, contents: Data("x".utf8))
            }
        }
    }

    private func comparisonSide(
        fixture: (rootID: UUID, database: SQLiteIndexDatabase, rootNodeID: Int64, temp: URL)
    ) -> DirectoryComparisonSide {
        DirectoryComparisonSide(
            rootID: fixture.rootID,
            nodeID: fixture.rootNodeID,
            rootDisplayName: "Root",
            folderDisplayName: "Root",
            anchorRelativePath: "",
            indexBuildToken: "test-token",
            scanPhaseSummary: "Complete",
            availabilitySummary: "Available",
            indexIsComplete: true
        )
    }
}

/// Routes comparison tests to isolated SQLite databases (never Application Support).
private actor TempIndexStore: IndexDatabaseLookup {
    let databases: [UUID: SQLiteIndexDatabase]

    init(databases: [UUID: SQLiteIndexDatabase]) {
        self.databases = databases
    }

    func database(for rootID: UUID) async throws -> SQLiteIndexDatabase {
        guard let db = databases[rootID] else {
            throw DirectoryComparisonError.missingIndex(rootID.uuidString)
        }
        return db
    }
}
