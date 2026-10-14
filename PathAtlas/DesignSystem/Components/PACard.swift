import SwiftUI

struct PACard<Content: View>: View {
    var prominent: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(PathAtlasDesign.Spacing.md)
            .background {
                RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.md, style: .continuous)
                    .fill(.background.secondary.opacity(prominent ? 0.95 : 0.75))
                    .background {
                        RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.md, style: .continuous)
                            .fill(.ultraThinMaterial)
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.md, style: .continuous)
                    .strokeBorder(PathAtlasDesign.Colors.cardStroke, lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.04), radius: prominent ? 8 : 2, y: 1)
    }
}

struct PAMetricCard: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        PACard(prominent: true) {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                Label(title, systemImage: symbol)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(PathAtlasDesign.Typography.title)
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
