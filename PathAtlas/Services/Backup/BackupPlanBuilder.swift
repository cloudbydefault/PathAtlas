import Foundation

enum BackupPlanBuilder: Sendable {
    static func buildPlan(
        sourceRoot: URL,
        priorManifest: BackupManifest?,
        requireContentDigest: Bool,
        fileManager: FileManager = .default
    ) throws -> BackupPlan {
        var warnings: [String] = []
        if priorManifest == nil {
            warnings.append("No prior backup manifest — this run will copy all accessible files.")
        }
        var priorByPath: [String: BackupManifestEntry] = [:]
        priorManifest?.entries.forEach { priorByPath[$0.relativePath] = $0 }

        var entries: [BackupPlanEntry] = []
        var newCount = 0, changedCount = 0, unchangedCount = 0, removedCount = 0, inaccessibleCount = 0
        var bytesToTransfer: Int64 = 0

        let discovered = try BackupCopyEngine.enumerateRelativePaths(sourceRoot: sourceRoot, fileManager: fileManager)
        var seen = Set<String>()
        for item in discovered {
            seen.insert(item.relative)
            let rel = item.relative
            guard rel != "." || item.kind == .directory else { continue }
            if rel == "." { continue }

            var size: Int64 = 0
            if item.kind == .file || item.kind == .package {
                let vals = try? item.url.resourceValues(forKeys: [.fileSizeKey])
                size = Int64(vals?.fileSize ?? 0)
            }

            if let prior = priorByPath[rel] {
                if prior.removedFromSource { changedCount += 1; bytesToTransfer += size
                    entries.append(BackupPlanEntry(id: rel, relativePath: rel, kind: .changed, itemKind: item.kind, byteSize: size, errorMessage: nil))
                    continue
                }
                let digest = try? digestIfNeeded(url: item.url, require: requireContentDigest || prior.contentSHA256 != nil)
                if let digest, let priorDigest = prior.contentSHA256, digest == priorDigest, prior.itemKind == item.kind {
                    unchangedCount += 1
                    entries.append(BackupPlanEntry(id: rel, relativePath: rel, kind: .unchanged, itemKind: item.kind, byteSize: size, errorMessage: nil))
                } else if let digest, let priorDigest = prior.contentSHA256, digest != priorDigest {
                    changedCount += 1; bytesToTransfer += size
                    entries.append(BackupPlanEntry(id: rel, relativePath: rel, kind: .changed, itemKind: item.kind, byteSize: size, errorMessage: nil))
                } else {
                    // No reliable digest — treat as changed to avoid silent data loss.
                    changedCount += 1; bytesToTransfer += size
                    if !requireContentDigest {
                        warnings.append("Metadata-only comparison for some files; enable SHA-256 verification for stronger guarantees.")
                    }
                    entries.append(BackupPlanEntry(id: rel, relativePath: rel, kind: .changed, itemKind: item.kind, byteSize: size, errorMessage: nil))
                }
            } else {
                newCount += 1
                if item.kind == .file || item.kind == .package { bytesToTransfer += size }
                entries.append(BackupPlanEntry(id: rel, relativePath: rel, kind: .new, itemKind: item.kind, byteSize: size, errorMessage: nil))
            }
        }

        for (path, prior) in priorByPath where !seen.contains(path) && !prior.removedFromSource {
            removedCount += 1
            entries.append(BackupPlanEntry(
                id: "removed:\(path)",
                relativePath: path,
                kind: .removed,
                itemKind: prior.itemKind,
                byteSize: prior.size,
                errorMessage: nil
            ))
        }

        return BackupPlan(
            entries: entries.sorted { $0.relativePath < $1.relativePath },
            newCount: newCount,
            changedCount: changedCount,
            unchangedCount: unchangedCount,
            removedCount: removedCount,
            inaccessibleCount: inaccessibleCount,
            bytesToTransfer: bytesToTransfer,
            warnings: warnings
        )
    }

    private static func digestIfNeeded(url: URL, require: Bool) throws -> String? {
        guard require else { return nil }
        let vals = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        if vals.isSymbolicLink == true || vals.isRegularFile != true { return nil }
        return try BackupVerificationService.sha256(fileURL: url)
    }
}
