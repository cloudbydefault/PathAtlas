import SwiftUI

private func formatDuration(_ seconds: TimeInterval) -> String {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = [.hour, .minute, .second]
    formatter.unitsStyle = .abbreviated
    return formatter.string(from: seconds) ?? "\(Int(seconds))s"
}

struct BackupProgressView: View {
    let summary: BackupJobSummary
    var cancelled: Bool = false
    var showTiming: Bool = true

    private var byteFormatter: ByteCountFormatter {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f
    }

    var body: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text(cancelled ? "Cancelled" : "Summary")
                    .font(PathAtlasDesign.Typography.headline)
                LabeledContent("Copied files", value: "\(summary.copiedFiles)")
                LabeledContent("Data transferred", value: byteFormatter.string(fromByteCount: summary.copiedBytes))
                LabeledContent("Skipped", value: "\(summary.skippedFiles)")
                LabeledContent("Verified", value: "\(summary.verifiedFiles)")
                LabeledContent("Failed", value: "\(summary.failedFiles)")
                if showTiming, let duration = summary.duration {
                    LabeledContent("Duration", value: formatDuration(duration))
                }
                if showTiming, let speed = summary.bytesPerSecond {
                    LabeledContent("Average speed", value: "\(byteFormatter.string(fromByteCount: Int64(speed)))/s")
                }
                if let path = summary.currentPath, !path.isEmpty {
                    LabeledContent("Last file") {
                        Text(path)
                            .font(PathAtlasDesign.Typography.mono)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                if !summary.errors.isEmpty {
                    ForEach(summary.errors.prefix(5), id: \.self) { err in
                        Text(err).font(PathAtlasDesign.Typography.caption).foregroundStyle(.red)
                    }
                }
            }
        }
    }
}

struct BackupFolderSelectionCard: View {
    let title: String
    let symbol: String
    let path: String
    let volume: VolumeCapacityInfo?
    var badge: String?
    var badgeStyle: PAStatusBadge.Style = .neutral

    var body: some View {
        PACard(prominent: true) {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                HStack {
                    Label(title, systemImage: symbol)
                        .font(PathAtlasDesign.Typography.headline)
                    Spacer()
                    if let badge {
                        PAStatusBadge(text: badge, style: badgeStyle)
                    }
                }
                if path.isEmpty {
                    Text("Choose a folder to continue")
                        .font(PathAtlasDesign.Typography.body)
                        .foregroundStyle(.secondary)
                } else {
                    Text(path)
                        .font(PathAtlasDesign.Typography.callout)
                        .lineLimit(3)
                        .truncationMode(.middle)
                }
                if let volume, volume.isReadable, let total = volume.totalBytes, let free = volume.availableBytes {
                    Text("\(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) free of \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct BackupWorkflowStepper: View {
    let current: BackupSyncWorkflowStep

    var body: some View {
        HStack(spacing: PathAtlasDesign.Spacing.xs) {
            ForEach(BackupSyncWorkflowStep.allCases) { step in
                if step.rawValue > 1 {
                    Capsule()
                        .fill(step.rawValue <= current.rawValue ? PathAtlasDesign.accent : Color.primary.opacity(0.15))
                        .frame(height: 2)
                        .frame(maxWidth: 28)
                }
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(step == current ? PathAtlasDesign.accent : Color.primary.opacity(step.rawValue < current.rawValue ? 0.2 : 0.08))
                            .frame(width: 28, height: 28)
                        Text("\(step.rawValue)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(step == current ? Color.white : .secondary)
                    }
                    Text(step.title)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(step == current ? .primary : .secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(minWidth: 64)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Step \(step.rawValue), \(step.title)")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, PathAtlasDesign.Spacing.sm)
    }
}