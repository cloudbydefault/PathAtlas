import SwiftUI

struct TimelineView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var tableController = ComparisonResultsController()
    @State private var selectedRowID: ComparisonRow.ID?
    @State private var pendingDeleteSnapshotID: UUID?
    @State private var showDeleteConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                header
                rootPicker
                if let rootID = workspaceModel.timelineRootID {
                    historyControls(rootID: rootID)
                    snapshotList
                    snapshotComparePickers
                    compareActions
                    if let result = workspaceModel.timelineComparisonResult,
                       workspaceModel.timelinePhase == .complete {
                        ComparisonResultsSection(
                            tableController: tableController,
                            result: result,
                            selectedRowID: $selectedRowID
                        ) { side, row in
                            Task { await workspaceModel.comparisonOpenInExplorer(side: side, row: row) }
                        }
                    } else {
                        timelineProgress
                    }
                } else {
                    PAEmptyStateView(
                        symbolName: "clock.arrow.circlepath",
                        title: "Select a root",
                        message: "Choose an indexed workspace root to view scan history and compare snapshots."
                    )
                }
            }
            .padding(PathAtlasDesign.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: workspaceModel.timelineComparisonResult?.cacheKey) { _, _ in
            tableController.bind(workspaceModel.timelineComparisonResult)
            selectedRowID = nil
        }
        .confirmationDialog(
            "Delete this snapshot?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Snapshot", role: .destructive) {
                if let rootID = workspaceModel.timelineRootID,
                   let snapshotID = pendingDeleteSnapshotID {
                    Task { await workspaceModel.deleteTimelineSnapshot(rootID: rootID, snapshotID: snapshotID) }
                }
                pendingDeleteSnapshotID = nil
            }
            Button("Cancel", role: .cancel) { pendingDeleteSnapshotID = nil }
        } message: {
            Text("This removes the historical index copy from PathAtlas storage. Your original files are not deleted.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            Text("Structure Timeline")
                .font(PathAtlasDesign.Typography.title)
            Text("Save metadata-only index snapshots and compare how a folder changed between scans—without duplicate folders on disk.")
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)
        }
    }

    private var rootPicker: some View {
        Picker("Root", selection: Binding(
            get: { workspaceModel.timelineRootID },
            set: { newValue in
                workspaceModel.timelineRootID = newValue
                Task { await workspaceModel.refreshTimelineManifest() }
            }
        )) {
            Text("Select root").tag(Optional<UUID>.none)
            ForEach(workspaceModel.indexedRootsForComparison) { root in
                Text(root.record.displayName).tag(Optional(root.id))
            }
        }
        .pickerStyle(.menu)
    }

    private func historyControls(rootID: UUID) -> some View {
        PACard(prominent: true) {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Toggle(
                    "Keep scan history for this root",
                    isOn: Binding(
                        get: { workspaceModel.timelineManifest?.scanHistoryEnabled ?? false },
                        set: { enabled in Task { await workspaceModel.setTimelineHistoryEnabled(rootID: rootID, enabled: enabled) } }
                    )
                )
                .toggleStyle(.switch)

                HStack {
                    Button("Save Snapshot") {
                        Task { await workspaceModel.saveTimelineSnapshot(for: rootID) }
                    }
                    .disabled(workspaceModel.timelineSnapshotPhase.isRunning)

                    if workspaceModel.timelineSnapshotPhase.isRunning {
                        ProgressView()
                            .controlSize(.small)
                        Text("Saving snapshot…")
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let manifest = workspaceModel.timelineManifest {
                    LabeledContent("Snapshots stored", value: "\(manifest.completeSnapshots.count) / \(manifest.retentionLimit)")
                    LabeledContent("Snapshot storage", value: ByteCountFormatter.string(fromByteCount: manifest.totalStorageBytes, countStyle: .file))
                    Stepper(
                        "Retention limit: \(manifest.retentionLimit)",
                        value: Binding(
                            get: { manifest.retentionLimit },
                            set: { value in Task { await workspaceModel.setTimelineRetention(rootID: rootID, limit: value) } }
                        ),
                        in: IndexSnapshotPolicy.minimumRetentionLimit...IndexSnapshotPolicy.maximumRetentionLimit
                    )
                }

                Text("Active index is live in Explorer. Snapshots are read-only SQLite copies for comparison.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var snapshotList: some View {
        Group {
            if let manifest = workspaceModel.timelineManifest {
                if manifest.completeSnapshots.isEmpty {
                    Text("No snapshots yet. Save an initial snapshot, then rescan to build history.")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                        Text("Scan history")
                            .font(PathAtlasDesign.Typography.headline)
                        ForEach(manifest.completeSnapshots) { snapshot in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(snapshot.displayTitle)
                                        .font(PathAtlasDesign.Typography.body)
                                    Text("\(snapshot.entryCount) entries · \(ByteCountFormatter.string(fromByteCount: snapshot.databaseBytes, countStyle: .file))")
                                        .font(PathAtlasDesign.Typography.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Delete", role: .destructive) {
                                    pendingDeleteSnapshotID = snapshot.id
                                    showDeleteConfirm = true
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
    }

    private var snapshotComparePickers: some View {
        HStack(alignment: .top, spacing: PathAtlasDesign.Spacing.md) {
            snapshotPicker(title: "Snapshot A (older)", selection: Binding(
                get: { workspaceModel.timelineSnapshotA },
                set: { workspaceModel.timelineSnapshotA = $0 }
            ))
            Image(systemName: "arrow.left.arrow.right")
                .padding(.top, 28)
            snapshotPicker(title: "Snapshot B (newer)", selection: Binding(
                get: { workspaceModel.timelineSnapshotB },
                set: { workspaceModel.timelineSnapshotB = $0 }
            ))
        }
    }

    private func snapshotPicker(title: String, selection: Binding<UUID?>) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                Text(title)
                    .font(PathAtlasDesign.Typography.headline)
                Picker(title, selection: selection) {
                    Text("Select snapshot").tag(Optional<UUID>.none)
                    ForEach(workspaceModel.timelineManifest?.completeSnapshots ?? []) { snapshot in
                        Text(snapshot.displayTitle).tag(Optional(snapshot.id))
                    }
                }
                .labelsHidden()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var compareActions: some View {
        HStack {
            Button("Compare Snapshots") {
                tableController.resetFilters()
                Task { await workspaceModel.compareTimelineSnapshots() }
            }
            .disabled(workspaceModel.timelineSnapshotA == nil || workspaceModel.timelineSnapshotB == nil || workspaceModel.timelinePhase.isRunning)

            if workspaceModel.timelinePhase.isRunning {
                Button("Cancel") { workspaceModel.cancelTimelineComparison() }
            }
        }
    }

    @ViewBuilder
    private var timelineProgress: some View {
        switch workspaceModel.timelinePhase {
        case .idle, .cancelled:
            EmptyView()
        case .running(let progress, _):
            VStack(alignment: .leading) {
                ProgressView(value: progress)
                Text(workspaceModel.timelineProgressMessage)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        case .complete:
            EmptyView()
        case .failed(let message):
            Text(message)
                .foregroundStyle(.red)
                .font(PathAtlasDesign.Typography.caption)
        }
    }
}

private extension ComparisonPhase {
    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }
}

private extension TimelineSnapshotPhase {
    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }
}
