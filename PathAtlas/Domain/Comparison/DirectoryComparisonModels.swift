import Foundation

enum ComparisonEntryStatus: String, Sendable, CaseIterable, Identifiable {
    case matching
    case metadataDiffers
    case typeDiffers
    case onlyInA
    case onlyInB
    case unknown

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .matching: "Matching"
        case .metadataDiffers: "Metadata differs"
        case .typeDiffers: "Type differs"
        case .onlyInA: "Only in A"
        case .onlyInB: "Only in B"
        case .unknown: "Unknown"
        }
    }

    var symbolName: String {
        switch self {
        case .matching: "equal.circle"
        case .metadataDiffers: "pencil.circle"
        case .typeDiffers: "arrow.left.arrow.right.circle"
        case .onlyInA: "a.circle"
        case .onlyInB: "b.circle"
        case .unknown: "questionmark.circle"
        }
    }
}

enum ComparisonMetadataField: String, Sendable, CaseIterable {
    case kind
    case logicalSize
    case allocatedSize
    case modificationDate
    case fileExtension

    var displayName: String {
        switch self {
        case .kind: "Entry type"
        case .logicalSize: "Logical size"
        case .allocatedSize: "Allocated size"
        case .modificationDate: "Modified"
        case .fileExtension: "Extension"
        }
    }
}

enum ComparisonFilterTab: String, CaseIterable, Identifiable {
    case all
    case onlyInA
    case onlyInB
    case changed
    case matching

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .onlyInA: "Only in A"
        case .onlyInB: "Only in B"
        case .changed: "Changed"
        case .matching: "Matching"
        }
    }
}

enum ComparisonSortKey: String, CaseIterable, Identifiable {
    case path
    case size
    case status

    var id: String { rawValue }

    var title: String {
        switch self {
        case .path: "Path"
        case .size: "Size"
        case .status: "Status"
        }
    }
}

struct ComparisonNodeReference: Sendable, Hashable {
    let rootID: UUID
    let nodeID: Int64
    let absolutePath: String
    let relativePath: String
    let name: String
    let kind: IndexedNodeKind
    let logicalSize: Int64
    let modificationDate: Date?
}

struct ComparisonIndexEntry: Sendable, Hashable {
    let matchKey: String
    let scopeRelativePath: String
    let nodeID: Int64
    let rootID: UUID
    let absolutePath: String
    let relativePath: String
    let name: String
    let kind: IndexedNodeKind
    let logicalSize: Int64
    let allocatedSize: Int64
    let modificationDate: Date?
    let fileExtension: String?

    var reference: ComparisonNodeReference {
        ComparisonNodeReference(
            rootID: rootID,
            nodeID: nodeID,
            absolutePath: absolutePath,
            relativePath: relativePath,
            name: name,
            kind: kind,
            logicalSize: logicalSize,
            modificationDate: modificationDate
        )
    }
}

struct DirectoryComparisonSide: Sendable, Hashable {
    let rootID: UUID
    let nodeID: Int64
    let rootDisplayName: String
    let folderDisplayName: String
    let anchorRelativePath: String
    let indexBuildToken: String?
    let scanPhaseSummary: String
    let availabilitySummary: String
    let indexIsComplete: Bool
    let snapshotID: UUID?
    let sourceDisplayName: String

    init(
        rootID: UUID,
        nodeID: Int64,
        rootDisplayName: String,
        folderDisplayName: String,
        anchorRelativePath: String,
        indexBuildToken: String?,
        scanPhaseSummary: String,
        availabilitySummary: String,
        indexIsComplete: Bool,
        snapshotID: UUID? = nil,
        sourceDisplayName: String? = nil
    ) {
        self.rootID = rootID
        self.nodeID = nodeID
        self.rootDisplayName = rootDisplayName
        self.folderDisplayName = folderDisplayName
        self.anchorRelativePath = anchorRelativePath
        self.indexBuildToken = indexBuildToken
        self.scanPhaseSummary = scanPhaseSummary
        self.availabilitySummary = availabilitySummary
        self.indexIsComplete = indexIsComplete
        self.snapshotID = snapshotID
        if let sourceDisplayName {
            self.sourceDisplayName = sourceDisplayName
        } else if snapshotID != nil {
            self.sourceDisplayName = "Historical snapshot"
        } else {
            self.sourceDisplayName = "Active index"
        }
    }

    var isHistoricalSnapshot: Bool { snapshotID != nil }
}

struct ComparisonSideStats: Sendable, Equatable {
    var totalEntries: Int = 0
    var fileCount: Int = 0
    var directoryCount: Int = 0
    var symlinkCount: Int = 0
    var packageCount: Int = 0
    var logicalBytes: Int64 = 0
}

struct ComparisonSummary: Sendable, Equatable, Codable {
    var matching: Int = 0
    var metadataDiffers: Int = 0
    var typeDiffers: Int = 0
    var onlyInA: Int = 0
    var onlyInB: Int = 0
    var unknown: Int = 0

    var totalCompared: Int {
        matching + metadataDiffers + typeDiffers + onlyInA + onlyInB + unknown
    }

    var differenceCount: Int {
        metadataDiffers + typeDiffers + onlyInA + onlyInB
    }
}

enum ComparisonLivePresence: String, Sendable, Hashable {
    case notApplicable
    case inCurrentIndex
    case historicalMetadataOnly

    var displayName: String {
        switch self {
        case .notApplicable: ""
        case .inCurrentIndex: "In current index"
        case .historicalMetadataOnly: "Historical metadata only"
        }
    }
}

struct ComparisonRow: Sendable, Identifiable, Hashable {
    let id: String
    let scopeRelativePath: String
    let status: ComparisonEntryStatus
    let sideA: ComparisonNodeReference?
    let sideB: ComparisonNodeReference?
    let metadataDiffs: [ComparisonMetadataField]
    var sideALivePresence: ComparisonLivePresence
    var sideBLivePresence: ComparisonLivePresence

    init(
        id: String,
        scopeRelativePath: String,
        status: ComparisonEntryStatus,
        sideA: ComparisonNodeReference?,
        sideB: ComparisonNodeReference?,
        metadataDiffs: [ComparisonMetadataField],
        sideALivePresence: ComparisonLivePresence = .notApplicable,
        sideBLivePresence: ComparisonLivePresence = .notApplicable
    ) {
        self.id = id
        self.scopeRelativePath = scopeRelativePath
        self.status = status
        self.sideA = sideA
        self.sideB = sideB
        self.metadataDiffs = metadataDiffs
        self.sideALivePresence = sideALivePresence
        self.sideBLivePresence = sideBLivePresence
    }
}

struct DirectoryComparisonResult: Sendable {
    let sideA: DirectoryComparisonSide
    let sideB: DirectoryComparisonSide
    let statsA: ComparisonSideStats
    let statsB: ComparisonSideStats
    let summary: ComparisonSummary
    let rows: [ComparisonRow]
    let warnings: [String]
    let generatedAt: Date
    let cacheKey: String
    let durationSeconds: TimeInterval
}

enum ComparisonPhase: Equatable {
    case idle
    case running(progress: Double, message: String)
    case complete
    case cancelled
    case failed(message: String)
}

struct ComparisonSideSelection: Equatable, Sendable {
    var rootID: UUID?
    var nodeID: Int64?
    var folderLabel: String = ""
}

enum ComparisonTableSide: String, Sendable {
    case a
    case b
}
