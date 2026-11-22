import Foundation

enum StorageBackupEvidenceService: Sendable {
    static func lookup(
        absolutePath: String,
        profiles: [BackupProfile],
        fileManager: FileManager = .default
    ) -> StorageBackupEvidence? {
        let normalized = PathUtilities.normalizedPath(absolutePath)
        for profile in profiles {
            let source = PathUtilities.normalizedPath(profile.sourcePath)
            guard PathUtilities.path(normalized, isContainedIn: source) else { continue }
            let relative = PathUtilities.relativePath(from: source, to: normalized)
            let dest = URL(fileURLWithPath: profile.destinationPath, isDirectory: true)
            let reachable = fileManager.fileExists(atPath: dest.path)
            let studio = BackupPathSafety.studioRoot(under: dest)
            guard let catalog = try? BackupManifestStore.loadCatalog(studioRoot: studio, fileManager: fileManager) else {
                return StorageBackupEvidence(
                    destinationPath: profile.destinationPath,
                    destinationName: dest.lastPathComponent,
                    sourceKey: BackupPathSafety.sourceKey(for: source),
                    version: 0,
                    manifestIsComplete: false,
                    entryHasContentDigest: false,
                    lastCompletedAt: profile.lastCompletedAt,
                    archiveReachable: reachable
                )
            }
            let key = BackupPathSafety.sourceKey(for: source)
            guard let record = catalog.sources.first(where: { $0.sourceKey == key }) else { continue }
            guard let latest = record.versions.filter(\.isComplete).max(by: { $0.version < $1.version }) else {
                continue
            }
            let versionDir = URL(fileURLWithPath: latest.manifestPath).deletingLastPathComponent()
            guard let manifest = try? BackupManifestStore.loadManifest(versionDir: versionDir, fileManager: fileManager) else {
                continue
            }
            guard let entry = manifest.entries.first(where: { $0.relativePath == relative && !$0.removedFromSource }) else {
                continue
            }
            return StorageBackupEvidence(
                destinationPath: profile.destinationPath,
                destinationName: dest.lastPathComponent,
                sourceKey: key,
                version: latest.version,
                manifestIsComplete: latest.isComplete && manifest.isComplete,
                entryHasContentDigest: entry.contentSHA256 != nil,
                lastCompletedAt: latest.completedAt ?? profile.lastCompletedAt,
                archiveReachable: reachable
            )
        }
        return nil
    }
}