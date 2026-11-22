import Foundation

struct BackupVersionDiffStats: Equatable, Sendable {
    var newCount: Int
    var changedCount: Int
    var unchangedCount: Int
    var removedAtSourceCount: Int
    var storedLogicalBytes: Int64
    var entriesWithDigest: Int
}

struct BackupVersionRestorability: Equatable, Sendable {
    var isRestorable: Bool
    var summary: String
    var missingPayloadCount: Int
}

struct BackupVersionDetail: Identifiable, Sendable {
    var id: String { "\(sourceKey)-v\(version)" }
    let sourceKey: String
    let sourceDisplayName: String
    let sourcePath: String
    let version: Int
    let record: BackupVersionRecord
    let stats: BackupVersionDiffStats
    let restorability: BackupVersionRestorability
}

enum BackupArchiveHistoryService: Sendable {
    static func loadVersionDetail(
        studioRoot: URL,
        source: BackupSourceRecord,
        version: BackupVersionRecord,
        fileManager: FileManager = .default
    ) -> BackupVersionDetail? {
        let versionDir = BackupManifestStore.versionDirectory(
            studioRoot: studioRoot,
            sourceKey: source.sourceKey,
            version: version.version
        )
        guard let manifest = try? BackupManifestStore.loadManifest(versionDir: versionDir, fileManager: fileManager) else {
            return nil
        }
        let priorVersion = source.versions
            .filter { $0.version < version.version && $0.isComplete }
            .max(by: { $0.version < $1.version })
        var priorManifest: BackupManifest?
        if let priorVersion {
            let priorDir = BackupManifestStore.versionDirectory(
                studioRoot: studioRoot,
                sourceKey: source.sourceKey,
                version: priorVersion.version
            )
            priorManifest = try? BackupManifestStore.loadManifest(versionDir: priorDir, fileManager: fileManager)
        }
        let stats = diffStats(current: manifest, prior: priorManifest)
        let restorability = assessRestorability(
            manifest: manifest,
            versionComplete: version.isComplete,
            versionDir: versionDir,
            studioRoot: studioRoot,
            sourceKey: source.sourceKey,
            fileManager: fileManager
        )
        return BackupVersionDetail(
            sourceKey: source.sourceKey,
            sourceDisplayName: source.displayName,
            sourcePath: source.lastSourcePath,
            version: version.version,
            record: version,
            stats: stats,
            restorability: restorability
        )
    }

    static func listEntries(manifest: BackupManifest) -> [BackupManifestEntry] {
        manifest.entries
            .filter { !$0.removedFromSource }
            .sorted { $0.relativePath.localizedCaseInsensitiveCompare($1.relativePath) == .orderedAscending }
    }

    static func diffStats(current: BackupManifest, prior: BackupManifest?) -> BackupVersionDiffStats {
        var stats = BackupVersionDiffStats(
            newCount: 0,
            changedCount: 0,
            unchangedCount: 0,
            removedAtSourceCount: 0,
            storedLogicalBytes: 0,
            entriesWithDigest: 0
        )
        let priorMap = Dictionary(uniqueKeysWithValues: (prior?.entries ?? []).map { ($0.relativePath, $0) })
        var seen = Set<String>()
        for entry in current.entries where !entry.removedFromSource {
            stats.storedLogicalBytes += entry.size
            if entry.contentSHA256 != nil { stats.entriesWithDigest += 1 }
            seen.insert(entry.relativePath)
            guard let prior = priorMap[entry.relativePath] else {
                stats.newCount += 1
                continue
            }
            if prior.size != entry.size || prior.modificationDate != entry.modificationDate {
                stats.changedCount += 1
            } else {
                stats.unchangedCount += 1
            }
        }
        for (path, prior) in priorMap where !seen.contains(path) && !prior.removedFromSource {
            if current.entries.contains(where: { $0.relativePath == path && $0.removedFromSource }) {
                stats.removedAtSourceCount += 1
            }
        }
        for entry in current.entries where entry.removedFromSource {
            stats.removedAtSourceCount += 1
        }
        return stats
    }

    static func assessRestorability(
        manifest: BackupManifest,
        versionComplete: Bool,
        versionDir: URL,
        studioRoot: URL,
        sourceKey: String,
        fileManager: FileManager = .default
    ) -> BackupVersionRestorability {
        guard manifest.isComplete, versionComplete else {
            return BackupVersionRestorability(
                isRestorable: false,
                summary: "This version did not finish recording. Restore is not available.",
                missingPayloadCount: 0
            )
        }
        var missing = 0
        let sampleCap = 40
        var checked = 0
        for entry in manifest.entries where !entry.removedFromSource {
            if let url = try? BackupRestoreService.resolvePayloadURL(
                entry: entry,
                versionDir: versionDir,
                studioRoot: studioRoot,
                sourceKey: sourceKey
            ) {
                if !fileManager.fileExists(atPath: url.path) {
                    missing += 1
                }
            } else {
                missing += 1
            }
            checked += 1
            if checked >= sampleCap, missing > 0 { break }
        }
        if missing > 0 {
            return BackupVersionRestorability(
                isRestorable: false,
                summary: "Some archived files are missing offline (\(missing) checked). Reconnect the archive drive.",
                missingPayloadCount: missing
            )
        }
        return BackupVersionRestorability(
            isRestorable: true,
            summary: "Archive catalog and file references are available for restore.",
            missingPayloadCount: 0
        )
    }
}