import Foundation

enum IntelligenceEnrichment {
    struct Result: Sendable {
        let facts: [String]
        let evidence: [FolderIntelligenceEvidence]
        let technologies: [String]
        let dependencies: [String]
        let explanation: String
    }

    static func build(from documents: [ExtractedDocumentSummary], folderName: String, rootID: UUID) -> Result {
        let scanned = documents.filter { $0.status == .scanned }
        var facts: [String] = []
        var evidence: [FolderIntelligenceEvidence] = []
        var tech = Set<String>()
        var deps = Set<String>()

        for doc in scanned.prefix(24) {
            let title = doc.title ?? doc.fileName
            facts.append("Extracted content from “\(doc.relativePath)” (\(doc.formatLabel)): \(title).")
            if let loc = doc.evidenceLocation {
                facts.append("Evidence location for \(doc.fileName): \(loc).")
            }
            for (key, value) in doc.metadataFields.prefix(6) {
                facts.append("\(doc.fileName) — \(key): \(value)")
            }
            doc.technologies.forEach { tech.insert($0) }
            doc.dependencies.forEach { deps.insert($0) }
            evidence.append(FolderIntelligenceEvidence(
                kind: "Deep scan",
                detail: doc.relativePath + (doc.evidenceLocation.map { " (\($0))" } ?? ""),
                nodeID: doc.nodeID,
                rootID: rootID
            ))
        }

        let explanation: String
        if scanned.isEmpty {
            explanation = "Deep Scan did not extract readable content from supported files in “\(folderName)”. Structural metadata may still apply."
        } else {
            explanation = "Deep Scan read \(scanned.count) supported file(s) in “\(folderName)” and merged extracted facts with structural intelligence. Snippets are truncated and not stored in full."
        }

        return Result(
            facts: facts,
            evidence: evidence,
            technologies: Array(tech).sorted(),
            dependencies: Array(deps).sorted().prefix(20).map { String($0) },
            explanation: explanation
        )
    }

    static func merge(quick: FolderIntelligenceReport, deep: DeepScanReport?) -> FolderIntelligenceReport {
        guard let deep else { return quick }
        var facts = quick.verifiedFacts
        facts.append("--- Deep Scan (local content) ---")
        facts.append(contentsOf: deep.verifiedContentFacts)
        if deep.isPartial {
            facts.append("Deep Scan ended before all files were processed (partial results).")
        }
        if deep.wasCancelled {
            facts.append("Deep Scan was cancelled; counts reflect work completed before cancellation.")
        }

        var tech = Set(quick.technologies)
        deep.recognizedTechnologies.forEach { tech.insert($0) }

        var evidence = quick.notablePaths
        evidence.append(contentsOf: deep.contentEvidence.map {
            FolderIntelligenceEvidence(kind: $0.kind, detail: $0.detail, nodeID: $0.nodeID, rootID: deep.rootID)
        })

        var explanation = quick.explanation
        if let extra = deep.enrichmentExplanation {
            explanation += " " + extra
        }

        var uncertainty = quick.uncertaintyNotes
        if deep.completionStatus != .complete {
            uncertainty.append("Deep Scan status is “\(deep.completionStatus.rawValue)”; do not treat this folder as fully understood from content.")
        }

        return FolderIntelligenceReport(
            rootID: quick.rootID,
            nodeID: quick.nodeID,
            folderName: quick.folderName,
            absolutePath: quick.absolutePath,
            indexBuildToken: quick.indexBuildToken,
            analyzedAt: quick.analyzedAt,
            verifiedFacts: facts,
            primaryCategory: quick.primaryCategory,
            secondaryCategories: quick.secondaryCategories,
            categoryScores: quick.categoryScores,
            inferredPurpose: quick.inferredPurpose,
            explanation: explanation,
            uncertaintyNotes: uncertainty,
            confidence: quick.confidence,
            extensionHighlights: quick.extensionHighlights,
            notablePaths: evidence,
            technologies: Array(tech).sorted()
        )
    }
}
