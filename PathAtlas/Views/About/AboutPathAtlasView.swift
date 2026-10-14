import SwiftUI

struct AboutPathAtlasView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: PathAtlasDesign.Spacing.md) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)

            Text("PathAtlas")
                .font(PathAtlasDesign.Typography.title)

            Text("Version \(BuildInfo.marketingVersion) (\(BuildInfo.buildNumber))")
                .font(PathAtlasDesign.Typography.body)

            VStack(spacing: PathAtlasDesign.Spacing.xxs) {
                Text("Build ID")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                Text(BuildInfo.buildIdentifier)
                    .font(PathAtlasDesign.Typography.mono)
                    .textSelection(.enabled)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 2) {
                LabeledContent("Git commit") {
                    Text(BuildInfo.gitCommit).font(PathAtlasDesign.Typography.mono)
                }
                LabeledContent("Built (UTC)") {
                    Text(BuildInfo.builtAtUTC).font(PathAtlasDesign.Typography.mono)
                }
            }
            .font(PathAtlasDesign.Typography.caption)

            Text("Read-only local filesystem analysis. No telemetry.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("OK") { dismiss() }
                .keyboardShortcut(.defaultAction)
        }
        .padding(PathAtlasDesign.Spacing.xl)
        .frame(width: 380)
    }
}
