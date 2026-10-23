import Foundation
import os

actor IndexSnapshotStore {
    static let shared = IndexSnapshotStore()

    private let logger = Logger(subsystem: "com.pathatlas.app", category: "index-snapshots")
    private var openSnapshotDatabases: [String: SQLiteIndexDatabase] = [:]
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    func manifest(for rootID: UUID, fileManager: FileManager = .default) throws -> RootSnapshotManifest {
        let url = try manifestURL(for: rootID, fileManager: fileManager)
        guard fileManager.fileExists(atPath: url.path) else {
            return RootSnapshotManifest(rootID: rootID)
        }
        let data = try Data(contentsOf: url)
        var manifest = try decoder.decode(RootSnapshotManifest.self, from: data)
        manifest.rootID = rootID
        manifest.snapshots = manifest.snapshots.filter { record in
            guard record.status == .complete else { return false }
            let dbURL = try? snapshotDatabaseURL(rootID: rootID, snapshotID: record.id, fileManager: fileManager)
            return dbURL.map { fileManager.fileExists(atPath: $0.path) } ?? false
        }
        return manifest
    }

    func saveManifest(_ manifest: RootSnapshotManifest, fileManager: FileManager = .default) throws {
        let url = try manifestURL(for: manifest.rootID, fileManager: fileManager)
        let temp = url.deletingLastPathComponent().appendingPathComponent(".manifest-\(UUID().uuidString).json")
        let data = try encoder.encode(manifest)
        try data.write(to: temp, options: [.atomic])
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
        try fileManager.moveItem(at: temp, to: url)
    }

    func setScanHistoryEnabled(_ enabled: Bool, rootID: UUID) throws -> RootSnapshotManifest {
        var manifest = try manifest(for: rootID)
        manifest.scanHistoryEnabled = enabled
        try saveManifest(manifest)
        return manifest
    }

    func setRetentionLimit(_ limit: Int, rootID: UUID) throws -> RootSnapshotManifest {
        var manifest = try manifest(for: rootID)
        manifest.retentionLimit = min(
            IndexSnapshotPolicy.maximumRetentionLimit,
            max(IndexSnapshotPolicy.minimumRetentionLimit, limit)
        )
        try saveManifest(manifest)
        return manifest
    }

    func createSnapshot(
        rootID: UUID,
        liveDatabaseURL: URL,
        inventory: RootInventory,
        indexBuildToken: String,
        sourceScannedAt: Date?,
        fileManager: FileManager = .default
    ) async throws -> IndexSnapshotRecord {
        try Task.checkCancellation()
        guard fileManager.fileExists(atPath: liveDatabaseURL.path) else {
            throw IndexSnapshotError.databaseUnavailable
        }

        let snapshotID = UUID()
        let destURL = try snapshotDatabaseURL(rootID: rootID, snapshotID: snapshotID, fileManager: fileManager)
        do {
            try SQLiteDatabaseBackup.backup(from: liveDatabaseURL, to: destURL)
        } catch {
            if fileManager.fileExists(atPath: destURL.path) {
                try? fileManager.removeItem(at: destURL)
            }
            throw error
        }

        let attrs = try fileManager.attributesOfItem(atPath: destURL.path)
        let bytes = (attrs[.size] as? NSNumber)?.int64Value ?? 0

        let readOnly = SQLiteIndexDatabase(dbURL: destURL, rootID: rootID, readOnly: true)
        let entryCount = try await readOnly.nodeCount()
        let token = try await readOnly.indexBuildToken() ?? indexBuildToken

        let record = IndexSnapshotRecord(
            id: snapshotID,
            createdAt: Date(),
            sourceScannedAt: sourceScannedAt ?? inventory.scannedAt,
            indexBuildToken: token,
            entryCount: entryCount,
            fileCount: inventory.fileCount,
            directoryCount: inventory.directoryCount,
            symlinkCount: inventory.symlinkCount,
            databaseBytes: bytes,
            schemaVersion: IndexSnapshotSchema.current,
            status: .complete,
            failureMessage: nil
        )

        var manifest = try manifest(for: rootID, fileManager: fileManager)
        manifest.snapshots.append(record)
        try saveManifest(manifest, fileManager: fileManager)
        try applyRetention(rootID: rootID, fileManager: fileManager)
        logger.info("Snapshot saved root=\(rootID.uuidString, privacy: .public) id=\(snapshotID.uuidString, privacy: .public)")
        return record
    }

    func deleteSnapshot(rootID: UUID, snapshotID: UUID, fileManager: FileManager = .default) throws {
        var manifest = try manifest(for: rootID, fileManager: fileManager)
        manifest.snapshots.removeAll { $0.id == snapshotID }
        try saveManifest(manifest, fileManager: fileManager)

        let dbURL = try snapshotDatabaseURL(rootID: rootID, snapshotID: snapshotID, fileManager: fileManager)
        if fileManager.fileExists(atPath: dbURL.path) {
            try fileManager.removeItem(at: dbURL)
        }
        openSnapshotDatabases.removeValue(forKey: cacheKey(rootID: rootID, snapshotID: snapshotID))
    }

    func openSnapshotDatabase(rootID: UUID, snapshotID: UUID, fileManager: FileManager = .default) throws -> SQLiteIndexDatabase {
        let key = cacheKey(rootID: rootID, snapshotID: snapshotID)
        if let existing = openSnapshotDatabases[key] {
            return existing
        }
        let url = try snapshotDatabaseURL(rootID: rootID, snapshotID: snapshotID, fileManager: fileManager)
        guard fileManager.fileExists(atPath: url.path) else {
            throw IndexSnapshotError.snapshotMissing(snapshotID)
        }
        let db = SQLiteIndexDatabase(dbURL: url, rootID: rootID, readOnly: true)
        openSnapshotDatabases[key] = db
        return db
    }

    func applyRetention(rootID: UUID, fileManager: FileManager = .default) throws {
        let current = try manifest(for: rootID, fileManager: fileManager)
        let sorted = current.completeSnapshots
        guard sorted.count > current.retentionLimit else { return }
        let overflowIDs = IndexSnapshotRetention.overflowSnapshotIDs(
            sortedNewestFirst: sorted.map(\.id),
            retentionLimit: current.retentionLimit
        )
        for snapshotID in overflowIDs {
            try deleteSnapshot(rootID: rootID, snapshotID: snapshotID, fileManager: fileManager)
        }
        let refreshed = try manifest(for: rootID, fileManager: fileManager)
        logger.info("Retention trimmed root=\(rootID.uuidString, privacy: .public) kept=\(refreshed.completeSnapshots.count)")
    }

    func cleanupPartialFiles(rootID: UUID, fileManager: FileManager = .default) throws {
        let dir = try PathAtlasStoragePaths.snapshotRootDirectory(rootID: rootID, fileManager: fileManager)
        let contents = try fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        for url in contents where url.lastPathComponent.hasPrefix(".snapshot-") && url.pathExtension == "sqlite" {
            try fileManager.removeItem(at: url)
        }
    }

    // MARK: - Private

    private func manifestURL(for rootID: UUID, fileManager: FileManager) throws -> URL {
        try PathAtlasStoragePaths.snapshotRootDirectory(rootID: rootID, fileManager: fileManager)
            .appendingPathComponent("manifest.json")
    }

    private func snapshotDatabaseURL(rootID: UUID, snapshotID: UUID, fileManager: FileManager) throws -> URL {
        try PathAtlasStoragePaths.snapshotRootDirectory(rootID: rootID, fileManager: fileManager)
            .appendingPathComponent("\(snapshotID.uuidString).sqlite")
    }

    private func cacheKey(rootID: UUID, snapshotID: UUID) -> String {
        "\(rootID.uuidString)-\(snapshotID.uuidString)"
    }
}
