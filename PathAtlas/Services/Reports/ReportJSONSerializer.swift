import Foundation

enum ReportJSONSerializer {
    static func render(document: ReportDocumentPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        switch document {
        case .overview(let payload):
            return try encoder.encode(JSONOverview(payload))
        case .inventory(let payload):
            return try encoder.encode(JSONInventory(payload))
        case .intelligence(let payload):
            return try encoder.encode(JSONIntelligence(payload))
        case .comparison(let payload):
            return try encoder.encode(JSONComparison(payload))
        }
    }

    private struct JSONOverview: Encodable {
        let schemaVersion = "pathatlas.report.v1"
        let category = "folderOverview"
        let provenance: ReportProvenance
        let fileCount: Int
        let directoryCount: Int
        let logicalBytes: Int64
        let allocatedBytes: Int64
        let extensions: [ExtensionAggregateRow]
        let largestFiles: [ReportInventoryRow]
        let intelligence: FolderIntelligenceReport?
        let warnings: [String]

        init(_ payload: ReportOverviewPayload) {
            provenance = payload.provenance
            fileCount = payload.fileCount
            directoryCount = payload.directoryCount
            logicalBytes = payload.logicalBytes
            allocatedBytes = payload.allocatedBytes
            extensions = payload.extensions
            largestFiles = payload.largestFiles
            intelligence = payload.intelligence
            warnings = payload.warnings
        }
    }

    private struct JSONInventory: Encodable {
        let schemaVersion = "pathatlas.report.v1"
        let category = "detailedInventory"
        let provenance: ReportProvenance
        let rows: [ReportInventoryRow]
        let truncated: Bool
        let totalListed: Int
        let warnings: [String]

        init(_ payload: ReportInventoryPayload) {
            provenance = payload.provenance
            rows = payload.rows
            truncated = payload.truncated
            totalListed = payload.totalListed
            warnings = payload.warnings
        }
    }

    private struct JSONIntelligence: Encodable {
        let schemaVersion = "pathatlas.report.v1"
        let category = "intelligence"
        let provenance: ReportProvenance
        let intelligence: FolderIntelligenceReport?
        let deepScan: DeepScanReport?
        let aiExplanationSummary: String?
        let warnings: [String]

        init(_ payload: ReportIntelligencePayload) {
            provenance = payload.provenance
            intelligence = payload.intelligence
            deepScan = payload.deepScan
            aiExplanationSummary = payload.aiExplanation?.purposeSummary
            warnings = payload.warnings
        }
    }

    private struct JSONComparison: Encodable {
        let schemaVersion = "pathatlas.report.v1"
        let category: String
        let provenance: ReportProvenance
        let summary: ComparisonSummary
        let rows: [JSONComparisonRow]
        let warnings: [String]

        init(_ payload: ReportComparisonPayload) {
            category = payload.isTimeline ? "timeline" : "comparison"
            provenance = payload.provenance
            summary = payload.result.summary
            rows = payload.result.rows.map(JSONComparisonRow.init)
            warnings = payload.warnings
        }
    }

    private struct JSONComparisonRow: Encodable {
        let path: String
        let status: String
        let metadataDiffs: [String]

        init(_ row: ComparisonRow) {
            path = row.scopeRelativePath
            status = row.status.rawValue
            metadataDiffs = row.metadataDiffs.map(\.rawValue)
        }
    }
}
