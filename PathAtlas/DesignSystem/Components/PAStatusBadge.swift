import SwiftUI

struct PAStatusBadge: View {
    enum Style {
        case neutral, success, warning, error, progress

        var color: Color {
            switch self {
            case .neutral: .secondary
            case .success: .green
            case .warning: .orange
            case .error: .red
            case .progress: PathAtlasDesign.accent
            }
        }
    }

    let text: String
    var style: Style = .neutral

    var body: some View {
        Text(text)
            .font(PathAtlasDesign.Typography.caption)
            .padding(.horizontal, PathAtlasDesign.Spacing.xs)
            .padding(.vertical, PathAtlasDesign.Spacing.xxs)
            .background(style.color.opacity(0.15), in: Capsule())
            .foregroundStyle(style.color)
            .accessibilityLabel(text)
    }
}
