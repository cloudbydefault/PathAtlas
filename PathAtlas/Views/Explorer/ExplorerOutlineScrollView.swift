import AppKit

/// Scroll view host for the explorer outline (standard AppKit sizing — no frame mutation during layout).
typealias ExplorerOutlineScrollView = NSScrollView

/// Pure layout helper (testable without AppKit hosting).
enum ExplorerOutlineLayout {
    static func documentHeight(for outline: NSOutlineView) -> CGFloat {
        let rows = outline.numberOfRows
        guard rows > 0 else { return outline.rowHeight }
        return outline.rect(ofRow: rows - 1).maxY
    }
}
