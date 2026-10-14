import Foundation

actor DeepScanService {
    static let shared = DeepScanService()
    private let cache = DeepScanCache()
    private let extractor = ContentExtractionService.shared

    func runDeepScan(
        rootID: UUID,
        folderNodeID: Int64,
        database: SQLiteIndexDatabase,
        options: DeepScanOptions,
        onProgress: @Sendable @escaping (DeepScanProgress) -> Void
    ) async throws -> DeepScanReport {
        guard let folderNode = try await database.node(id: folderNodeID) else {
            throw FolderIntelligenceServiceError.nodeNotFound
        }
        let buildToken = try await database.indexBuildToken() ?? ""
        let startedAt = Date()
        let scanToken = UUID().uuidString

        var files = try await database.subtreeIndexedFiles(under: folderNodeID, limit: options.limits.maxDocuments * 4)
        files = Self.prioritize(files: files)

        var progress = DeepScanProgress()
        var documents: [ExtractedDocumentSummary] = []
        var scannedCount = 0
        var extractedBytes = 0
        var stoppedEarly = false

        let deadline = Date().addingTimeInterval(options.limits.maxDurationSeconds)

        outer: for file in files {
            try Task.checkCancellation()
            if Date() > deadline {
                stoppedEarly = true
                break outer
            }
            if scannedCount >= options.limits.maxDocuments {
                stoppedEarly = true
                break outer
            }

            progress.filesConsidered += 1
            progress.currentFileName = file.name
            onProgress(progress)

            if file.logicalSize > options.limits.maxFileBytes {
                progress.skipped += 1
                documents.append(ExtractedDocumentSummary(
                    nodeID: file.id,
                    fileName: file.name,
                    relativePath: file.relativePath,
                    status: .skipped,
                    formatLabel: file.fileExtension ?? "unknown",
                    title: nil,
                    snippet: nil,
                    metadataFields: [:],
                    technologies: [],
                    dependencies: [],
                    evidenceLocation: nil,
                    skipReason: .oversize,
                    errorMessage: "Exceeds per-file limit",
                    indexedLogicalSize: file.logicalSize,
                    indexedModificationDate: file.modificationDate,
                    contentFingerprint: nil
                ))
                onProgress(progress)
                continue
            }

            if !ContentExtractorRegistry.isPotentiallySupported(node: file) && !(options.enableOCR && VisionOCRService.isImageFile(file)) {
                progress.unsupported += 1
                documents.append(ExtractedDocumentSummary(
                    nodeID: file.id,
                    fileName: file.name,
                    relativePath: file.relativePath,
                    status: .unsupported,
                    formatLabel: file.fileExtension ?? "unknown",
                    title: nil,
                    snippet: nil,
                    metadataFields: [:],
                    technologies: [],
                    dependencies: [],
                    evidenceLocation: nil,
                    skipReason: nil,
                    errorMessage: nil,
                    indexedLogicalSize: file.logicalSize,
                    indexedModificationDate: file.modificationDate,
                    contentFingerprint: nil
                ))
                onProgress(progress)
                continue
            }

            if extractedBytes >= options.limits.maxTotalExtractedTextBytes {
                progress.skipped += 1
                documents.append(ExtractedDocumentSummary(
                    nodeID: file.id,
                    fileName: file.name,
                    relativePath: file.relativePath,
                    status: .skipped,
                    formatLabel: file.fileExtension ?? "unknown",
                    title: nil,
                    snippet: nil,
                    metadataFields: [:],
                    technologies: [],
                    dependencies: [],
                    evidenceLocation: nil,
                    skipReason: .budgetText,
                    errorMessage: "Cumulative text budget reached",
                    indexedLogicalSize: file.logicalSize,
                    indexedModificationDate: file.modificationDate,
                    contentFingerprint: nil
                ))
                onProgress(progress)
                continue
            }

            let summary = try await extractor.extractDocument(node: file, options: options)
            documents.append(summary)
            switch summary.status {
            case .scanned:
                progress.scanned += 1
                scannedCount += 1
                extractedBytes += summary.snippet?.utf8.count ?? 0
                progress.extractedTextBytes = extractedBytes
            case .skipped: progress.skipped += 1
            case .failed: progress.failed += 1
            case .unsupported: progress.unsupported += 1
            }
            onProgress(progress)
        }

        let enrichment = IntelligenceEnrichment.build(from: documents, folderName: folderNode.name, rootID: rootID)
        let stats = DeepScanStats(
            scanned: progress.scanned,
            skipped: progress.skipped,
            failed: progress.failed,
            unsupported: progress.unsupported,
            considered: progress.filesConsidered,
            extractedTextBytes: progress.extractedTextBytes
        )

        let partial = stoppedEarly || progress.filesConsidered < files.count
        let completion: DeepScanCompletionStatus = if Task.isCancelled {
            .cancelled
        } else if partial {
            .partial
        } else {
            .complete
        }

        let report = DeepScanReport(
            rootID: rootID,
            folderNodeID: folderNodeID,
            folderName: folderNode.name,
            indexBuildToken: buildToken,
            scanToken: scanToken,
            startedAt: startedAt,
            completedAt: Date(),
            isPartial: partial,
            wasCancelled: Task.isCancelled,
            completionStatus: completion,
            failureMessage: nil,
            options: options,
            stats: stats,
            documents: documents,
            verifiedContentFacts: enrichment.facts,
            contentEvidence: enrichment.evidence,
            recognizedTechnologies: enrichment.technologies,
            recognizedDependencies: enrichment.dependencies,
            enrichmentExplanation: enrichment.explanation
        )
        try cache.save(report)
        return report
    }

    func loadCached(rootID: UUID, folderNodeID: Int64, buildToken: String) throws -> DeepScanReport? {
        try cache.load(rootID: rootID, folderNodeID: folderNodeID, buildToken: buildToken)
    }

    func loadValidatedCached(
        rootID: UUID,
        folderNodeID: Int64,
        buildToken: String,
        database: SQLiteIndexDatabase
    ) async throws -> DeepScanReport? {
        guard let cached = try loadCached(rootID: rootID, folderNodeID: folderNodeID, buildToken: buildToken) else {
            return nil
        }
        return try await DeepScanFreshnessValidator.validate(report: cached, database: database).report
    }

    func clearCachedScan(rootID: UUID, folderNodeID: Int64) throws {
        try cache.remove(rootID: rootID, folderNodeID: folderNodeID)
    }

    func purgeCache(for rootID: UUID) throws {
        try cache.removeAll(for: rootID)
    }

    private static func prioritize(files: [IndexedNodeRow]) -> [IndexedNodeRow] {
        let manifestNames = Set(FolderIntelligenceManifests.allManifestFilenames.map { $0.lowercased() })
        return files.sorted { lhs, rhs in
            let lp = manifestNames.contains(lhs.name.lowercased()) ? 0 : 1
            let rp = manifestNames.contains(rhs.name.lowercased()) ? 0 : 1
            if lp != rp { return lp < rp }
            return lhs.logicalSize < rhs.logicalSize
        }
    }
}

extension VisionOCRService {
    static func isImageFile(_ node: IndexedNodeRow) -> Bool {
        guard let ext = node.fileExtension?.lowercased() else { return false }
        return ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif", "bmp", "webp"].contains(ext)
    }
}
