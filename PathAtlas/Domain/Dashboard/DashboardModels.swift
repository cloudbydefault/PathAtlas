import Foundation

struct VolumeCapacityInfo: Equatable, Sendable {
    var volumeName: String?
    var totalBytes: Int64?
    var availableBytes: Int64?
    var isReadable: Bool

    var usedBytes: Int64? {
        guard let totalBytes, let availableBytes, totalBytes >= availableBytes else { return nil }
        return totalBytes - availableBytes
    }

    var usedFraction: Double? {
        guard let totalBytes, let usedBytes, totalBytes > 0 else { return nil }
        return Double(usedBytes) / Double(totalBytes)
    }
}

enum ArchiveConnectionStatus: Equatable, Sendable {
    case notConfigured
    case connected
    case notConnected(path: String)
}

struct ArchiveStatusSummary: Equatable, Sendable {
    var connection: ArchiveConnectionStatus
    var volume: VolumeCapacityInfo
    var lastCompletedArchiveAt: Date?
    var hasIncompleteBackup: Bool
    var sourceCount: Int
}

enum DashboardBackupActivity: Equatable, Sendable {
    case idle
    case running
    case needsAttention(message: String)
    case lastSuccess(Date)
}

struct DashboardActivityItem: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var subtitle: String
    var symbolName: String
}

struct DashboardSnapshot: Equatable, Sendable {
    var macVolume: VolumeCapacityInfo
    var archive: ArchiveStatusSummary
    var backupActivity: DashboardBackupActivity
    var pendingPreviewAvailable: Bool
    var pendingNew: Int
    var pendingChanged: Int
    var analyzedRootCount: Int
    var activity: [DashboardActivityItem]

    static let empty = DashboardSnapshot(
        macVolume: VolumeCapacityInfo(volumeName: nil, totalBytes: nil, availableBytes: nil, isReadable: false),
        archive: ArchiveStatusSummary(
            connection: .notConfigured,
            volume: VolumeCapacityInfo(volumeName: nil, totalBytes: nil, availableBytes: nil, isReadable: false),
            lastCompletedArchiveAt: nil,
            hasIncompleteBackup: false,
            sourceCount: 0
        ),
        backupActivity: .idle,
        pendingPreviewAvailable: false,
        pendingNew: 0,
        pendingChanged: 0,
        analyzedRootCount: 0,
        activity: []
    )
}