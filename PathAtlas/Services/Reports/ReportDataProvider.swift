import Foundation

struct ReportDataProvider: Sendable {
    let inventoryRowLimit = 250_000
    let pdfInventoryRowLimit = 5_000
    let previewSampleLimit = 40

    func buildProvenance(
        request: ReportExportRequest,
        rootDisplayName: String,
        scopeRelativePath: String,
        indexBuildToken: String?,
        scanTimestamp: Date?,
        indexIsComplete: Bool,
        scanPhaseSummary: String
    ) -> ReportProvenance {
        let comparison = request.comparisonResult
        return ReportProvenance(
            schemaVersion: "pathatlas.report.v1",
            reportCategory: request.category,
            generatedAt: Date(),
            rootID: request.rootID,
            rootDisplayName: rootDisplayName,
            anchorNodeID: request.anchorNodeID,
            scopeRelativePath: scopeRelativePath,
            indexBuildToken: indexBuildToken,
            scanTimestamp: scanTimestamp,
            indexIsComplete: indexIsComplete,
            scanPhaseSummary: scanPhaseSummary,
            snapshotIDA: comparison?.sideA.snapshotID,
            snapshotIDB: comparison?.sideB.snapshotID,
            sideALabel: comparison?.sideA.sourceDisplayName,
            sideBLabel: comparison?.sideB.sourceDisplayName
        )
    }

    func loadOverview(
        request: ReportExportRequest,
        database: SQLiteIndexDatabase,
        rootDisplayName: String,
        scopeRelativePath: String,
        indexBuildToken: String?,
        scanTimestamp: Date?,
        indexIsComplete: Bool,
        scanPhaseSummary: String,
        intelligence: FolderIntelligenceReport?
    ) async throws -> ReportOverviewPayload {
        let inventory = try await database.inventorySummary()
        let extensions = try await database.extensionAggregates(limit: 40)
        let largestFolders = try await database.largestDirectories(limit: 15)
        var largestFiles: [ReportInventoryRow] = []
        try await database.forEachComparisonSubtreeRecord(under: request.anchorNodeID) { record in
            guard record.kind == .file else { return }
            largestFiles.append(mapRecord(record, privacy: request.privacy))
        }
        largestFiles.sort { $0.logicalSize > $1.logicalSize }
        largestFiles = Array(largestFiles.prefix(20))

        var hierarchyLines: [String] = []
        if request.sections.contains(.hierarchySummary) {
            let chain = try await database.ancestorChain(of: request.anchorNodeID)
            hierarchyLines = chain.map { node in
                ReportPathFormatting.displayPath(
                    relativePath: node.relativePath,
                    absolutePath: node.absolutePath,
                    privacy: request.privacy
                )
            }
        }

        var warnings: [String] = []
        if !indexIsComplete {
            warnings.append("Index scan is incomplete; totals may change after scanning finishes.")
        }

        return ReportOverviewPayload(
            provenance: buildProvenance(
                request: request,
                rootDisplayName: rootDisplayName,
                scopeRelativePath: scopeRelativePath,
                indexBuildToken: indexBuildToken,
                scanTimestamp: scanTimestamp,
                indexIsComplete: indexIsComplete,
                scanPhaseSummary: scanPhaseSummary
            ),
            fileCount: inventory.fileCount,
            directoryCount: inventory.directoryCount,
            symlinkCount: inventory.symlinkCount,
            logicalBytes: inventory.logicalByteTotal,
            allocatedBytes: inventory.allocatedByteTotal,
            extensions: extensions,
            largestFolders: largestFolders,
            largestFiles: largestFiles,
            hierarchyLines: hierarchyLines,
            intelligence: intelligence,
            warnings: warnings
        )
    }

    func loadInventory(
        request: ReportExportRequest,
        database: SQLiteIndexDatabase,
        rootDisplayName: String,
        scopeRelativePath: String,
        indexBuildToken: String?,
        scanTimestamp: Date?,
        indexIsComplete: Bool,
        scanPhaseSummary: String,
        rowLimit: Int
    ) async throws -> ReportInventoryPayload {
        var rows: [ReportInventoryRow] = []
        var truncated = false
        try await database.forEachComparisonSubtreeRecord(under: request.anchorNodeID) { record in
            let mapped = mapRecord(record, privacy: request.privacy)
            if !request.privacy.includeHiddenFiles && mapped.isHidden { return }
            if rows.count >= rowLimit {
                truncated = true
                return
            }
            rows.append(mapped)
        }
        var warnings: [String] = []
        if truncated {
            warnings.append("Inventory listing truncated at \(rowLimit.formatted()) rows.")
        }
        if !indexIsComplete {
            warnings.append("Index scan is incomplete.")
        }
        return ReportInventoryPayload(
            provenance: buildProvenance(
                request: request,
                rootDisplayName: rootDisplayName,
                scopeRelativePath: scopeRelativePath,
                indexBuildToken: indexBuildToken,
                scanTimestamp: scanTimestamp,
                indexIsComplete: indexIsComplete,
                scanPhaseSummary: scanPhaseSummary
            ),
            rows: rows,
            truncated: truncated,
            totalListed: rows.count,
            warnings: warnings
        )
    }

    func loadIntelligence(
        request: ReportExportRequest,
        rootDisplayName: String,
        scopeRelativePath: String,
        indexBuildToken: String?,
        scanTimestamp: Date?,
        indexIsComplete: Bool,
        scanPhaseSummary: String
    ) -> ReportIntelligencePayload {
        var warnings: [String] = []
        if request.intelligenceReport == nil {
            warnings.append("No cached Structural Intelligence report for this folder.")
        }
        if request.deepScanReport == nil {
            warnings.append("No cached Deep Scan report for this folder.")
        }
        if request.privacy.includeAIExplanations, request.aiExplanation == nil {
            warnings.append("AI explanations are only included when already generated in this session.")
        }
        return ReportIntelligencePayload(
            provenance: buildProvenance(
                request: request,
                rootDisplayName: rootDisplayName,
                scopeRelativePath: scopeRelativePath,
                indexBuildToken: indexBuildToken,
                scanTimestamp: scanTimestamp,
                indexIsComplete: indexIsComplete,
                scanPhaseSummary: scanPhaseSummary
            ),
            intelligence: request.intelligenceReport,
            deepScan: request.privacy.includeExtractedExcerpts ? request.deepScanReport : nil,
            aiExplanation: request.privacy.includeAIExplanations ? request.aiExplanation : nil,
            warnings: warnings
        )
    }

    func loadComparison(
        request: ReportExportRequest,
        rootDisplayName: String,
        scopeRelativePath: String,
        indexBuildToken: String?,
        scanTimestamp: Date?,
        indexIsComplete: Bool,
        scanPhaseSummary: String,
        isTimeline: Bool
    ) throws -> ReportComparisonPayload {
        guard let result = request.comparisonResult else {
            throw ReportError.missingComparison
        }
        var warnings = result.warnings
        warnings.append("Matching entries are not verified byte-identical—only indexed metadata was compared.")
        if isTimeline {
            warnings.append("Historical snapshots preserve indexed metadata only. PathAtlas is not a backup tool and cannot recover removed file contents.")
        }
        return ReportComparisonPayload(
            provenance: buildProvenance(
                request: request,
                rootDisplayName: rootDisplayName,
                scopeRelativePath: scopeRelativePath,
                indexBuildToken: indexBuildToken,
                scanTimestamp: scanTimestamp,
                indexIsComplete: indexIsComplete,
                scanPhaseSummary: scanPhaseSummary
            ),
            result: result,
            isTimeline: isTimeline,
            warnings: warnings
        )
    }

    func mapRecord(
        _ record: SQLiteIndexDatabase.ComparisonSubtreeRecord,
        privacy: ReportPrivacyOptions
    ) -> ReportInventoryRow {
        ReportInventoryRow(
            relativePath: record.relativePath,
            displayPath: ReportPathFormatting.displayPath(
                relativePath: record.relativePath,
                absolutePath: record.absolutePath,
                privacy: privacy
            ),
            name: record.name,
            kind: kindLabel(record.kind),
            fileExtension: record.fileExtension,
            logicalSize: record.logicalSize,
            allocatedSize: record.allocatedSize,
            modificationDate: record.modificationDate,
            isHidden: ReportPathFormatting.isHiddenPath(record.relativePath, name: record.name)
        )
    }

    private func kindLabel(_ kind: IndexedNodeKind) -> String {
        switch kind {
        case .file: "File"
        case .directory: "Folder"
        case .symlink: "Symbolic link"
        case .package: "Package"
        }
    }
}
