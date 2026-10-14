import SwiftUI

struct ExplorerView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var breadcrumbChain: [IndexedNodeRow] = []

    var body: some View {
        if workspaceModel.roots.isEmpty {
            PAEmptyStateView(
                symbolName: "folder",
                title: "No Roots to Explore",
                message: "Add folders or files from Overview to browse their indexed structure here.",
                actionTitle: "Go to Overview"
            ) {
                workspaceModel.selectedSection = .overview
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let rootID = workspaceModel.explorerRootID,
                  let root = workspaceModel.roots.first(where: { $0.id == rootID }) {
            if workspaceModel.indexReadyRootIDs.contains(rootID) {
                explorerContent
            } else if root.scanPhase.isActive {
                scanningState(for: root)
            } else {
                rootUnavailableState(root)
            }
        } else if workspaceModel.explorerRootID != nil {
            explorerContent
        } else {
            PAEmptyStateView(
                symbolName: "folder.badge.questionmark",
                title: "Index Unavailable",
                message: "Select a root with a completed scan to explore its contents."
            )
        }
    }

    private func scanningState(for root: WorkspaceRootState) -> some View {
        VStack(spacing: PathAtlasDesign.Spacing.md) {
            ProgressView()
            Text("Building file index…")
                .foregroundStyle(.secondary)
            Text(root.record.displayName)
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
            if case .scanning(let visited, _) = root.scanPhase {
                Text("Visited \(visited) items")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.tertiary)
            }
            Button("Cancel Scan") {
                workspaceModel.cancelScan(for: root.id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func rootUnavailableState(_ root: WorkspaceRootState) -> some View {
        VStack(spacing: PathAtlasDesign.Spacing.md) {
            ContentUnavailableView {
                Label("Cannot Explore This Root", systemImage: "exclamationmark.triangle")
            } description: {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                    Text(root.record.displayName)
                        .font(PathAtlasDesign.Typography.headline)
                    Text(root.lastErrorMessage ?? root.availability.displayName)
                    if root.availability != .available {
                        Text("Availability: \(root.availability.displayName)")
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: 420)
            } actions: {
                Button("Reconnect…") {
                    workspaceModel.reconnectRootViaOpenPanel(id: root.id)
                }
                Button("Remove Root", role: .destructive) {
                    workspaceModel.removeRoot(id: root.id)
                }
                if let other = workspaceModel.roots.first(where: {
                    $0.id != root.id && workspaceModel.indexReadyRootIDs.contains($0.id)
                }) {
                    Button("Switch to \(other.record.displayName)") {
                        workspaceModel.selectRoot(other.id)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var explorerContent: some View {
        @Bindable var workspaceModel = workspaceModel
        let activeRootID = workspaceModel.explorerRootID!

        VStack(spacing: 0) {
            explorerToolbar(activeRootID: activeRootID)

            if !breadcrumbChain.isEmpty {
                ExplorerBreadcrumbsView(chain: breadcrumbChain) { node in
                    Task { await workspaceModel.navigateToNode(id: node.id, rootID: node.rootID) }
                }
                .padding(.horizontal, PathAtlasDesign.Spacing.md)
                .padding(.vertical, PathAtlasDesign.Spacing.xs)
                .background(PathAtlasDesign.Colors.toolbarFill)
            }
            Divider()

            if workspaceModel.explorer.isSearching {
                searchResultsList
            } else if let filter = workspaceModel.explorer.extensionFilter {
                ExtensionFilteredExplorerView(extensionKey: filter)
            } else {
                ExplorerBrowserView(rootID: activeRootID)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
        .background(PAContentBackground())
        .onChange(of: workspaceModel.selectedIndexedNode?.id) { _, _ in
            refreshBreadcrumbs()
        }
        .onAppear {
            refreshBreadcrumbs()
        }
    }

    @ViewBuilder
    private func explorerToolbar(activeRootID: UUID) -> some View {
        @Bindable var workspaceModel = workspaceModel

        HStack(spacing: PathAtlasDesign.Spacing.sm) {
            Button {
                Task { await workspaceModel.explorerGoBack() }
            } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(!workspaceModel.explorer.canGoBack)
            .help("Back")

            Button {
                Task { await workspaceModel.explorerGoForward() }
            } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(!workspaceModel.explorer.canGoForward)
            .help("Forward")

            Picker("Root", selection: Binding(
                get: { workspaceModel.explorer.focusedRootID ?? activeRootID },
                set: {
                    workspaceModel.explorer.focusedRootID = $0
                    workspaceModel.selectedRootID = $0
                }
            )) {
                ForEach(workspaceModel.roots) { root in
                    Text(root.record.displayName).tag(Optional(root.id))
                }
            }
            .frame(width: 180)

            TextField("Search", text: Binding(
                get: { workspaceModel.explorer.searchQuery },
                set: { workspaceModel.updateExplorerSearch($0) }
            ))
            .textFieldStyle(.roundedBorder)
            .frame(minWidth: 180, maxWidth: 280)

            Picker("Sort", selection: Binding(
                get: { workspaceModel.explorer.sortOrder },
                set: { workspaceModel.setExplorerSort($0) }
            )) {
                ForEach(ExplorerSortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }
            .frame(width: 170)

            Spacer()

            if workspaceModel.explorer.extensionFilter != nil {
                Button("Clear Filter") {
                    workspaceModel.explorer.extensionFilter = nil
                }
            }
        }
        .padding(PathAtlasDesign.Spacing.md)
        .background(PathAtlasDesign.Colors.toolbarFill)
    }

    @ViewBuilder
    private var searchResultsList: some View {
        List(workspaceModel.explorer.searchResults) { node in
            ExplorerNodeRow(node: node)
                .contentShape(Rectangle())
                .onTapGesture {
                    Task { await workspaceModel.navigateToNode(id: node.id, rootID: node.rootID) }
                }
                .onTapGesture(count: 2) {
                    if node.kind == .file {
                        QuickLookService.preview(path: node.absolutePath)
                    }
                }
        }
    }

    private func refreshBreadcrumbs() {
        guard let node = workspaceModel.selectedIndexedNode else {
            breadcrumbChain = []
            return
        }
        Task {
            breadcrumbChain = await workspaceModel.breadcrumbChain(for: node.id, rootID: node.rootID)
        }
    }
}

private struct ExtensionFilteredExplorerView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let extensionKey: String
    @State private var files: [IndexedNodeRow] = []

    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            Text(filterTitle)
                .font(PathAtlasDesign.Typography.headline)
                .padding(.horizontal, PathAtlasDesign.Spacing.md)
                .padding(.top, PathAtlasDesign.Spacing.sm)

            List(files) { node in
                ExplorerNodeRow(node: node)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        workspaceModel.selectIndexedNode(node, pushHistory: true, revealInOutline: true)
                    }
                    .onTapGesture(count: 2) {
                        Task { await workspaceModel.navigateToNode(id: node.id, rootID: node.rootID) }
                    }
            }
        }
        .overlay {
            if files.isEmpty {
                ProgressView("Loading .\(extensionKey) files…")
            }
        }
        .task(id: taskKey) {
            switch workspaceModel.explorer.extensionFilterScope {
            case .workspace:
                files = await workspaceModel.filesForExtensionWorkspaceWide(extensionKey)
            case .root(let rootID):
                files = await workspaceModel.filesForExtension(extensionKey, rootID: rootID)
            }
        }
    }

    private var taskKey: String {
        switch workspaceModel.explorer.extensionFilterScope {
        case .workspace: "ws-\(extensionKey)"
        case .root(let id): "root-\(id.uuidString)-\(extensionKey)"
        }
    }

    private var filterTitle: String {
        switch workspaceModel.explorer.extensionFilterScope {
        case .workspace:
            "Matching files across workspace (.\(extensionKey))"
        case .root:
            "Matching files (.\(extensionKey))"
        }
    }
}

struct ExplorerNodeRow: View {
    let node: IndexedNodeRow

    var body: some View {
        HStack {
            Image(systemName: iconName)
                .foregroundStyle(PathAtlasDesign.accent)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(node.name)
                Text(node.absolutePath)
                    .font(PathAtlasDesign.Typography.mono)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if node.kind == .file {
                Text(ByteFormatting.string(for: node.logicalSize))
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Text(ByteFormatting.string(for: node.subtreeLogicalSize))
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 2)
    }

    private var iconName: String {
        switch node.kind {
        case .file: "doc"
        case .directory: "folder"
        case .package: "shippingbox"
        case .symlink: "link"
        }
    }
}
