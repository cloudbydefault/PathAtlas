import Foundation

struct RootBreakdownRow: Identifiable, Sendable, Equatable {
    let id: UUID
    let displayName: String
    let path: String
    let fileCount: Int
    let directoryCount: Int
    let logicalBytes: Int64
    let allocatedBytes: Int64
    let contributesToWorkspaceTotal: Bool
    let overlapNote: String?
}

struct ExtensionAggregateRow: Identifiable, Sendable, Equatable, Codable {
    var id: String { extensionKey }
    let extensionKey: String
    let fileCount: Int
    let logicalBytes: Int64
    let allocatedBytes: Int64
}

struct LargestFolderRow: Identifiable, Sendable, Equatable {
    let id: Int64
    let rootID: UUID
    let name: String
    let absolutePath: String
    let subtreeFileCount: Int
    let subtreeLogicalSize: Int64
}

struct WorkspaceAggregateStats: Sendable, Equatable {
    var totalFiles: Int = 0
    var totalDirectories: Int = 0
    var totalLogicalBytes: Int64 = 0
    var totalAllocatedBytes: Int64 = 0
    var rootBreakdowns: [RootBreakdownRow] = []
    var extensionDistribution: [ExtensionAggregateRow] = []
    var largestFolders: [LargestFolderRow] = []
    var deduplicatedPathCount: Int = 0
    var excludedOverlapPaths: Int = 0
}
