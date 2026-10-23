import Foundation

enum ReportFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case html
    case pdf
    case markdown
    case csv
    case json

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .html: "HTML"
        case .pdf: "PDF"
        case .markdown: "Markdown"
        case .csv: "Comma-separated (CSV)"
        case .json: "JSON"
        }
    }

    var fileExtension: String {
        switch self {
        case .html: "html"
        case .pdf: "pdf"
        case .markdown: "md"
        case .csv: "csv"
        case .json: "json"
        }
    }

    func isSupported(for category: ReportCategory) -> Bool {
        category.supportedFormats.contains(self)
    }
}

enum ReportCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case folderOverview
    case detailedInventory
    case intelligence
    case comparison
    case timeline

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .folderOverview: "Folder Overview"
        case .detailedInventory: "Detailed Inventory"
        case .intelligence: "Intelligence Report"
        case .comparison: "Comparison Report"
        case .timeline: "Timeline Report"
        }
    }

    var supportedFormats: [ReportFormat] {
        switch self {
        case .folderOverview: [.html, .pdf, .markdown, .json]
        case .detailedInventory: [.csv, .json, .html, .pdf, .markdown]
        case .intelligence: [.html, .pdf, .markdown, .json]
        case .comparison, .timeline: [.html, .pdf, .markdown, .csv, .json]
        }
    }
}

enum ReportSection: String, CaseIterable, Identifiable, Codable, Sendable {
    case provenance
    case summaryStatistics
    case extensionBreakdown
    case largestItems
    case hierarchySummary
    case structuralIntelligence
    case inventoryRows
    case intelligenceFacts
    case deepScan
    case aiExplanation
    case comparisonSummary
    case comparisonChanges
    case timelineDisclosure

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .provenance: "Data provenance"
        case .summaryStatistics: "Summary statistics"
        case .extensionBreakdown: "Extensions & categories"
        case .largestItems: "Largest files & folders"
        case .hierarchySummary: "Folder hierarchy"
        case .structuralIntelligence: "Structural Intelligence"
        case .inventoryRows: "Inventory rows"
        case .intelligenceFacts: "Verified facts & technologies"
        case .deepScan: "Deep Scan (cached)"
        case .aiExplanation: "AI explanation (session only)"
        case .comparisonSummary: "Comparison summary"
        case .comparisonChanges: "Change listing"
        case .timelineDisclosure: "Historical snapshot disclosure"
        }
    }

    static func defaults(for category: ReportCategory) -> Set<ReportSection> {
        switch category {
        case .folderOverview:
            return [.provenance, .summaryStatistics, .extensionBreakdown, .largestItems, .hierarchySummary, .structuralIntelligence]
        case .detailedInventory:
            return [.provenance, .inventoryRows]
        case .intelligence:
            return [.provenance, .intelligenceFacts, .deepScan, .structuralIntelligence]
        case .comparison:
            return [.provenance, .comparisonSummary, .comparisonChanges]
        case .timeline:
            return [.provenance, .timelineDisclosure, .comparisonSummary, .comparisonChanges]
        }
    }
}

struct ReportPrivacyOptions: Codable, Sendable, Equatable {
    var includeAbsolutePaths: Bool = false
    var includeHiddenFiles: Bool = false
    var includeExtractedExcerpts: Bool = false
    var includeAIExplanations: Bool = false
    var includeDetailedInventoryRows: Bool = true
}

struct ReportProvenance: Codable, Sendable, Equatable {
    let schemaVersion: String
    let reportCategory: ReportCategory
    let generatedAt: Date
    let rootID: UUID
    let rootDisplayName: String
    let anchorNodeID: Int64
    let scopeRelativePath: String
    let indexBuildToken: String?
    let scanTimestamp: Date?
    let indexIsComplete: Bool
    let scanPhaseSummary: String
    let snapshotIDA: UUID?
    let snapshotIDB: UUID?
    let sideALabel: String?
    let sideBLabel: String?
}

struct ReportExportRequest: Sendable {
    let category: ReportCategory
    let format: ReportFormat
    let rootID: UUID
    let anchorNodeID: Int64
    let sections: Set<ReportSection>
    let privacy: ReportPrivacyOptions
    let comparisonResult: DirectoryComparisonResult?
    let intelligenceReport: FolderIntelligenceReport?
    let deepScanReport: DeepScanReport?
    let aiExplanation: ValidatedFolderAIInterpretation?
}

struct ReportInventoryRow: Codable, Sendable, Equatable {
    let relativePath: String
    let displayPath: String
    let name: String
    let kind: String
    let fileExtension: String?
    let logicalSize: Int64
    let allocatedSize: Int64
    let modificationDate: Date?
    let isHidden: Bool
}

struct ReportOverviewPayload: Sendable {
    let provenance: ReportProvenance
    let fileCount: Int
    let directoryCount: Int
    let symlinkCount: Int
    let logicalBytes: Int64
    let allocatedBytes: Int64
    let extensions: [ExtensionAggregateRow]
    let largestFolders: [LargestFolderRow]
    let largestFiles: [ReportInventoryRow]
    let hierarchyLines: [String]
    let intelligence: FolderIntelligenceReport?
    let warnings: [String]
}

struct ReportInventoryPayload: Codable, Sendable {
    let provenance: ReportProvenance
    let rows: [ReportInventoryRow]
    let truncated: Bool
    let totalListed: Int
    let warnings: [String]
}

struct ReportIntelligencePayload: Sendable {
    let provenance: ReportProvenance
    let intelligence: FolderIntelligenceReport?
    let deepScan: DeepScanReport?
    let aiExplanation: ValidatedFolderAIInterpretation?
    let warnings: [String]
}

struct ReportComparisonPayload: Sendable {
    let provenance: ReportProvenance
    let result: DirectoryComparisonResult
    let isTimeline: Bool
    let warnings: [String]
}

enum ReportDocumentPayload: Sendable {
    case overview(ReportOverviewPayload)
    case inventory(ReportInventoryPayload)
    case intelligence(ReportIntelligencePayload)
    case comparison(ReportComparisonPayload)
}

struct ReportPreviewModel: Sendable, Equatable {
    let title: String
    let subtitle: String
    let format: ReportFormat
    let lineSamples: [String]
    let estimatedRows: Int?
    let warnings: [String]
}

enum ReportExportPhase: Equatable, Sendable {
    case idle
    case running(progress: Double, message: String)
    case complete
    case failed(message: String)
    case cancelled
}

enum ReportError: LocalizedError {
    case unsupportedFormat
    case indexNotReady
    case missingComparison
    case missingIntelligence
    case cancelled
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat: "This report type does not support the selected format."
        case .indexNotReady: "The index for this location is not ready."
        case .missingComparison: "Run a comparison or select timeline snapshots first."
        case .missingIntelligence: "No cached intelligence data for this folder."
        case .cancelled: "Report export was cancelled."
        case .writeFailed(let detail): "Could not write report: \(detail)"
        }
    }
}
