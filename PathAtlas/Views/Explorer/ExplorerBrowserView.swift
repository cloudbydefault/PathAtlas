import SwiftUI

/// Explorer tree + metadata table (avoid nested AppKit `NSSplitView` — conflicts with window inspector constraints).
struct ExplorerBrowserView: View {
    let rootID: UUID

    @State private var treePaneWidth: CGFloat = WindowLayoutPolicy.explorerTreeIdealWidth

    var body: some View {
        HStack(spacing: 0) {
            ExplorerOutlineView(rootID: rootID)
                .frame(
                    width: min(
                        max(treePaneWidth, WindowLayoutPolicy.explorerTreeMinWidth),
                        WindowLayoutPolicy.explorerTreeMaxWidth
                    )
                )
                .layoutPriority(0)
                .clipped()
                .background(PathAtlasDesign.Colors.explorerTreeBackground)

            ExplorerSplitDivider(width: $treePaneWidth)

            ExplorerDirectoryTableView(rootID: rootID)
                .frame(minWidth: WindowLayoutPolicy.explorerTableMinWidth, maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)
                .clipped()
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ExplorerSplitDivider: View {
    @Binding var width: CGFloat
    @State private var dragStartWidth: CGFloat?

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.12))
            .frame(width: 1)
            .overlay {
                Color.clear
                    .frame(width: 8)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { value in
                                if dragStartWidth == nil {
                                    dragStartWidth = width
                                }
                                let base = dragStartWidth ?? width
                                width = min(
                                    max(base + value.translation.width, WindowLayoutPolicy.explorerTreeMinWidth),
                                    WindowLayoutPolicy.explorerTreeMaxWidth
                                )
                            }
                            .onEnded { _ in
                                dragStartWidth = nil
                            }
                    )
            }
    }
}
