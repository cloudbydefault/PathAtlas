import Foundation

struct IndexRollupNode: Sendable {
    let id: Int64
    let parentID: Int64?
    let kind: IndexedNodeKind
    let logicalSize: Int64
    let allocatedSize: Int64
}

protocol IndexDatabaseLookup: Sendable {
    func database(for rootID: UUID) async throws -> SQLiteIndexDatabase
}

actor IndexStore: IndexDatabaseLookup {
    private var databases: [UUID: SQLiteIndexDatabase] = [:]

    func databaseURL(for rootID: UUID, fileManager: FileManager = .default) throws -> URL {
        let indices = try PathAtlasStoragePaths.indicesDirectory(fileManager: fileManager)
        return indices.appendingPathComponent("\(rootID.uuidString).sqlite", isDirectory: false)
    }

    func database(for rootID: UUID) async throws -> SQLiteIndexDatabase {
        if let existing = databases[rootID] {
            return existing
        }
        let url = try databaseURL(for: rootID)
        let db = SQLiteIndexDatabase(dbURL: url, rootID: rootID)
        databases[rootID] = db
        return db
    }

    func releaseDatabase(for rootID: UUID) async {
        if let existing = databases[rootID] {
            await existing.close()
            databases[rootID] = nil
        }
    }

    func removeIndex(for rootID: UUID) throws {
        databases[rootID] = nil
        let url = try databaseURL(for: rootID)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        try FolderIntelligenceCache().removeAll(for: rootID)
    }

    func hasPersistedIndex(for rootID: UUID) async throws -> Bool {
        let db = try await database(for: rootID)
        return try await db.hasIndexContent()
    }
}
