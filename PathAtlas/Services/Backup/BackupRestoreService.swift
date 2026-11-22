import Foundation

enum BackupRestoreConflictPolicy: String, Sendable {
    case skip
    case replace
}

enum BackupRestoreService: Sendable {
    static func resolvePayloadURL(
        entry: BackupManifestEntry,
        versionDir: URL,
        studioRoot: URL,
        sourceKey: String
    ) throws -> URL? {
        if entry.removedFromSource { return nil }
        if let inline = entry.inlineRelativePath {
            return BackupManifestStore.payloadDirectory(versionDir: versionDir)
                .appendingPathComponent(inline)
        }
        if let ref = entry.contentRef {
            let refDir = BackupManifestStore.versionDirectory(studioRoot: studioRoot, sourceKey: sourceKey, version: ref.version)
            return BackupManifestStore.payloadDirectory(versionDir: refDir)
                .appendingPathComponent(ref.relativePath)
        }
        return nil
    }

    static func runRestore(
        manifest: BackupManifest,
        versionDir: URL,
        studioRoot: URL,
        sourceKey: String,
        destination: URL,
        selectedPaths: Set<String>?,
        restoreEntireVersion: Bool,
        conflict: BackupRestoreConflictPolicy,
        verify: Bool,
        fileManager: FileManager = .default
    ) throws -> BackupJobSummary {
        var summary = BackupJobSummary()
        try BackupManifestStore.loadManifest(versionDir: versionDir)
        guard manifest.isComplete else { throw BackupManifestStoreError.versionIncomplete }
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        let options = BackupCopyOptions(verifySHA256: verify)
        for entry in manifest.entries {
            if entry.removedFromSource { continue }
            if !restoreEntireVersion, let selected = selectedPaths, !selected.contains(entry.relativePath) {
                if !selected.contains(where: { PathUtilities.path(entry.relativePath, isContainedIn: $0) }) {
                    continue
                }
            }
            guard let src = try resolvePayloadURL(entry: entry, versionDir: versionDir, studioRoot: studioRoot, sourceKey: sourceKey) else {
                continue
            }
            guard fileManager.fileExists(atPath: src.path) else {
                summary.failedFiles += 1
                summary.errors.append("Missing backup object: \(entry.relativePath)")
                continue
            }
            let dst = destination.appendingPathComponent(entry.relativePath)
            if fileManager.fileExists(atPath: dst.path) {
                switch conflict {
                case .skip:
                    summary.skippedFiles += 1
                    continue
                case .replace:
                    try fileManager.removeItem(at: dst)
                }
            }
            summary.currentPath = entry.relativePath
            let verified = try BackupCopyEngine.copyFile(from: src, to: dst, options: options, fileManager: fileManager) { false }
            summary.copiedFiles += 1
            summary.copiedBytes += entry.size
            if verified { summary.verifiedFiles += 1 }
            if let expected = entry.contentSHA256, verify {
                let actual = try BackupVerificationService.sha256(fileURL: dst)
                if actual != expected {
                    summary.verificationFailures += 1
                    summary.errors.append("Hash mismatch after restore: \(entry.relativePath)")
                }
            }
        }
        summary.currentPath = nil
        return summary
    }
}
