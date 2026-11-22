import SwiftUI

struct PAPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(PathAtlasDesign.Typography.headline)
            .padding(.horizontal, PathAtlasDesign.Spacing.md)
            .padding(.vertical, PathAtlasDesign.Spacing.sm)
            .background(PathAtlasDesign.accent.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.sm, style: .continuous))
            .foregroundStyle(.white)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct PASecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(PathAtlasDesign.Typography.body.weight(.medium))
            .padding(.horizontal, PathAtlasDesign.Spacing.md)
            .padding(.vertical, PathAtlasDesign.Spacing.sm)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.sm, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.sm, style: .continuous)
                    .strokeBorder(PathAtlasDesign.Colors.cardStroke, lineWidth: 0.5)
            }
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}