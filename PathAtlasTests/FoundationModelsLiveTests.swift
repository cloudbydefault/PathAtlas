import XCTest
@testable import PathAtlas

/// Opt-in live Apple Foundation Models checks (set `PATHATLAS_LIVE_FM=1` in the test scheme).
final class FoundationModelsLiveTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["PATHATLAS_LIVE_FM"] == "1",
            "Set PATHATLAS_LIVE_FM=1 to run live on-device model tests."
        )
        try super.setUpWithError()
    }

    @available(macOS 26.0, *)
    func testLargePackagePromptFitsTokenBudget() async throws {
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
        let quick = FolderIntelligenceReport(
            rootID: rootID,
            nodeID: 1,
            folderName: "Condominium",
            absolutePath: "/Condominium",
            indexBuildToken: "t",
            analyzedAt: Date(),
            verifiedFacts: ["Indexed folder with many documents."],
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
        let package = EvidencePackageBuilder.build(quick: quick, deep: deep, rootID: rootID, profile: .standard)
        let prompt = EvidencePackageBuilder.promptText(from: package)
        let contextSize = await AppleModelTokenEstimator.contextSize()
        let measured = try await AppleModelTokenEstimator.measuredPromptTokens(prompt: prompt)
        let maxPrompt = ModelTokenBudget.maxPromptTokens(contextSize: contextSize)
        XCTAssertLessThanOrEqual(
            measured + ModelTokenBudget.structuredOutputReserve,
            contextSize - ModelTokenBudget.responseReserve,
            "prompt=\(measured) context=\(contextSize) maxPrompt=\(maxPrompt)"
        )
    }

    @available(macOS 26.0, *)
    func testMinimalPackageGeneratesExplanation() async throws {
        let provider = AppleOnDeviceAIProvider()
        guard case .available = await provider.availability() else {
            throw XCTSkip("Apple Intelligence model not available on this machine.")
        }
        let rootID = UUID()
        let package = FolderEvidencePackage(
            rootID: rootID,
            folderNodeID: 1,
            folderName: "Smoke",
            indexBuildToken: "t",
            structuralSummary: "Test folder",
            primaryCategory: "Documents",
            verifiedFacts: ["Two text files indexed."],
            deepScanComplete: false,
            deepScanStatus: "none",
            extractedSnippets: [("node:1", "a.txt", "Hello from file A.")],
            technologies: [],
            dependencies: [],
            evidenceItems: [
                FolderEvidenceItem(
                    evidenceID: "node:1",
                    nodeID: 1,
                    rootID: rootID,
                    relativePath: "a.txt",
                    kind: "Extracted",
                    detail: "a.txt"
                )
            ],
            packagingProfile: .minimal,
            totalScannedDocuments: 1,
            includedSnippetCount: 1,
            evidenceWasSampled: false,
            totalSubtreeFiles: 2
        )
        let interpretation = try await provider.generateExplanation(package: package)
        XCTAssertFalse(interpretation.purposeSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
