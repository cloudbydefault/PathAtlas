import XCTest
@testable import PathAtlas

@MainActor
final class DeepScanFreshnessTests: XCTestCase {
    func testStaleSizeMarksPartialOnReload() async throws {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("PathAtlasFresh-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        let rootURL = temp.appendingPathComponent("Root", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let fileURL = rootURL.appendingPathComponent("note.txt")
        FileManager.default.createFile(atPath: fileURL.path, contents: Data("hello".utf8))

        let dbURL = temp.appendingPathComponent("index.sqlite")
        let database = SQLiteIndexDatabase(dbURL: dbURL, rootID: rootID)
        let build = try await IndexBuildScanner().buildIndex(
            rootURL: rootURL,
            rootID: rootID,
            rootDisplayName: "Root",
            isFileRoot: false,
            database: database
        )
        try await database.setIndexBuildToken("fresh-token")

        let fileNode = try await database.search(query: "note").first!
        let staleReport = DeepScanReport(
            rootID: rootID,
            folderNodeID: build.rootNodeID,
            folderName: "Root",
            indexBuildToken: "fresh-token",
            scanToken: "s1",
            startedAt: Date(),
            completedAt: Date(),
            isPartial: false,
            wasCancelled: false,
            completionStatus: .complete,
            failureMessage: nil,
            options: .init(),
            stats: DeepScanStats(scanned: 1, skipped: 0, failed: 0, unsupported: 0, considered: 1, extractedTextBytes: 10),
            documents: [
                ExtractedDocumentSummary(
                    nodeID: fileNode.id,
                    fileName: fileNode.name,
                    relativePath: fileNode.relativePath,
                    status: .scanned,
                    formatLabel: "text",
                    title: "note",
                    snippet: "hello",
                    metadataFields: [:],
                    technologies: [],
                    dependencies: [],
                    evidenceLocation: nil,
                    skipReason: nil,
                    errorMessage: nil,
                    indexedLogicalSize: 999,
                    indexedModificationDate: fileNode.modificationDate,
                    contentFingerprint: "abc"
                )
            ],
            verifiedContentFacts: [],
            contentEvidence: [],
            recognizedTechnologies: [],
            recognizedDependencies: [],
            enrichmentExplanation: nil
        )

        let validated = try await DeepScanFreshnessValidator.validate(report: staleReport, database: database)
        XCTAssertEqual(validated.staleDocumentCount, 1)
        XCTAssertEqual(validated.report.completionStatus, .partial)
    }

    func testClearDeepScanPreservesQuickMerge() async throws {
        let rootID = UUID()
        let quick = FolderIntelligenceReport(
            rootID: rootID,
            nodeID: 1,
            folderName: "R",
            absolutePath: "/R",
            indexBuildToken: "t",
            analyzedAt: Date(),
            verifiedFacts: ["v"],
            primaryCategory: .unknown,
            secondaryCategories: [],
            categoryScores: [],
            inferredPurpose: "unknown",
            explanation: "e",
            uncertaintyNotes: [],
            confidence: .low,
            extensionHighlights: [],
            notablePaths: [],
            technologies: []
        )
        let merged = IntelligenceEnrichment.merge(quick: quick, deep: nil)
        XCTAssertFalse(merged.verifiedFacts.contains(where: { $0.contains("Deep Scan") }))
    }
}
