import SwiftUI

struct ExplorerInventoryExportSheet: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var body: some View {
        let state = workspaceModel.explorerInventoryExport
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
            header(for: state)
            content(for: state.phase)
            footer(for: state)
        }
        .padding(PathAtlasDesign.Spacing.xl)
        .frame(minWidth: 440, idealWidth: 480)
    }

    @ViewBuilder
    private func header(for state: ExplorerInventoryExportUIState) -> some View {
        let title: String = {
            if let name = state.activeRootDisplayName(workspaceModel: workspaceModel) {
                return "Exporting \(name) inventory…"
            }
            return "Exporting inventory…"
        }()
        Text(title)
            .font(PathAtlasDesign.Typography.title)
    }

    @ViewBuilder
    private func content(for phase: ExplorerInventoryExportPhase) -> some View {
        switch phase {
        case .idle:
            Text("Starting…")
                .foregroundStyle(.secondary)
        case .exporting(let progress, let processed, let total, let status):
            ProgressView(value: progress)
            if total > 0 {
                Text("Files processed: \(processed.formatted()) / \(total.formatted())")
                    .font(PathAtlasDesign.Typography.body)
            } else {
                Text("Files processed: \(processed.formatted())")
                    .font(PathAtlasDesign.Typography.body)
            }
            Text("Current status: \(status)")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
        case .succeeded(let info):
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Label("Inventory exported successfully", systemImage: "checkmark.circle.fill")
                    .font(PathAtlasDesign.Typography.headline)
                    .foregroundStyle(.green)
                LabeledContent("Filename", value: info.fileURL.lastPathComponent)
                LabeledContent("Location", value: info.fileURL.deletingLastPathComponent().path)
                LabeledContent("Exported entries", value: info.entryCount.formatted())
                if info.excludedHiddenCount > 0 {
                    LabeledContent("Hidden entries omitted", value: info.excludedHiddenCount.formatted())
                }
                if info.indexedScopeCount != info.entryCount {
                    LabeledContent("Indexed in scope", value: info.indexedScopeCount.formatted())
                }
                LabeledContent("File size", value: ByteCountFormatter.string(fromByteCount: info.fileByteCount, countStyle: .file))
                ForEach(info.warnings, id: \.self) { warning in
                    Text(warning)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.orange)
                }
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(PathAtlasDesign.Typography.body)
        case .cancelled:
            Text("Export cancelled.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func footer(for state: ExplorerInventoryExportUIState) -> some View {
        HStack {
            switch state.phase {
            case .exporting:
                Button("Cancel") {
                    workspaceModel.cancelExplorerInventoryExport()
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
            case .succeeded(let info):
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([info.fileURL])
                }
                Button("Open File") {
                    NSWorkspace.shared.open(info.fileURL)
                }
                .keyboardShortcut(.defaultAction)
                Spacer()
                Button("Done") {
                    state.dismissAll()
                }
            case .failed, .cancelled:
                Spacer()
                Button("Close") {
                    state.dismissAll()
                }
                .keyboardShortcut(.defaultAction)
            default:
                Spacer()
            }
        }
    }
}

private extension ExplorerInventoryExportUIState {
    func activeRootDisplayName(workspaceModel: WorkspaceModel) -> String? {
        guard let id = activeRootID else { return nil }
        return workspaceModel.roots.first(where: { $0.id == id })?.record.displayName
    }
}