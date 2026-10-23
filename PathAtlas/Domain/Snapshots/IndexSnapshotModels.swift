import Foundation

enum IndexSnapshotSchema {
    static let current = 1
}

enum SnapshotRecordStatus: String, Codable, Sendable {
    case complete
    case failed
}

struct IndexSnapshotRecord: Codable, Identifiable, Sendable, Equatable {
    var id: UUID
    var createdAt: Date
    var sourceScannedAt: Date?
    var indexBuildToken: String
    var entryCount: Int
    var fileCount: Int
    var directoryCount: Int
    var symlinkCount: Int
    var databaseBytes: Int64
    var schemaVersion: Int
    var status: SnapshotRecordStatus
    var failureMessage: String?

    var displayTitle: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: sourceScannedAt ?? createdAt)
    }
}

struct RootSnapshotManifest: Codable, Sendable, Equatable {
    var schemaVersion: Int = IndexSnapshotSchema.current
    var rootID: UUID
    var scanHistoryEnabled: Bool = false
    var retentionLimit: Int = IndexSnapshotPolicy.defaultRetentionLimit
    var snapshots: [IndexSnapshotRecord] = []

    var completeSnapshots: [IndexSnapshotRecord] {
        snapshots.filter { $0.status == .complete }.sorted { $0.createdAt > $1.createdAt }
    }

    var totalStorageBytes: Int64 {
        completeSnapshots.reduce(0) { $0 + $1.databaseBytes }
    }
}

enum IndexSnapshotPolicy {
    static let defaultRetentionLimit = 10
    static let minimumRetentionLimit = 1
    static let maximumRetentionLimit = 100
}

enum TimelineSnapshotPhase: Equatable {
    case idle
    case running
    case failed(message: String)
}

enum IndexSnapshotError: LocalizedError {
    case manifestMissing
    case snapshotMissing(UUID)
    case databaseUnavailable
    case backupFailed(String)
    case scanNotComplete
    case cancelled
    case corruptSnapshot(UUID)

    var errorDescription: String? {
        switch self {
        case .manifestMissing: "Snapshot manifest is missing for this root."
        case .snapshotMissing(let id): "Snapshot \(id.uuidString) was not found."
        case .databaseUnavailable: "The index database is not available for snapshotting."
        case .backupFailed(let detail): "Snapshot backup failed: \(detail)"
        case .scanNotComplete: "Snapshots can only be created from a completed scan."
        case .cancelled: "Snapshot creation was cancelled."
        case .corruptSnapshot(let id): "Snapshot \(id.uuidString) is corrupt or incomplete."
        }
    }
}
