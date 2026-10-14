import SwiftUI

struct PAEmptyStateView: View {
    let symbolName: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: PathAtlasDesign.Spacing.md) {
            Image(systemName: symbolName)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)

            Text(title)
                .font(PathAtlasDesign.Typography.title)
                .multilineTextAlignment(.center)

            Text(message)
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(PathAtlasDesign.Spacing.xl)
        .accessibilityElement(children: .combine)
    }
}
