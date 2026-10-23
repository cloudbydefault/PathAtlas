import Foundation

/// Resolves on-disk storage for workspace JSON and SQLite indices.
enum PathAtlasStoragePaths {
    private static let appFolderName = "PathAtlas"

    /// When set (tests), all persistence uses this directory instead of Application Support.
    static func storageDirectory(fileManager: FileManager = .default) throws -> URL {
        let folder: URL
        if let isolated = isolatedStorageDirectory(fileManager: fileManager) {
            folder = isolated
        } else {
            let base = try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            folder = base.appendingPathComponent(appFolderName, isDirectory: true)
        }
        if !fileManager.fileExists(atPath: folder.path) {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }

    static func workspaceJSONURL(fileManager: FileManager = .default) throws -> URL {
        try storageDirectory(fileManager: fileManager).appendingPathComponent("workspace.json", isDirectory: false)
    }

    static func indicesDirectory(fileManager: FileManager = .default) throws -> URL {
        let indices = try storageDirectory(fileManager: fileManager).appendingPathComponent("indices", isDirectory: true)
        if !fileManager.fileExists(atPath: indices.path) {
            try fileManager.createDirectory(at: indices, withIntermediateDirectories: true)
        }
        return indices
    }

    static func snapshotsDirectory(fileManager: FileManager = .default) throws -> URL {
        let snapshots = try storageDirectory(fileManager: fileManager).appendingPathComponent("snapshots", isDirectory: true)
        if !fileManager.fileExists(atPath: snapshots.path) {
            try fileManager.createDirectory(at: snapshots, withIntermediateDirectories: true)
        }
        return snapshots
    }

    static func snapshotRootDirectory(rootID: UUID, fileManager: FileManager = .default) throws -> URL {
        let dir = try snapshotsDirectory(fileManager: fileManager).appendingPathComponent(rootID.uuidString, isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// Prefix used by in-app test fixtures; safe to prune from production workspace.json.
    static let testFixtureDisplayNamePrefix = "PathAtlasExplorerSmoke-"

    static func isTestFixtureDisplayName(_ name: String) -> Bool {
        name.hasPrefix(testFixtureDisplayNamePrefix)
    }

    private static func isolatedStorageDirectory(fileManager: FileManager) -> URL? {
        if let explicit = ProcessInfo.processInfo.environment["PATHATLAS_STORAGE_ROOT"],
           !explicit.isEmpty {
            return URL(fileURLWithPath: explicit, isDirectory: true)
        }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return processTestStorageDirectory(fileManager: fileManager)
        }
        return nil
    }

    private static func processTestStorageDirectory(fileManager: FileManager) -> URL {
        let dir = fileManager.temporaryDirectory
            .appendingPathComponent("PathAtlasTestStorage-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
