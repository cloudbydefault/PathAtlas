import SwiftUI

struct UnavailableSectionView: View {
    let section: AppSection

    var body: some View {
        PAEmptyStateView(
            symbolName: section.symbolName,
            title: section.title,
            message: "\(section.unavailableReason) PathAtlas v0.1 includes Overview only."
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
