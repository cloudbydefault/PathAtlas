import SwiftUI

struct FileTypesView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var rows: [ExtensionAggregateRow] = []
    @State private var scopeRootID: UUID?

    var body: some View {
        if workspaceModel.roots.isEmpty {
            PAEmptyStateView(
                symbolName: "doc.badge.gearshape",
                title: "No Indexed Files",
                message: "Add and scan workspace roots to analyze file type distribution."
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
                HStack {
                    Label("File Types", systemImage: "doc.badge.gearshape")
                        .font(PathAtlasDesign.Typography.headline)
                    Spacer()
                    Picker("Scope", selection: $scopeRootID) {
                        Text("Workspace (deduplicated)").tag(Optional<UUID>.none)
                        ForEach(workspaceModel.roots.filter { workspaceModel.indexReadyRootIDs.contains($0.id) }) { root in
                            Text(root.record.displayName).tag(Optional(root.id))
                        }
                    }
                    .frame(width: 240)
                }
                .padding(.horizontal, PathAtlasDesign.Spacing.md)
                .padding(.vertical, PathAtlasDesign.Spacing.sm)
                .background(PathAtlasDesign.Colors.toolbarFill)

                Divider()

                if rows.isEmpty {
                    ProgressView("Loading extension statistics…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Table(rows) {
                        TableColumn("Extension") { row in
                            Text(row.extensionKey)
                                .font(PathAtlasDesign.Typography.mono)
                                .lineLimit(1)
                        }
                        TableColumn("Files") { row in Text("\(row.fileCount)").monospacedDigit() }
                        TableColumn("Logical") { row in
                            Text(ByteFormatting.string(for: row.logicalBytes)).monospacedDigit()
                        }
                        TableColumn("Allocated") { row in
                            Text(ByteFormatting.string(for: row.allocatedBytes)).monospacedDigit()
                        }
                    }
                    .contextMenu(forSelectionType: ExtensionAggregateRow.ID.self) { selection in
                        if let ext = selection.first {
                            Button("Show in Explorer") {
                                let scope: ExtensionFilterScope = scopeRootID.map { .root($0) } ?? .workspace
                                workspaceModel.openExtensionInExplorer(extension: ext, scope: scope)
                            }
                        }
                    }
                }
            }
            .background(PAContentBackground())
            .task(id: scopeRootID) {
                await reloadRows()
            }
            .task(id: workspaceModel.workspaceStats.totalFiles) {
                await reloadRows()
            }
        }
    }

    private func reloadRows() async {
        if scopeRootID == nil {
            rows = workspaceModel.workspaceStats.extensionDistribution
        } else if let scopeRootID {
            rows = await workspaceModel.extensionAggregates(for: scopeRootID)
        }
    }
}
