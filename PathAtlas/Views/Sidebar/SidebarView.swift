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
                ForEach(AppSection.primaryNavigation) { section in
                    NavigationLink(value: section) {
                        sidebarRow(for: section)
                    }
                    .disabled(!section.isAvailable)
                }
            } header: {
                Text("Navigate")
                    .font(PathAtlasDesign.Typography.sectionLabel)
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
            }

            Section(isExpanded: indexedFoldersExpanded) {
                if workspaceModel.roots.isEmpty {
                    Text("Add folders from Home or Explorer")
                        .font(PathAtlasDesign.Typography.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(workspaceModel.roots) { root in
                        Button {
                            selectedRootID = root.id
                            workspaceModel.openRootInExplorer(root.id)
                        } label: {
                            rootRow(root)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(
                            selectedRootID == root.id
                                ? PathAtlasDesign.Colors.sidebarSelection
                                : Color.clear
                        )
                        .accessibilityLabel("\(root.record.displayName), indexed folder")
                    }
                }
            } header: {
                indexedFoldersHeader
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(PASidebarBackground())
    }

    private var indexedFoldersExpanded: Binding<Bool> {
        Binding(
            get: { workspaceModel.sidebarIndexedFoldersExpanded },
            set: { workspaceModel.setSidebarIndexedFoldersExpanded($0) }
        )
    }

    private var indexedFoldersHeader: some View {
        HStack(spacing: PathAtlasDesign.Spacing.xs) {
            Text("Indexed folders")
                .font(PathAtlasDesign.Typography.sectionLabel)
                .textCase(.uppercase)
            Text("(\(workspaceModel.roots.count))")
                .font(PathAtlasDesign.Typography.sectionLabel)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Indexed folders, \(workspaceModel.roots.count) folders")
    }

    @ViewBuilder
    private func sidebarRow(for section: AppSection) -> some View {
        Label {
            Text(section.title)
                .font(PathAtlasDesign.Typography.sidebarNav)
                .lineLimit(1)
        } icon: {
            Image(systemName: section.symbolName)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(selectedSection == section ? PathAtlasDesign.accent : PathAtlasDesign.Colors.sidebarPrimaryText)
                .frame(width: 20)
        }
        .padding(.vertical, 4)
        .accessibilityLabel("\(section.title), \(section.subtitle)")
    }

    @ViewBuilder
    private func rootRow(_ root: WorkspaceRootState) -> some View {
        HStack(spacing: PathAtlasDesign.Spacing.sm) {
            Image(systemName: root.record.isFileRoot ? "doc.fill" : "folder.fill")
                .foregroundStyle(PathAtlasDesign.accent)
                .font(.system(size: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text(root.record.displayName)
                    .font(PathAtlasDesign.Typography.callout)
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
        .padding(.vertical, 3)
    }
}