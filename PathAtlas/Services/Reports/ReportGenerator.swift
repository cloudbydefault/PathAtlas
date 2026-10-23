import Foundation

actor ReportGenerator {
    private let dataProvider = ReportDataProvider()
    private var cancelFlag = false

    func cancel() {
        cancelFlag = true
    }

    func generate(
        request: ReportExportRequest,
        database: SQLiteIndexDatabase,
        rootDisplayName: String,
        scopeRelativePath: String,
        indexBuildToken: String?,
        scanTimestamp: Date?,
        indexIsComplete: Bool,
        scanPhaseSummary: String,
        intelligence: FolderIntelligenceReport?,
        progress: (@Sendable (Double, String) -> Void)?
    ) async throws -> (document: ReportDocumentPayload, preview: ReportPreviewModel) {
        cancelFlag = false
        guard request.format.isSupported(for: request.category) else {
            throw ReportError.unsupportedFormat
        }
        guard try await database.hasIndexContent() else {
            throw ReportError.indexNotReady
        }

        progress?(0.05, "Collecting indexed data…")
        try Task.checkCancellation()
        if cancelFlag { throw ReportError.cancelled }

        let document: ReportDocumentPayload
        switch request.category {
        case .folderOverview:
            let payload = try await dataProvider.loadOverview(
                request: request,
                database: database,
                rootDisplayName: rootDisplayName,
                scopeRelativePath: scopeRelativePath,
                indexBuildToken: indexBuildToken,
                scanTimestamp: scanTimestamp,
                indexIsComplete: indexIsComplete,
                scanPhaseSummary: scanPhaseSummary,
                intelligence: intelligence ?? request.intelligenceReport
            )
            document = .overview(payload)
        case .detailedInventory:
            let limit = request.format == .pdf ? dataProvider.pdfInventoryRowLimit : dataProvider.inventoryRowLimit
            progress?(0.2, "Streaming inventory rows…")
            let payload = try await dataProvider.loadInventory(
                request: request,
                database: database,
                rootDisplayName: rootDisplayName,
                scopeRelativePath: scopeRelativePath,
                indexBuildToken: indexBuildToken,
                scanTimestamp: scanTimestamp,
                indexIsComplete: indexIsComplete,
                scanPhaseSummary: scanPhaseSummary,
                rowLimit: limit
            )
            document = .inventory(payload)
        case .intelligence:
            document = .intelligence(dataProvider.loadIntelligence(
                request: request,
                rootDisplayName: rootDisplayName,
                scopeRelativePath: scopeRelativePath,
                indexBuildToken: indexBuildToken,
                scanTimestamp: scanTimestamp,
                indexIsComplete: indexIsComplete,
                scanPhaseSummary: scanPhaseSummary
            ))
        case .comparison:
            document = try .comparison(dataProvider.loadComparison(
                request: request,
                rootDisplayName: rootDisplayName,
                scopeRelativePath: scopeRelativePath,
                indexBuildToken: indexBuildToken,
                scanTimestamp: scanTimestamp,
                indexIsComplete: indexIsComplete,
                scanPhaseSummary: scanPhaseSummary,
                isTimeline: false
            ))
        case .timeline:
            document = try .comparison(dataProvider.loadComparison(
                request: request,
                rootDisplayName: rootDisplayName,
                scopeRelativePath: scopeRelativePath,
                indexBuildToken: indexBuildToken,
                scanTimestamp: scanTimestamp,
                indexIsComplete: indexIsComplete,
                scanPhaseSummary: scanPhaseSummary,
                isTimeline: true
            ))
        }

        progress?(0.85, "Building preview…")
        let preview = buildPreview(document: document, format: request.format)
        progress?(1.0, "Ready to export")
        return (document, preview)
    }

    @MainActor
    func serialize(
        document: ReportDocumentPayload,
        format: ReportFormat,
        sections: Set<ReportSection>,
        privacy: ReportPrivacyOptions
    ) throws -> Data {
        switch format {
        case .html:
            let html = ReportHTMLSerializer.render(document: document, sections: sections, privacy: privacy)
            guard let data = html.data(using: .utf8) else { throw ReportError.writeFailed("UTF-8 encoding") }
            return data
        case .markdown:
            let md = ReportMarkdownSerializer.render(document: document, sections: sections, privacy: privacy)
            guard let data = md.data(using: .utf8) else { throw ReportError.writeFailed("UTF-8 encoding") }
            return data
        case .json:
            return try ReportJSONSerializer.render(document: document)
        case .csv:
            let csv = ReportCSVSerializer.render(document: document, sections: sections)
            guard let data = csv.data(using: .utf8) else { throw ReportError.writeFailed("UTF-8 encoding") }
            return data
        case .pdf:
            let html = ReportHTMLSerializer.render(document: document, sections: sections, privacy: privacy)
            return ReportPDFExporter.export(html: html)
        }
    }

    private func buildPreview(document: ReportDocumentPayload, format: ReportFormat) -> ReportPreviewModel {
        switch document {
        case .overview(let payload):
            return ReportPreviewModel(
                title: "Folder Overview",
                subtitle: payload.provenance.rootDisplayName,
                format: format,
                lineSamples: [
                    "Files: \(payload.fileCount)",
                    "Logical: \(ByteFormatting.string(for: payload.logicalBytes))",
                    payload.intelligence.map { "Intelligence: \($0.primaryCategory.displayName)" }
                ].compactMap { $0 },
                estimatedRows: nil,
                warnings: payload.warnings
            )
        case .inventory(let payload):
            return ReportPreviewModel(
                title: "Detailed Inventory",
                subtitle: payload.provenance.scopeRelativePath,
                format: format,
                lineSamples: payload.rows.prefix(dataProvider.previewSampleLimit).map { $0.displayPath },
                estimatedRows: payload.totalListed,
                warnings: payload.warnings
            )
        case .intelligence(let payload):
            return ReportPreviewModel(
                title: "Intelligence Report",
                subtitle: payload.provenance.rootDisplayName,
                format: format,
                lineSamples: Array(payload.intelligence?.verifiedFacts.prefix(5) ?? []),
                estimatedRows: nil,
                warnings: payload.warnings
            )
        case .comparison(let payload):
            return ReportPreviewModel(
                title: payload.isTimeline ? "Timeline Report" : "Comparison Report",
                subtitle: "\(payload.result.sideA.sourceDisplayName) vs \(payload.result.sideB.sourceDisplayName)",
                format: format,
                lineSamples: payload.result.rows.prefix(dataProvider.previewSampleLimit).map(\.scopeRelativePath),
                estimatedRows: payload.result.rows.count,
                warnings: payload.warnings
            )
        }
    }
}
