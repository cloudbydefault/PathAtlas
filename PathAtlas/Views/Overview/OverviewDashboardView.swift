import SwiftUI

struct OverviewDashboardView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var body: some View {
        let stats = workspaceModel.workspaceStats

        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
            summaryCards(stats)
            HStack(alignment: .top, spacing: PathAtlasDesign.Spacing.lg) {
                rootBreakdownCard(stats)
                extensionDistributionCard(stats)
            }
            largestFoldersCard(stats)
        }
    }

    @ViewBuilder
    private func summaryCards(_ stats: WorkspaceAggregateStats) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: PathAtlasDesign.Spacing.md)], spacing: PathAtlasDesign.Spacing.md) {
            PAMetricCard(title: "Files (deduplicated)", value: "\(stats.totalFiles)", symbol: "doc")
            PAMetricCard(title: "Indexed folders", value: "\(stats.totalDirectories)", symbol: "folder")
            PAMetricCard(title: "Logical size", value: ByteFormatting.string(for: stats.totalLogicalBytes), symbol: "scalemass")
            PAMetricCard(title: "Allocated size", value: ByteFormatting.string(for: stats.totalAllocatedBytes), symbol: "internaldrive")
        }

        if stats.excludedOverlapPaths > 0 {
            Label(
                "\(stats.excludedOverlapPaths) paths excluded from workspace totals due to overlapping roots.",
                systemImage: "info.circle"
            )
            .font(PathAtlasDesign.Typography.caption)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func rootBreakdownCard(_ stats: WorkspaceAggregateStats) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Roots")
                    .font(PathAtlasDesign.Typography.headline)
                if stats.rootBreakdowns.isEmpty {
                    Text("Scan roots to populate breakdowns.")
                        .foregroundStyle(.secondary)
                } else {
                    Table(stats.rootBreakdowns) {
                        TableColumn("Name") { row in
                            VStack(alignment: .leading) {
                                Text(row.displayName)
                                Text(row.path)
                                    .font(PathAtlasDesign.Typography.mono)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                        TableColumn("Files") { row in Text("\(row.fileCount)").monospacedDigit() }
                        TableColumn("Size") { row in
                            Text(ByteFormatting.string(for: row.logicalBytes))
                                .monospacedDigit()
                        }
                        TableColumn("Overlap") { row in
                            if let note = row.overlapNote {
                                Text(note).font(PathAtlasDesign.Typography.caption).foregroundStyle(.orange)
                            } else {
                                Text("—").foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .frame(minHeight: 160)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func extensionDistributionCard(_ stats: WorkspaceAggregateStats) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                HStack {
                    Text("File Types")
                        .font(PathAtlasDesign.Typography.headline)
                    Spacer()
                    Button("View All") {
                        workspaceModel.selectedSection = .fileTypes
                    }
                }

                if stats.extensionDistribution.isEmpty {
                    Text("No indexed files yet.")
                        .foregroundStyle(.secondary)
                } else {
                    let maxBytes = stats.extensionDistribution.first?.logicalBytes ?? 1
                    ForEach(stats.extensionDistribution.prefix(8)) { row in
                        HStack(spacing: PathAtlasDesign.Spacing.sm) {
                            Text(row.extensionKey)
                                .frame(width: 56, alignment: .leading)
                                .font(PathAtlasDesign.Typography.mono)
                            extensionBar(fraction: barFraction(row.logicalBytes, max: maxBytes))
                            Text("\(row.fileCount)")
                                .font(PathAtlasDesign.Typography.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func largestFoldersCard(_ stats: WorkspaceAggregateStats) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Largest Folders")
                    .font(PathAtlasDesign.Typography.headline)
                if stats.largestFolders.isEmpty {
                    Text("Folder sizes appear after indexing completes.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(stats.largestFolders) { folder in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(folder.name)
                                Text(folder.absolutePath)
                                    .font(PathAtlasDesign.Typography.mono)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(ByteFormatting.string(for: folder.subtreeLogicalSize))
                                    .monospacedDigit()
                                Text("\(folder.subtreeFileCount) files")
                                    .font(PathAtlasDesign.Typography.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Task { await workspaceModel.navigateToIndexedFolder(folder) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func extensionBar(fraction: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.primary.opacity(0.08))
            RoundedRectangle(cornerRadius: 3)
                .fill(PathAtlasDesign.accent.opacity(0.65))
                .frame(width: max(4, 160 * fraction))
        }
        .frame(width: 160, height: 10)
    }

    private func barFraction(_ value: Int64, max: Int64) -> CGFloat {
        guard max > 0 else { return 0 }
        return CGFloat(Double(value) / Double(max))
    }
}
