import AppKit
import UniformTypeIdentifiers
import os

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
    private static let logger = Logger(subsystem: "com.pathatlas.app", category: "save-panel")

    static func present(_ config: ReportSavePanelConfiguration) async -> URL? {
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
                logger.info("Save panel as sheet on window \(window.title, privacy: .public)")
                panel.beginSheetModal(for: window) { response in
                    if response == .OK, let url = panel.url {
                        resume(url)
                    } else {
                        logger.info("Save panel dismissed (response \(response.rawValue))")
                        resume(nil)
                    }
                }
            } else {
                logger.warning("No key window — presenting detached save panel")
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