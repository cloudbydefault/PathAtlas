import SwiftUI

struct RootListView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var body: some View {
        @Bindable var workspaceModel = workspaceModel

        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            HStack {
                Text("Workspace Roots")
                    .font(PathAtlasDesign.Typography.headline)
                Spacer()
                Text("\(workspaceModel.roots.count) root\(workspaceModel.roots.count == 1 ? "" : "s")")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }

            Table(workspaceModel.roots, selection: $workspaceModel.selectedRootID) {
                TableColumn("Name") { root in
                    HStack(spacing: PathAtlasDesign.Spacing.xs) {
                        Image(systemName: root.record.isFileRoot ? "doc" : "folder.fill")
                            .foregroundStyle(PathAtlasDesign.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(root.record.displayName)
                            if let path = root.resolvedPath {
                                Text(path)
                                    .font(PathAtlasDesign.Typography.mono)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                    }
                }
                .width(min: 180, ideal: 280)

                TableColumn("Availability") { root in
                    availabilityBadge(for: root)
                }
                .width(ideal: 110)

                TableColumn("Scan") { root in
                    scanStatus(for: root)
                }
                .width(ideal: 140)

                TableColumn("Items") { root in
                    if root.scanPhase == .completed {
                        Text("\(root.inventory.totalEntries)")
                            .monospacedDigit()
                    } else {
                        Text("—")
                            .foregroundStyle(.tertiary)
                    }
                }
                .width(ideal: 64)
            }
            .contextMenu(forSelectionType: UUID.self) { selection in
                if let id = selection.first {
                    Button("Rescan") { workspaceModel.rescanRoot(id) }
                    Button("Remove", role: .destructive) { workspaceModel.removeRoot(id: id) }
                }
            }
            .accessibilityLabel("Workspace roots")
        }
    }

    @ViewBuilder
    private func availabilityBadge(for root: WorkspaceRootState) -> some View {
        switch root.availability {
        case .available:
            PAStatusBadge(text: root.availability.displayName, style: .success)
        case .unknown:
            PAStatusBadge(text: root.availability.displayName, style: .neutral)
        case .missing, .accessDenied, .notDirectory:
            PAStatusBadge(text: root.availability.displayName, style: .error)
        }
    }

    @ViewBuilder
    private func scanStatus(for root: WorkspaceRootState) -> some View {
        switch root.scanPhase {
        case .idle:
            PAStatusBadge(text: root.scanPhase.displayName, style: .neutral)
        case .queued:
            PAStatusBadge(text: root.scanPhase.displayName, style: .progress)
        case .scanning(let visited, _):
            PALoadingRow(title: "\(visited)", progress: nil)
        case .completed:
            PAStatusBadge(text: root.scanPhase.displayName, style: .success)
        case .failed:
            PAStatusBadge(text: "Failed", style: .error)
        case .cancelled:
            PAStatusBadge(text: root.scanPhase.displayName, style: .warning)
        }
    }
}
