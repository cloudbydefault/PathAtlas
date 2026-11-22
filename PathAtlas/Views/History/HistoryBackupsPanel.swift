import SwiftUI

struct HistoryBackupsPanel: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var browseContext: BrowseContext?
    @State private var restoreContext: RestoreContext?

    struct BrowseContext: Identifiable {
        let id = UUID()
        let profile: BackupProfile
        let source: BackupSourceRecord
        let version: BackupVersionRecord
        let detail: BackupVersionDetail
        let manifest: BackupManifest
    }

    struct RestoreContext: Identifiable {
        let id = UUID()
        let profile: BackupProfile
        let sourceKey: String
        let version: Int
        let detail: BackupVersionDetail
        let selectedPaths: Set<String>?
        let entireVersion: Bool
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                archiveVsTimelineNote

                if workspaceModel.backupProfiles.isEmpty {
                    PAEmptyStateView(
                        symbolName: "externaldrive.badge.plus",
                        title: "No saved backup profiles",
                        message: "Create a profile in Backup & Sync to track archive versions here.",
                        actionTitle: "Open Backup & Sync"
                    ) {
                        workspaceModel.selectedSection = .backupSync
                    }
                } else {
                    ForEach(workspaceModel.backupProfiles) { profile in
                        profileCard(profile)
                    }
                }
            }
            .padding(PathAtlasDesign.Spacing.lg)
        }
        .onAppear { workspaceModel.backupStudio.refreshCatalog() }
        .sheet(item: $browseContext) { ctx in
            HistoryVersionBrowserSheet(
                profile: ctx.profile,
                detail: ctx.detail,
                entries: BackupArchiveHistoryService.listEntries(manifest: ctx.manifest),
                onRestoreSelection: { paths, entire in
                    browseContext = nil
                    restoreContext = RestoreContext(
                        profile: ctx.profile,
                        sourceKey: ctx.source.sourceKey,
                        version: ctx.version.version,
                        detail: ctx.detail,
                        selectedPaths: paths,
                        entireVersion: entire
                    )
                }
            )
        }
        .sheet(item: $restoreContext) { ctx in
            HistoryRestoreConfirmationSheet(
                profile: ctx.profile,
                detail: ctx.detail,
                selectedPaths: ctx.selectedPaths,
                restoreEntireVersion: ctx.entireVersion
            )
        }
    }

    private var archiveVsTimelineNote: some View {
        PACard {
            Label {
                Text("Archive backups keep real file contents you can restore. Structure timeline snapshots only remember past index metadata.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            } icon: {
                Image(systemName: "archivebox.fill")
                    .foregroundStyle(PathAtlasDesign.accent)
            }
        }
    }

    @ViewBuilder
    private func profileCard(_ profile: BackupProfile) -> some View {
        let destExists = FileManager.default.fileExists(atPath: profile.destinationPath)
        let catalog = workspaceModel.catalogForProfile(profile)
        let studio = BackupPathSafety.studioRoot(under: URL(fileURLWithPath: profile.destinationPath, isDirectory: true))

        PACard(prominent: true) {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
                HStack {
                    Text(profile.name)
                        .font(PathAtlasDesign.Typography.headline)
                    Spacer()
                    PAStatusBadge(
                        text: destExists ? "Archive connected" : "Archive offline",
                        style: destExists ? .success : .warning
                    )
                }
                LabeledContent("Source", value: profile.sourcePath)
                    .font(PathAtlasDesign.Typography.caption)
                LabeledContent("Archive", value: profile.destinationPath)
                    .font(PathAtlasDesign.Typography.caption)

                if !destExists {
                    Text("History is shown from the last known catalog. Reconnect the archive to verify files or restore.")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }

                if catalog.sources.isEmpty {
                    Text("No completed archive versions for this profile yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(catalog.sources) { source in
                        sourceSection(profile: profile, source: source, studio: studio, offline: !destExists)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func sourceSection(
        profile: BackupProfile,
        source: BackupSourceRecord,
        studio: URL,
        offline: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            Text(source.displayName)
                .font(PathAtlasDesign.Typography.headline)
            let complete = source.versions.filter(\.isComplete)
            let incomplete = source.versions.filter { !$0.isComplete }
            ForEach(complete.sorted { $0.version > $1.version }) { version in
                versionRow(profile: profile, source: source, version: version, studio: studio, offline: offline)
            }
            if !incomplete.isEmpty {
                Text("Interrupted versions")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.orange)
                ForEach(incomplete) { version in
                    HStack {
                        Text("Version \(version.version) — incomplete")
                        Spacer()
                        Text(version.createdAt.formatted(date: .abbreviated, time: .shortened))
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func versionRow(
        profile: BackupProfile,
        source: BackupSourceRecord,
        version: BackupVersionRecord,
        studio: URL,
        offline: Bool
    ) -> some View {
        let detail = BackupArchiveHistoryService.loadVersionDetail(studioRoot: studio, source: source, version: version)
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Version \(version.version)")
                    .font(PathAtlasDesign.Typography.headline)
                Text(version.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                if let detail {
                    Text("New \(detail.stats.newCount) · Changed \(detail.stats.changedCount) · Unchanged \(detail.stats.unchangedCount)")
                        .font(PathAtlasDesign.Typography.caption)
                    Text(ByteFormatting.string(for: detail.stats.storedLogicalBytes))
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                    if detail.stats.entriesWithDigest > 0 {
                        Text("\(detail.stats.entriesWithDigest) entries include SHA-256 in catalog")
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.tertiary)
                    }
                    Text(detail.restorability.summary)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(
                            detail.restorability.isRestorable && !offline
                                ? Color.secondary
                                : Color.orange
                        )
                }
            }
            Spacer()
            VStack(spacing: PathAtlasDesign.Spacing.xs) {
                Button("Browse…") {
                    openBrowse(profile: profile, source: source, version: version, studio: studio)
                }
                .disabled(detail == nil)
                Button("Restore…") {
                    guard let detail else { return }
                    restoreContext = RestoreContext(
                        profile: profile,
                        sourceKey: source.sourceKey,
                        version: version.version,
                        detail: detail,
                        selectedPaths: nil,
                        entireVersion: true
                    )
                }
                .buttonStyle(.borderedProminent)
                .disabled(!(detail?.restorability.isRestorable ?? false) || offline)
            }
        }
        .padding(.vertical, PathAtlasDesign.Spacing.xs)
    }

    private func openBrowse(profile: BackupProfile, source: BackupSourceRecord, version: BackupVersionRecord, studio: URL) {
        let versionDir = BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: source.sourceKey, version: version.version)
        guard let manifest = try? BackupManifestStore.loadManifest(versionDir: versionDir),
              let detail = BackupArchiveHistoryService.loadVersionDetail(studioRoot: studio, source: source, version: version) else {
            return
        }
        browseContext = BrowseContext(profile: profile, source: source, version: version, detail: detail, manifest: manifest)
    }
}