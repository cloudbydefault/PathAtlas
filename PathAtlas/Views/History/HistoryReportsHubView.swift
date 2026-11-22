import SwiftUI

struct HistoryReportsHubView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var body: some View {
        @Bindable var workspaceModel = workspaceModel

        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            Picker("History section", selection: $workspaceModel.history.primaryTab) {
                ForEach(HistoryPrimaryTab.allCases) { tab in
                    Label(tab.title, systemImage: tab.symbolName).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(PathAtlasDesign.Spacing.md)

            Group {
                switch workspaceModel.history.primaryTab {
                case .backups:
                    HistoryBackupsPanel()
                case .changes:
                    HistoryChangesPanel()
                case .reports:
                    HistoryReportsPanel()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(PAContentBackground())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("History & Reports")
                .font(PathAtlasDesign.Typography.title)
            Text("Archive versions, structural changes and exports — all on your Mac.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
        }
        .padding(PathAtlasDesign.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PathAtlasDesign.Colors.toolbarFill)
    }
}

struct HistoryChangesPanel: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var body: some View {
        @Bindable var workspaceModel = workspaceModel
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            PACard {
                Label {
                    Text("Compare and Timeline use indexed metadata only. To recover deleted file contents, restore from an Archive backup version.")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                }
            }
            .padding(.horizontal, PathAtlasDesign.Spacing.md)
            .padding(.top, PathAtlasDesign.Spacing.sm)

            Picker("Changes tool", selection: $workspaceModel.history.changesTab) {
                ForEach(HistoryChangesTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, PathAtlasDesign.Spacing.md)

            switch workspaceModel.history.changesTab {
            case .compare:
                CompareView()
            case .timeline:
                TimelineView()
            }
        }
    }
}