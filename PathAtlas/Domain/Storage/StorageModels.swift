import Foundation

struct StorageIndexedItem: Identifiable, Hashable, Sendable {
    var id: String { "\(rootID.uuidString)-\(nodeID)" }
    let nodeID: Int64
    let rootID: UUID
    let name: String
    let absolutePath: String
    let relativePath: String
    let kind: IndexedNodeKind
    let logicalSize: Int64
    let allocatedSize: Int64
    let modificationDate: Date?

    init(node: IndexedNodeRow) {
        nodeID = node.id
        rootID = node.rootID
        name = node.name
        absolutePath = node.absolutePath
        relativePath = node.relativePath
        kind = node.kind
        logicalSize = node.kind == .file ? node.logicalSize : node.subtreeLogicalSize
        allocatedSize = node.kind == .file ? node.allocatedSize : node.subtreeAllocatedSize
        modificationDate = node.modificationDate
    }

    init(folder: LargestFolderRow, kind: IndexedNodeKind = .directory) {
        nodeID = folder.id
        rootID = folder.rootID
        name = folder.name
        absolutePath = folder.absolutePath
        relativePath = folder.name
        self.kind = kind
        logicalSize = folder.subtreeLogicalSize
        allocatedSize = folder.subtreeLogicalSize
        modificationDate = nil
    }
}

struct StorageVolumeBreakdown: Identifiable, Sendable, Equatable {
    var id: String { mountPath }
    let mountPath: String
    let volumeName: String
    let capacity: VolumeCapacityInfo
    let indexedLogicalBytes: Int64
    let indexedAllocatedBytes: Int64
    let indexedFileCount: Int
    let analyzedFolderCount: Int
    let lastScannedAt: Date?
    let allScansComplete: Bool

    /// Best-effort gap between whole-volume used space and summed indexed logical sizes (never negative).
    var unindexedUsedEstimate: Int64? {
        guard let used = capacity.usedBytes, used >= indexedLogicalBytes else { return nil }
        return used - indexedLogicalBytes
    }
}

struct StorageCategoryRow: Identifiable, Sendable, Equatable {
    var id: String { key }
    let key: String
    let label: String
    let fileCount: Int
    let logicalBytes: Int64
    let allocatedBytes: Int64
}

struct StorageListMeta: Sendable, Equatable {
    let shownCount: Int
    let isPartialList: Bool
    let partialExplanation: String?
}

struct StorageDashboardSnapshot: Sendable, Equatable {
    var builtAt: Date = .distantPast
    var macVolume: VolumeCapacityInfo = VolumeCapacityInfo(volumeName: nil, totalBytes: nil, availableBytes: nil, isReadable: false)
    var volumeBreakdowns: [StorageVolumeBreakdown] = []
    var workspaceStats: WorkspaceAggregateStats = WorkspaceAggregateStats()
    var largestFiles: [StorageIndexedItem] = []
    var largestFilesMeta: StorageListMeta = StorageListMeta(shownCount: 0, isPartialList: false, partialExplanation: nil)
    var largestFolders: [LargestFolderRow] = []
    var largestFoldersMeta: StorageListMeta = StorageListMeta(shownCount: 0, isPartialList: false, partialExplanation: nil)
    var applicationBundles: [StorageIndexedItem] = []
    var applicationsMeta: StorageListMeta = StorageListMeta(shownCount: 0, isPartialList: false, partialExplanation: nil)
    var categories: [StorageCategoryRow] = []
    var disclaimers: [String] = []
    var incompleteRootCount: Int = 0
    var analyzedRootCount: Int = 0

    static let empty = StorageDashboardSnapshot()
}

struct StorageBackupEvidence: Sendable, Equatable {
    let destinationPath: String
    let destinationName: String
    let sourceKey: String
    let version: Int
    let manifestIsComplete: Bool
    let entryHasContentDigest: Bool
    let lastCompletedAt: Date?
    let archiveReachable: Bool

    var summaryLine: String {
        if !archiveReachable {
            return "Archive destination not reachable — cannot confirm backup contents."
        }
        if !manifestIsComplete {
            return "Listed in incomplete backup v\(version) — not verified complete."
        }
        var parts = ["Appears in archive v\(version) at \(destinationName)"]
        if entryHasContentDigest {
            parts.append("manifest includes SHA-256 (per-file verification not re-run here)")
        }
        return parts.joined(separator: ". ")
    }
}

enum StorageSortOrder: String, CaseIterable, Identifiable, Sendable {
    case sizeDescending
    case sizeAscending
    case nameAscending
    case modifiedDescending

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sizeDescending: "Largest first"
        case .sizeAscending: "Smallest first"
        case .nameAscending: "Name"
        case .modifiedDescending: "Recently modified"
        }
    }
}