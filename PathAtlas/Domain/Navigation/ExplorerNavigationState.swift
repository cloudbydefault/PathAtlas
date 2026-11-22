import Foundation

@MainActor
struct ExplorerNavigationState {
    var focusedRootID: UUID?
    var selectedNodeID: Int64?
    var expandedNodeIDs: Set<Int64> = []
    var searchQuery: String = ""
    var sortOrder: ExplorerSortOrder = .nameAscending
    var searchResults: [IndexedNodeRow] = []
    var isSearching: Bool = false

    var extensionFilter: String?
    var extensionFilterScope: ExtensionFilterScope = .workspace
    var showLargestFiles: Bool = false

    /// Consumed once by Explorer outline to expand/select/scroll.
    var pendingOutlineReveal: ExplorerNavigationTarget?

    var backStack: [ExplorerNavigationTarget] = []
    var forwardStack: [ExplorerNavigationTarget] = []

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }
}
