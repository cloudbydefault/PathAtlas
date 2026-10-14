import SwiftUI

struct SidebarView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Binding var selectedSection: AppSection
    @Binding var selectedRootID: UUID?

    var body: some View {
        @Bindable var workspaceModel = workspaceModel

        List(selection: $selectedSection) {
            Section {
                PASidebarHeader()
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }

            Section {
                ForEach(AppSection.allCases) { section in
                    NavigationLink(value: section) {
                        sidebarRow(for: section)
                    }
                    .disabled(!section.isAvailable)
                }
            } header: {
                Text("Navigate")
                    .font(PathAtlasDesign.Typography.sectionLabel)
                    .foregroundStyle(.secondary)
            }

            Section {
                if workspaceModel.roots.isEmpty {
                    Text("No roots yet")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(workspaceModel.roots) { root in
                        Button {
                            selectedRootID = root.id
                            workspaceModel.selectRoot(root.id)
                        } label: {
                            rootRow(root)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(
                            selectedRootID == root.id
                                ? PathAtlasDesign.Colors.selectionTint
                                : Color.clear
                        )
                    }
                }
            } header: {
                Text("Workspace")
                    .font(PathAtlasDesign.Typography.sectionLabel)
                    .foregroundStyle(.secondary)
            }

            Section {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Indexed files")
                        Text("\(workspaceModel.workspaceStats.totalFiles)")
                            .font(PathAtlasDesign.Typography.mono)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "doc.text.magnifyingglass")
                }
                .font(PathAtlasDesign.Typography.caption)

                Label("Settings", systemImage: "gearshape")
                    .foregroundStyle(.tertiary)
                    .font(PathAtlasDesign.Typography.caption)
            } header: {
                Text("Summary")
                    .font(PathAtlasDesign.Typography.sectionLabel)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(PASidebarBackground())
    }

    @ViewBuilder
    private func sidebarRow(for section: AppSection) -> some View {
        Label {
            HStack {
                Text(section.title)
                if !section.isAvailable {
                    Spacer(minLength: 4)
                    Text("Soon")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        } icon: {
            Image(systemName: section.symbolName)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(selectedSection == section ? PathAtlasDesign.accent : .primary)
        }
    }

    @ViewBuilder
    private func rootRow(_ root: WorkspaceRootState) -> some View {
        HStack(spacing: PathAtlasDesign.Spacing.xs) {
            Image(systemName: root.record.isFileRoot ? "doc.fill" : "folder.fill")
                .foregroundStyle(PathAtlasDesign.accent)
                .font(.caption)
            VStack(alignment: .leading, spacing: 2) {
                Text(root.record.displayName)
                    .font(PathAtlasDesign.Typography.body)
                    .lineLimit(1)
                if root.scanPhase == .completed {
                    Text("\(root.inventory.fileCount) files")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                } else if root.scanPhase.isActive {
                    Text(root.scanPhase.displayName)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 2)
    }
}
