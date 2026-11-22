import Foundation
import Observation

@MainActor
@Observable
final class BackupStudioModel {
    var mode: BackupOperationMode = .incremental
    var workflowStep: BackupSyncWorkflowStep = .source
    var sourcePath: String = ""
    var sourceBookmarkData: Data?
    var destinationPath: String = ""
    var destinationBookmarkData: Data?
    var destinationVolumeUUID: String?
    var destinationTrustConfirmed: Bool = false
    var destinationTrustMessage: String?
    var verifySHA256: Bool = false
    var phase: BackupJobPhase = .idle
    var plan: BackupPlan = .empty
    var capacityAssessment: BackupCapacityAssessment?
    var destinationVolume: VolumeCapacityInfo = VolumeCapacityInfo(volumeName: nil, totalBytes: nil, availableBytes: nil, isReadable: false)
    var catalog: BackupCatalog = .empty
    var selectedRestoreSourceKey: String?
    var selectedRestoreVersion: Int?
    var restoreEntireVersion: Bool = true
    var restoreConflict: BackupRestoreConflictPolicy = .skip
    var liveProgress: BackupJobSummary = .empty
    var showAdvancedOptions: Bool = false
    var previewFreshness: BackupPreviewFreshness?
    var lastAccessValidationMessage: String?

    private let backupService = BackupService()
    private var jobAccess: BackupScopedJobAccess?
    private var transferFileTarget: Int = 0

    func invalidatePreviewFreshness() {
        previewFreshness = nil
    }

    /// Keeps the guided workflow on a valid step when source/destination or preview are missing.
    func normalizeWorkflowForSetup() {
        guard mode != .restore else { return }
        if sourcePath.isEmpty {
            workflowStep = .source
            plan = .empty
            return
        }
        if destinationPath.isEmpty {
            workflowStep = .destination
            plan = .empty
            return
        }
        if workflowStep == .preview || workflowStep == .run {
            if plan.entries.isEmpty, previewFreshness == nil {
                workflowStep = .destination
            }
        }
    }

    var canRunArchiveJob: Bool {
        !sourcePath.isEmpty
            && !destinationPath.isEmpty
            && !plan.entries.isEmpty
            && (destinationTrustConfirmed || destinationTrustMessage == nil)
    }

    func recordPreviewFreshness(profileID: UUID) {
        guard !plan.entries.isEmpty else { return }
        previewFreshness = BackupPreviewFreshness(
            profileID: profileID,
            sourcePath: sourcePath,
            destinationPath: destinationPath,
            builtAt: Date(),
            newCount: plan.newCount,
            changedCount: plan.changedCount,
            bytesToTransfer: plan.bytesToTransfer
        )
    }

    func applyProfile(from profile: BackupProfile?) {
        guard let profile else { return }
        if previewFreshness?.profileID != profile.id {
            invalidatePreviewFreshness()
        }
        sourcePath = profile.sourcePath
        sourceBookmarkData = profile.sourceBookmarkData
        destinationPath = profile.destinationPath
        destinationBookmarkData = profile.destinationBookmarkData
        destinationVolumeUUID = profile.destinationVolumeUUID
        mode = profile.preferredMode
        verifySHA256 = profile.verifySHA256
        destinationTrustConfirmed = profile.destinationVolumeUUID != nil
        refreshDestinationVolume()
        evaluateDestinationTrust()
        refreshCatalog()
    }

    func applyExplorerDefault(from workspace: WorkspaceModel) {
        if let node = workspace.selectedIndexedNode, node.kind == .directory || node.kind == .package {
            sourcePath = node.absolutePath
        } else if let root = workspace.selectedRoot?.resolvedPath {
            sourcePath = root
        }
    }

    func chooseSource() {
        let urls = FolderPickerService.pickFilesAndFolders()
        guard let first = urls.first else { return }
        sourcePath = PathUtilities.standardizedPath(for: first)
        sourceBookmarkData = try? SecurityScopedBookmarkService().createBookmark(for: first)
    }

    func evaluateDestinationTrust() {
        guard !destinationPath.isEmpty else {
            destinationTrustMessage = nil
            return
        }
        let url = URL(fileURLWithPath: destinationPath, isDirectory: true)
        let level = BackupDestinationTrust.evaluate(
            destinationURL: url,
            savedVolumeUUID: destinationVolumeUUID
        )
        switch level {
        case .trusted:
            destinationTrustMessage = nil
        case .needsConfirmation(let reason):
            destinationTrustMessage = reason
            if destinationVolumeUUID == nil {
                destinationTrustConfirmed = false
            }
        }
    }

    func confirmDestinationTrust(volumeUUID: String?) {
        destinationVolumeUUID = volumeUUID ?? VolumeIdentityReader.identity(for: URL(fileURLWithPath: destinationPath)).volumeUUID
        destinationTrustConfirmed = true
        destinationTrustMessage = nil
    }

    func refreshDestinationVolume() {
        guard !destinationPath.isEmpty else {
            destinationVolume = .init(volumeName: nil, totalBytes: nil, availableBytes: nil, isReadable: false)
            return
        }
        destinationVolume = VolumeCapacityReader.read(for: URL(fileURLWithPath: destinationPath, isDirectory: true))
    }

    func refreshCatalog() {
        guard !destinationPath.isEmpty else {
            catalog = .empty
            return
        }
        let dest = URL(fileURLWithPath: destinationPath, isDirectory: true)
        let studio = BackupPathSafety.studioRoot(under: dest)
        catalog = (try? BackupManifestStore.loadCatalog(studioRoot: studio)) ?? .empty
    }

    var canAdvanceFromDestination: Bool {
        !destinationPath.isEmpty && (destinationTrustConfirmed || destinationTrustMessage == nil)
    }

    func validatePathsForProfile() async -> String? {
        lastAccessValidationMessage = nil
        let access = BackupScopedJobAccess()
        defer { access.end() }
        guard FileManager.default.fileExists(atPath: sourcePath) else {
            lastAccessValidationMessage = "Source folder is not available."
            return lastAccessValidationMessage
        }
        do {
            _ = try access.resolveSource(path: sourcePath, bookmarkData: sourceBookmarkData)
        } catch {
            lastAccessValidationMessage = error.localizedDescription
            return lastAccessValidationMessage
        }
        guard FileManager.default.fileExists(atPath: destinationPath) else {
            lastAccessValidationMessage = "Archive destination is not connected."
            return lastAccessValidationMessage
        }
        do {
            _ = try access.resolveDestination(path: destinationPath, bookmarkData: destinationBookmarkData)
        } catch {
            lastAccessValidationMessage = error.localizedDescription
            return lastAccessValidationMessage
        }
        evaluateDestinationTrust()
        if let message = destinationTrustMessage, !destinationTrustConfirmed {
            lastAccessValidationMessage = message
            return message
        }
        return nil
    }

    func buildPreview() async {
        phase = .planning
        defer { if case .planning = phase { phase = .idle } }
        guard !sourcePath.isEmpty, !destinationPath.isEmpty else {
            plan = .empty
            capacityAssessment = nil
            return
        }
        guard destinationTrustConfirmed || destinationTrustMessage == nil else {
            plan = .empty
            return
        }
        let src = URL(fileURLWithPath: sourcePath, isDirectory: true)
        let dest = URL(fileURLWithPath: destinationPath, isDirectory: true)
        refreshDestinationVolume()
        do {
            try BackupPathSafety.validateCopyEndpoints(source: src, destination: dest)
            let studio = BackupPathSafety.studioRoot(under: dest)
            let key = BackupPathSafety.sourceKey(for: sourcePath)
            let catalog = try BackupManifestStore.loadCatalog(studioRoot: studio)
            let priorVersion = catalog.sources.first { $0.sourceKey == key }?
                .versions.filter(\.isComplete).map(\.version).max() ?? 0
            let priorManifest: BackupManifest? = {
                guard priorVersion > 0 else { return nil }
                let dir = BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: key, version: priorVersion)
                return try? BackupManifestStore.loadManifest(versionDir: dir)
            }()
            let built = try BackupPlanBuilder.buildPlan(
                sourceRoot: src,
                priorManifest: mode == .incremental ? priorManifest : nil,
                requireContentDigest: verifySHA256
            )
            var merged = built
            let assessment = BackupCapacityAssessmentService.assess(bytesToCopy: built.bytesToTransfer, destination: dest)
            capacityAssessment = assessment
            if assessment.status == .insufficient || assessment.status == .uncertain {
                merged.warnings.append(assessment.message)
            } else if assessment.status == .unknown {
                merged.warnings.append(assessment.message)
            }
            if mode == .incremental,
               let resumable = try? BackupManifestStore.findResumableVersion(studioRoot: studio, sourceKey: key) {
                merged.warnings.append(
                    "A previous archive update did not finish. Starting again will safely resume."
                )
                _ = resumable
            }
            plan = merged
            transferFileTarget = merged.entries.filter { $0.kind == .new || $0.kind == .changed }.count
        } catch {
            plan = BackupPlan(entries: [], newCount: 0, changedCount: 0, unchangedCount: 0, removedCount: 0, inaccessibleCount: 0, bytesToTransfer: 0, warnings: [error.localizedDescription])
            capacityAssessment = nil
        }
    }

    func startJob(workspace: WorkspaceModel) async {
        guard !sourcePath.isEmpty, !destinationPath.isEmpty else { return }
        guard destinationTrustConfirmed || destinationTrustMessage == nil else { return }
        workflowStep = .run
        let access = BackupScopedJobAccess()
        jobAccess = access
        defer {
            access.end()
            jobAccess = nil
        }
        let started = Date()
        var summary = BackupJobSummary(startedAt: started)
        liveProgress = summary
        phase = .running(progress: 0)
        do {
            let src = try access.resolveSource(path: sourcePath, bookmarkData: sourceBookmarkData)
            let dest = try access.resolveDestination(path: destinationPath, bookmarkData: destinationBookmarkData)
            let onProgress: @Sendable (BackupJobSummary) -> Void = { [weak self] partial in
                Task { @MainActor in
                    guard let self else { return }
                    var merged = partial
                    merged.startedAt = started
                    self.liveProgress = merged
                    let total = max(self.transferFileTarget, 1)
                    let fraction = min(1, Double(merged.copiedFiles + merged.failedFiles) / Double(total))
                    self.phase = .running(progress: fraction)
                }
            }
            switch mode {
            case .copyOnce:
                summary = try await backupService.runCopyOnce(source: src, destination: dest, verify: verifySHA256, onProgress: onProgress)
            case .incremental:
                let (partial, manifest) = try await backupService.runIncremental(
                    source: src,
                    destinationRoot: dest,
                    verify: verifySHA256,
                    onProgress: onProgress
                )
                summary = partial
                if manifest.isComplete {
                    workspace.markProfileRunStatus(.success, completedAt: Date())
                } else {
                    workspace.markProfileRunStatus(.incomplete, completedAt: nil)
                }
                refreshCatalog()
            case .restore:
                await runRestore()
                return
            }
            summary.finishedAt = Date()
            liveProgress = summary
            workspace.upsertCurrentBackupProfile()
            if summary.failedFiles > 0 {
                phase = .failed(summary.errors.joined(separator: "\n"))
                workflowStep = .result
                workspace.markProfileRunStatus(.failed, completedAt: nil)
            } else {
                phase = .completed(summary)
                workflowStep = .result
                if mode == .copyOnce {
                    workspace.markProfileRunStatus(.success, completedAt: summary.finishedAt)
                }
            }
        } catch {
            summary.finishedAt = Date()
            liveProgress = summary
            phase = .failed(error.localizedDescription)
            workflowStep = .result
            workspace.markProfileRunStatus(.failed, completedAt: nil)
        }
    }

    func cancelJob() async {
        await backupService.cancel()
        if case .running = phase {
            var summary = liveProgress
            summary.finishedAt = Date()
            phase = .cancelled(summary)
            liveProgress = summary
            workflowStep = .result
        }
    }

    private func runRestore() async {
        guard let key = selectedRestoreSourceKey, let version = selectedRestoreVersion, !destinationPath.isEmpty else {
            phase = .failed("Select a backup version and restore destination.")
            workflowStep = .result
            return
        }
        let access = BackupScopedJobAccess()
        jobAccess = access
        defer {
            access.end()
            jobAccess = nil
        }
        do {
            let destRoot = try access.resolveDestination(path: destinationPath, bookmarkData: destinationBookmarkData)
            let studio = BackupPathSafety.studioRoot(under: destRoot)
            let versionDir = BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: key, version: version)
            let manifest = try BackupManifestStore.loadManifest(versionDir: versionDir)
            let restoreDest = destRoot.appendingPathComponent("Restore-\(key)-v\(version)", isDirectory: true)
            var summary = try BackupRestoreService.runRestore(
                manifest: manifest,
                versionDir: versionDir,
                studioRoot: studio,
                sourceKey: key,
                destination: restoreDest,
                selectedPaths: nil,
                restoreEntireVersion: restoreEntireVersion,
                conflict: restoreConflict,
                verify: verifySHA256
            )
            summary.finishedAt = Date()
            liveProgress = summary
            phase = summary.failedFiles > 0 ? .failed(summary.errors.joined(separator: "\n")) : .completed(summary)
            workflowStep = .result
        } catch {
            phase = .failed(error.localizedDescription)
            workflowStep = .result
        }
    }
}