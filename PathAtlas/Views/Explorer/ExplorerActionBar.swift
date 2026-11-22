import SwiftUI

struct ExplorerActionBar: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let rootID: UUID
    @Binding var showUnderstandSheet: Bool
    @State private var copyOutcome: CopySummaryOutcome?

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
                    Task { await runCopySummary() }
                } label: {
                    Label("Copy Summary to Clipboard", systemImage: "doc.on.doc")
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
                    workspaceModel.startExplorerInventoryExport(rootID: rootID, format: format)
                }
            }
        } label: {
            Label("Export Inventory", systemImage: "square.and.arrow.up")
        }
        .menuStyle(.borderlessButton)
        .help("Export a complete inventory (CSV or JSON recommended)")
    }

    private var copySummaryLabel: String {
        switch copyOutcome {
        case .copied: "Copied to clipboard"
        case .failed: "Copy failed"
        case .unavailable: "Summary unavailable"
        case .none: "Copy Summary to Clipboard"
        }
    }

    private var copySummarySymbol: String {
        switch copyOutcome {
        case .copied: "checkmark"
        case .failed, .unavailable: "exclamationmark.triangle"
        case .none: "doc.on.doc"
        }
    }

    private func summaryButton(fullLabel: Bool) -> some View {
        Button {
            Task { await runCopySummary() }
        } label: {
            Label(
                fullLabel ? copySummaryLabel : (copyOutcome == .copied ? "Copied" : "Summary"),
                systemImage: copySummarySymbol
            )
        }
        .help("Copy a text summary of this folder to the clipboard (does not export the full inventory)")
    }

    private func runCopySummary() async {
        let outcome = await workspaceModel.copyExplorerSummaryToClipboard(rootID: rootID)
        copyOutcome = outcome
        if case .copied = outcome {
            try? await Task.sleep(for: .seconds(2.5))
            if copyOutcome == .copied { copyOutcome = nil }
        }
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
}