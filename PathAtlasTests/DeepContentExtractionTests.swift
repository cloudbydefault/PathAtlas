import XCTest
@testable import PathAtlas

final class DeepContentExtractionTests: XCTestCase {
    private func tempFile(name: String, contents: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("PathAtlasDeep-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func node(for url: URL, id: Int64 = 1) -> IndexedNodeRow {
        IndexedNodeRow(
            id: id,
            rootID: UUID(),
            parentID: nil,
            name: url.lastPathComponent,
            relativePath: url.lastPathComponent,
            absolutePath: url.path,
            kind: .file,
            fileExtension: PathUtilities.fileExtension(for: url.path),
            logicalSize: Int64((try? Data(contentsOf: url).count) ?? 0),
            allocatedSize: 0,
            modificationDate: nil,
            directChildCount: 0,
            subtreeFileCount: 0,
            subtreeDirectoryCount: 0,
            subtreeLogicalSize: 0,
            subtreeAllocatedSize: 0
        )
    }

    func testPlainTextAndMarkdownExtraction() async throws {
        let md = try tempFile(name: "README.md", contents: "# Sample Project\n\nHello world.")
        let data = try Data(contentsOf: md)
        let input = ContentExtractionInput(node: node(for: md), data: data, options: .init())
        let out = PlainTextContentExtractor.extract(input: input, maxSnippetChars: 200)
        XCTAssertEqual(out?.title, "Sample Project")
        XCTAssertTrue(out?.snippet.contains("Hello") == true)
    }

    func testJSONPackageManifest() async throws {
        let json = try tempFile(name: "package.json", contents: #"{"name":"demo-app","version":"1.0.0","dependencies":{"lodash":"^4.0.0"}}"#)
        let data = try Data(contentsOf: json)
        let input = ContentExtractionInput(node: node(for: json), data: data, options: .init())
        let out = JSONContentExtractor.extract(input: input, maxSnippetChars: 400)
        XCTAssertEqual(out?.metadataFields["name"], "demo-app")
        XCTAssertTrue(out?.dependencies.contains("lodash") == true)
    }

    func testRequirementsTxtDependencies() async throws {
        let req = try tempFile(name: "requirements.txt", contents: "requests\nflask>=2.0\n")
        let data = try Data(contentsOf: req)
        let input = ContentExtractionInput(node: node(for: req), data: data, options: .init())
        let out = PythonConfigContentExtractor.extract(input: input, maxSnippetChars: 200)
        XCTAssertTrue(out?.dependencies.contains("requests") == true)
    }

    func testUnsupportedBinaryNotReadableAsText() async throws {
        let bin = try tempFile(name: "data.bin", contents: "\u{0000}\u{0001}\u{0002}")
        let node = self.node(for: bin)
        XCTAssertFalse(ContentExtractorRegistry.isPotentiallySupported(node: node))
    }

    func testOCRDisabledByDefault() async throws {
        let png = try tempFile(name: "scan.png", contents: "not a real png")
        let node = self.node(for: png)
        let result = await VisionOCRService.recognizeTextIfEnabled(for: node, options: .init(enableOCR: false))
        XCTAssertNil(result)
    }

    func testOversizeFileSkippedByReader() {
        let limits = DeepScanLimits(maxFileBytes: 8)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("PathAtlasDeepBig-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let big = dir.appendingPathComponent("big.txt")
        FileManager.default.createFile(atPath: big.path, contents: Data(repeating: 0x41, count: 64))
        XCTAssertThrowsError(try SafeFileReader.readPrefix(at: big.path, maxBytes: limits.maxFileBytes))
    }

    func testDeepScanCacheInvalidatesOnTokenChange() throws {
        let cache = DeepScanCache()
        let rootID = UUID()
        let report = DeepScanReport(
            rootID: rootID,
            folderNodeID: 1,
            folderName: "Root",
            indexBuildToken: "a",
            scanToken: "s",
            startedAt: Date(),
            completedAt: Date(),
            isPartial: false,
            wasCancelled: false,
            completionStatus: .complete,
            failureMessage: nil,
            options: .init(),
            stats: DeepScanStats(scanned: 1, skipped: 0, failed: 0, unsupported: 0, considered: 1, extractedTextBytes: 10),
            documents: [],
            verifiedContentFacts: [],
            contentEvidence: [],
            recognizedTechnologies: [],
            recognizedDependencies: [],
            enrichmentExplanation: nil
        )
        let isolated = FileManager.default.temporaryDirectory.appendingPathComponent("PathAtlasDeepCache-\(UUID().uuidString)")
        setenv("PATHATLAS_STORAGE_ROOT", isolated.path, 1)
        defer { unsetenv("PATHATLAS_STORAGE_ROOT") }
        try cache.save(report)
        XCTAssertNotNil(try cache.load(rootID: rootID, folderNodeID: 1, buildToken: "a"))
        XCTAssertNil(try cache.load(rootID: rootID, folderNodeID: 1, buildToken: "b"))
    }
}
