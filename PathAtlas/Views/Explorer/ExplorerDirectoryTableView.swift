import SwiftUI

struct ExplorerDirectoryTableView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let rootID: UUID

    @State private var rows: [IndexedNodeRow] = []
    @State private var loadToken = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(tableTitle)
                    .font(PathAtlasDesign.Typography.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text("\(rows.count) items")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, PathAtlasDesign.Spacing.md)
            .padding(.vertical, PathAtlasDesign.Spacing.sm)

            if rows.isEmpty {
                ContentUnavailableView(
                    "No Items",
                    systemImage: "folder",
                    description: Text("Select a folder in the tree to browse its contents.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(rows, selection: Binding(
                    get: { workspaceModel.explorer.selectedNodeID },
                    set: { id in
                        guard let id, let node = rows.first(where: { $0.id == id }) else { return }
                        workspaceModel.selectIndexedNode(node, pushHistory: false, revealInOutline: true)
                    }
                )) {
                    TableColumn("Name") { row in
                        HStack(spacing: 6) {
                            Image(systemName: icon(for: row.kind))
                                .foregroundStyle(PathAtlasDesign.accent)
                                .frame(width: 14)
                            Text(row.name)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(row.name)
                        }
                    }
                    .width(min: 120, ideal: 220)
                    TableColumn("Size") { row in
                        Text(sizeLabel(for: row))
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    .width(min: 72, ideal: 88, max: 120)
                    TableColumn("Modified") { row in
                        if let date = row.modificationDate {
                            Text(date.formatted(date: .abbreviated, time: .shortened))
                                .font(PathAtlasDesign.Typography.caption)
                                .lineLimit(1)
                        } else {
                            Text("—")
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .width(min: 120, ideal: 140, max: 180)
                    TableColumn("Kind") { row in
                        Text(kindLabel(row.kind))
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .width(min: 64, ideal: 80, max: 100)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
        .background(PathAtlasDesign.Colors.explorerTreeBackground)
        .task(id: loadToken) {
            await reloadRows()
        }
        .onChange(of: workspaceModel.selectedIndexedNode?.id) { _, _ in
            loadToken = UUID()
        }
        .onChange(of: workspaceModel.explorer.sortOrder) { _, _ in
            loadToken = UUID()
        }
    }

    private var tableTitle: String {
        if let node = workspaceModel.selectedIndexedNode {
            return node.kind == .file ? node.name : "Contents of \(node.name)"
        }
        return "Contents"
    }

    private func reloadRows() async {
        let parentID: Int64?
        if let selected = workspaceModel.selectedIndexedNode {
            if selected.kind == .file, let parent = selected.parentID {
                parentID = parent
            } else if selected.kind == .directory || selected.kind == .package {
                parentID = selected.id
            } else {
                parentID = selected.parentID
            }
        } else if let rootNodeID = await workspaceModel.rootIndexNodeID(for: rootID) {
            parentID = rootNodeID
        } else {
            rows = []
            return
        }

        guard let parentID else {
            rows = []
            return
        }
        rows = await workspaceModel.children(for: parentID, rootID: rootID)
    }

    private func sizeLabel(for row: IndexedNodeRow) -> String {
        if row.kind == .file {
            return ByteFormatting.string(for: row.logicalSize)
        }
        return ByteFormatting.string(for: row.subtreeLogicalSize)
    }

    private func icon(for kind: IndexedNodeKind) -> String {
        switch kind {
        case .file: "doc"
        case .directory: "folder"
        case .package: "shippingbox"
        case .symlink: "link"
        }
    }

    private func kindLabel(_ kind: IndexedNodeKind) -> String {
        switch kind {
        case .file: "File"
        case .directory: "Folder"
        case .package: "Package"
        case .symlink: "Link"
        }
    }
}
