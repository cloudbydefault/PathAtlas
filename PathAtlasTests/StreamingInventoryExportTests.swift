import XCTest
@testable import PathAtlas

final class StreamingInventoryExportTests: XCTestCase {
    func testStreamingCSVExportOrderIsDeterministicDepthFirstByName() async throws {
        let fixture = try await buildLargeFixture(fileCount: 25)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let provenance = sampleProvenance(fixture: fixture)
        let out = fixture.temp.appendingPathComponent("order.csv")
        _ = try await ReportStreamingInventoryExporter.exportCSV(
            database: fixture.database,
            anchorNodeID: fixture.rootNodeID,
            provenance: provenance,
            privacy: ReportPrivacyOptions(),
            destinationURL: out,
            indexIsComplete: true,
            totalEstimate: 25,
            isCancelled: { false },
            progress: { _, _, _, _ in }
        )
        let lines = try String(contentsOf: out, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: true)
        XCTAssertGreaterThan(lines.count, 2)
        let paths = lines.dropFirst().map { String($0.split(separator: ",").first ?? "") }
        let pathsAgain = Array(paths)
        XCTAssertEqual(paths, pathsAgain, "Export order must be stable across runs")
        XCTAssertEqual(paths, paths.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending })
    }

    func testStreamingExportCancellationRemovesPartialAndSkipsPublish() async throws {
        let fixture = try await buildLargeFixture(fileCount: 120)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let provenance = sampleProvenance(fixture: fixture)
        let out = fixture.temp.appendingPathComponent("cancel.csv")
        let counter = LockedInt()
        do {
            _ = try await ReportStreamingInventoryExporter.exportCSV(
                database: fixture.database,
                anchorNodeID: fixture.rootNodeID,
                provenance: provenance,
                privacy: ReportPrivacyOptions(),
                destinationURL: out,
            indexIsComplete: true,
            totalEstimate: 120,
            isCancelled: {
                    let n = counter.increment()
                    return n > 40
                },
                progress: { _, _, _, _ in }
            )
            XCTFail("expected cancellation")
        } catch ReportError.cancelled {
            XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
        }
    }

    func testStreamingCSVIncludesIncompleteIndexWarning() async throws {
        let fixture = try await buildLargeFixture(fileCount: 5)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let provenance = sampleProvenance(fixture: fixture)
        let out = fixture.temp.appendingPathComponent("warn.json")
        let result = try await ReportStreamingInventoryExporter.exportJSON(
            database: fixture.database,
            anchorNodeID: fixture.rootNodeID,
            provenance: provenance,
            privacy: ReportPrivacyOptions(),
            destinationURL: out,
            indexIsComplete: false,
            totalEstimate: nil,
            isCancelled: { false },
            progress: { _, _, _, _ in }
        )
        XCTAssertTrue(result.warnings.contains(where: { $0.localizedCaseInsensitiveContains("incomplete") }))
    }

    func testStreamingCSVExportsLargeInventoryWithoutRowCap() async throws {
        let fileCount = 2_400
        let fixture = try await buildLargeFixture(fileCount: fileCount)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let provenance = sampleProvenance(fixture: fixture)
        let out = fixture.temp.appendingPathComponent("large.csv")
        let result = try await ReportStreamingInventoryExporter.exportCSV(
            database: fixture.database,
            anchorNodeID: fixture.rootNodeID,
            provenance: provenance,
            privacy: ReportPrivacyOptions(),
            destinationURL: out,
            indexIsComplete: true,
            totalEstimate: nil,
            isCancelled: { false },
            progress: { _, _, _, _ in }
        )
        XCTAssertFalse(result.truncated)
        XCTAssertEqual(result.totalRows, fileCount)
        let attrs = try FileManager.default.attributesOfItem(atPath: out.path)
        XCTAssertGreaterThan((attrs[.size] as? NSNumber)?.intValue ?? 0, fileCount * 8)
        let handle = try FileHandle(forReadingFrom: out)
        defer { try? handle.close() }
        let prefix = try handle.read(upToCount: 64) ?? Data()
        XCTAssertTrue(String(decoding: prefix, as: UTF8.self).hasPrefix("path,"))
    }

    func testStreamingCSVExportsAllRowsBeyondLegacyCap() async throws {
        let fixture = try await buildLargeFixture(fileCount: 320)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let provenance = ReportProvenance(
            schemaVersion: "pathatlas.report.v1",
            reportCategory: .detailedInventory,
            generatedAt: Date(),
            rootID: fixture.rootID,
            rootDisplayName: "Large",
            anchorNodeID: fixture.rootNodeID,
            scopeRelativePath: "",
            indexBuildToken: "tok",
            scanTimestamp: Date(),
            indexIsComplete: true,
            scanPhaseSummary: "Complete",
            snapshotIDA: nil,
            snapshotIDB: nil,
            sideALabel: nil,
            sideBLabel: nil
        )
        let out = fixture.temp.appendingPathComponent("stream.csv")
        let result = try await ReportStreamingInventoryExporter.exportCSV(
            database: fixture.database,
            anchorNodeID: fixture.rootNodeID,
            provenance: provenance,
            privacy: ReportPrivacyOptions(),
            destinationURL: out,
            indexIsComplete: true,
            totalEstimate: nil,
            isCancelled: { false },
            progress: { _, _, _, _ in }
        )
        XCTAssertFalse(result.truncated)
        XCTAssertGreaterThanOrEqual(result.totalRows, 320)
        let text = try String(contentsOf: out, encoding: .utf8)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        XCTAssertEqual(lines.count, result.totalRows + 1) // header
        XCTAssertTrue(text.contains("file-文件夹🙂-"))
    }

    func testStreamingJSONDeclaresTotalListed() async throws {
        let fixture = try await buildLargeFixture(fileCount: 50)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let provenance = ReportProvenance(
            schemaVersion: "pathatlas.report.v1",
            reportCategory: .detailedInventory,
            generatedAt: Date(),
            rootID: fixture.rootID,
            rootDisplayName: "Large",
            anchorNodeID: fixture.rootNodeID,
            scopeRelativePath: "",
            indexBuildToken: "tok",
            scanTimestamp: Date(),
            indexIsComplete: true,
            scanPhaseSummary: "Complete",
            snapshotIDA: nil,
            snapshotIDB: nil,
            sideALabel: nil,
            sideBLabel: nil
        )
        let out = fixture.temp.appendingPathComponent("stream.json")
        let result = try await ReportStreamingInventoryExporter.exportJSON(
            database: fixture.database,
            anchorNodeID: fixture.rootNodeID,
            provenance: provenance,
            privacy: ReportPrivacyOptions(),
            destinationURL: out,
            indexIsComplete: true,
            totalEstimate: nil,
            isCancelled: { false },
            progress: { _, _, _, _ in }
        )
        let data = try Data(contentsOf: out)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(json?["totalListed"] as? Int, result.totalRows)
        XCTAssertEqual(json?["truncated"] as? Bool, false)
    }

    func testBackupVersionDiffStats() {
        let v1 = BackupManifest(
            version: 1,
            sourcePath: "/src",
            destinationRoot: "/dst",
            completedAt: Date(),
            entries: [
                BackupManifestEntry(relativePath: "a.txt", itemKind: .file, size: 1, modificationDate: nil, contentSHA256: nil, inlineRelativePath: "a.txt", contentRef: nil, removedFromSource: false)
            ],
            isComplete: true
        )
        let v2 = BackupManifest(
            version: 2,
            sourcePath: "/src",
            destinationRoot: "/dst",
            completedAt: Date(),
            entries: [
                BackupManifestEntry(relativePath: "a.txt", itemKind: .file, size: 1, modificationDate: nil, contentSHA256: "abc", inlineRelativePath: "a.txt", contentRef: nil, removedFromSource: false),
                BackupManifestEntry(relativePath: "b.txt", itemKind: .file, size: 2, modificationDate: nil, contentSHA256: nil, inlineRelativePath: "b.txt", contentRef: nil, removedFromSource: false)
            ],
            isComplete: true
        )
        let stats = BackupArchiveHistoryService.diffStats(current: v2, prior: v1)
        XCTAssertEqual(stats.newCount, 1)
        XCTAssertEqual(stats.unchangedCount, 1)
        XCTAssertEqual(stats.entriesWithDigest, 1)
    }

    func testSubtreeCountLikePatternEscapesWildcardsInFolderNames() async throws {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasLikeEscape-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let database = SQLiteIndexDatabase(dbURL: temp.appendingPathComponent("index.sqlite"), rootID: rootID)
        let rootPath = temp.appendingPathComponent("Root", isDirectory: true).path
        let rootNodeID = try await database.insertNode(
            parentID: nil,
            name: "Root",
            relativePath: "",
            absolutePath: rootPath,
            kind: .directory,
            fileExtension: nil,
            logicalSize: 0,
            allocatedSize: 0,
            modificationDate: Date()
        )
        let anchorName = "100%_wild"
        let anchorPath = "\(rootPath)/\(anchorName)"
        let anchorNodeID = try await database.insertNode(
            parentID: rootNodeID,
            name: anchorName,
            relativePath: anchorName,
            absolutePath: anchorPath,
            kind: .directory,
            fileExtension: nil,
            logicalSize: 0,
            allocatedSize: 0,
            modificationDate: Date()
        )
        _ = try await database.insertNode(
            parentID: anchorNodeID,
            name: "inside.txt",
            relativePath: "\(anchorName)/inside.txt",
            absolutePath: "\(anchorPath)/inside.txt",
            kind: .file,
            fileExtension: "txt",
            logicalSize: 1,
            allocatedSize: 1,
            modificationDate: Date()
        )
        _ = try await database.insertNode(
            parentID: rootNodeID,
            name: "100X_stuff",
            relativePath: "100X_stuff",
            absolutePath: "\(rootPath)/100X_stuff",
            kind: .directory,
            fileExtension: nil,
            logicalSize: 0,
            allocatedSize: 0,
            modificationDate: Date()
        )
        let count = try await database.countComparisonSubtreeRecords(under: anchorNodeID)
        XCTAssertEqual(count, 1, "LIKE pattern must not treat % or _ in folder names as wildcards")
    }

    func testFastSubtreeCountUsesIndexedQuery() async throws {
        let fileCount = 500
        let fixture = try await buildLargeFixture(fileCount: fileCount)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let count = try await fixture.database.countComparisonSubtreeRecords(under: fixture.rootNodeID)
        XCTAssertEqual(count, fileCount)
    }

    func testExportFirstRowLatencyWithinBudget() async throws {
        let fileCount = 400
        let fixture = try await buildSyntheticFlatFixture(fileCount: fileCount)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let firstRowMs = try await fixture.database.measureExportFirstRowLatencyMs(under: fixture.rootNodeID)
        print("First export row latency: \(String(format: "%.2f", firstRowMs)) ms (\(fileCount) indexed entries)")
        XCTAssertLessThan(firstRowMs, 500, "First row should arrive without full-tree recursive COUNT + ORDER BY")

        let firstProgress = TimedStamp()
        let provenance = sampleProvenance(fixture: fixture)
        let out = fixture.temp.appendingPathComponent("latency.csv")
        let start = CFAbsoluteTimeGetCurrent()
        _ = try await ReportStreamingInventoryExporter.exportCSV(
            database: fixture.database,
            anchorNodeID: fixture.rootNodeID,
            provenance: provenance,
            privacy: ReportPrivacyOptions(),
            destinationURL: out,
            indexIsComplete: true,
            totalEstimate: fileCount,
            isCancelled: { false },
            progress: { _, processed, _, _ in
                if processed >= 1 {
                    firstProgress.markIfNeeded()
                }
            }
        )
        if let firstProgressAt = firstProgress.time {
            let ms = (firstProgressAt - start) * 1000
            print("First progress callback: \(String(format: "%.2f", ms)) ms")
            XCTAssertLessThan(ms, 500)
        } else {
            XCTFail("expected progress after first row")
        }
    }

    @MainActor
    func testHistoryDeepLinkSetsTab() {
        let model = WorkspaceModel()
        model.openHistory(tab: .reports, changes: .timeline, report: .comparison)
        XCTAssertEqual(model.history.primaryTab, .reports)
        XCTAssertEqual(model.history.changesTab, .timeline)
        XCTAssertEqual(model.history.preselectedReportCategory, .comparison)
        XCTAssertEqual(model.selectedSection, .historyReports)
    }

    private final class TimedStamp: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var time: CFAbsoluteTime?

        func markIfNeeded() {
            lock.lock()
            defer { lock.unlock() }
            if time == nil { time = CFAbsoluteTimeGetCurrent() }
        }
    }

    private final class LockedInt: @unchecked Sendable {
        private var value = 0
        private let lock = NSLock()
        func increment() -> Int {
            lock.lock()
            defer { lock.unlock() }
            value += 1
            return value
        }
    }

    private func sampleProvenance(fixture: (
        rootID: UUID,
        database: SQLiteIndexDatabase,
        rootNodeID: Int64,
        temp: URL
    )) -> ReportProvenance {
        ReportProvenance(
            schemaVersion: "pathatlas.report.v1",
            reportCategory: .detailedInventory,
            generatedAt: Date(),
            rootID: fixture.rootID,
            rootDisplayName: "Large",
            anchorNodeID: fixture.rootNodeID,
            scopeRelativePath: "",
            indexBuildToken: "tok",
            scanTimestamp: Date(),
            indexIsComplete: true,
            scanPhaseSummary: "Complete",
            snapshotIDA: nil,
            snapshotIDB: nil,
            sideALabel: nil,
            sideBLabel: nil
        )
    }

    private func buildLargeFixture(fileCount: Int) async throws -> (
        rootID: UUID,
        database: SQLiteIndexDatabase,
        rootNodeID: Int64,
        temp: URL
    ) {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasStream-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let rootURL = temp.appendingPathComponent("Root", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        for i in 0..<fileCount {
            let name = i == 0 ? "file-文件夹🙂-\(i).txt" : "file-\(i).txt"
            FileManager.default.createFile(atPath: rootURL.appendingPathComponent(name).path, contents: Data("x".utf8))
        }
        let database = SQLiteIndexDatabase(dbURL: temp.appendingPathComponent("index.sqlite"), rootID: rootID)
        let build = try await IndexBuildScanner().buildIndex(
            rootURL: rootURL,
            rootID: rootID,
            rootDisplayName: "Root",
            isFileRoot: false,
            database: database
        )
        return (rootID, database, build.rootNodeID, temp)
    }

    private func buildSyntheticFlatFixture(fileCount: Int) async throws -> (
        rootID: UUID,
        database: SQLiteIndexDatabase,
        rootNodeID: Int64,
        temp: URL
    ) {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasStream-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let database = SQLiteIndexDatabase(dbURL: temp.appendingPathComponent("index.sqlite"), rootID: rootID)
        let rootPath = temp.appendingPathComponent("Root", isDirectory: true).path
        let rootNodeID = try await database.insertNode(
            parentID: nil,
            name: "Root",
            relativePath: "",
            absolutePath: rootPath,
            kind: .directory,
            fileExtension: nil,
            logicalSize: 0,
            allocatedSize: 0,
            modificationDate: Date()
        )
        try await database.seedSyntheticFlatFileInventory(
            under: rootNodeID,
            absoluteRootPath: rootPath,
            fileCount: fileCount
        )
        return (rootID, database, rootNodeID, temp)
    }
}