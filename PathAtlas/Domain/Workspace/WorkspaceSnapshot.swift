import Foundation

struct PersistedExplorerSelection: Codable, Sendable, Equatable {
    var focusedRootID: UUID?
    var selectedNodeID: Int64?
    var expandedNodeIDs: [Int64] = []
}

struct WorkspaceSnapshot: Codable, Sendable, Equatable {
    var version: Int = 3
    var roots: [WorkspaceRootRecord] = []
    var explorerSelection: PersistedExplorerSelection?
    var archivePreferences: WorkspaceArchivePreferences?
    var backupProfiles: [BackupProfile]?
    var selectedBackupProfileID: UUID?
    /// When nil, Explorer restores inspector preference default (hidden until selection).
    var explorerInspectorVisible: Bool?
    /// When nil, indexed folders sidebar section starts collapsed.
    var sidebarIndexedFoldersExpanded: Bool?
}
