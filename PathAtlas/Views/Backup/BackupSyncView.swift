import SwiftUI

struct BackupSyncView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Bindable var studio: BackupStudioModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                header
                profileBar
                modeBar
                BackupWorkflowStepper(current: studio.workflowStep)
                stepContent
            }
            .padding(PathAtlasDesign.Spacing.lg)
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(PAContentBackground())
        .onAppear {
            if workspaceModel.selectedBackupProfileID == nil {
                studio.mode = .incremental
                studio.normalizeWorkflowForSetup()
            } else {
                studio.normalizeWorkflowForSetup()
            }
            studio.refreshCatalog()
            studio.refreshDestinationVolume()
        }
        .onChange(of: studio.mode) { _, newMode in
            if newMode != .restore {
                studio.normalizeWorkflowForSetup()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            Text("Backup & Sync")
                .font(PathAtlasDesign.Typography.title)
            Text("Archive update is the default — your originals stay on this Mac. Removed files remain in the archive for recovery.")
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)
        }
    }

    private var profileBar: some View {
        PACard {
            HStack {
                Picker("Profile", selection: Binding(
                    get: { workspaceModel.selectedBackupProfileID },
                    set: { newID in
                        if let newID {
                            workspaceModel.selectBackupProfile(newID)
                        } else {
                            workspaceModel.resetBackupStudioForFreshSetup(clearProfileSelection: true)
                        }
                    }
                )) {
                    Text("Current setup").tag(Optional<UUID>.none)
                    ForEach(workspaceModel.backupProfiles) { profile in
                        Text(profile.name).tag(Optional(profile.id))
                    }
                }
                .frame(maxWidth: 280)
                Button("Save profile") {
                    workspaceModel.upsertCurrentBackupProfile()
                }
                .buttonStyle(PASecondaryButtonStyle())
                .disabled(studio.sourcePath.isEmpty || studio.destinationPath.isEmpty)
            }
        }
    }

    private var modeBar: some View {
        Picker("Mode", selection: $studio.mode) {
            Text(BackupOperationMode.incremental.title).tag(BackupOperationMode.incremental)
            Text(BackupOperationMode.copyOnce.title).tag(BackupOperationMode.copyOnce)
            Text(BackupOperationMode.restore.title).tag(BackupOperationMode.restore)
        }
        .pickerStyle(.segmented)
        .controlSize(.large)
        .onChange(of: studio.mode) { _, _ in
            if studio.mode == .restore {
                studio.workflowStep = .preview
            } else {
                studio.workflowStep = studio.sourcePath.isEmpty ? .source : (studio.destinationPath.isEmpty ? .destination : .source)
                studio.normalizeWorkflowForSetup()
            }
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        if studio.mode == .restore {
            restoreContent
        } else {
            switch studio.workflowStep {
            case .source: sourceStep
            case .destination: destinationStep
            case .preview: previewStep
            case .run: runStep
            case .result: resultStep
            }
        }
    }

    private func isQuickPickSelected(_ folder: StandardUserFolder) -> Bool {
        guard !studio.sourcePath.isEmpty else { return false }
        return PathUtilities.normalizedPath(studio.sourcePath) == folder.standardizedPath
    }

    private var sourceStep: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("What do you want to back up?")
                .font(PathAtlasDesign.Typography.title)
            BackupFolderSelectionCard(
                title: "Source folder",
                symbol: "folder.fill",
                path: studio.sourcePath,
                volume: nil
            )
            Text("Quick picks")
                .font(PathAtlasDesign.Typography.headline)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 156, maximum: 220), spacing: PathAtlasDesign.Spacing.md)],
                spacing: PathAtlasDesign.Spacing.md
            ) {
                ForEach(workspaceModel.standardUserFolders.filter(\.isUsable)) { folder in
                    BackupSourceQuickPickCard(
                        folder: folder,
                        isSelected: isQuickPickSelected(folder)
                    ) {
                        workspaceModel.registerBackupSource(url: folder.url!)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: PathAtlasDesign.Spacing.md) {
                Button {
                    workspaceModel.suggestHomeFolderForBackup()
                } label: {
                    Label("Home Folder", systemImage: "house.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PASecondaryButtonStyle())
                .controlSize(.large)

                Button {
                    if let url = FolderPickerService.pickFilesAndFolders().first {
                        workspaceModel.registerBackupSource(url: url)
                    }
                } label: {
                    Label("Choose Another Folder…", systemImage: "folder.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PASecondaryButtonStyle())
                .controlSize(.large)
            }

            Button("Use current Explorer selection") {
                studio.applyExplorerDefault(from: workspaceModel)
            }
            .buttonStyle(.plain)
            .font(PathAtlasDesign.Typography.callout)
            .foregroundStyle(.secondary)
            .disabled(studio.sourcePath.isEmpty && workspaceModel.selectedRoot == nil)
            navigationFooter(nextEnabled: !studio.sourcePath.isEmpty) {
                studio.workflowStep = .destination
            }
        }
    }

    private var destinationStep: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("Where should the archive live?")
                .font(PathAtlasDesign.Typography.headline)
            Text("Any folder or drive works — from a small portable SSD to a large external volume.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
            BackupFolderSelectionCard(
                title: "Destination",
                symbol: "externaldrive.fill",
                path: studio.destinationPath,
                volume: studio.destinationVolume,
                badge: destinationBadge?.text,
                badgeStyle: destinationBadge?.style ?? .neutral
            )
            if let message = studio.destinationTrustMessage, !studio.destinationTrustConfirmed {
                PACard {
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                        Label(message, systemImage: "exclamationmark.shield")
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(PathAtlasDesign.Semantic.statusWarning)
                        Button("I confirm this destination") {
                            studio.confirmDestinationTrust(volumeUUID: nil)
                            workspaceModel.upsertCurrentBackupProfile()
                        }
                        .buttonStyle(PAPrimaryButtonStyle())
                    }
                }
            }
            mountedVolumes
            HStack {
                Button("Choose folder…") {
                    guard let url = FolderPickerService.pickDestinationFolder(title: "Choose Archive Destination") else { return }
                    workspaceModel.registerBackupDestination(url: url, confirmed: false)
                    studio.evaluateDestinationTrust()
                }
                .buttonStyle(PAPrimaryButtonStyle())
            }
            navigationFooter(
                back: { studio.workflowStep = .source },
                nextEnabled: studio.canAdvanceFromDestination
            ) {
                studio.workflowStep = .preview
                Task { await studio.buildPreview() }
            }
        }
    }

    private var destinationBadge: (text: String, style: PAStatusBadge.Style)? {
        guard !studio.destinationPath.isEmpty else { return nil }
        if !FileManager.default.fileExists(atPath: studio.destinationPath) {
            return ("Not connected", .warning)
        }
        if studio.destinationVolume.isReadable {
            return ("Connected", .success)
        }
        return ("Limited info", .neutral)
    }

    @ViewBuilder
    private var mountedVolumes: some View {
        let volumes = MountedVolumeDiscovery.list()
        if volumes.isEmpty { EmptyView() } else {
            PACard {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                    Text("Mounted volumes")
                        .font(PathAtlasDesign.Typography.headline)
                    ForEach(volumes.prefix(6)) { vol in
                        Button {
                            let url = URL(fileURLWithPath: vol.mountPath, isDirectory: true)
                            workspaceModel.registerBackupDestination(url: url, confirmed: false)
                            studio.evaluateDestinationTrust()
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(vol.volumeName)
                                        .font(PathAtlasDesign.Typography.body)
                                    Text(vol.mountPath)
                                        .font(PathAtlasDesign.Typography.mono)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if vol.capacity.isReadable, let free = vol.capacity.availableBytes {
                                    Text(ByteCountFormatter.string(fromByteCount: free, countStyle: .file))
                                        .font(PathAtlasDesign.Typography.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        if vol.id != volumes.prefix(6).last?.id { Divider() }
                    }
                }
            }
        }
    }

    private var previewStep: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("Preview changes")
                .font(PathAtlasDesign.Typography.headline)
            if let message = studio.lastAccessValidationMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(PathAtlasDesign.Semantic.statusWarning)
            }
            Text("Review what will copy, then continue to Run when you're ready. Nothing copies until you tap Start.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
            if studio.plan.entries.isEmpty {
                Text("Choose source and destination, then build a preview.")
                    .foregroundStyle(.secondary)
                Button("Build preview") {
                    Task { await studio.buildPreview() }
                }
                .buttonStyle(PAPrimaryButtonStyle())
            } else {
                previewGrid
                if let assessment = studio.capacityAssessment {
                    capacityCard(assessment)
                }
                ForEach(studio.plan.warnings, id: \.self) { warning in
                    Text(warning)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(PathAtlasDesign.Semantic.statusWarning)
                }
            }
            advancedOptions
            HStack {
                Button("Refresh preview") {
                    Task { await studio.buildPreview() }
                }
                .buttonStyle(PASecondaryButtonStyle())
            }
            navigationFooter(
                back: { studio.workflowStep = .destination },
                nextEnabled: studio.canRunArchiveJob
            ) {
                studio.workflowStep = .run
            }
        }
    }

    private var previewGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: PathAtlasDesign.Spacing.md) {
            PAMetricCard(title: "New", value: "\(studio.plan.newCount)", symbol: "plus.circle")
            PAMetricCard(title: "Updated", value: "\(studio.plan.changedCount)", symbol: "arrow.triangle.2.circlepath")
            PAMetricCard(title: "Unchanged", value: "\(studio.plan.unchangedCount)", symbol: "checkmark.circle")
            PAMetricCard(title: "Removed at source", value: "\(studio.plan.removedCount)", symbol: "archivebox")
        }
    }

    private func capacityCard(_ assessment: BackupCapacityAssessment) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                Text("Destination space")
                    .font(PathAtlasDesign.Typography.headline)
                Text(assessment.message)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                LabeledContent(
                    "Estimated copy size",
                    value: ByteCountFormatter.string(fromByteCount: assessment.bytesToCopy, countStyle: .file)
                )
                if let free = assessment.availableBytes {
                    LabeledContent(
                        "Available now",
                        value: ByteCountFormatter.string(fromByteCount: free, countStyle: .file)
                    )
                }
            }
        }
    }

    private var advancedOptions: some View {
        DisclosureGroup("Advanced options", isExpanded: $studio.showAdvancedOptions) {
            Toggle("Verify file contents (SHA-256)", isOn: $studio.verifySHA256)
            Text("Slower on large folders, but confirms copied data matches the originals.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
            Text("Mirror mode is not available yet — it will require a deletion preview when released.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.tertiary)
        }
        .font(PathAtlasDesign.Typography.body)
    }

    private var runStep: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("Run archive update")
                .font(PathAtlasDesign.Typography.headline)
            switch studio.phase {
            case .idle, .planning:
                Text("Ready when you are.")
                    .foregroundStyle(.secondary)
                Button("Start") {
                    Task { await studio.startJob(workspace: workspaceModel) }
                }
                .buttonStyle(PAPrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(!studio.canRunArchiveJob)
            case .running(let progress):
                ProgressView(value: progress)
                liveStats
                Button("Cancel") {
                    Task { await studio.cancelJob() }
                }
                .buttonStyle(PASecondaryButtonStyle())
            case .completed(let summary), .cancelled(let summary):
                BackupProgressView(summary: summary, cancelled: studio.phase.isCancelled)
                Button("View result") { studio.workflowStep = .result }
                    .buttonStyle(PASecondaryButtonStyle())
            case .failed(let message):
                Text(message).foregroundStyle(.red)
            case .paused:
                Text("Paused")
            }
            if case .running = studio.phase {} else {
                navigationFooter(back: { studio.workflowStep = .preview }, nextEnabled: false) {}
            }
        }
    }

    private var liveStats: some View {
        let s = studio.liveProgress
        return PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                LabeledContent("Files copied", value: "\(s.copiedFiles)")
                LabeledContent("Transferred", value: ByteCountFormatter.string(fromByteCount: s.copiedBytes, countStyle: .file))
                LabeledContent("Verified", value: "\(s.verifiedFiles)")
                if let path = s.currentPath {
                    LabeledContent("Current") {
                        Text(path)
                            .font(PathAtlasDesign.Typography.mono)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
        }
    }

    private var resultStep: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("Result")
                .font(PathAtlasDesign.Typography.headline)
            switch studio.phase {
            case .completed(let summary):
                BackupProgressView(summary: summary)
                Text("Next: return to Home to see archive status, or run another update.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            case .cancelled(let summary):
                BackupProgressView(summary: summary, cancelled: true)
            case .failed(let message):
                Label(message, systemImage: "xmark.octagon")
                    .foregroundStyle(.red)
            default:
                Text("No result yet.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Run again") {
                    studio.workflowStep = .preview
                    studio.phase = .idle
                }
                .buttonStyle(PASecondaryButtonStyle())
                Button("Done") {
                    studio.workflowStep = .source
                    studio.phase = .idle
                }
                .buttonStyle(PAPrimaryButtonStyle())
            }
        }
    }

    private var restoreContent: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("Restore from archive")
                .font(PathAtlasDesign.Typography.headline)
            BackupFolderSelectionCard(
                title: "Archive library",
                symbol: "externaldrive.fill",
                path: studio.destinationPath,
                volume: studio.destinationVolume
            )
            Button("Choose archive folder…") {
                guard let url = FolderPickerService.pickDestinationFolder(title: "Choose Archive Library") else { return }
                workspaceModel.registerBackupDestination(url: url, confirmed: true)
                studio.refreshCatalog()
            }
            .buttonStyle(PASecondaryButtonStyle())
            if studio.catalog.sources.isEmpty {
                Text("No archive versions found at this location.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(studio.catalog.sources) { source in
                    PACard {
                        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                            Text(source.displayName)
                                .font(PathAtlasDesign.Typography.headline)
                            ForEach(source.versions.filter(\.isComplete)) { version in
                                HStack {
                                    Text(version.id)
                                    Text(version.createdAt.formatted())
                                        .font(PathAtlasDesign.Typography.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button("Restore") {
                                        studio.selectedRestoreSourceKey = source.sourceKey
                                        studio.selectedRestoreVersion = version.version
                                        Task { await studio.startJob(workspace: workspaceModel) }
                                    }
                                    .buttonStyle(PASecondaryButtonStyle())
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func navigationFooter(
        back: (() -> Void)? = nil,
        nextEnabled: Bool,
        next: @escaping () -> Void
    ) -> some View {
        HStack {
            if let back {
                Button("Back", action: back)
                    .buttonStyle(PASecondaryButtonStyle())
            }
            Spacer()
            Button("Continue") {
                next()
            }
            .buttonStyle(PAPrimaryButtonStyle())
            .disabled(!nextEnabled)
        }
    }
}

private extension BackupJobPhase {
    var isCancelled: Bool {
        if case .cancelled = self { return true }
        return false
    }
}