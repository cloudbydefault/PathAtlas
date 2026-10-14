import AppKit
import Quartz

final class QuickLookPreviewController: NSObject, QLPreviewPanelDataSource {
    nonisolated(unsafe) static let shared = QuickLookPreviewController()

    nonisolated(unsafe) private var previewURL: URL?

    @MainActor
    func showPreview(for path: String) {
        previewURL = URL(fileURLWithPath: path)
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.makeKeyAndOrderFront(nil)
        panel.reloadData()
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        previewURL == nil ? 0 : 1
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        previewURL as (any QLPreviewItem)?
    }
}
