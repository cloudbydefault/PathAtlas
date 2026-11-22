import Foundation

enum CopySummaryOutcome: Equatable, Sendable {
    case copied
    case failed(String)
    case unavailable
}

struct InventoryExportSuccessInfo: Equatable, Sendable {
    let fileURL: URL
    let entryCount: Int
    let indexedScopeCount: Int
    let excludedHiddenCount: Int
    let fileByteCount: Int64
    let format: ReportFormat
    let rootDisplayName: String
    let warnings: [String]
}

enum ExplorerInventoryExportPhase: Equatable, Sendable {
    case idle
    case exporting(progress: Double, processed: Int, total: Int, status: String)
    case succeeded(InventoryExportSuccessInfo)
    case failed(message: String)
    case cancelled
}

enum ExplorerInventoryExportScope: String, CaseIterable, Identifiable, Sendable {
    case entireRoot
    case selectedFolder

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .entireRoot: "Entire indexed root"
        case .selectedFolder: "Selected folder only"
        }
    }
}

@MainActor
@Observable
final class ExplorerInventoryExportUIState {
    var isSetupSheetPresented = false
    var isProgressSheetPresented = false
    var phase: ExplorerInventoryExportPhase = .idle

    var activeRootID: UUID?
    var selectedFormat: ReportFormat = .csv
    var exportScope: ExplorerInventoryExportScope = .entireRoot
    var includeHiddenEntries = false

    var indexedItemCount: Int?
    /// Cached scope anchor used for `indexedItemCount` (avoids recount at export).
    var exportAnchorNodeID: Int64?
    var isLoadingIndexedCount = false
    var setupError: String?
    var savePanelError: String?

    /// After setup dismiss, run native save panel (no `Task.sleep`).
    var pendingNativeSavePanel = false

    func openSetup(for rootID: UUID) {
        activeRootID = rootID
        selectedFormat = .csv
        exportScope = .entireRoot
        includeHiddenEntries = false
        indexedItemCount = nil
        exportAnchorNodeID = nil
        isLoadingIndexedCount = false
        setupError = nil
        savePanelError = nil
        pendingNativeSavePanel = false
        phase = .idle
        isSetupSheetPresented = true
        isProgressSheetPresented = false
    }

    func requestNativeSavePanel() {
        pendingNativeSavePanel = true
        isSetupSheetPresented = false
    }

    func beginProgressExport() {
        isProgressSheetPresented = true
        phase = .exporting(progress: 0, processed: 0, total: 0, status: "Preparing…")
    }

    func dismissAll() {
        isSetupSheetPresented = false
        isProgressSheetPresented = false
        phase = .idle
        activeRootID = nil
        pendingNativeSavePanel = false
        setupError = nil
        savePanelError = nil
    }

}