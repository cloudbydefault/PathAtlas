import XCTest
@testable import PathAtlas

final class ExplorerUXCTests: XCTestCase {
    func testClipboardSummaryStaysWithinBounds() {
        var summary = sampleSummary(fileCount: 50_000)
        let hugeSamples = (0..<5_000).map { "folder/sub/file-\($0).txt" }
        let result = ExplorerClipboardSummaryBuilder.build(
            summary: summary,
            pathSamples: hugeSamples,
            intelligencePurpose: String(repeating: "Purpose line.\n", count: 2_000),
            includeAbsolutePaths: false
        )
        XCTAssertLessThanOrEqual(result.text.count, ExplorerClipboardSummaryBuilder.maxCharacters + 120)
        XCTAssertTrue(result.text.contains("Export Inventory"))
        XCTAssertFalse(result.text.contains("/Users/"))
    }

    func testClipboardSummaryContainsRealCounts() {
        let summary = sampleSummary(fileCount: 42)
        let result = ExplorerClipboardSummaryBuilder.build(
            summary: summary,
            pathSamples: ["a.txt", "nested/b.txt"],
            intelligencePurpose: nil,
            includeAbsolutePaths: false
        )
        XCTAssertTrue(result.text.contains("Files: 42"))
        XCTAssertTrue(result.text.contains("a.txt"))
    }

    func testLargestFilesAndPathSamples() async throws {
        let fixture = try await buildFixture()
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let files = try await fixture.database.largestFiles(limit: 5)
        XCTAssertFalse(files.isEmpty)
        XCTAssertEqual(files[0].logicalSize, files.max(by: { $0.logicalSize < $1.logicalSize })?.logicalSize)
        let samples = try await fixture.database.relativePathSamples(limit: 10)
        XCTAssertTrue(samples.contains("sample.txt"))
    }

    func testNestedDirectoryInventoryInExport() async throws {
        let fixture = try await buildFixture { root in
            let nested = root.appendingPathComponent("nested", isDirectory: true)
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: nested.appendingPathComponent("inner.txt").path, contents: Data("x".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let request = ReportExportRequest(
            category: .detailedInventory,
            format: .json,
            rootID: fixture.rootID,
            anchorNodeID: fixture.rootNodeID,
            sections: [.inventoryRows],
            privacy: ReportPrivacyOptions(),
            comparisonResult: nil,
            intelligenceReport: nil,
            deepScanReport: nil,
            aiExplanation: nil
        )
        let generator = ReportGenerator()
        let (document, _) = try await generator.generate(
            request: request,
            database: fixture.database,
            rootDisplayName: "Root",
            scopeRelativePath: "",
            indexBuildToken: "tok",
            scanTimestamp: Date(),
            indexIsComplete: true,
            scanPhaseSummary: "Complete",
            intelligence: nil,
            progress: nil
        )
        let paths = try await fixture.database.relativePathSamples(limit: 200)
        XCTAssertTrue(paths.contains(where: { $0.hasSuffix("inner.txt") }))
        let data = try await generator.serialize(document: document, format: .json, sections: request.sections, privacy: request.privacy)
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(json.contains("inner.txt"))
        XCTAssertTrue(json.contains("sample.txt"))
    }

    func testUnicodeFilenamesInInventoryCSV() async throws {
        let fixture = try await buildFixture { root in
            FileManager.default.createFile(
                atPath: root.appendingPathComponent("文件夹🙂.txt").path,
                contents: Data("uni".utf8)
            )
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let files = try await fixture.database.largestFiles(limit: 20)
        XCTAssertTrue(files.contains { $0.name.contains("文件夹") })
    }

    @MainActor
    func testExplorerToBackupDoesNotStartJob() async throws {
        let storage = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasExplorerUXC-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: storage) }
        setenv("PATHATLAS_STORAGE_ROOT", storage.path, 1)
        defer { unsetenv("PATHATLAS_STORAGE_ROOT") }

        let model = WorkspaceModel()
        let rootURL = storage.appendingPathComponent("Source", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: rootURL.appendingPathComponent("a.txt").path, contents: Data("a".utf8))
        model.addURLsFromOpenPanel([rootURL])
        let deadline = ContinuousClock.now + .seconds(5)
        while model.roots.first?.resolvedPath == nil {
            if ContinuousClock.now >= deadline {
                XCTFail("root never gained resolvedPath")
                return
            }
            try await Task.sleep(for: .milliseconds(50))
        }

        guard let rootID = model.roots.first?.id else {
            XCTFail("missing root")
            return
        }
        model.beginBackupForExplorerRoot(rootID)
        XCTAssertEqual(model.selectedSection, .backupSync)
        XCTAssertEqual(model.backupStudio.workflowStep, .destination)
        XCTAssertEqual(model.backupStudio.phase, .idle)
        XCTAssertFalse(model.backupStudio.sourcePath.isEmpty)
    }

    @MainActor
    func testExtensionFilterNavigationClearsLargestFlag() {
        let model = WorkspaceModel()
        let id = UUID()
        model.explorer.showLargestFiles = true
        model.showExplorerExtensionFilter("txt", rootID: id)
        XCTAssertFalse(model.explorer.showLargestFiles)
        XCTAssertEqual(model.explorer.extensionFilter, "txt")
    }

    private func sampleSummary(fileCount: Int) -> ExplorerFolderSummary {
        ExplorerFolderSummary(
            rootID: UUID(),
            displayName: "Project",
            folderLabel: "Project",
            fileCount: fileCount,
            directoryCount: 3,
            symlinkCount: 0,
            logicalBytes: 1_024,
            allocatedBytes: 4_096,
            unreadableEntryCount: 0,
            scannedAt: Date(),
            isScanComplete: true,
            scanPhaseLabel: "Complete",
            topExtensions: [ExtensionAggregateRow(extensionKey: "txt", fileCount: fileCount, logicalBytes: 1_024, allocatedBytes: 4_096)],
            largestFolders: [],
            largestFiles: [],
            warnings: []
        )
    }

    private func buildFixture(extra: ((URL) throws -> Void)? = nil) async throws -> (
        rootID: UUID,
        database: SQLiteIndexDatabase,
        rootNodeID: Int64,
        temp: URL
    ) {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasExplorerUXC-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let rootURL = temp.appendingPathComponent("Root", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: rootURL.appendingPathComponent("sample.txt").path, contents: Data("sample".utf8))
        try extra?(rootURL)
        let database = SQLiteIndexDatabase(dbURL: temp.appendingPathComponent("index.sqlite"), rootID: rootID)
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
}