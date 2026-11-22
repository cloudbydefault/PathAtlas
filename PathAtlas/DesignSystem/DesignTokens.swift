import SwiftUI

enum PathAtlasDesign {
    static let accent = Color("AccentColor", bundle: .main)

    enum Semantic {
        static let statusSuccess = Color.green
        static let statusWarning = Color.orange
        static let statusError = Color.red
    }

    enum Colors {
        static let sidebarGradientTop = Color(nsColor: .windowBackgroundColor)
        static let sidebarGradientBottom = Color(nsColor: .controlBackgroundColor)
        static let sidebarSelection = accent.opacity(0.14)
        static let cardFill = Color(nsColor: .controlBackgroundColor).opacity(0.65)
        static let cardStroke = Color.primary.opacity(0.08)
        static let toolbarFill = Color(nsColor: .windowBackgroundColor).opacity(0.92)
        static let explorerTreeBackground = Color(nsColor: .textBackgroundColor).opacity(0.35)
        static let selectionTint = accent.opacity(0.14)
        static let sidebarPrimaryText = Color.primary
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
        static let appTitle = Font.system(size: 17, weight: .bold, design: .rounded)
        static let tagline = Font.system(size: 12, weight: .medium, design: .rounded)
        static let title = Font.system(size: 22, weight: .semibold, design: .rounded)
        static let headline = Font.system(size: 15, weight: .semibold, design: .rounded)
        static let body = Font.system(size: 14)
        static let callout = Font.system(size: 13)
        static let caption = Font.system(size: 12)
        static let sidebarNav = Font.system(size: 14, weight: .medium)
        static let mono = Font.system(.caption, design: .monospaced)
        static let sectionLabel = Font.system(size: 11, weight: .semibold, design: .rounded)
    }
}

struct PASidebarBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(
            colors: [
                PathAtlasDesign.Colors.sidebarGradientTop,
                PathAtlasDesign.Colors.sidebarGradientBottom.opacity(colorScheme == .dark ? 1 : 0.6)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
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
