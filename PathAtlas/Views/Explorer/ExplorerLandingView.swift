import SwiftUI

/// Large drop target when the workspace has no folders yet, or as a compact add-more strip.
struct ExplorerLandingView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    var compact: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: PathAtlasDesign.Spacing.xl) {
                DropTargetCard(compact: compact)
                    .frame(maxWidth: compact ? .infinity : 560)
                    .padding(.top, compact ? PathAtlasDesign.Spacing.md : PathAtlasDesign.Spacing.lg)

                if !compact {
                    MyFoldersSection()
                        .frame(maxWidth: 900)
                    if !readyRoots.isEmpty {
                        savedAndRecentSection
                    }
                }
            }
            .padding(compact ? PathAtlasDesign.Spacing.md : PathAtlasDesign.Spacing.xxl)
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var readyRoots: [WorkspaceRootState] {
        workspaceModel.roots.filter { workspaceModel.indexReadyRootIDs.contains($0.id) }
    }

    private var savedAndRecentSection: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            Text("Indexed folders in this workspace")
                .font(PathAtlasDesign.Typography.headline)
            ForEach(recentReadyRoots) { root in
                Button {
                    workspaceModel.selectRoot(root.id)
                    workspaceModel.selectedSection = .explorer
                } label: {
                    HStack {
                        Image(systemName: "folder.fill")
                            .foregroundStyle(PathAtlasDesign.accent)
                        VStack(alignment: .leading) {
                            Text(root.record.displayName)
                            if let scanned = root.inventory.scannedAt {
                                Text("Scanned \(scanned.formatted(date: .abbreviated, time: .shortened))")
                                    .font(PathAtlasDesign.Typography.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(.tertiary)
                    }
                    .padding(PathAtlasDesign.Spacing.md)
                    .background(RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.md).fill(.background.secondary))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: 480)
    }

    private var recentReadyRoots: [WorkspaceRootState] {
        readyRoots.sorted { ($0.inventory.scannedAt ?? .distantPast) > ($1.inventory.scannedAt ?? .distantPast) }
    }
}