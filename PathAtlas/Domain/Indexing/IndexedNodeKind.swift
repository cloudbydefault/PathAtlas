import Foundation

enum IndexedNodeKind: Int, Codable, Sendable {
    case file = 1
    case directory = 2
    case symlink = 3
    case package = 4
}

struct IndexedNodeRow: Identifiable, Sendable, Hashable {
    let id: Int64
    let rootID: UUID
    let parentID: Int64?
    let name: String
    let relativePath: String
    let absolutePath: String
    let kind: IndexedNodeKind
    let fileExtension: String?
    let logicalSize: Int64
    let allocatedSize: Int64
    let modificationDate: Date?
    let directChildCount: Int
    let subtreeFileCount: Int
    let subtreeDirectoryCount: Int
    let subtreeLogicalSize: Int64
    let subtreeAllocatedSize: Int64
}
