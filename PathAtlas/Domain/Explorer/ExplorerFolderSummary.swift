import Foundation

struct ExplorerFolderSummary: Equatable, Sendable {
    var rootID: UUID
    var displayName: String
    var folderLabel: String
    var fileCount: Int
    var directoryCount: Int
    var symlinkCount: Int
    var logicalBytes: Int64
    var allocatedBytes: Int64
    var unreadableEntryCount: Int
    var scannedAt: Date?
    var isScanComplete: Bool
    var scanPhaseLabel: String
    var topExtensions: [ExtensionAggregateRow]
    var largestFolders: [LargestFolderRow]
    var largestFiles: [IndexedNodeRow]
    var warnings: [String]
}