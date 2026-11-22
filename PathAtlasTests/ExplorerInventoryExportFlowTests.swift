import XCTest
import UniformTypeIdentifiers
@testable import PathAtlas

final class ExplorerInventoryExportFlowTests: XCTestCase {
    @MainActor
    func testPresentExportSetupShowsSheetSynchronously() {
        let model = WorkspaceModel()
        let rootID = UUID()
        XCTAssertFalse(model.explorerInventoryExport.isSetupSheetPresented)
        model.presentExplorerInventoryExportSetup(rootID: rootID)
        XCTAssertTrue(model.explorerInventoryExport.isSetupSheetPresented)
        XCTAssertEqual(model.explorerInventoryExport.activeRootID, rootID)
        XCTAssertFalse(model.explorerInventoryExport.isProgressSheetPresented)
    }

    @MainActor
    func testSavePanelInjectableHookReceivesConfiguration() async {
        let prior = ReportSavePanelService.presentSavePanel
        defer { ReportSavePanelService.presentSavePanel = prior }

        let config = ReportSavePanelConfiguration(
            defaultFilename: "PythonBench-inventory.csv",
            allowedContentType: .commaSeparatedText,
            title: "Export Inventory",
            message: "Choose destination"
        )
        var received: ReportSavePanelConfiguration?
        ReportSavePanelService.presentSavePanel = { incoming in
            received = incoming
            return nil
        }
        _ = await ReportSavePanelService.presentSavePanel(config)
        XCTAssertEqual(received?.defaultFilename, "PythonBench-inventory.csv")
    }

    @MainActor
    func testCopySummaryUnavailableWithoutIndex() async {
        let model = WorkspaceModel()
        let outcome = await model.copyExplorerSummaryToClipboard(rootID: UUID())
        XCTAssertEqual(outcome, .unavailable)
    }

    func testStreamingExportLargeInventoryFixture() async throws {
        let fileCount = 12_000
        let fixture = try await buildSyntheticIndexedFixture(fileCount: fileCount)
        defer { try? FileManager.default.removeItem(at: fixture.temp) }
        let provenance = sampleProvenance(fixture: fixture)
        let out = fixture.temp.appendingPathComponent("huge.csv")
        let start = CFAbsoluteTimeGetCurrent()
        let result = try await ReportStreamingInventoryExporter.exportCSV(
            database: fixture.database,
            anchorNodeID: fixture.rootNodeID,
            provenance: provenance,
            privacy: ReportPrivacyOptions(),
            destinationURL: out,
            indexIsComplete: true,
            totalEstimate: fileCount,
            isCancelled: { false },
            progress: { _, _, _, _ in }
        )
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        XCTAssertGreaterThanOrEqual(result.totalRows, fileCount)
        XCTAssertTrue(FileManager.default.fileExists(atPath: out.path))
        let attrs = try FileManager.default.attributesOfItem(atPath: out.path)
        XCTAssertGreaterThan((attrs[.size] as? NSNumber)?.intValue ?? 0, fileCount * 4)
        print("Large CSV export elapsed: \(String(format: "%.2f", elapsed))s rows=\(result.totalRows)")
        XCTAssertLessThan(elapsed, 120, "12k-row export should finish within 2 minutes")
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

    private func buildSyntheticIndexedFixture(fileCount: Int) async throws -> (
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