import SwiftUI

struct ComparisonResultsSection: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Bindable var tableController: ComparisonResultsController
    let result: DirectoryComparisonResult
    @Binding var selectedRowID: ComparisonRow.ID?
    var openExplorer: (ComparisonTableSide, ComparisonRow) -> Void

    var body: some View {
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
            ComparisonStatsCard(
                title: "A — \(result.sideA.sourceDisplayName)",
                subtitle: result.sideA.folderDisplayName,
                stats: result.statsA
            )
            ComparisonStatsCard(
                title: "B — \(result.sideB.sourceDisplayName)",
                subtitle: result.sideB.folderDisplayName,
                stats: result.statsB
            )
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
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.scopeRelativePath.isEmpty ? "—" : row.scopeRelativePath)
                        .lineLimit(1)
                    if row.sideALivePresence == .historicalMetadataOnly || row.sideBLivePresence == .historicalMetadataOnly {
                        Text("Historical metadata only — not a backup")
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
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
                    if row.sideA != nil, canOpenExplorer(presence: row.sideALivePresence) {
                        Button("A") { openExplorer(.a, row) }
                            .help("Open in Explorer (Side A)")
                    }
                    if row.sideB != nil, canOpenExplorer(presence: row.sideBLivePresence) {
                        Button("B") { openExplorer(.b, row) }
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
            Text("\(tableController.totalFilteredCount) rows · page \(tableController.pageIndex + 1) of \(tableController.pageCount)")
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

    private func canOpenExplorer(presence: ComparisonLivePresence) -> Bool {
        presence != .historicalMetadataOnly
    }

    private func formatSize(_ value: Int64?) -> String {
        guard let value else { return "—" }
        return ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}

struct ComparisonStatsCard: View {
    let title: String
    var subtitle: String = ""
    let stats: ComparisonSideStats

    var body: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                Text(title)
                    .font(PathAtlasDesign.Typography.headline)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Entries", value: "\(stats.totalEntries)")
                LabeledContent("Files", value: "\(stats.fileCount)")
                LabeledContent("Folders", value: "\(stats.directoryCount + stats.packageCount)")
                LabeledContent("Logical size", value: ByteCountFormatter.string(fromByteCount: stats.logicalBytes, countStyle: .file))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
