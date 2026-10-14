import SwiftUI

struct ExplorerBreadcrumbsView: View {
    let chain: [IndexedNodeRow]
    var onSelect: (IndexedNodeRow) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PathAtlasDesign.Spacing.xxs) {
                ForEach(Array(chain.enumerated()), id: \.element.id) { index, node in
                    if index > 0 {
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Button(node.name.isEmpty ? "Root" : node.name) {
                        onSelect(node)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(index == chain.count - 1 ? Color.primary : Color.secondary)
                    .help(node.absolutePath)
                }
            }
            .padding(.vertical, PathAtlasDesign.Spacing.xxs)
        }
    }
}
