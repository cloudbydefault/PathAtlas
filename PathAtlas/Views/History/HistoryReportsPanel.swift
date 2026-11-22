import SwiftUI

struct HistoryReportsPanel: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var category: ReportCategory = .folderOverview
    @State private var format: ReportFormat = .html
    @State private var sections: Set<ReportSection> = ReportSection.defaults(for: .folderOverview)
    @State private var privacy = ReportPrivacyOptions()
    @State private var showExporter = false

    private let reportCards: [(ReportCategory, String, String)] = [
        (.folderOverview, "Folder Overview", "Summarize indexed counts, types and largest items."),
        (.detailedInventory, "Detailed Inventory", "Every indexed path — CSV/JSON export all rows."),
        (.intelligence, "Intelligence", "Structural analysis and optional Deep Scan excerpts."),
        (.comparison, "Comparison", "Differences between two indexed folder snapshots."),
        (.timeline, "Timeline", "Structure changes from historical index snapshots only.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                Text("Export reports from indexed data on this Mac.")
                    .font(PathAtlasDesign.Typography.body)
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: PathAtlasDesign.Spacing.md)], spacing: PathAtlasDesign.Spacing.md) {
                    ForEach(reportCards, id: \.0) { card in
                        PAQuickActionCard(
                            title: card.0.displayName,
                            subtitle: card.2,
                            symbol: symbol(for: card.0)
                        ) {
                            category = card.0
                            sections = ReportSection.defaults(for: card.0)
                            if let first = card.0.supportedFormats.first { format = first }
                            showExporter = true
                        }
                    }
                }

                if workspaceModel.selectedRootID == nil {
                    PAEmptyStateView(
                        symbolName: "folder",
                        title: "Select a workspace folder",
                        message: "Reports use indexed workspace roots from Explorer.",
                        actionTitle: "Open Explorer"
                    ) {
                        workspaceModel.selectedSection = .explorer
                    }
                }
            }
            .padding(PathAtlasDesign.Spacing.lg)
        }
        .sheet(isPresented: $showExporter) {
            NavigationStack {
                ReportsView(initialCategory: category, initialFormat: format)
                    .navigationTitle(category.displayName)
            }
            .frame(minWidth: 640, minHeight: 520)
        }
        .onChange(of: workspaceModel.history.preselectedReportCategory) { _, newValue in
            if let newValue {
                category = newValue
                sections = ReportSection.defaults(for: newValue)
                showExporter = true
                workspaceModel.history.preselectedReportCategory = nil
            }
        }
        .onAppear {
            if let pre = workspaceModel.history.preselectedReportCategory {
                category = pre
                showExporter = true
                workspaceModel.history.preselectedReportCategory = nil
            }
        }
    }

    private func symbol(for category: ReportCategory) -> String {
        switch category {
        case .folderOverview: "folder.fill"
        case .detailedInventory: "list.bullet.rectangle"
        case .intelligence: "sparkles"
        case .comparison: "arrow.left.arrow.right"
        case .timeline: "clock.arrow.circlepath"
        }
    }
}