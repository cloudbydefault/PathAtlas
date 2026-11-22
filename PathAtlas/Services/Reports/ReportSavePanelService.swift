import AppKit
import UniformTypeIdentifiers

struct ReportSavePanelConfiguration: Sendable {
    let defaultFilename: String
    let allowedContentType: UTType
    let title: String
    let message: String
}

enum ReportSavePanelService {
    /// Injectable hook for unit tests (`nil` = user cancelled).
    @MainActor
    static var presentSavePanel: @MainActor (ReportSavePanelConfiguration) async -> URL? = { config in
        await LiveReportSavePanelPresenter.present(config)
    }
}

@MainActor
private enum LiveReportSavePanelPresenter {
    /// Presents after the current runloop turn so SwiftUI menus can dismiss first.
    static func present(_ config: ReportSavePanelConfiguration) async -> URL? {
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(120))
        return await withCheckedContinuation { continuation in
            let panel = NSSavePanel()
            panel.title = config.title
            panel.message = config.message
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = config.defaultFilename
            panel.allowedContentTypes = [config.allowedContentType]
            panel.isExtensionHidden = false

            let resume: (URL?) -> Void = { url in
                continuation.resume(returning: url)
            }

            if let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: { $0.isVisible }) {
                panel.beginSheetModal(for: window) { response in
                    if response == .OK, let url = panel.url {
                        resume(url)
                    } else {
                        resume(nil)
                    }
                }
            } else {
                panel.begin { response in
                    if response == .OK, let url = panel.url {
                        resume(url)
                    } else {
                        resume(nil)
                    }
                }
            }
        }
    }
}