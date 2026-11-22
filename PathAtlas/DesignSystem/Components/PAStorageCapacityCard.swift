import SwiftUI

struct PAStorageCapacityCard: View {
    let title: String
    let symbol: String
    let volume: VolumeCapacityInfo
  var statusBadge: String?
    var statusStyle: PAStatusBadge.Style = .neutral
    var footnote: String?

    var body: some View {
        PACard(prominent: true) {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
                HStack(alignment: .top) {
                    Label(title, systemImage: symbol)
                        .font(PathAtlasDesign.Typography.headline)
                    Spacer()
                    if let statusBadge {
                        PAStatusBadge(text: statusBadge, style: statusStyle)
                    }
                }

                if volume.isReadable, let fraction = volume.usedFraction {
                    HStack(alignment: .center, spacing: PathAtlasDesign.Spacing.lg) {
                        PAStorageRing(fraction: fraction)
                            .frame(width: 72, height: 72)
                            .accessibilityValue(Text("\(Int(fraction * 100)) percent used"))

                        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                            if let name = volume.volumeName {
                                Text(name)
                                    .font(PathAtlasDesign.Typography.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if let used = volume.usedBytes, let total = volume.totalBytes {
                                Text("\(ByteCountFormatter.string(fromByteCount: used, countStyle: .file)) used")
                                    .font(PathAtlasDesign.Typography.title)
                                    .monospacedDigit()
                                Text("\(ByteCountFormatter.string(fromByteCount: total - used, countStyle: .file)) free of \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))")
                                    .font(PathAtlasDesign.Typography.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    Text(footnote ?? "Capacity information isn’t available right now.")
                        .font(PathAtlasDesign.Typography.body)
                        .foregroundStyle(.secondary)
                }

                if let footnote, volume.isReadable {
                    Text(footnote)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct PAStorageRing: View {
    let fraction: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(PathAtlasDesign.Colors.cardStroke, lineWidth: 8)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(
                    ringColor,
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Text("\(Int(fraction * 100))%")
                .font(PathAtlasDesign.Typography.caption.weight(.semibold))
                .monospacedDigit()
        }
    }

    private var ringColor: Color {
        if fraction > 0.9 { return PathAtlasDesign.Semantic.statusWarning }
        return PathAtlasDesign.accent
    }
}