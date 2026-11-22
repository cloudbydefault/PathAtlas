import SwiftUI

struct ExplorerFolderSummaryView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let summary: ExplorerFolderSummary
    @State private var expanded = false

    var body: some View {
        PACard(prominent: true) {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
                header
                if expanded {
                    metricsRow
                    if !summary.topExtensions.isEmpty {
                        extensionChips
                    }
                    if !summary.largestFolders.isEmpty || !summary.largestFiles.isEmpty {
                        highlightRow
                    }
                    if !summary.warnings.isEmpty {
                        warningsRow
                    }
                }
            }
        }
        .padding(.horizontal, PathAtlasDesign.Spacing.md)
        .padding(.top, PathAtlasDesign.Spacing.sm)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.displayName)
                    .font(PathAtlasDesign.Typography.title)
                HStack(spacing: PathAtlasDesign.Spacing.sm) {
                    PAStatusBadge(
                        text: summary.scanPhaseLabel,
                        style: summary.isScanComplete ? .success : .warning
                    )
                    if let scanned = summary.scannedAt {
                        Text("Last scan \(scanned.formatted(date: .abbreviated, time: .shortened))")
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(.plain)
            .help(expanded ? "Collapse summary" : "Expand summary")
        }
    }

    private var metricsRow: some View {
        HStack(spacing: PathAtlasDesign.Spacing.lg) {
            metric(title: "Files", value: "\(summary.fileCount)")
            metric(title: "Folders", value: "\(summary.directoryCount)")
            metric(title: "Logical size", value: ByteFormatting.string(for: summary.logicalBytes))
            if summary.allocatedBytes > 0 {
                metric(title: "On disk", value: ByteFormatting.string(for: summary.allocatedBytes))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func metric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(PathAtlasDesign.Typography.headline)
        }
    }

    private var extensionChips: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            Text("Common file types")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PathAtlasDesign.Spacing.xs) {
                    ForEach(summary.topExtensions.prefix(8), id: \.extensionKey) { ext in
                        Button {
                            workspaceModel.showExplorerExtensionFilter(ext.extensionKey, rootID: summary.rootID)
                        } label: {
                            Text(chipLabel(for: ext))
                                .font(PathAtlasDesign.Typography.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Color.secondary.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                        .help("Show all .\(ext.extensionKey) files")
                    }
                }
            }
        }
    }

    private var highlightRow: some View {
        HStack(alignment: .top, spacing: PathAtlasDesign.Spacing.lg) {
            if !summary.largestFiles.isEmpty {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                    Button("Largest files") {
                        workspaceModel.showExplorerLargestFiles(rootID: summary.rootID)
                    }
                    .font(PathAtlasDesign.Typography.caption)
                    ForEach(summary.largestFiles.prefix(3)) { file in
                        Button {
                            Task { await workspaceModel.navigateToNode(id: file.id, rootID: file.rootID) }
                        } label: {
                            HStack {
                                Text(file.relativePath)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer(minLength: 8)
                                Text(ByteFormatting.string(for: file.logicalSize))
                                    .foregroundStyle(.secondary)
                            }
                            .font(PathAtlasDesign.Typography.caption)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !summary.largestFolders.isEmpty {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                    Text("Largest subfolders")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                    ForEach(summary.largestFolders.prefix(3)) { folder in
                        Button {
                            Task { await workspaceModel.navigateToIndexedFolder(folder) }
                        } label: {
                            HStack {
                                Text(folder.name)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Text(ByteFormatting.string(for: folder.subtreeLogicalSize))
                                    .foregroundStyle(.secondary)
                            }
                            .font(PathAtlasDesign.Typography.caption)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var warningsRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(summary.warnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func chipLabel(for ext: ExtensionAggregateRow) -> String {
        let name = ext.extensionKey == "(none)" ? "no ext" : ".\(ext.extensionKey)"
        return "\(name) · \(ext.fileCount)"
    }
}