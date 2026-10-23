import Foundation

actor ComparisonDatabaseResolver {
    private let liveLookup: any IndexDatabaseLookup
    private let snapshotStore: IndexSnapshotStore

    init(liveLookup: some IndexDatabaseLookup, snapshotStore: IndexSnapshotStore) {
        self.liveLookup = liveLookup
        self.snapshotStore = snapshotStore
    }

    init(indexStore: IndexStore, snapshotStore: IndexSnapshotStore = .shared) {
        self.liveLookup = indexStore
        self.snapshotStore = snapshotStore
    }

    func database(for side: DirectoryComparisonSide) async throws -> SQLiteIndexDatabase {
        if let snapshotID = side.snapshotID {
            return try await snapshotStore.openSnapshotDatabase(rootID: side.rootID, snapshotID: snapshotID)
        }
        return try await liveLookup.database(for: side.rootID)
    }

    func liveDatabase(for rootID: UUID) async throws -> SQLiteIndexDatabase {
        try await liveLookup.database(for: rootID)
    }
}
