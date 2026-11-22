import AppKit
import SwiftUI

struct ExplorerOutlineView: NSViewRepresentable {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let rootID: UUID

    func makeCoordinator() -> Coordinator {
        Coordinator(workspaceModel: workspaceModel, rootID: rootID)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = ExplorerOutlineScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.autoresizingMask = [.width, .height]
        scrollView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        scrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        scrollView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let outline = NSOutlineView()
        outline.headerView = nil
        outline.autoresizesOutlineColumn = false
        outline.rowSizeStyle = .medium
        outline.usesAlternatingRowBackgroundColors = true
        outline.delegate = context.coordinator
        outline.dataSource = context.coordinator
        outline.doubleAction = #selector(Coordinator.handleDoubleClick(_:))
        outline.target = context.coordinator
        outline.columnAutoresizingStyle = .noColumnAutoresizing
        outline.setContentHuggingPriority(.defaultLow, for: .horizontal)
        outline.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        column.title = "Name"
        column.minWidth = 80
        column.maxWidth = 10_000
        column.width = 220
        column.resizingMask = [.userResizingMask, .autoresizingMask]
        outline.addTableColumn(column)
        outline.outlineTableColumn = column

        scrollView.documentView = outline
        context.coordinator.outlineView = outline
        context.coordinator.bootstrapIfNeeded()
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.workspaceModel = workspaceModel

        if coordinator.rootID != rootID {
            coordinator.rootID = rootID
            coordinator.resetForNewRoot()
            coordinator.bootstrapIfNeeded()
            return
        }

        if coordinator.lastSort != workspaceModel.explorer.sortOrder {
            coordinator.refreshSortOrder(workspaceModel.explorer.sortOrder)
        }

        if let pending = workspaceModel.explorer.pendingOutlineReveal,
           pending.rootID == rootID {
            coordinator.applyPendingReveal(pending)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSOutlineViewDelegate, NSOutlineViewDataSource {
        var workspaceModel: WorkspaceModel
        var rootID: UUID
        weak var outlineView: NSOutlineView?
        private var rootItem: OutlineItem?
        private var itemByNodeID: [Int64: OutlineItem] = [:]
        private var childIDsByParent: [Int64: [Int64]] = [:]
        private var loadingParentIDs = Set<Int64>()
        var lastSort: ExplorerSortOrder = .nameAscending
        private var isSyncingSelectionToModel = false
        private var hasBootstrapped = false

        init(workspaceModel: WorkspaceModel, rootID: UUID) {
            self.workspaceModel = workspaceModel
            self.rootID = rootID
            self.lastSort = workspaceModel.explorer.sortOrder
        }

        func resetForNewRoot() {
            hasBootstrapped = false
            rootItem = nil
            itemByNodeID.removeAll()
            childIDsByParent.removeAll()
            loadingParentIDs.removeAll()
        }

        func bootstrapIfNeeded() {
            guard !hasBootstrapped || rootItem == nil else { return }
            itemByNodeID.removeAll()
            childIDsByParent.removeAll()
            loadingParentIDs.removeAll()
            rootItem = nil
            lastSort = workspaceModel.explorer.sortOrder

            Task { @MainActor in
                guard let rootNodeID = await workspaceModel.rootIndexNodeID(for: rootID),
                      let node = await workspaceModel.indexedNode(id: rootNodeID, rootID: rootID) else {
                    outlineView?.reloadData()
                    return
                }
                let item = outlineItem(for: node)
                rootItem = item
                hasBootstrapped = true
                outlineView?.reloadData()

                for expandedID in workspaceModel.explorer.expandedNodeIDs {
                    if let expandedItem = itemByNodeID[expandedID] {
                        await ensureChildrenLoaded(for: expandedItem)
                        outlineView?.expandItem(expandedItem)
                    }
                }

                outlineView?.expandItem(item)

                if let selectedID = workspaceModel.explorer.selectedNodeID,
                   let selectedItem = itemByNodeID[selectedID] {
                    selectItem(selectedItem, scroll: false)
                } else if let pending = workspaceModel.explorer.pendingOutlineReveal,
                          pending.rootID == rootID {
                    applyPendingReveal(pending)
                }
            }
        }

        func refreshSortOrder(_ sort: ExplorerSortOrder) {
            lastSort = sort
            childIDsByParent.removeAll()
            loadingParentIDs.removeAll()
            guard let outlineView, let rootItem else { return }

            Task { @MainActor in
                await reloadExpandedChildren(startingAt: rootItem)
                outlineView.reloadItem(rootItem, reloadChildren: true)
                for expandedID in workspaceModel.explorer.expandedNodeIDs {
                    if let item = itemByNodeID[expandedID] {
                        outlineView.expandItem(item)
                    }
                }
            }
        }

        func applyPendingReveal(_ target: ExplorerNavigationTarget) {
            Task { @MainActor in
                workspaceModel.explorer.pendingOutlineReveal = nil
                guard target.rootID == rootID else { return }

                let chain = await workspaceModel.breadcrumbChain(for: target.nodeID, rootID: rootID)
                let expandIDs = IndexNavigationPlanner.expansionAncestorIDs(in: chain, targetID: target.nodeID)

                for id in expandIDs {
                    workspaceModel.explorer.expandedNodeIDs.insert(id)
                    if let item = itemByNodeID[id] {
                        await ensureChildrenLoaded(for: item)
                        outlineView?.expandItem(item)
                    }
                }

                if let targetNode = await workspaceModel.indexedNode(id: target.nodeID, rootID: rootID) {
                    let targetItem = outlineItem(for: targetNode)
                    if targetNode.kind == .directory || targetNode.kind == .package {
                        await ensureChildrenLoaded(for: targetItem)
                        outlineView?.expandItem(targetItem)
                        workspaceModel.explorer.expandedNodeIDs.insert(targetNode.id)
                    }
                    selectItem(targetItem, scroll: true)
                }
            }
        }

        @objc func handleDoubleClick(_ sender: NSOutlineView) {
            guard sender.clickedRow >= 0,
                  let item = sender.item(atRow: sender.clickedRow) as? OutlineItem else { return }

            if item.node.kind == .file {
                QuickLookService.preview(path: item.node.absolutePath)
                return
            }

            Task { @MainActor in
                if sender.isItemExpanded(item) == false {
                    await ensureChildrenLoaded(for: item)
                    sender.expandItem(item)
                    workspaceModel.explorer.expandedNodeIDs.insert(item.node.id)
                }
                selectItem(item, scroll: true)
                workspaceModel.recordExplorerNavigation(to: item.node, pushHistory: true)
            }
        }

        func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
            if item == nil { return rootItem == nil ? 0 : 1 }
            guard let folder = item as? OutlineItem else { return 0 }
            if folder.node.kind == .file || folder.node.kind == .symlink { return 0 }
            return childIDsByParent[folder.node.id]?.count ?? 0
        }

        func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
            guard let row = item as? OutlineItem else { return false }
            if row.isLoadingPlaceholder { return false }
            if row.node.kind == .file || row.node.kind == .symlink { return false }
            return row.node.directChildCount > 0 || row.node.kind == .directory || row.node.kind == .package
        }

        func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
            if item == nil, let rootItem { return rootItem }
            guard let folder = item as? OutlineItem else { return OutlineItem.loading(in: rootID) }
            guard let childIDs = childIDsByParent[folder.node.id],
                  index < childIDs.count,
                  let childItem = itemByNodeID[childIDs[index]] else {
                return OutlineItem.loading(in: rootID)
            }
            return childItem
        }

        func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
            guard let row = item as? OutlineItem else { return nil }
            let identifier = NSUserInterfaceItemIdentifier("Cell")
            let cell: NSTableCellView
            if let reused = outlineView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView {
                cell = reused
            } else {
                cell = NSTableCellView()
                cell.identifier = identifier
                let imageView = NSImageView()
                imageView.translatesAutoresizingMaskIntoConstraints = false
                cell.addSubview(imageView)
                cell.imageView = imageView
                let textField = NSTextField(labelWithString: "")
                textField.translatesAutoresizingMaskIntoConstraints = false
                textField.lineBreakMode = .byTruncatingMiddle
                textField.cell?.truncatesLastVisibleLine = true
                textField.cell?.lineBreakMode = .byTruncatingMiddle
                textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
                cell.addSubview(textField)
                cell.textField = textField
                NSLayoutConstraint.activate([
                    imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                    imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                    imageView.widthAnchor.constraint(equalToConstant: 16),
                    imageView.heightAnchor.constraint(equalToConstant: 16),
                    textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 6),
                    textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                    textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
                ])
            }
            cell.textField?.stringValue = row.isLoadingPlaceholder ? "Loading…" : row.node.name
            cell.imageView?.image = icon(for: row.node.kind)
            cell.toolTip = row.node.absolutePath
            return cell
        }

        func outlineView(_ outlineView: NSOutlineView, willExpandItem item: Any) {
            guard let folder = item as? OutlineItem else { return }
            workspaceModel.explorer.expandedNodeIDs.insert(folder.node.id)
            Task { @MainActor in
                await ensureChildrenLoaded(for: folder)
            }
        }

        func outlineView(_ outlineView: NSOutlineView, didCollapseItem item: Any) {
            guard let folder = item as? OutlineItem else { return }
            workspaceModel.explorer.expandedNodeIDs.remove(folder.node.id)
        }

        func outlineViewSelectionDidChange(_ notification: Notification) {
            guard !isSyncingSelectionToModel,
                  let outlineView = notification.object as? NSOutlineView else { return }
            let row = outlineView.selectedRow
            guard row >= 0, let item = outlineView.item(atRow: row) as? OutlineItem,
                  !item.isLoadingPlaceholder, item.node.id >= 0 else { return }
            workspaceModel.selectIndexedNode(item.node, pushHistory: false, revealInOutline: false)
        }

        private func outlineItem(for node: IndexedNodeRow) -> OutlineItem {
            if let existing = itemByNodeID[node.id] {
                existing.node = node
                return existing
            }
            let created = OutlineItem(node: node, rootID: rootID)
            itemByNodeID[node.id] = created
            return created
        }

        private func ensureChildrenLoaded(for item: OutlineItem) async {
            let parentID = item.node.id
            if childIDsByParent[parentID] != nil || loadingParentIDs.contains(parentID) {
                return
            }
            loadingParentIDs.insert(parentID)
            let children = await workspaceModel.children(for: parentID, rootID: rootID)
            childIDsByParent[parentID] = children.map(\.id)
            for child in children {
                _ = outlineItem(for: child)
            }
            loadingParentIDs.remove(parentID)
            outlineView?.reloadItem(item, reloadChildren: true)
        }

        private func reloadExpandedChildren(startingAt item: OutlineItem) async {
            await ensureChildrenLoaded(for: item)
            guard let childIDs = childIDsByParent[item.node.id] else { return }
            for childID in childIDs {
                if workspaceModel.explorer.expandedNodeIDs.contains(childID),
                   let childItem = itemByNodeID[childID] {
                    await reloadExpandedChildren(startingAt: childItem)
                }
            }
        }

        private func selectItem(_ item: OutlineItem, scroll: Bool) {
            guard let outlineView else { return }
            isSyncingSelectionToModel = true
            let row = outlineView.row(forItem: item)
            if row >= 0 {
                outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                if scroll {
                    outlineView.scrollRowToVisible(row)
                }
            }
            isSyncingSelectionToModel = false
            workspaceModel.selectIndexedNode(item.node, pushHistory: false, revealInOutline: false)
        }

        private func icon(for kind: IndexedNodeKind) -> NSImage {
            switch kind {
            case .file: NSImage(systemSymbolName: "doc", accessibilityDescription: nil) ?? NSImage()
            case .directory: NSImage(systemSymbolName: "folder", accessibilityDescription: nil) ?? NSImage()
            case .package: NSImage(systemSymbolName: "shippingbox", accessibilityDescription: nil) ?? NSImage()
            case .symlink: NSImage(systemSymbolName: "link", accessibilityDescription: nil) ?? NSImage()
            }
        }
    }

    final class OutlineItem: NSObject {
        var node: IndexedNodeRow
        let rootID: UUID
        let isLoadingPlaceholder: Bool

        init(node: IndexedNodeRow, rootID: UUID, isLoadingPlaceholder: Bool = false) {
            self.node = node
            self.rootID = rootID
            self.isLoadingPlaceholder = isLoadingPlaceholder
        }

        static func loading(in rootID: UUID) -> OutlineItem {
            OutlineItem(
                node: IndexedNodeRow(
                    id: -1,
                    rootID: rootID,
                    parentID: nil,
                    name: "Loading…",
                    relativePath: "",
                    absolutePath: "",
                    kind: .directory,
                    fileExtension: nil,
                    logicalSize: 0,
                    allocatedSize: 0,
                    modificationDate: nil,
                    directChildCount: 0,
                    subtreeFileCount: 0,
                    subtreeDirectoryCount: 0,
                    subtreeLogicalSize: 0,
                    subtreeAllocatedSize: 0
                ),
                rootID: rootID,
                isLoadingPlaceholder: true
            )
        }
    }
}
