import Foundation

enum QuickLookService {
    @MainActor
    static func preview(path: String) {
        QuickLookPreviewController.shared.showPreview(for: path)
    }
}
