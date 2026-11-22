import SwiftUI

private enum InspectorPane: String, CaseIterable, Identifiable {
    case details = "Details"
    case distribution = "Distribution"

    var id: String { rawValue }
}

struct ItemInspectorView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var pane: InspectorPane = .details

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Inspector")
                .font(PathAtlasDesign.Typography.headline)
                .padding(.horizontal, PathAtlasDesign.Spacing.md)
                .padding(.top, PathAtlasDesign.Spacing.md)
                .padding(.bottom, PathAtlasDesign.Spacing.xs)
                .accessibilityAddTraits(.isHeader)

            Divider()

            Group {
                if !workspaceModel.inspectorContentAllowed {
                    PAEmptyStateView(
                        symbolName: "sidebar.trailing",
                        title: "No Inspector Here",
                        message: "Open Explorer and select a file or folder to see details."
                    )
                    .padding(PathAtlasDesign.Spacing.md)
                } else if let node = workspaceModel.selectedIndexedNode {
                    ScrollView {
                        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
                            inspectorHeader(node)
                            if node.kind != .file {
                                Picker("Inspector section", selection: $pane) {
                                    ForEach(InspectorPane.allCases) { p in
                                        Text(p.rawValue).tag(p)
                                    }
                                }
                                .pickerStyle(.segmented)
                            }
                            if node.kind != .file {
                                FolderIntelligenceInspectorSection(node: node)
                            }
                            switch pane {
                            case .details:
                                nodeDetails(node)
                            case .distribution:
                                nodeDistribution(node)
                            }
                        }
                        .padding(PathAtlasDesign.Spacing.md)
                    }
                } else if workspaceModel.selectedRoot != nil {
                    RootInspectorView()
                } else {
                    PAEmptyStateView(
                        symbolName: "sidebar.trailing",
                        title: "Nothing Selected",
                        message: "Select a root or indexed item to inspect metadata, sizes and scan status."
                    )
                    .padding(PathAtlasDesign.Spacing.md)
                }
            }
        }
        .frame(minWidth: WindowLayoutPolicy.inspectorMinWidth, maxWidth: .infinity)
        .background(PathAtlasDesign.Colors.cardFill.opacity(0.35))
        .onChange(of: workspaceModel.selectedIndexedNode?.id) { _, _ in
            pane = .details
        }
    }

    @ViewBuilder
    private func inspectorHeader(_ node: IndexedNodeRow) -> some View {
        HStack(alignment: .top, spacing: PathAtlasDesign.Spacing.sm) {
            Image(systemName: icon(for: node.kind))
                .font(.system(size: 28))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(PathAtlasDesign.accent)
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(node.name)
                    .font(PathAtlasDesign.Typography.title)
                    .lineLimit(2)
                Text(node.absolutePath)
                    .font(PathAtlasDesign.Typography.mono)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .help(node.absolutePath)
            }
        }
    }

    @ViewBuilder
    private func nodeDetails(_ node: IndexedNodeRow) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                LabeledContent("Kind", value: kindLabel(node.kind))
                if node.kind == .file {
                    LabeledContent("Extension") {
                        Text(node.fileExtension ?? "(none)")
                    }
                    LabeledContent("Logical size") {
                        Text(ByteFormatting.string(for: node.logicalSize))
                    }
                    LabeledContent("Allocated size") {
                        Text(ByteFormatting.string(for: node.allocatedSize))
                    }
                } else {
                    LabeledContent("Direct children") {
                        Text("\(node.directChildCount)")
                    }
                    LabeledContent("Subtree files") {
                        Text("\(node.subtreeFileCount)")
                    }
                    LabeledContent("Subtree size") {
                        Text(ByteFormatting.string(for: node.subtreeLogicalSize))
                    }
                }
                if let date = node.modificationDate {
                    LabeledContent("Modified") {
                        Text(date.formatted(date: .abbreviated, time: .shortened))
                    }
                }
            }
        }

        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            Button("Copy Path") {
                ClipboardService.copyText(node.absolutePath)
            }
            Button("Reveal in Finder") {
                FinderRevealService.reveal(path: node.absolutePath)
            }
            if node.kind == .file {
                Button("Quick Look") {
                    QuickLookService.preview(path: node.absolutePath)
                }
            }
        }
    }

    @ViewBuilder
    private func nodeDistribution(_ node: IndexedNodeRow) -> some View {
        if node.kind == .file {
            Text("Distribution applies to folders and packages.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
        } else {
            PACard {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                    Text("Subtree composition")
                        .font(PathAtlasDesign.Typography.headline)
                    let files = node.subtreeFileCount
                    let dirs = max(0, node.directChildCount)
                    distributionRow(label: "Files in subtree", count: files, total: max(files + dirs, 1), color: PathAtlasDesign.accent)
                    distributionRow(label: "Immediate children", count: dirs, total: max(files + dirs, 1), color: .secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func distributionRow(label: String, count: Int, total: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(PathAtlasDesign.Typography.caption)
                Spacer()
                Text("\(count)")
                    .font(PathAtlasDesign.Typography.mono)
            }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(color.opacity(0.75))
                    .frame(width: max(4, 160 * CGFloat(count) / CGFloat(total)))
            }
            .frame(width: 160, height: 6)
        }
    }

    private func icon(for kind: IndexedNodeKind) -> String {
        switch kind {
        case .file: "doc"
        case .directory: "folder"
        case .package: "shippingbox"
        case .symlink: "link"
        }
    }

    private func kindLabel(_ kind: IndexedNodeKind) -> String {
        switch kind {
        case .file: "File"
        case .directory: "Folder"
        case .package: "Package"
        case .symlink: "Symlink"
        }
    }
}
