import SwiftUI

struct ExplorerActionBar: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let rootID: UUID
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
            exportButton
            summaryButton(fullLabel: true)
            backupButton(fullLabel: true)
            Spacer(minLength: 0)
            treeResetButton
        }
    }

    private var compactBar: some View {
        HStack(spacing: PathAtlasDesign.Spacing.sm) {
            exportButton
            summaryButton(fullLabel: false)
            backupButton(fullLabel: false)
            Spacer(minLength: 0)
            treeResetButton
        }
    }

    private var exportButton: some View {
        Button {
            workspaceModel.presentExplorerInventoryExportSetup(rootID: rootID)
        } label: {
            Label("Export Inventory", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("explorer.exportInventory")
        .help("Export complete CSV or JSON inventory for this indexed root")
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