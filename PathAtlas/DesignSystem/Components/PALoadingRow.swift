import SwiftUI

struct PALoadingRow: View {
    let title: String
    var progress: Double?

    var body: some View {
        HStack(spacing: PathAtlasDesign.Spacing.sm) {
            if let progress {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 120)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
            Text(title)
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
    }
}
