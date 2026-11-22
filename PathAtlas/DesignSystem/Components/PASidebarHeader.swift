import SwiftUI

struct PASidebarHeader: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            HStack(spacing: PathAtlasDesign.Spacing.sm) {
                Image("BrandMark")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("PathAtlas")
                        .font(PathAtlasDesign.Typography.appTitle)
                    Text("Your Mac, understood")
                        .font(PathAtlasDesign.Typography.tagline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, PathAtlasDesign.Spacing.sm)
        .padding(.top, PathAtlasDesign.Spacing.sm)
        .padding(.bottom, PathAtlasDesign.Spacing.xs)
    }
}
