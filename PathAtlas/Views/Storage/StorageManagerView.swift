import SwiftUI

struct StorageManagerView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var showCleanupSheet = false

    var body: some View {
        @Bindable var workspaceModel = workspaceModel
        let dash = workspaceModel.storageDashboard

        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                    StorageSegmentedNav(panel: $workspaceModel.storage.panel)

                    switch workspaceModel.storage.panel {
                    case .overview:
                        overviewSection(dash)
                    case .volumes:
                        volumesSection(dash)
                    case .categories:
                        categoriesSection(dash)
                    case .largestFiles:
                        largestFilesSection(dash)
                    case .folders:
                        foldersSection(dash)
                    case .applications:
                        applicationsSection(dash)
                    case .cleanup:
                        cleanupSection(dash)
                    }

                    StorageDisclaimerFooter(disclaimers: dash.disclaimers)
                }
                .padding(PathAtlasDesign.Spacing.lg)
            }
        }
        .background(PAContentBackground())
        .task {
            await workspaceModel.refreshStorageDashboard()
        }
        .task(id: refreshToken) {
            await workspaceModel.refreshStorageDashboard()
        }
        .sheet(item: detailItemBinding) { item in
            StorageItemDetailSheet(item: item)
        }
        .sheet(isPresented: $showCleanupSheet) {
            StorageCleanupConfirmationSheet(items: selectedItems)
        }
    }

    private var refreshToken: String {
        "\(workspaceModel.roots.count)-\(workspaceModel.indexReadyRootIDs.count)-\(workspaceModel.workspaceStats.totalFiles)"
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Storage Manager")
                    .font(PathAtlasDesign.Typography.title)
                Text("Indexed insights from folders you’ve analyzed — not a full-disk scan.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let built = builtLabel {
                Text(built)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.tertiary)
            }
            Button {
                Task { await workspaceModel.refreshStorageDashboard() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("Refresh storage analysis")
        }
        .padding(PathAtlasDesign.Spacing.md)
        .background(PathAtlasDesign.Colors.toolbarFill)
    }

    private var builtLabel: String? {
        let date = workspaceModel.storageDashboard.builtAt
        guard date != .distantPast else { return nil }
        return "Updated \(date.formatted(date: .omitted, time: .shortened))"
    }

    @ViewBuilder
    private func overviewSection(_ dash: StorageDashboardSnapshot) -> some View {
        if workspaceModel.roots.isEmpty {
            emptyExplorerCTA
        } else if dash.analyzedRootCount == 0 {
            scanningState
        } else {
            PAStorageCapacityCard(
                title: "Macintosh volume",
                symbol: "internaldrive",
                volume: dash.macVolume,
                footnote: "Whole-volume capacity from macOS. Indexed workspace totals below are only from analyzed folders."
            )

            indexedSummaryGrid(dash)

            if !dash.largestFiles.isEmpty {
                PACard {
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                        HStack {
                            Text("Largest indexed files")
                                .font(PathAtlasDesign.Typography.headline)
                            Spacer()
                            Button("See all") { workspaceModel.storage.panel = .largestFiles }
                        }
                        ForEach(dash.largestFiles.prefix(5)) { item in
                            StorageIndexedItemRow(item: item)
                        }
                    }
                }
            }
        }
    }

    private func indexedSummaryGrid(_ dash: StorageDashboardSnapshot) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: PathAtlasDesign.Spacing.md)], spacing: PathAtlasDesign.Spacing.md) {
            PAMetricCard(title: "Indexed files", value: "\(dash.workspaceStats.totalFiles)", symbol: "doc")
            PAMetricCard(title: "Logical (indexed)", value: ByteFormatting.string(for: dash.workspaceStats.totalLogicalBytes), symbol: "scalemass")
            PAMetricCard(title: "Allocated (indexed)", value: ByteFormatting.string(for: dash.workspaceStats.totalAllocatedBytes), symbol: "externaldrive")
            PAMetricCard(title: "Analyzed folders", value: "\(dash.analyzedRootCount)", symbol: "folder")
        }
    }

    @ViewBuilder
    private func volumesSection(_ dash: StorageDashboardSnapshot) -> some View {
        if dash.volumeBreakdowns.isEmpty {
            Text("No mounted volumes readable.")
                .foregroundStyle(.secondary)
        } else {
            ForEach(dash.volumeBreakdowns) { vol in
                PACard(prominent: vol.capacity.isReadable) {
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                        HStack {
                            Text(vol.volumeName)
                                .font(PathAtlasDesign.Typography.headline)
                            Spacer()
                            if !vol.allScansComplete {
                                PAStatusBadge(text: "Partial index", style: .warning)
                            }
                        }
                        if vol.capacity.isReadable {
                            PAStorageRingSummary(volume: vol.capacity)
                        }
                        LabeledContent("Indexed logical (workspace)") {
                            Text(ByteFormatting.string(for: vol.indexedLogicalBytes))
                        }
                        if let gap = vol.unindexedUsedEstimate, vol.capacity.isReadable {
                            LabeledContent("Other volume usage (estimate)") {
                                Text(ByteFormatting.string(for: gap))
                            }
                            Text("Difference between whole-volume used space and indexed logical totals — includes system data and anything you haven’t analyzed.")
                                .font(PathAtlasDesign.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let scanned = vol.lastScannedAt {
                            Text("Last indexed scan \(scanned.formatted(date: .abbreviated, time: .shortened))")
                                .font(PathAtlasDesign.Typography.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func categoriesSection(_ dash: StorageDashboardSnapshot) -> some View {
        let categories = dash.categories
        if categories.isEmpty {
            emptyExplorerCTA
        } else {
            let maxBytes = categories.first?.logicalBytes ?? 1
            PACard {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                    Text("File types (indexed)")
                        .font(PathAtlasDesign.Typography.headline)
                    ForEach(categories.prefix(16)) { row in
                        Button {
                            guard let rootID = workspaceModel.explorerRootID else { return }
                            workspaceModel.showExplorerExtensionFilter(row.key, rootID: rootID)
                            workspaceModel.storage.pendingReturnFromExplorer = false
                            workspaceModel.selectedSection = .explorer
                        } label: {
                            HStack {
                                Text(row.label)
                                    .frame(width: 72, alignment: .leading)
                                    .font(PathAtlasDesign.Typography.mono)
                                GeometryReader { geo in
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(PathAtlasDesign.accent.opacity(0.35))
                                        .frame(width: geo.size.width * barFraction(row.logicalBytes, max: maxBytes))
                                }
                                .frame(height: 10)
                                Text(ByteFormatting.string(for: row.logicalBytes))
                                    .font(PathAtlasDesign.Typography.caption)
                                    .foregroundStyle(.secondary)
                                Text("\(row.fileCount)")
                                    .font(PathAtlasDesign.Typography.caption)
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 40, alignment: .trailing)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func largestFilesSection(_ dash: StorageDashboardSnapshot) -> some View {
        itemListSection(
            title: "Largest files",
            items: dash.largestFiles,
            meta: dash.largestFilesMeta,
            selectable: true
        )
    }

    @ViewBuilder
    private func foldersSection(_ dash: StorageDashboardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            listToolbar(title: "Largest folders")
            StoragePartialListBadge(meta: dash.largestFoldersMeta)
            ForEach(filteredFolders(dash.largestFolders)) { folder in
                HStack {
                    VStack(alignment: .leading) {
                        Text(folder.name)
                            .font(PathAtlasDesign.Typography.headline)
                        Text(folder.absolutePath)
                            .font(PathAtlasDesign.Typography.mono)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Text(ByteFormatting.string(for: folder.subtreeLogicalSize))
                        .monospacedDigit()
                    Menu {
                        Button("Open in Explorer") {
                            Task { await workspaceModel.openStorageFolderInExplorer(folder) }
                        }
                        Button("Reveal in Finder") { FinderRevealService.reveal(path: folder.absolutePath) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                }
                .padding(.vertical, PathAtlasDesign.Spacing.xs)
            }
        }
    }

    @ViewBuilder
    private func applicationsSection(_ dash: StorageDashboardSnapshot) -> some View {
        itemListSection(
            title: "Application bundles (.app)",
            items: dash.applicationBundles,
            meta: dash.applicationsMeta,
            selectable: true
        )
    }

    @ViewBuilder
    private func cleanupSection(_ dash: StorageDashboardSnapshot) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Move to Trash")
                    .font(PathAtlasDesign.Typography.headline)
                Text("Select items from Large files or Applications, then review before anything moves to the Trash.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                Text("\(workspaceModel.storage.selectedItemIDs.count) selected")
                    .font(PathAtlasDesign.Typography.body)
                HStack {
                    Button("Select from large files") { workspaceModel.storage.panel = .largestFiles }
                    Button("Review & move to Trash…") { showCleanupSheet = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(selectedItems.isEmpty || workspaceModel.isBackupJobActive)
                }
                if workspaceModel.isBackupJobActive {
                    Label("Backup or restore is running — cleanup is paused.", systemImage: "pause.circle")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.orange)
                }
            }
        }

        if !selectedItems.isEmpty {
            PACard {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                    Text("Selected for cleanup")
                        .font(PathAtlasDesign.Typography.headline)
                    ForEach(selectedItems) { item in
                        Text("\(item.name) — \(ByteFormatting.string(for: item.logicalSize))")
                            .font(PathAtlasDesign.Typography.caption)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func itemListSection(title: String, items: [StorageIndexedItem], meta: StorageListMeta, selectable: Bool) -> some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            listToolbar(title: title)
            StoragePartialListBadge(meta: meta)
            if items.isEmpty {
                emptyExplorerCTA
            } else {
                ForEach(filteredItems(items)) { item in
                    StorageIndexedItemRow(item: item, selectable: selectable)
                }
            }
        }
    }

    @ViewBuilder
    private func listToolbar(title: String) -> some View {
        @Bindable var workspaceModel = workspaceModel
        HStack {
            Text(title)
                .font(PathAtlasDesign.Typography.headline)
            Spacer()
            Picker("Sort", selection: $workspaceModel.storage.sortOrder) {
                ForEach(StorageSortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .frame(width: 160)
            TextField("Search", text: $workspaceModel.storage.searchQuery)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 220)
        }
    }

    private var emptyExplorerCTA: some View {
        PAEmptyStateView(
            symbolName: "folder.badge.plus",
            title: "Analyze folders first",
            message: "Add folders in Explorer to see where indexed space is used.",
            actionTitle: "Open Explorer"
        ) {
            workspaceModel.selectedSection = .explorer
        }
    }

    private var scanningState: some View {
        PAEmptyStateView(
            symbolName: "clock.arrow.circlepath",
            title: "Scanning",
            message: "Finish analyzing your folders, then return for storage breakdowns."
        )
    }

    private func filteredItems(_ items: [StorageIndexedItem]) -> [StorageIndexedItem] {
        let filtered = StorageViewSorting.filterItems(items, query: workspaceModel.storage.searchQuery)
        return StorageViewSorting.sortedItems(filtered, order: workspaceModel.storage.sortOrder)
    }

    private func filteredFolders(_ folders: [LargestFolderRow]) -> [LargestFolderRow] {
        let q = workspaceModel.storage.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        var rows = folders
        if !q.isEmpty {
            rows = rows.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.absolutePath.localizedCaseInsensitiveContains(q) }
        }
        switch workspaceModel.storage.sortOrder {
        case .sizeDescending: rows.sort { $0.subtreeLogicalSize > $1.subtreeLogicalSize }
        case .sizeAscending: rows.sort { $0.subtreeLogicalSize < $1.subtreeLogicalSize }
        case .nameAscending: rows.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .modifiedDescending: break
        }
        return rows
    }

    private var selectedItems: [StorageIndexedItem] {
        let all = workspaceModel.storageDashboard.largestFiles + workspaceModel.storageDashboard.applicationBundles
        return all.filter { workspaceModel.storage.selectedItemIDs.contains($0.id) }
    }

    private var detailItemBinding: Binding<StorageIndexedItem?> {
        Binding(
            get: {
                guard let id = workspaceModel.storage.detailItemID else { return nil }
                let all = workspaceModel.storageDashboard.largestFiles
                    + workspaceModel.storageDashboard.applicationBundles
                return all.first { $0.id == id }
            },
            set: { workspaceModel.storage.detailItemID = $0?.id }
        )
    }

    private func barFraction(_ value: Int64, max: Int64) -> CGFloat {
        guard max > 0 else { return 0 }
        return CGFloat(min(1, Double(value) / Double(max)))
    }
}

private struct PAStorageRingSummary: View {
    let volume: VolumeCapacityInfo

    var body: some View {
        if let fraction = volume.usedFraction, let used = volume.usedBytes, let total = volume.totalBytes {
            HStack(spacing: PathAtlasDesign.Spacing.md) {
                ProgressView(value: fraction)
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 240)
                Text("\(ByteCountFormatter.string(fromByteCount: used, countStyle: .file)) of \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
