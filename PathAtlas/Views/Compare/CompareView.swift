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
                    resultsSection(result)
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

    private func resultsSection(_ result: DirectoryComparisonResult) -> some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            if !result.warnings.isEmpty {
                PACard {
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                        Label("Comparison notes", systemImage: "exclamationmark.triangle")
                            .font(PathAtlasDesign.Typography.headline)
                        ForEach(Array(result.warnings.enumerated()), id: \.offset) { _, warning in
                            Text(warning)
                                .font(PathAtlasDesign.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            summaryCards(result)
            sideStatsRow(result)
            filtersAndSearch
            comparisonTable
            paginationControls
        }
    }

    private func summaryCards(_ result: DirectoryComparisonResult) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: PathAtlasDesign.Spacing.sm)], spacing: PathAtlasDesign.Spacing.sm) {
            PAMetricCard(title: "Matching", value: "\(result.summary.matching)", symbol: "equal.circle")
            PAMetricCard(title: "Changed", value: "\(result.summary.metadataDiffers + result.summary.typeDiffers)", symbol: "pencil.circle")
            PAMetricCard(title: "Only in A", value: "\(result.summary.onlyInA)", symbol: "a.circle")
            PAMetricCard(title: "Only in B", value: "\(result.summary.onlyInB)", symbol: "b.circle")
            PAMetricCard(title: "Compared", value: "\(result.summary.totalCompared)", symbol: "list.bullet")
        }
    }

    private func sideStatsRow(_ result: DirectoryComparisonResult) -> some View {
        HStack(alignment: .top, spacing: PathAtlasDesign.Spacing.md) {
            ComparisonStatsCard(title: "Side A — \(result.sideA.folderDisplayName)", stats: result.statsA)
            ComparisonStatsCard(title: "Side B — \(result.sideB.folderDisplayName)", stats: result.statsB)
        }
    }

    private var filtersAndSearch: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            Picker("Filter", selection: $tableController.filter) {
                ForEach(ComparisonFilterTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: tableController.filter) { _, _ in tableController.pageIndex = 0 }

            HStack {
                TextField("Search paths", text: $tableController.searchText)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: tableController.searchText) { _, _ in tableController.pageIndex = 0 }
                Picker("Sort", selection: $tableController.sortKey) {
                    ForEach(ComparisonSortKey.allCases) { key in
                        Text(key.title).tag(key)
                    }
                }
                Toggle("Ascending", isOn: $tableController.sortAscending)
                    .toggleStyle(.checkbox)
            }
        }
    }

    private var comparisonTable: some View {
        Table(tableController.pageRows, selection: $selectedRowID) {
            TableColumn("Status") { row in
                Label(row.status.displayName, systemImage: row.status.symbolName)
                    .font(PathAtlasDesign.Typography.caption)
            }
            .width(min: 120, ideal: 150)
            TableColumn("Relative path") { row in
                Text(row.scopeRelativePath.isEmpty ? "—" : row.scopeRelativePath)
                    .lineLimit(1)
                    .help(row.scopeRelativePath)
            }
            TableColumn("Size A") { row in
                Text(formatSize(row.sideA?.logicalSize))
                    .monospacedDigit()
            }
            .width(ideal: 80)
            TableColumn("Size B") { row in
                Text(formatSize(row.sideB?.logicalSize))
                    .monospacedDigit()
            }
            .width(ideal: 80)
            TableColumn("Actions") { row in
                HStack {
                    if row.sideA != nil {
                        Button("A") { Task { await workspaceModel.comparisonOpenInExplorer(side: .a, row: row) } }
                            .help("Open in Explorer (Side A)")
                    }
                    if row.sideB != nil {
                        Button("B") { Task { await workspaceModel.comparisonOpenInExplorer(side: .b, row: row) } }
                            .help("Open in Explorer (Side B)")
                    }
                    Menu("Finder") {
                        if row.sideA != nil {
                            Button("Reveal A") { workspaceModel.comparisonRevealInFinder(side: .a, row: row) }
                        }
                        if row.sideB != nil {
                            Button("Reveal B") { workspaceModel.comparisonRevealInFinder(side: .b, row: row) }
                        }
                    }
                }
            }
            .width(min: 120, ideal: 140)
        }
        .frame(minHeight: 280)
    }

    private var paginationControls: some View {
        HStack {
            Text("\(tableController.totalFilteredCount) differences · page \(tableController.pageIndex + 1) of \(tableController.pageCount)")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Previous") {
                tableController.pageIndex = max(0, tableController.pageIndex - 1)
            }
            .disabled(tableController.pageIndex == 0)
            Button("Next") {
                tableController.pageIndex = min(tableController.pageCount - 1, tableController.pageIndex + 1)
            }
            .disabled(tableController.pageIndex >= tableController.pageCount - 1)
        }
    }

    private func formatSize(_ value: Int64?) -> String {
        guard let value else { return "—" }
        return ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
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

private struct ComparisonStatsCard: View {
    let title: String
    let stats: ComparisonSideStats

    var body: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                Text(title)
                    .font(PathAtlasDesign.Typography.headline)
                LabeledContent("Entries", value: "\(stats.totalEntries)")
                LabeledContent("Files", value: "\(stats.fileCount)")
                LabeledContent("Folders", value: "\(stats.directoryCount + stats.packageCount)")
                LabeledContent("Symlinks", value: "\(stats.symlinkCount)")
                LabeledContent("Logical size", value: ByteCountFormatter.string(fromByteCount: stats.logicalBytes, countStyle: .file))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private extension ComparisonPhase {
    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }
}
