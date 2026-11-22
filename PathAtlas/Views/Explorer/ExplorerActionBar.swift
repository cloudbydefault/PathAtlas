import SwiftUI
import UniformTypeIdentifiers

struct ExplorerActionBar: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let rootID: UUID
    @Binding var showUnderstandSheet: Bool
    @State private var copyAcknowledged = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            expandedBar
            compactBar
        }
        .padding(.horizontal, PathAtlasDesign.Spacing.md)
        .padding(.vertical, PathAtlasDesign.Spacing.sm)
        .background(PathAtlasDesign.Colors.toolbarFill.opacity(0.65))
    }

    private var expandedBar: some View {
        HStack(spacing: PathAtlasDesign.Spacing.md) {
            exportMenu
            summaryButton(fullLabel: true)
            understandButton(fullLabel: true)
            backupButton(fullLabel: true)
            Spacer(minLength: 0)
            treeResetButton
        }
    }

    private var compactBar: some View {
        HStack(spacing: PathAtlasDesign.Spacing.sm) {
            exportMenu
            Menu {
                Button {
                    Task {
                        await workspaceModel.copyExplorerSummaryToClipboard(rootID: rootID)
                        copyAcknowledged = true
                        try? await Task.sleep(for: .seconds(2))
                        copyAcknowledged = false
                    }
                } label: {
                    Label("Copy Summary", systemImage: "doc.on.doc")
                }
                Button { showUnderstandSheet = true } label: {
                    Label("Understand This Folder", systemImage: "sparkles")
                }
                Button { workspaceModel.beginBackupForExplorerRoot(rootID) } label: {
                    Label("Back Up This Folder", systemImage: "externaldrive")
                }
            } label: {
                Label("More actions", systemImage: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            Spacer(minLength: 0)
            treeResetButton
        }
    }

    private var exportMenu: some View {
        Menu {
            ForEach(ReportFormat.allCases.filter { $0.isSupported(for: .detailedInventory) }) { format in
                Button(format.displayName) {
                    exportInventory(format: format)
                }
            }
        } label: {
            Label("Export Inventory", systemImage: "square.and.arrow.up")
        }
        .menuStyle(.borderlessButton)
        .help("Export a complete inventory (CSV or JSON recommended)")
    }

    private func summaryButton(fullLabel: Bool) -> some View {
        Button {
            Task {
                await workspaceModel.copyExplorerSummaryToClipboard(rootID: rootID)
                copyAcknowledged = true
                try? await Task.sleep(for: .seconds(2))
                copyAcknowledged = false
            }
        } label: {
            Label(
                copyAcknowledged ? "Copied" : (fullLabel ? "Copy Summary" : "Summary"),
                systemImage: copyAcknowledged ? "checkmark" : "doc.on.doc"
            )
        }
        .help("Copy a text summary of this folder to the clipboard")
    }

    private func understandButton(fullLabel: Bool) -> some View {
        Button {
            showUnderstandSheet = true
        } label: {
            Label(fullLabel ? "Understand This Folder" : "Understand", systemImage: "sparkles")
        }
        .help("Explain what this folder contains using on-device intelligence")
        .keyboardShortcut("u", modifiers: [.command, .shift])
    }

    private func backupButton(fullLabel: Bool) -> some View {
        Button {
            workspaceModel.beginBackupForExplorerRoot(rootID)
        } label: {
            Label(fullLabel ? "Back Up This Folder" : "Back Up", systemImage: "externaldrive")
        }
        .help("Set up an archive update for this folder")
        .keyboardShortcut("b", modifiers: [.command, .shift])
    }

    @ViewBuilder
    private var treeResetButton: some View {
        if workspaceModel.explorer.extensionFilter != nil || workspaceModel.explorer.showLargestFiles {
            Button("Show Tree") {
                workspaceModel.clearExplorerListFilters()
            }
            .buttonStyle(PASecondaryButtonStyle())
        }
    }

    private func exportInventory(format: ReportFormat) {
        Task {
            await workspaceModel.prepareExplorerInventoryExport(rootID: rootID)
            let panel = NSSavePanel()
            panel.canCreateDirectories = true
            let rootName = workspaceModel.roots.first(where: { $0.id == rootID })?
                .record.displayName.replacingOccurrences(of: " ", with: "-") ?? "PathAtlas"
            panel.nameFieldStringValue = "\(rootName)-inventory.\(format.fileExtension)"
            panel.allowedContentTypes = [contentType(for: format)]
            guard panel.runModal() == .OK, let url = panel.url else { return }
            var privacy = ReportPrivacyOptions()
            privacy.includeAbsolutePaths = false
            privacy.includeDetailedInventoryRows = true
            await workspaceModel.exportReport(
                to: url,
                category: .detailedInventory,
                format: format,
                sections: [.inventoryRows, .provenance],
                privacy: privacy
            )
        }
    }

    private func contentType(for format: ReportFormat) -> UTType {
        switch format {
        case .html: .html
        case .pdf: .pdf
        case .markdown: .plainText
        case .csv: .commaSeparatedText
        case .json: .json
        }
    }
}