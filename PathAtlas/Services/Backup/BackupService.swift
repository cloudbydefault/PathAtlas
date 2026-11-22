import Foundation

final class BackupCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    func reset() {
        lock.lock()
        cancelled = false
        lock.unlock()
    }

    func isCancelled() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

private enum BackupServiceResume {
    static func priorPayloadValid(
        relativePath: String,
        manifestEntry: BackupManifestEntry?,
        payloadRoot: URL,
        verify: Bool,
        fileManager: FileManager
    ) throws -> Bool {
        guard let manifestEntry, manifestEntry.inlineRelativePath != nil else { return false }
        let dst = payloadRoot.appendingPathComponent(relativePath)
        guard fileManager.fileExists(atPath: dst.path) else { return false }
        let size = (try? dst.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? -1
        guard size == manifestEntry.size else { return false }
        if verify {
            guard let expected = manifestEntry.contentSHA256 else { return false }
            return try BackupVerificationService.sha256(fileURL: dst) == expected
        }
        return true
    }
}

actor BackupService {
    private let cancellation = BackupCancellation()

    func cancel() { cancellation.cancel() }
    func resetCancellation() { cancellation.reset() }

    func runCopyOnce(
        source: URL,
        destination: URL,
        verify: Bool,
        onProgress: @Sendable @escaping (BackupJobSummary) -> Void
    ) async throws -> BackupJobSummary {
        resetCancellation()
        try BackupPathSafety.validateCopyEndpoints(source: source, destination: destination)
        var summary = BackupJobSummary()
        let plan = try BackupPlanBuilder.buildPlan(sourceRoot: source, priorManifest: nil, requireContentDigest: verify)
        let toCopy = plan.entries.filter { $0.kind == .new || $0.kind == .changed }
        let fm = FileManager.default
        let options = BackupCopyOptions(verifySHA256: verify)
        for entry in toCopy where entry.itemKind == .file || entry.itemKind == .package {
            if cancellation.isCancelled() { throw BackupCopyEngineError.cancelled }
            let src = source.appendingPathComponent(entry.relativePath)
            let dst = destination.appendingPathComponent(entry.relativePath)
            summary.currentPath = entry.relativePath
            do {
                let verified = try BackupCopyEngine.copyFile(from: src, to: dst, options: options, fileManager: fm) { [cancellation] in cancellation.isCancelled() }
                summary.copiedFiles += 1
                summary.copiedBytes += entry.byteSize
                if verified { summary.verifiedFiles += 1 }
                onProgress(summary)
            } catch {
                summary.failedFiles += 1
                summary.errors.append("\(entry.relativePath): \(error.localizedDescription)")
            }
        }
        summary.currentPath = nil
        return summary
    }

    func runIncremental(
        source: URL,
        destinationRoot: URL,
        verify: Bool,
        onProgress: @Sendable @escaping (BackupJobSummary) -> Void
    ) async throws -> (BackupJobSummary, BackupManifest) {
        resetCancellation()
        try BackupPathSafety.validateCopyEndpoints(source: source, destination: destinationRoot)
        let fm = FileManager.default
        let studio = BackupPathSafety.studioRoot(under: destinationRoot)
        var catalog = try BackupManifestStore.loadCatalog(studioRoot: studio, fileManager: fm)
        let key = BackupPathSafety.sourceKey(for: PathUtilities.standardizedPath(for: source))
        let display = source.lastPathComponent
        var sourceRecord = catalog.sources.first { $0.sourceKey == key }
        let priorCompleteVersion = sourceRecord?.versions.filter(\.isComplete).map(\.version).max() ?? 0
        let resumable = try BackupManifestStore.findResumableVersion(studioRoot: studio, sourceKey: key, fileManager: fm)
        let nextVersion = resumable?.version ?? (priorCompleteVersion + 1)
        let versionDir = resumable?.versionDir
            ?? BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: key, version: nextVersion)
        let priorManifest: BackupManifest? = {
            let baseline = priorCompleteVersion
            guard baseline > 0 else { return nil }
            let dir = BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: key, version: baseline)
            return try? BackupManifestStore.loadManifest(versionDir: dir, fileManager: fm)
        }()
        let plan = try BackupPlanBuilder.buildPlan(
            sourceRoot: source,
            priorManifest: priorManifest,
            requireContentDigest: verify,
            fileManager: fm
        )
        var summary = BackupJobSummary()
        var journal: BackupResumeJournal
        if let resumable {
            journal = resumable.journal
            journal.failedRelativePaths = []
        } else {
            journal = BackupResumeJournal(
                jobID: UUID(),
                mode: .incremental,
                version: nextVersion,
                completedRelativePaths: [],
                pendingRelativePaths: plan.entries.filter { $0.kind == .new || $0.kind == .changed }.map(\.relativePath),
                failedRelativePaths: [],
                lastUpdated: Date(),
                isComplete: false
            )
            try BackupManifestStore.saveJournal(journal, versionDir: versionDir, fileManager: fm)
        }
        var manifest: BackupManifest
        if resumable != nil, let partial = try? BackupManifestStore.loadManifest(versionDir: versionDir, fileManager: fm) {
            manifest = partial
        } else {
            manifest = BackupManifest(
                version: nextVersion,
                sourcePath: PathUtilities.standardizedPath(for: source),
                destinationRoot: PathUtilities.standardizedPath(for: destinationRoot),
                completedAt: nil,
                entries: [],
                isComplete: false
            )
        }
        let payload = BackupManifestStore.payloadDirectory(versionDir: versionDir)
        let options = BackupCopyOptions(verifySHA256: verify)
        var entryMap: [String: BackupManifestEntry] = [:]
        manifest.entries.forEach { entryMap[$0.relativePath] = $0 }
        priorManifest?.entries.forEach {
            if entryMap[$0.relativePath] == nil {
                entryMap[$0.relativePath] = $0
            }
        }
        let completedSet = Set(journal.completedRelativePaths)

        for planEntry in plan.entries {
            if cancellation.isCancelled() { throw BackupCopyEngineError.cancelled }
            switch planEntry.kind {
            case .removed:
                if var prior = entryMap[planEntry.relativePath] {
                    prior.removedFromSource = true
                    entryMap[planEntry.relativePath] = prior
                    manifest.entries.append(prior)
                }
            case .unchanged:
                if var prior = entryMap[planEntry.relativePath] {
                    prior.removedFromSource = false
                    prior.contentRef = BackupContentRef(version: priorCompleteVersion, relativePath: planEntry.relativePath)
                    prior.inlineRelativePath = nil
                    entryMap[planEntry.relativePath] = prior
                    manifest.entries.append(prior)
                    summary.skippedFiles += 1
                }
            case .new, .changed:
                guard planEntry.itemKind == .file || planEntry.itemKind == .package || planEntry.itemKind == .symlink else {
                    continue
                }
                if completedSet.contains(planEntry.relativePath),
                   try BackupServiceResume.priorPayloadValid(
                    relativePath: planEntry.relativePath,
                    manifestEntry: entryMap[planEntry.relativePath],
                    payloadRoot: payload,
                    verify: verify,
                    fileManager: fm
                   ) {
                    if !manifest.entries.contains(where: { $0.relativePath == planEntry.relativePath }),
                       let entry = entryMap[planEntry.relativePath] {
                        manifest.entries.append(entry)
                    }
                    summary.skippedFiles += 1
                    continue
                }
                journal.completedRelativePaths.removeAll { $0 == planEntry.relativePath }
                if !journal.pendingRelativePaths.contains(planEntry.relativePath) {
                    journal.pendingRelativePaths.append(planEntry.relativePath)
                }
                summary.currentPath = planEntry.relativePath
                let src = source.appendingPathComponent(planEntry.relativePath)
                let dst = payload.appendingPathComponent(planEntry.relativePath)
                do {
                    let verified = try BackupCopyEngine.copyFile(from: src, to: dst, options: options, fileManager: fm) { [cancellation] in cancellation.isCancelled() }
                    var digest: String?
                    if verify || planEntry.itemKind == .file {
                        digest = try? BackupVerificationService.sha256(fileURL: src)
                    }
                    let entry = BackupManifestEntry(
                        relativePath: planEntry.relativePath,
                        itemKind: planEntry.itemKind,
                        size: planEntry.byteSize,
                        modificationDate: try? src.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                        contentSHA256: digest,
                        inlineRelativePath: planEntry.relativePath,
                        contentRef: nil,
                        removedFromSource: false
                    )
                    manifest.entries.removeAll { $0.relativePath == planEntry.relativePath }
                    manifest.entries.append(entry)
                    entryMap[planEntry.relativePath] = entry
                    summary.copiedFiles += 1
                    summary.copiedBytes += planEntry.byteSize
                    if verified { summary.verifiedFiles += 1 }
                    journal.completedRelativePaths.append(planEntry.relativePath)
                    journal.pendingRelativePaths.removeAll { $0 == planEntry.relativePath }
                    journal.lastUpdated = Date()
                    try BackupManifestStore.saveJournal(journal, versionDir: versionDir, fileManager: fm)
                    onProgress(summary)
                } catch {
                    summary.failedFiles += 1
                    journal.failedRelativePaths.append(planEntry.relativePath)
                    summary.errors.append("\(planEntry.relativePath): \(error.localizedDescription)")
                }
            default:
                continue
            }
        }
        manifest.isComplete = summary.failedFiles == 0
        manifest.completedAt = manifest.isComplete ? Date() : nil
        if manifest.isComplete {
            journal.isComplete = true
            try BackupManifestStore.saveJournal(journal, versionDir: versionDir, fileManager: fm)
            try BackupManifestStore.saveManifest(manifest, versionDir: versionDir, fileManager: fm)
            let record = BackupVersionRecord(
                version: nextVersion,
                createdAt: Date(),
                completedAt: manifest.completedAt,
                isComplete: true,
                manifestPath: BackupManifestStore.manifestURL(versionDir: versionDir).path
            )
            if var sourceRecord {
                sourceRecord.versions.append(record)
                sourceRecord.lastSourcePath = manifest.sourcePath
                catalog.sources.removeAll { $0.sourceKey == key }
                catalog.sources.append(sourceRecord)
            } else {
                catalog.sources.append(BackupSourceRecord(
                    sourceKey: key,
                    displayName: display,
                    lastSourcePath: manifest.sourcePath,
                    versions: [record]
                ))
            }
            try BackupManifestStore.saveCatalog(catalog, studioRoot: studio, fileManager: fm)
        } else {
            try BackupManifestStore.saveManifest(manifest, versionDir: versionDir, fileManager: fm)
        }
        summary.currentPath = nil
        return (summary, manifest)
    }
}
