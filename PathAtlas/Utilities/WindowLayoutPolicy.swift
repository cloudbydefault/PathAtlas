import CoreGraphics

/// Central layout limits so split views, tables and the window scene stay within sensible bounds.
enum WindowLayoutPolicy {
    static let contentMinWidth: CGFloat = 820
    static let contentMinHeight: CGFloat = 560
    static let defaultContentWidth: CGFloat = 1200
    static let defaultContentHeight: CGFloat = 780

    static let sidebarMinWidth: CGFloat = 200
    static let sidebarIdealWidth: CGFloat = 248
    static let sidebarMaxWidth: CGFloat = 300

    static let inspectorMinWidth: CGFloat = 260
    static let inspectorIdealWidth: CGFloat = 300
    static let inspectorMaxWidth: CGFloat = 360

    static let explorerTreeMinWidth: CGFloat = 180
    static let explorerTreeIdealWidth: CGFloat = 240
    static let explorerTreeMaxWidth: CGFloat = 380

    static let explorerTableMinWidth: CGFloat = 280

    /// Width below which the inspector should start collapsed to preserve the center column.
    static let autoHideInspectorBelowWidth: CGFloat = 980
}
