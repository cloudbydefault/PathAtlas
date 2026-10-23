import XCTest
@testable import PathAtlas

final class ReportExportTests: XCTestCase {
    func testCSVFormulaInjectionNeutralized() {
        let escaped = ReportCSVFormatting.escapeField("=1+1")
        XCTAssertTrue(escaped.hasPrefix("'"))
        let row = ReportCSVFormatting.row(["=cmd", "+plus", "-minus", "@sum"])
        XCTAssertTrue(row.contains("'=cmd"))
    }

    func testCSVUnicodeFilename() {
        let row = ReportCSVFormatting.row(["文件夹/🙂.txt", "File", "txt"])
        XCTAssertTrue(row.contains("文件夹"))
    }

    func testHTMLEscapesPathCharacters() {
        let html = ReportHTMLSerializer.escape("<script>&\"")
        XCTAssertEqual(html, "&lt;script&gt;&amp;&quot;")
    }

    func testJSONSchemaValidForOverview() throws {
        let provenance = sampleProvenance(category: .folderOverview)
        let payload = ReportOverviewPayload(
            provenance: provenance,
            fileCount: 2,
            directoryCount: 1,
            symlinkCount: 0,
            logicalBytes: 100,
            allocatedBytes: 4096,
            extensions: [ExtensionAggregateRow(extensionKey: "txt", fileCount: 2, logicalBytes: 100, allocatedBytes: 4096)],
            largestFolders: [],
            largestFiles: [],
            hierarchyLines: ["."],
            intelligence: nil,
            warnings: []
        )
        let data = try ReportJSONSerializer.render(document: .overview(payload))
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(json?["schemaVersion"] as? String, "pathatlas.report.v1")
        XCTAssertEqual(json?["category"] as? String, "folderOverview")
    }

    func testFolderOverviewHTMLContainsProvenance() async throws {
        let fixture = try await buildFixture()
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let request = ReportExportRequest(
            category: .folderOverview,
            format: .html,
            rootID: fixture.rootID,
            anchorNodeID: fixture.rootNodeID,
            sections: ReportSection.defaults(for: .folderOverview),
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
        let data = try await generator.serialize(document: document, format: .html, sections: request.sections, privacy: request.privacy)
        let html = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(html.contains("PathAtlas Folder Overview"))
        XCTAssertTrue(html.contains("tok"))
        XCTAssertFalse(html.contains("<script>"))
    }

    func testDetailedInventoryCSVFileWritten() async throws {
        let fixture = try await buildFixture(extra: { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("=evil.csv").path, contents: Data("x".utf8))
        })
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let request = ReportExportRequest(
            category: .detailedInventory,
            format: .csv,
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
        let data = try await generator.serialize(document: document, format: .csv, sections: request.sections, privacy: request.privacy)
        let csv = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(csv.contains("path,kind"))
        XCTAssertTrue(csv.contains("'=evil.csv") || csv.contains("\"'=evil.csv"))
        let out = fixture.temp.appendingPathComponent("inventory.csv")
        try ReportExportService.writeAtomically(data: Data(csv.utf8), to: out)
        XCTAssertTrue(FileManager.default.fileExists(atPath: out.path))
    }

    func testPDFGenerationProducesBytes() async throws {
        let fixture = try await buildFixture()
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let request = ReportExportRequest(
            category: .folderOverview,
            format: .pdf,
            rootID: fixture.rootID,
            anchorNodeID: fixture.rootNodeID,
            sections: ReportSection.defaults(for: .folderOverview),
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
        let pdf = try await generator.serialize(document: document, format: .pdf, sections: request.sections, privacy: request.privacy)
        XCTAssertGreaterThan(pdf.count, 500)
        XCTAssertEqual(String(data: pdf.prefix(4), encoding: .ascii), "%PDF")
    }

    func testComparisonReportRequiresResult() async throws {
        let fixture = try await buildFixture()
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let request = ReportExportRequest(
            category: .comparison,
            format: .html,
            rootID: fixture.rootID,
            anchorNodeID: fixture.rootNodeID,
            sections: ReportSection.defaults(for: .comparison),
            privacy: ReportPrivacyOptions(),
            comparisonResult: nil,
            intelligenceReport: nil,
            deepScanReport: nil,
            aiExplanation: nil
        )
        let provider = ReportDataProvider()
        XCTAssertThrowsError(try provider.loadComparison(
            request: request,
            rootDisplayName: "Root",
            scopeRelativePath: "",
            indexBuildToken: "t",
            scanTimestamp: nil,
            indexIsComplete: true,
            scanPhaseSummary: "Complete",
            isTimeline: false
        ))
    }

    func testMarkdownOutput() async throws {
        let fixture = try await buildFixture()
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let request = ReportExportRequest(
            category: .folderOverview,
            format: .markdown,
            rootID: fixture.rootID,
            anchorNodeID: fixture.rootNodeID,
            sections: ReportSection.defaults(for: .folderOverview),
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
        let data = try await generator.serialize(document: document, format: .markdown, sections: request.sections, privacy: request.privacy)
        let md = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(md.contains("# PathAtlas Folder Overview"))
    }

    private func sampleProvenance(category: ReportCategory) -> ReportProvenance {
        ReportProvenance(
            schemaVersion: "pathatlas.report.v1",
            reportCategory: category,
            generatedAt: Date(),
            rootID: UUID(),
            rootDisplayName: "Sample",
            anchorNodeID: 1,
            scopeRelativePath: "",
            indexBuildToken: "token",
            scanTimestamp: Date(),
            indexIsComplete: true,
            scanPhaseSummary: "Complete",
            snapshotIDA: nil,
            snapshotIDB: nil,
            sideALabel: nil,
            sideBLabel: nil
        )
    }

    private func buildFixture(extra: ((URL) -> Void)? = nil) async throws -> (
        rootID: UUID,
        database: SQLiteIndexDatabase,
        rootNodeID: Int64,
        temp: URL
    ) {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasReportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let rootURL = temp.appendingPathComponent("Root", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: rootURL.appendingPathComponent("sample.txt").path, contents: Data("sample".utf8))
        extra?(rootURL)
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
