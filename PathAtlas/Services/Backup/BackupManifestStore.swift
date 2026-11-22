import Foundation

enum BackupManifestStoreError: LocalizedError {
    case invalidManifest
    case versionIncomplete

    var errorDescription: String? {
        switch self {
        case .invalidManifest: "Backup manifest is invalid or corrupt."
        case .versionIncomplete: "This backup version is incomplete and cannot be used for restore."
        }
    }
}

enum BackupManifestStore: Sendable {
    static func catalogURL(studioRoot: URL) -> URL {
        studioRoot.appendingPathComponent("catalog.json", isDirectory: false)
    }

    static func loadCatalog(studioRoot: URL, fileManager: FileManager = .default) throws -> BackupCatalog {
        let url = catalogURL(studioRoot: studioRoot)
        guard fileManager.fileExists(atPath: url.path) else { return .empty }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(BackupCatalog.self, from: data)
    }

    static func saveCatalog(_ catalog: BackupCatalog, studioRoot: URL, fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(at: studioRoot, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(catalog)
        let url = catalogURL(studioRoot: studioRoot)
        try data.write(to: url, options: .atomic)
    }

    static func versionDirectory(studioRoot: URL, sourceKey: String, version: Int) -> URL {
        studioRoot
            .appendingPathComponent("sources", isDirectory: true)
            .appendingPathComponent(sourceKey, isDirectory: true)
            .appendingPathComponent(String(format: "v%04d", version), isDirectory: true)
    }

    static func manifestURL(versionDir: URL) -> URL {
        versionDir.appendingPathComponent("manifest.json", isDirectory: false)
    }

    static func payloadDirectory(versionDir: URL) -> URL {
        versionDir.appendingPathComponent("payload", isDirectory: true)
    }

    static func journalURL(versionDir: URL) -> URL {
        versionDir.appendingPathComponent("journal.json", isDirectory: false)
    }

    static func loadManifest(versionDir: URL, fileManager: FileManager = .default) throws -> BackupManifest {
        let url = manifestURL(versionDir: versionDir)
        let data = try Data(contentsOf: url)
        let manifest = try JSONDecoder().decode(BackupManifest.self, from: data)
        guard manifest.entries.allSatisfy({ !$0.relativePath.isEmpty }) else {
            throw BackupManifestStoreError.invalidManifest
        }
        return manifest
    }

    static func saveManifest(_ manifest: BackupManifest, versionDir: URL, fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(at: versionDir, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: payloadDirectory(versionDir: versionDir), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: manifestURL(versionDir: versionDir), options: .atomic)
    }

    static func loadJournal(versionDir: URL, fileManager: FileManager = .default) throws -> BackupResumeJournal? {
        let url = journalURL(versionDir: versionDir)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(BackupResumeJournal.self, from: data)
    }

    static func saveJournal(_ journal: BackupResumeJournal, versionDir: URL, fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(at: versionDir, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(journal)
        try data.write(to: journalURL(versionDir: versionDir), options: .atomic)
    }

    static func findResumableVersion(
        studioRoot: URL,
        sourceKey: String,
        fileManager: FileManager = .default
    ) throws -> (version: Int, versionDir: URL, journal: BackupResumeJournal)? {
        let sourceRoot = studioRoot
            .appendingPathComponent("sources", isDirectory: true)
            .appendingPathComponent(sourceKey, isDirectory: true)
        guard fileManager.fileExists(atPath: sourceRoot.path) else { return nil }
        let dirs = try fileManager.contentsOfDirectory(at: sourceRoot, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("v") && $0.lastPathComponent.count == 5 }
        let sorted = dirs.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for dir in sorted.reversed() {
            guard let journal = try loadJournal(versionDir: dir), !journal.isComplete else { continue }
            guard let version = versionNumber(fromFolderName: dir.lastPathComponent) else { continue }
            return (version, dir, journal)
        }
        return nil
    }

    private static func versionNumber(fromFolderName name: String) -> Int? {
        guard name.hasPrefix("v"), name.count == 5 else { return nil }
        return Int(name.dropFirst())
    }
}
