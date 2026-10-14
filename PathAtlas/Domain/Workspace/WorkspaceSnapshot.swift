import Foundation

struct PersistedExplorerSelection: Codable, Sendable, Equatable {
    var focusedRootID: UUID?
    var selectedNodeID: Int64?
    var expandedNodeIDs: [Int64] = []
}

struct WorkspaceSnapshot: Codable, Sendable, Equatable {
    var version: Int = 2
    var roots: [WorkspaceRootRecord] = []
    var explorerSelection: PersistedExplorerSelection?
}
