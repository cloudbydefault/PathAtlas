import SwiftUI

struct BackupSourceQuickPickCard: View {
    let folder: StandardUserFolder
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                ZStack {
                    RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.md, style: .continuous)
                        .fill(iconBackground)
                        .frame(width: 52, height: 52)
                    Image(systemName: folder.kind.symbolName)
                        .font(.system(size: 24, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(iconForeground)
                }
                Text(folder.kind.displayName)
                    .font(PathAtlasDesign.Typography.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(PathAtlasDesign.Spacing.md)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            .background(cardBackground)
            .overlay {
                RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.md, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isSelected ? 2 : 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.md, style: .continuous))
            .shadow(color: .black.opacity(isHovered ? 0.12 : 0.04), radius: isHovered ? 6 : 2, y: isHovered ? 3 : 1)
            .scaleEffect(isHovered && !isSelected ? 1.01 : 1)
            .animation(.easeOut(duration: 0.15), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityLabel("\(folder.kind.displayName), backup source quick pick")
        .accessibilityHint(isSelected ? "Selected source folder" : "Choose as backup source")
        .disabled(!folder.isUsable)
        .opacity(folder.isUsable ? 1 : 0.45)
    }

    private var iconBackground: Color {
        switch folder.kind {
        case .desktop: Color.blue.opacity(colorScheme == .dark ? 0.35 : 0.18)
        case .documents: Color.indigo.opacity(colorScheme == .dark ? 0.35 : 0.18)
        case .downloads: Color.teal.opacity(colorScheme == .dark ? 0.35 : 0.18)
        case .pictures: Color.pink.opacity(colorScheme == .dark ? 0.35 : 0.18)
        case .movies: Color.purple.opacity(colorScheme == .dark ? 0.35 : 0.18)
        case .music: Color.orange.opacity(colorScheme == .dark ? 0.35 : 0.18)
        }
    }

    private var iconForeground: Color {
        switch folder.kind {
        case .desktop: .blue
        case .documents: .indigo
        case .downloads: .teal
        case .pictures: .pink
        case .movies: .purple
        case .music: .orange
        }
    }

    @ViewBuilder
    private var cardBackground: some View {
        if isSelected {
            PathAtlasDesign.Colors.selectionTint
        } else if isHovered {
            Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.04)
        } else {
            PathAtlasDesign.Colors.cardFill
        }
    }

    private var borderColor: Color {
        if isSelected { return PathAtlasDesign.accent }
        if isHovered { return Color.primary.opacity(0.2) }
        return PathAtlasDesign.Colors.cardStroke
    }
}