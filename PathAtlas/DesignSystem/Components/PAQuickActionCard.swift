import SwiftUI

struct PAQuickActionCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            PACard {
                HStack(spacing: PathAtlasDesign.Spacing.md) {
                    Image(systemName: symbol)
                        .font(.title2)
                        .foregroundStyle(PathAtlasDesign.accent)
                        .frame(width: 36)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(PathAtlasDesign.Typography.headline)
                            .foregroundStyle(.primary)
                        Text(subtitle)
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }
}