import SwiftUI

struct HomeProfileCard: View {
    let status: HomeProfileStatus
    var onPreviewUpdate: () -> Void
    var onReconnect: () -> Void
    var onOpenBackupSync: () -> Void

    var body: some View {
        PACard(prominent: true) {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(status.profile.name)
                            .font(PathAtlasDesign.Typography.headline)
                        connectionBadge
                    }
                    Spacer()
                    if status.profile.verifySHA256 {
                        PAStatusBadge(text: "Verify on", style: .neutral)
                    }
                }

                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                    Label {
                        Text(status.profile.sourcePath)
                            .font(PathAtlasDesign.Typography.mono)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } icon: {
                        Image(systemName: "folder.fill")
                            .foregroundStyle(PathAtlasDesign.accent)
                    }
                    if !status.sourceExists {
                        Text("Source is not available")
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(PathAtlasDesign.Semantic.statusWarning)
                    }

                    Label {
                        Text(destinationLabel)
                            .font(PathAtlasDesign.Typography.mono)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } icon: {
                        Image(systemName: "externaldrive.fill")
                            .foregroundStyle(PathAtlasDesign.accent)
                    }
                }
                .font(PathAtlasDesign.Typography.caption)

                runStatusRow

                if let preview = status.freshPreview {
                    HStack(spacing: PathAtlasDesign.Spacing.md) {
                        Text("Last preview: \(preview.newCount) new · \(preview.changedCount) updated")
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Preview from \(preview.builtAt.formatted(date: .omitted, time: .shortened)), \(preview.newCount) new, \(preview.changedCount) updated")
                }

                HStack {
                    if case .disconnected = status.destinationConnection {
                        Button("Reconnect", action: onReconnect)
                            .buttonStyle(PASecondaryButtonStyle())
                    } else if case .needsTrustConfirmation = status.destinationConnection {
                        Button("Confirm in Backup & Sync", action: onOpenBackupSync)
                            .buttonStyle(PASecondaryButtonStyle())
                    }
                    Spacer()
                    Button("Preview update", action: onPreviewUpdate)
                        .buttonStyle(PAPrimaryButtonStyle())
                        .disabled(!status.sourceExists || status.destinationConnection == .disconnected)
                    Button("Manage") { onOpenBackupSync() }
                        .buttonStyle(PASecondaryButtonStyle())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var connectionBadge: some View {
        switch status.destinationConnection {
        case .connected:
            PAStatusBadge(text: "Connected", style: .success)
        case .disconnected:
            PAStatusBadge(text: "Not connected", style: .warning)
        case .needsTrustConfirmation:
            PAStatusBadge(text: "Confirm drive", style: .warning)
        }
    }

    private var destinationLabel: String {
        switch status.destinationConnection {
        case .connected(let name):
            if let name, let free = status.destinationFreeBytes {
                return "\(status.profile.destinationPath) · \(name) · \(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) free"
            }
            return status.profile.destinationPath
        case .disconnected, .needsTrustConfirmation:
            return status.profile.destinationPath
        }
    }

    @ViewBuilder
    private var runStatusRow: some View {
        if let completed = status.profile.lastCompletedAt, status.profile.lastRunStatus == .success {
            Label(
                "Last success: \(completed.formatted(date: .abbreviated, time: .shortened))",
                systemImage: "checkmark.circle.fill"
            )
            .font(PathAtlasDesign.Typography.caption)
            .foregroundStyle(PathAtlasDesign.Semantic.statusSuccess)
        } else if status.profile.lastRunStatus == .incomplete || status.profile.lastRunStatus == .cancelled {
            Label("Last run did not finish", systemImage: "exclamationmark.arrow.circlepath")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(PathAtlasDesign.Semantic.statusWarning)
        } else if status.profile.lastRunStatus == .failed {
            Label("Last run failed", systemImage: "xmark.circle")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(PathAtlasDesign.Semantic.statusError)
        }
    }
}