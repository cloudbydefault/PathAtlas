import SwiftUI

struct OverviewView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                if workspaceModel.roots.isEmpty {
                    DropTargetCard()
                        .frame(maxWidth: .infinity)
                } else {
                    DropTargetCard(compact: true)
                    if workspaceModel.roots.contains(where: { $0.scanPhase == .completed }) {
                        OverviewDashboardView()
                    }
                    RootListView()
                }
            }
            .padding(PathAtlasDesign.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(PAContentBackground())
    }
}
