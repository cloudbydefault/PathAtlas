import SwiftUI

struct ExplorerInventoryExportSetupSheet: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var export = workspaceModel.explorerInventoryExport

        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
            Text("Export Inventory")
                .font(PathAtlasDesign.Typography.title)

            if let message = export.setupError {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(PathAtlasDesign.Typography.caption)
            }
            if let message = export.savePanelError {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(PathAtlasDesign.Typography.caption)
            }

            rootSummary

            Picker("Format", selection: $export.selectedFormat) {
                ForEach([ReportFormat.csv, ReportFormat.json], id: \.self) { format in
                    Text(format.displayName).tag(format)
                }
            }
            .pickerStyle(.segmented)

            Picker("Scope", selection: $export.exportScope) {
                ForEach(ExplorerInventoryExportScope.allCases) { scope in
                    Text(scope.displayName).tag(scope)
                }
            }

            Toggle("Include hidden entries", isOn: $export.includeHiddenEntries)

            Text("CSV and JSON stream the full index without row caps. Large trees may take several minutes.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button("Cancel") {
                    export.dismissAll()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Choose save location…") {
                    export.savePanelError = nil
                    export.requestNativeSavePanel()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("explorer.export.chooseSaveLocation")
                .disabled(export.setupError != nil)
            }
        }
        .padding(PathAtlasDesign.Spacing.xl)
        .frame(minWidth: 460, idealWidth: 500)
        .task(id: export.activeRootID) {
            await workspaceModel.refreshExplorerExportSetupStats()
        }
    }

    @ViewBuilder
    private var rootSummary: some View {
        let export = workspaceModel.explorerInventoryExport
        let name = rootDisplayName
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            LabeledContent("Root", value: name)
            if export.isLoadingIndexedCount {
                LabeledContent("Indexed items") {
                    ProgressView()
                        .controlSize(.small)
                }
            } else if let count = export.indexedItemCount {
                LabeledContent("Indexed items", value: count.formatted())
            } else {
                LabeledContent("Indexed items", value: "—")
            }
        }
        .font(PathAtlasDesign.Typography.body)
    }

    private var rootDisplayName: String {
        guard let id = workspaceModel.explorerInventoryExport.activeRootID,
              let root = workspaceModel.roots.first(where: { $0.id == id }) else {
            return "Unknown"
        }
        return root.record.displayName
    }
}