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

@MainActor
@Observable
final class ExplorerInventoryExportUIState {
    var isSheetPresented = false
    var phase: ExplorerInventoryExportPhase = .idle
    var activeRootID: UUID?
    var activeFormat: ReportFormat?

    func resetForNewExport(rootID: UUID, format: ReportFormat) {
        activeRootID = rootID
        activeFormat = format
        phase = .exporting(progress: 0, processed: 0, total: 0, status: "Preparing…")
        isSheetPresented = true
    }

    func dismiss() {
        isSheetPresented = false
        phase = .idle
        activeRootID = nil
        activeFormat = nil
    }
}