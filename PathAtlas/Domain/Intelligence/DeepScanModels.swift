import Foundation

enum IntelligenceScanMode: String, Codable, Sendable {
    case quick
    case deep
}

enum ExtractedDocumentStatus: String, Codable, Sendable {
    case scanned
    case skipped
    case failed
    case unsupported
}

enum DeepScanSkipReason: String, Codable, Sendable {
    case oversize
    case iCloudPlaceholder
    case unreadable
    case budgetDocuments
    case budgetText
    case notDownloaded
}

struct DeepScanLimits: Codable, Sendable, Equatable {
    var maxFileBytes: Int64 = 5_000_000
    var maxDocuments: Int = 250
    var maxTotalExtractedTextBytes: Int = 25_000_000
    var maxSnippetCharacters: Int = 480
    var maxConcurrency: Int = 4
    var maxDurationSeconds: TimeInterval = 600

    static let `default` = DeepScanLimits()
}

struct DeepScanOptions: Codable, Sendable, Equatable {
    var limits: DeepScanLimits = .default
    var enableOCR: Bool = false
}

struct DeepScanProgress: Sendable, Equatable {
    var filesConsidered: Int = 0
    var scanned: Int = 0
    var skipped: Int = 0
    var failed: Int = 0
    var unsupported: Int = 0
    var currentFileName: String?
    var extractedTextBytes: Int = 0
}

struct ExtractedDocumentSummary: Codable, Sendable, Identifiable, Hashable {
    var id: String { "\(nodeID)-\(relativePath)" }
    let nodeID: Int64
    let fileName: String
    let relativePath: String
    let status: ExtractedDocumentStatus
    let formatLabel: String
    let title: String?
    let snippet: String?
    let metadataFields: [String: String]
    let technologies: [String]
    let dependencies: [String]
    let evidenceLocation: String?
    let skipReason: DeepScanSkipReason?
    let errorMessage: String?
    /// Indexed size at extraction time (for cache freshness).
    let indexedLogicalSize: Int64?
    let indexedModificationDate: Date?
    /// SHA-256 of bytes read for extraction, when applicable.
    let contentFingerprint: String?
}

enum DeepScanCompletionStatus: String, Codable, Sendable {
    case complete
    case partial
    case cancelled
    case failed
}

struct DeepScanStats: Codable, Sendable, Equatable {
    let scanned: Int
    let skipped: Int
    let failed: Int
    let unsupported: Int
    let considered: Int
    let extractedTextBytes: Int
}

struct DeepScanReport: Codable, Sendable, Identifiable {
    var id: String { "\(rootID.uuidString)-\(folderNodeID)-\(scanToken)" }
    let rootID: UUID
    let folderNodeID: Int64
    let folderName: String
    let indexBuildToken: String
    let scanToken: String
    let startedAt: Date
    let completedAt: Date
    let isPartial: Bool
    let wasCancelled: Bool
    let completionStatus: DeepScanCompletionStatus
    let failureMessage: String?
    let options: DeepScanOptions
    let stats: DeepScanStats
    let documents: [ExtractedDocumentSummary]
    let verifiedContentFacts: [String]
    let contentEvidence: [FolderIntelligenceEvidence]
    let recognizedTechnologies: [String]
    let recognizedDependencies: [String]
    let enrichmentExplanation: String?
}

enum DeepScanPhase: Equatable, Sendable {
    case idle
    case running(DeepScanProgress)
    case completed
    case cancelled
    case failed(message: String)
}
