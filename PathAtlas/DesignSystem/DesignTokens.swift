import SwiftUI

enum PathAtlasDesign {
    static let accent = Color("AccentColor", bundle: .main)

    enum Colors {
        static let sidebarGradientTop = Color(red: 0.08, green: 0.14, blue: 0.28)
        static let sidebarGradientBottom = Color(red: 0.05, green: 0.08, blue: 0.16)
        static let cardFill = Color(nsColor: .controlBackgroundColor).opacity(0.65)
        static let cardStroke = Color.primary.opacity(0.08)
        static let toolbarFill = Color(nsColor: .windowBackgroundColor).opacity(0.92)
        static let explorerTreeBackground = Color(nsColor: .textBackgroundColor).opacity(0.35)
        static let selectionTint = accent.opacity(0.18)
    }

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
    }

    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
    }

    enum Typography {
        static let appTitle = Font.system(.title3, design: .rounded).weight(.bold)
        static let tagline = Font.system(.caption, design: .rounded).weight(.medium)
        static let title = Font.system(.title2, design: .rounded).weight(.semibold)
        static let headline = Font.system(.headline, design: .rounded)
        static let body = Font.system(.body)
        static let caption = Font.system(.caption)
        static let mono = Font.system(.caption, design: .monospaced)
        static let sectionLabel = Font.system(.caption, design: .rounded).weight(.semibold)
    }
}

struct PASidebarBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            LinearGradient(
                colors: [PathAtlasDesign.Colors.sidebarGradientTop, PathAtlasDesign.Colors.sidebarGradientBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            Color(nsColor: .windowBackgroundColor)
        }
    }
}

struct PAContentBackground: View {
    var body: some View {
        Color(nsColor: .windowBackgroundColor)
            .overlay {
                LinearGradient(
                    colors: [PathAtlasDesign.accent.opacity(0.04), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
    }
}
