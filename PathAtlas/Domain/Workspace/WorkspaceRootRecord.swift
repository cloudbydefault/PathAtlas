import Foundation

/// Persisted root entry (bookmark is source of truth for access).
struct WorkspaceRootRecord: Codable, Identifiable, Sendable, Equatable {
    var id: UUID
    var displayName: String
    var bookmarkData: Data
    var addedAt: Date
    var isFileRoot: Bool

    init(
        id: UUID = UUID(),
        displayName: String,
        bookmarkData: Data,
        addedAt: Date = Date(),
        isFileRoot: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.bookmarkData = bookmarkData
        self.addedAt = addedAt
        self.isFileRoot = isFileRoot
    }
}

/// Runtime state for a workspace root (not fully persisted).
struct WorkspaceRootState: Identifiable, Sendable {
    let record: WorkspaceRootRecord
    var resolvedPath: String?
    var availability: RootAvailability
    var scanPhase: ScanPhase
    var inventory: RootInventory
    var lastErrorMessage: String?
    var overlapWarning: String?

    var id: UUID { record.id }

    init(
        record: WorkspaceRootRecord,
        resolvedPath: String? = nil,
        availability: RootAvailability = .unknown,
        scanPhase: ScanPhase = .idle,
        inventory: RootInventory = .empty,
        lastErrorMessage: String? = nil,
        overlapWarning: String? = nil
    ) {
        self.record = record
        self.resolvedPath = resolvedPath
        self.availability = availability
        self.scanPhase = scanPhase
        self.inventory = inventory
        self.lastErrorMessage = lastErrorMessage
        self.overlapWarning = overlapWarning
    }
}
