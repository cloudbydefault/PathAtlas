import SwiftUI

struct RootInspectorView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var body: some View {
        Group {
            if let root = workspaceModel.selectedRoot {
                ScrollView {
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
                        inspectorHeader(root)
                        metadataSection(root)
                        inventorySection(root)
                        if let overlap = root.overlapWarning {
                            overlapSection(overlap)
                        }
                        if let error = root.lastErrorMessage {
                            errorSection(error)
                        }
                        actionsSection(root)
                    }
                    .padding(PathAtlasDesign.Spacing.md)
                }
            } else {
                PAEmptyStateView(
                    symbolName: "sidebar.trailing",
                    title: "No Root Selected",
                    message: "Select a workspace root to inspect metadata and scan status."
                )
            }
        }
    }

    @ViewBuilder
    private func inspectorHeader(_ root: WorkspaceRootState) -> some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            Label(root.record.displayName, systemImage: root.record.isFileRoot ? "doc" : "folder.fill")
                .font(PathAtlasDesign.Typography.title)
            if let path = root.resolvedPath {
                Text(path)
                    .font(PathAtlasDesign.Typography.mono)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }

    @ViewBuilder
    private func metadataSection(_ root: WorkspaceRootState) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Status")
                    .font(PathAtlasDesign.Typography.headline)
                LabeledContent("Availability", value: root.availability.displayName)
                LabeledContent("Scan", value: root.scanPhase.displayName)
                LabeledContent("Added") {
                    Text(root.record.addedAt.formatted(date: .abbreviated, time: .shortened))
                }
            }
        }
    }

    @ViewBuilder
    private func inventorySection(_ root: WorkspaceRootState) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Inventory")
                    .font(PathAtlasDesign.Typography.headline)
                if root.scanPhase == .completed {
                    LabeledContent("Files", value: "\(root.inventory.fileCount)")
                    LabeledContent("Folders", value: "\(root.inventory.directoryCount)")
                    LabeledContent("Symlinks", value: "\(root.inventory.symlinkCount)")
                    LabeledContent("Unreadable", value: "\(root.inventory.unreadableEntryCount)")
                    LabeledContent("Logical size") {
                        Text(ByteFormatting.string(for: root.inventory.logicalByteTotal))
                    }
                    LabeledContent("Allocated size") {
                        Text(ByteFormatting.string(for: root.inventory.allocatedByteTotal))
                    }
                    if let scannedAt = root.inventory.scannedAt {
                        LabeledContent("Scanned") {
                            Text(scannedAt.formatted(date: .abbreviated, time: .standard))
                        }
                    }
                } else if case .scanning(let visited, _) = root.scanPhase {
                    PALoadingRow(title: "Visited \(visited) items", progress: nil)
                } else {
                    Text("Run a scan to collect inventory metadata.")
                        .foregroundStyle(.secondary)
                        .font(PathAtlasDesign.Typography.body)
                }
            }
        }
    }

    @ViewBuilder
    private func overlapSection(_ message: String) -> some View {
        PACard {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(PathAtlasDesign.Typography.body)
        }
    }

    @ViewBuilder
    private func errorSection(_ message: String) -> some View {
        PACard {
            Label(message, systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
                .font(PathAtlasDesign.Typography.body)
        }
    }

    @ViewBuilder
    private func actionsSection(_ root: WorkspaceRootState) -> some View {
        HStack {
            Button("Rescan") {
                workspaceModel.rescanRoot(root.id)
            }
            .disabled(root.availability != .available)

            Button("Cancel Scan") {
                workspaceModel.cancelScanForSelectedRoot()
            }
            .disabled(!root.scanPhase.isActive)

            Spacer()

            Button("Remove Root", role: .destructive) {
                workspaceModel.removeRoot(id: root.id)
            }
        }
    }
}
