import SwiftUI

struct CompareView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var tableController = ComparisonResultsController()
    @State private var selectedRowID: ComparisonRow.ID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                headerSection
                sourcesSection
                actionSection
                if let result = workspaceModel.comparisonResult, workspaceModel.comparisonPhase == .complete {
                    ComparisonResultsSection(
                        tableController: tableController,
                        result: result,
                        selectedRowID: $selectedRowID
                    ) { side, row in
                        Task { await workspaceModel.comparisonOpenInExplorer(side: side, row: row) }
                    }
                } else {
                    idleOrProgressSection
                }
            }
            .padding(PathAtlasDesign.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: workspaceModel.comparisonResult?.cacheKey) { _, _ in
            tableController.bind(workspaceModel.comparisonResult)
            selectedRowID = nil
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            Text("Compare Folders")
                .font(PathAtlasDesign.Typography.title)
            Text("Compare indexed directory trees using SQLite metadata—no rescan and no filesystem changes.")
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)
            Button("Folder timeline…") {
                workspaceModel.openHistory(tab: .changes, changes: .compare)
            }
            .font(PathAtlasDesign.Typography.caption)
        }
    }

    private var sourcesSection: some View {
        HStack(alignment: .top, spacing: PathAtlasDesign.Spacing.md) {
            ComparisonSidePanel(title: "Side A", side: .a, selection: bindSideA)
            Image(systemName: "arrow.left.arrow.right")
                .font(.title2)
                .foregroundStyle(PathAtlasDesign.accent)
                .padding(.top, 36)
            ComparisonSidePanel(title: "Side B", side: .b, selection: bindSideB)
        }
    }

    private var bindSideA: Binding<ComparisonSideSelection> {
        Binding(
            get: { workspaceModel.comparisonSideA },
            set: { workspaceModel.comparisonSideA = $0 }
        )
    }

    private var bindSideB: Binding<ComparisonSideSelection> {
        Binding(
            get: { workspaceModel.comparisonSideB },
            set: { workspaceModel.comparisonSideB = $0 }
        )
    }

    private var actionSection: some View {
        HStack(spacing: PathAtlasDesign.Spacing.sm) {
            Button("Compare") {
                tableController.resetFilters()
                workspaceModel.runDirectoryComparison()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!canCompare || workspaceModel.comparisonPhase.isRunning)

            if workspaceModel.comparisonPhase.isRunning {
                Button("Cancel") { workspaceModel.cancelDirectoryComparison() }
            }

            if case .failed(let message) = workspaceModel.comparisonPhase {
                Text(message)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private var canCompare: Bool {
        workspaceModel.comparisonSideA.rootID != nil
            && workspaceModel.comparisonSideA.nodeID != nil
            && workspaceModel.comparisonSideB.rootID != nil
            && workspaceModel.comparisonSideB.nodeID != nil
    }

    @ViewBuilder
    private var idleOrProgressSection: some View {
        switch workspaceModel.comparisonPhase {
        case .idle, .cancelled:
            if workspaceModel.indexedRootsForComparison.count < 2 {
                PAEmptyStateView(
                    symbolName: "arrow.left.arrow.right",
                    title: "Add indexed roots",
                    message: "Add at least two workspace roots and wait for indexing to complete before comparing folders."
                )
            } else {
                PAEmptyStateView(
                    symbolName: "arrow.left.arrow.right",
                    title: "Ready to compare",
                    message: "Choose Side A and Side B, then run Compare to diff indexed metadata."
                )
            }
        case .running(let progress, _):
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                ProgressView(value: progress)
                Text(workspaceModel.comparisonProgressMessage)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 420)
        case .complete:
            EmptyView()
        case .failed:
            EmptyView()
        }
    }

}

private struct ComparisonSidePanel: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let title: String
    let side: ComparisonTableSide
    @Binding var selection: ComparisonSideSelection
    @State private var folderQuery: String = ""

    var body: some View {
        PACard(prominent: true) {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text(title)
                    .font(PathAtlasDesign.Typography.headline)
                Picker("Root", selection: rootBinding) {
                    Text("Select root").tag(Optional<UUID>.none)
                    ForEach(workspaceModel.indexedRootsForComparison) { root in
                        Text(root.record.displayName).tag(Optional(root.id))
                    }
                }
                if selection.rootID != nil {
                    TextField("Search folder", text: $folderQuery)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { Task { await refreshFolderHits() } }
                    if !selection.folderLabel.isEmpty {
                        Text(selection.folderLabel)
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Button("Use Explorer selection") {
                        switch side {
                        case .a: workspaceModel.setComparisonSideAFromExplorer()
                        case .b: workspaceModel.setComparisonSideBFromExplorer()
                        }
                        selection = side == .a ? workspaceModel.comparisonSideA : workspaceModel.comparisonSideB
                    }
                    .disabled(!explorerFolderAvailable)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
        .onChange(of: selection.rootID) { _, newValue in
            folderQuery = ""
            Task {
                if let newValue, selection.nodeID == nil {
                    if let rootNodeID = await workspaceModel.rootIndexNodeID(for: newValue),
                       let node = await workspaceModel.indexedNode(id: rootNodeID, rootID: newValue) {
                        selection.nodeID = node.id
                        selection.folderLabel = node.name
                    }
                }
            }
        }
        .task(id: folderQuery) {
            await refreshFolderHits()
        }
    }

    private var rootBinding: Binding<UUID?> {
        Binding(
            get: { selection.rootID },
            set: { selection.rootID = $0; selection.nodeID = nil; selection.folderLabel = "" }
        )
    }

    private var explorerFolderAvailable: Bool {
        guard let node = workspaceModel.selectedIndexedNode else { return false }
        return node.kind == .directory || node.kind == .package
    }

    private func refreshFolderHits() async {
        guard let rootID = selection.rootID else { return }
        let hits = await workspaceModel.searchComparisonFolders(rootID: rootID, query: folderQuery)
        if let first = hits.first, folderQuery.isEmpty {
            selection.nodeID = first.id
            selection.folderLabel = first.relativePath.isEmpty ? first.name : first.relativePath
        } else if let exact = hits.first(where: { $0.relativePath == folderQuery || $0.name == folderQuery }) {
            selection.nodeID = exact.id
            selection.folderLabel = exact.relativePath.isEmpty ? exact.name : exact.relativePath
        } else if hits.count == 1 {
            let only = hits[0]
            selection.nodeID = only.id
            selection.folderLabel = only.relativePath.isEmpty ? only.name : only.relativePath
        }
    }
}

private extension ComparisonPhase {
    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }
}
