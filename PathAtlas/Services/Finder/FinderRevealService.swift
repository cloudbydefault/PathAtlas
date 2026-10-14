import AppKit
import Foundation

enum FinderRevealService {
    @MainActor
    static func reveal(path: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
