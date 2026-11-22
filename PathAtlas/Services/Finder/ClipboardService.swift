import AppKit

enum ClipboardService {
    @MainActor
    @discardableResult
    static func copyText(_ text: String) -> Bool {
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setString(text, forType: .string)
    }
}
