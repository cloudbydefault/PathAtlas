import XCTest
@testable import PathAtlas

private final class OverflowOnceMockProvider: OnDeviceAIProvider, @unchecked Sendable {
    var calls = 0

    func availability() async -> AIModelAvailability { .available }

    func generateExplanation(package: FolderEvidencePackage) async throws -> FolderAIInterpretation {
        calls += 1
        if package.packagingProfile == .standard {
            throw OnDeviceAIError.contextTooLarge
        }
        return FolderAIInterpretation(
            purposeSummary: "Recovered",
            importantContents: [],
            technologies: [],
            explorationStartingPoints: [],
            evidenceReferences: package.evidenceItems.map(\.evidenceID),
            limitations: ""
        )
    }

    func answerQuestion(_ question: String, package: FolderEvidencePackage) async throws -> FolderAIAnswerPayload {
        try await generateExplanation(package: package)
        return FolderAIAnswerPayload(answer: "ok", evidenceReferences: [], limitations: "")
    }
}

final class FolderAIContextBudgetTests: XCTestCase {
    override func tearDown() {
        OnDeviceAIProviderFactory.testingProvider = nil
        super.tearDown()
    }

    func testLargeDeepScanPackageSamplesSnippets() {
        let rootID = UUID()
        var docs: [ExtractedDocumentSummary] = []
        for index in 0..<120 {
            docs.append(ExtractedDocumentSummary(
                nodeID: Int64(index + 1),
                fileName: "file\(index).txt",
                relativePath: "folder/file\(index).txt",
                status: .scanned,
                formatLabel: "text",
                title: nil,
                snippet: String(repeating: "x", count: 400),
                metadataFields: [:],
                technologies: [],
                dependencies: [],
                evidenceLocation: nil,
                skipReason: nil,
                errorMessage: nil,
                indexedLogicalSize: 400,
                indexedModificationDate: nil,
                contentFingerprint: nil
            ))
        }
        let deep = DeepScanReport(
            rootID: rootID,
            folderNodeID: 1,
            folderName: "Condominium",
            indexBuildToken: "t",
            scanToken: "s",
            startedAt: Date(),
            completedAt: Date(),
            isPartial: false,
            wasCancelled: false,
            completionStatus: .complete,
            failureMessage: nil,
            options: .init(),
            stats: DeepScanStats(scanned: 120, skipped: 0, failed: 0, unsupported: 0, considered: 120, extractedTextBytes: 1000),
            documents: docs,
            verifiedContentFacts: [],
            contentEvidence: [],
            recognizedTechnologies: [],
            recognizedDependencies: [],
            enrichmentExplanation: nil
        )
        let quick = sampleQuick(rootID: rootID)
        let package = EvidencePackageBuilder.build(quick: quick, deep: deep, rootID: rootID, profile: .standard)
        XCTAssertEqual(package.includedSnippetCount, EvidencePackagingProfile.standard.maxSnippets)
        XCTAssertTrue(package.evidenceWasSampled)
        let prompt = EvidencePackageBuilder.promptText(from: package)
        XCTAssertLessThan(prompt.count, 8_000)
    }

    func testStructuralFactsExcludeDeepDump() {
        var facts = ["--- Deep Scan ---", "Extracted content from foo", "Indexed folder ok"]
        facts.append(contentsOf: (0..<30).map { "Extracted content from \($0)" })
        let quick = sampleQuick(rootID: UUID(), facts: facts)
        let package = EvidencePackageBuilder.build(quick: quick, deep: nil, rootID: quick.rootID, profile: .compact)
        XCTAssertFalse(package.verifiedFacts.contains(where: { $0.hasPrefix("Extracted content") }))
        XCTAssertLessThanOrEqual(package.verifiedFacts.count, EvidencePackagingProfile.compact.maxStructuralFacts)
    }

    func testContextOverflowRetriesWithSmallerProfile() async throws {
        let mock = OverflowOnceMockProvider()
        OnDeviceAIProviderFactory.testingProvider = mock
        let service = OnDeviceAIService(provider: mock)
        let result = try await service.explain(quick: sampleQuick(rootID: UUID()), deep: nil)
        XCTAssertEqual(result.purposeSummary, "Recovered")
        XCTAssertGreaterThanOrEqual(mock.calls, 2)
    }

    func testTokenBudgetConservativeFor4096Window() {
        let maxPrompt = ModelTokenBudget.maxPromptTokens(contextSize: 4096)
        XCTAssertLessThan(maxPrompt, 2800)
        XCTAssertGreaterThan(maxPrompt, 1500)
    }

    func testSmallFolderUsesAllAvailableSnippets() {
        let rootID = UUID()
        let docs = (1...3).map { index in
            ExtractedDocumentSummary(
                nodeID: Int64(index),
                fileName: "doc\(index).txt",
                relativePath: "doc\(index).txt",
                status: .scanned,
                formatLabel: "text",
                title: nil,
                snippet: "Short snippet \(index)",
                metadataFields: [:],
                technologies: [],
                dependencies: [],
                evidenceLocation: nil,
                skipReason: nil,
                errorMessage: nil,
                indexedLogicalSize: 20,
                indexedModificationDate: nil,
                contentFingerprint: nil
            )
        }
        let deep = DeepScanReport(
            rootID: rootID,
            folderNodeID: 1,
            folderName: "Small",
            indexBuildToken: "t",
            scanToken: "s",
            startedAt: Date(),
            completedAt: Date(),
            isPartial: false,
            wasCancelled: false,
            completionStatus: .complete,
            failureMessage: nil,
            options: .init(),
            stats: DeepScanStats(scanned: 3, skipped: 0, failed: 0, unsupported: 0, considered: 3, extractedTextBytes: 60),
            documents: docs,
            verifiedContentFacts: [],
            contentEvidence: [],
            recognizedTechnologies: [],
            recognizedDependencies: [],
            enrichmentExplanation: nil
        )
        let package = EvidencePackageBuilder.build(quick: sampleQuick(rootID: rootID), deep: deep, rootID: rootID)
        XCTAssertEqual(package.includedSnippetCount, 3)
        XCTAssertFalse(package.evidenceWasSampled)
    }

    func testLongFilenamesDoNotBreakEvidenceIDs() {
        let longName = String(repeating: "a", count: 200) + ".txt"
        let rootID = UUID()
        let doc = ExtractedDocumentSummary(
            nodeID: 42,
            fileName: longName,
            relativePath: "nested/\(longName)",
            status: .scanned,
            formatLabel: "text",
            title: nil,
            snippet: "content",
            metadataFields: [:],
            technologies: [],
            dependencies: [],
            evidenceLocation: nil,
            skipReason: nil,
            errorMessage: nil,
            indexedLogicalSize: 10,
            indexedModificationDate: nil,
            contentFingerprint: nil
        )
        let deep = DeepScanReport(
            rootID: rootID,
            folderNodeID: 1,
            folderName: "LongNames",
            indexBuildToken: "t",
            scanToken: "s",
            startedAt: Date(),
            completedAt: Date(),
            isPartial: false,
            wasCancelled: false,
            completionStatus: .complete,
            failureMessage: nil,
            options: .init(),
            stats: DeepScanStats(scanned: 1, skipped: 0, failed: 0, unsupported: 0, considered: 1, extractedTextBytes: 10),
            documents: [doc],
            verifiedContentFacts: [],
            contentEvidence: [],
            recognizedTechnologies: [],
            recognizedDependencies: [],
            enrichmentExplanation: nil
        )
        let package = EvidencePackageBuilder.build(quick: sampleQuick(rootID: rootID), deep: deep, rootID: rootID)
        XCTAssertEqual(package.evidenceItems.first?.evidenceID, "node:42")
        let prompt = EvidencePackageBuilder.promptText(from: package)
        XCTAssertTrue(prompt.contains("node:42"))
    }

    private func sampleQuick(rootID: UUID = UUID(), facts: [String] = ["Indexed folder."]) -> FolderIntelligenceReport {
        FolderIntelligenceReport(
            rootID: rootID,
            nodeID: 1,
            folderName: "Condominium",
            absolutePath: "/Condominium",
            indexBuildToken: "t",
            analyzedAt: Date(),
            verifiedFacts: facts,
            primaryCategory: .documentCollection,
            secondaryCategories: [],
            categoryScores: [],
            inferredPurpose: "Documents",
            explanation: "e",
            uncertaintyNotes: [],
            confidence: .moderate,
            extensionHighlights: [ExtensionHighlightRow(ext: "pdf", fileCount: 150, logicalBytes: 1000)],
            notablePaths: [],
            technologies: []
        )
    }
}
