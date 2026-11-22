import Foundation

enum BackupOperationMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case copyOnce
    case incremental
    case restore

    var id: String { rawValue }

    /// Primary archive workflow modes in UI order (Archive update first).
    static let archiveWorkflowModes: [BackupOperationMode] = [.incremental, .copyOnce]

    var title: String {
        switch self {
        case .copyOnce: "Copy once"
        case .incremental: "Archive update"
        case .restore: "Restore files"
        }
    }

    var subtitle: String {
        switch self {
        case .copyOnce: "One-time copy to a folder you choose — no version history"
        case .incremental: "Adds and updates files; keeps older versions when you delete from the source"
        case .restore: "Recover files from a previous archive version"
        }
    }

    var symbolName: String {
        switch self {
        case .copyOnce: "doc.on.doc"
        case .incremental: "externaldrive.badge.timemachine"
        case .restore: "arrow.counterclockwise"
        }
    }
}

enum BackupItemKind: String, Codable, Sendable {
    case file
    case directory
    case symlink
    case package
}

enum BackupPlanEntryKind: String, Codable, Sendable {
    case new
    case changed
    case unchanged
    case removed
    case inaccessible
    case conflict
}

enum BackupJobPhase: Equatable, Sendable {
    case idle
    case planning
    case running(progress: Double)
    case paused
    case completed(BackupJobSummary)
    case failed(String)
    case cancelled(BackupJobSummary)
}

struct BackupJobSummary: Equatable, Sendable {
    var copiedFiles: Int = 0
    var copiedBytes: Int64 = 0
    var skippedFiles: Int = 0
    var failedFiles: Int = 0
    var verifiedFiles: Int = 0
    var verificationFailures: Int = 0
    var errors: [String] = []
    var currentPath: String?
    var startedAt: Date?
    var finishedAt: Date?

    var duration: TimeInterval? {
        guard let startedAt, let finishedAt else { return nil }
        return finishedAt.timeIntervalSince(startedAt)
    }

    var bytesPerSecond: Double? {
        guard let duration, duration > 0, copiedBytes > 0 else { return nil }
        return Double(copiedBytes) / duration
    }

    static let empty = BackupJobSummary()
}

struct BackupPlanEntry: Identifiable, Sendable, Hashable {
    let id: String
    let relativePath: String
    let kind: BackupPlanEntryKind
    let itemKind: BackupItemKind
    let byteSize: Int64
    let errorMessage: String?
}

struct BackupPlan: Sendable {
    var entries: [BackupPlanEntry]
    var newCount: Int
    var changedCount: Int
    var unchangedCount: Int
    var removedCount: Int
    var inaccessibleCount: Int
    var bytesToTransfer: Int64
    var warnings: [String] = []

    static let empty = BackupPlan(
        entries: [],
        newCount: 0,
        changedCount: 0,
        unchangedCount: 0,
        removedCount: 0,
        inaccessibleCount: 0,
        bytesToTransfer: 0,
        warnings: []
    )
}

struct BackupJob: Identifiable, Sendable {
    let id: UUID
    let mode: BackupOperationMode
    let sourcePath: String
    let destinationPath: String
    var createdAt: Date
}

struct BackupContentRef: Codable, Sendable, Equatable {
    var version: Int
    var relativePath: String
}

struct BackupManifestEntry: Codable, Sendable, Equatable {
    var relativePath: String
    var itemKind: BackupItemKind
    var size: Int64
    var modificationDate: Date?
    var contentSHA256: String?
    var inlineRelativePath: String?
    var contentRef: BackupContentRef?
    var removedFromSource: Bool
}

struct BackupManifest: Codable, Sendable {
    var version: Int
    var sourcePath: String
    var destinationRoot: String
    var completedAt: Date?
    var entries: [BackupManifestEntry]
    var isComplete: Bool
}

struct BackupVersionRecord: Codable, Sendable, Identifiable {
    var id: String { "v\(String(format: "%04d", version))" }
    var version: Int
    var createdAt: Date
    var completedAt: Date?
    var isComplete: Bool
    var manifestPath: String
}

struct BackupSourceRecord: Codable, Sendable, Identifiable {
    var id: String { sourceKey }
    var sourceKey: String
    var displayName: String
    var lastSourcePath: String
    var versions: [BackupVersionRecord]
}

struct BackupCatalog: Codable, Sendable {
    var schemaVersion: Int = 1
    var sources: [BackupSourceRecord]

    static let empty = BackupCatalog(sources: [])
}

struct BackupResumeJournal: Codable, Sendable {
    var jobID: UUID
    var mode: BackupOperationMode
    var version: Int
    var completedRelativePaths: [String]
    var pendingRelativePaths: [String]
    var failedRelativePaths: [String]
    var lastUpdated: Date
    var isComplete: Bool
}

struct BackupRestoreSelection: Sendable {
    var sourceKey: String
    var version: Int
    var selectedRelativePaths: Set<String>
    var restoreEntireVersion: Bool
}
