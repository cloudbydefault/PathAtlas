import Foundation

struct RootInventory: Codable, Sendable, Equatable {
    var fileCount: Int = 0
    var directoryCount: Int = 0
    var symlinkCount: Int = 0
    var unreadableEntryCount: Int = 0
    var logicalByteTotal: Int64 = 0
    var allocatedByteTotal: Int64 = 0
    var scannedAt: Date?

    var totalEntries: Int { fileCount + directoryCount }

    static let empty = RootInventory()
}
