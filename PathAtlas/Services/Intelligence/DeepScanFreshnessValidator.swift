import Foundation

struct DeepScanValidationResult: Sendable {
    let report: DeepScanReport
    let staleDocumentCount: Int
    let removedDocumentCount: Int
}

enum DeepScanFreshnessValidator {
    static func validate(
        report: DeepScanReport,
        database: SQLiteIndexDatabase
    ) async throws -> DeepScanValidationResult {
        var stale = 0
        var removed = 0
        var validatedDocuments: [ExtractedDocumentSummary] = []

        for doc in report.documents {
            guard doc.status == .scanned else {
                validatedDocuments.append(doc)
                continue
            }
            guard let node = try await database.node(id: doc.nodeID) else {
                removed += 1
                continue
            }
            if node.kind != .file {
                removed += 1
                continue
            }
            let sizeMismatch = doc.indexedLogicalSize.map { $0 != node.logicalSize } ?? false
            let dateMismatch: Bool = {
                guard let cached = doc.indexedModificationDate else { return false }
                guard let current = node.modificationDate else { return true }
                return abs(cached.timeIntervalSince(current)) > 1
            }()
            if sizeMismatch || dateMismatch {
                stale += 1
                validatedDocuments.append(doc)
            } else {
                validatedDocuments.append(doc)
            }
        }

        let stillPartial = report.isPartial
            || stale > 0
            || removed > 0
            || report.completionStatus != .complete

        let status: DeepScanCompletionStatus = switch report.completionStatus {
        case .cancelled: .cancelled
        case .failed: .failed
        case .partial: .partial
        case .complete: stillPartial ? .partial : .complete
        }

        let adjusted = DeepScanReport(
            rootID: report.rootID,
            folderNodeID: report.folderNodeID,
            folderName: report.folderName,
            indexBuildToken: report.indexBuildToken,
            scanToken: report.scanToken,
            startedAt: report.startedAt,
            completedAt: report.completedAt,
            isPartial: stillPartial,
            wasCancelled: report.wasCancelled,
            completionStatus: status,
            failureMessage: report.failureMessage,
            options: report.options,
            stats: report.stats,
            documents: validatedDocuments,
            verifiedContentFacts: report.verifiedContentFacts,
            contentEvidence: report.contentEvidence,
            recognizedTechnologies: report.recognizedTechnologies,
            recognizedDependencies: report.recognizedDependencies,
            enrichmentExplanation: report.enrichmentExplanation
        )

        return DeepScanValidationResult(
            report: adjusted,
            staleDocumentCount: stale,
            removedDocumentCount: removed
        )
    }
}
