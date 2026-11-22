import SwiftUI

struct DashboardHomeView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var snapshot: DashboardSnapshot = .empty
    @State private var profileStatuses: [HomeProfileStatus] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                header
                PAStorageCapacityCard(
                    title: "This Mac",
                    symbol: "desktopcomputer",
                    volume: snapshot.macVolume,
                    statusBadge: snapshot.macVolume.isReadable ? "Available" : nil,
                    statusStyle: .success,
                    footnote: snapshot.macVolume.volumeName.map { "Volume “\($0)”" }
                )
                lowSpaceBanner
                archiveProfilesSection
                MyFoldersSection()
                quickActions
                recentActivity
            }
            .padding(PathAtlasDesign.Spacing.lg)
            .frame(maxWidth: 1200, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(PAContentBackground())
        .task(id: refreshToken) {
            refreshContent()
        }
    }

    private var refreshToken: String {
        let ids = workspaceModel.backupProfiles.map(\.id.uuidString).joined(separator: ",")
        let fresh = workspaceModel.backupStudio.previewFreshness?.builtAt.timeIntervalSince1970 ?? 0
        return "\(ids)-\(workspaceModel.roots.count)-\(fresh)-\(workspaceModel.backupStudio.phase)"
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            Text("Welcome back")
                .font(PathAtlasDesign.Typography.appTitle)
                .accessibilityAddTraits(.isHeader)
            Text("See how much space you have, run archive updates, and open your standard folders when you're ready.")
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var lowSpaceBanner: some View {
        if let free = snapshot.macVolume.availableBytes, free < 15 * 1024 * 1024 * 1024, snapshot.macVolume.isReadable {
            PACard {
                HStack(alignment: .top, spacing: PathAtlasDesign.Spacing.md) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(PathAtlasDesign.Semantic.statusWarning)
                        .font(.title2)
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                        Text("Storage is getting low")
                            .font(PathAtlasDesign.Typography.headline)
                        Text("About \(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) free on this Mac.")
                            .font(PathAtlasDesign.Typography.body)
                            .foregroundStyle(.secondary)
                        Button("Open Storage Manager") {
                            workspaceModel.selectedSection = .storage
                        }
                        .buttonStyle(PASecondaryButtonStyle())
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var archiveProfilesSection: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            Text("Archive profiles")
                .font(PathAtlasDesign.Typography.headline)
            if profileStatuses.isEmpty {
                PACard(prominent: true) {
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
                        Label("No archive profiles yet", systemImage: "externaldrive.badge.plus")
                            .font(PathAtlasDesign.Typography.headline)
                        Text("Save a profile in Backup & Sync after choosing a source and destination. Then you can preview updates from here in one step.")
                            .font(PathAtlasDesign.Typography.body)
                            .foregroundStyle(.secondary)
                        Button("Set up Backup & Sync") {
                            workspaceModel.selectedSection = .backupSync
                        }
                        .buttonStyle(PAPrimaryButtonStyle())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                LazyVStack(spacing: PathAtlasDesign.Spacing.md) {
                    ForEach(profileStatuses) { status in
                        HomeProfileCard(
                            status: status,
                            onPreviewUpdate: {
                                Task { await workspaceModel.beginHomePreviewArchiveUpdate(profileID: status.profile.id) }
                            },
                            onReconnect: {
                                workspaceModel.reconnectProfileDestination(profileID: status.profile.id)
                                refreshContent()
                            },
                            onOpenBackupSync: {
                                workspaceModel.selectBackupProfile(status.profile.id)
                                workspaceModel.selectedSection = .backupSync
                            }
                        )
                    }
                }
            }
        }
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            Text("Quick actions")
                .font(PathAtlasDesign.Typography.headline)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 240, maximum: 360))],
                spacing: PathAtlasDesign.Spacing.md
            ) {
                PAQuickActionCard(
                    title: "Explore folder",
                    subtitle: "Browse and export folder inventories",
                    symbol: "folder.badge.plus"
                ) {
                    workspaceModel.selectedSection = .explorer
                }
                PAQuickActionCard(
                    title: "Storage manager",
                    subtitle: "See largest items in analyzed folders",
                    symbol: "chart.pie"
                ) {
                    workspaceModel.selectedSection = .storage
                }
                PAQuickActionCard(
                    title: "History & reports",
                    subtitle: "Archive versions, changes and exports",
                    symbol: "clock.arrow.circlepath"
                ) {
                    workspaceModel.openHistory()
                }
                if let firstProfile = workspaceModel.backupProfiles.first {
                    PAQuickActionCard(
                        title: "Preview archive update",
                        subtitle: "For “\(firstProfile.name)”",
                        symbol: "doc.text.magnifyingglass"
                    ) {
                        Task { await workspaceModel.beginHomePreviewArchiveUpdate(profileID: firstProfile.id) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var recentActivity: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            Text("Recent activity")
                .font(PathAtlasDesign.Typography.headline)
            if snapshot.activity.isEmpty {
                Text("Completed backups and analyzed folders appear here.")
                    .font(PathAtlasDesign.Typography.body)
                    .foregroundStyle(.secondary)
            } else {
                PACard {
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                        ForEach(snapshot.activity) { item in
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(PathAtlasDesign.Typography.body)
                                    Text(item.subtitle)
                                        .font(PathAtlasDesign.Typography.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: item.symbolName)
                                    .foregroundStyle(PathAtlasDesign.accent)
                            }
                            if item.id != snapshot.activity.last?.id {
                                Divider()
                            }
                        }
                    }
                }
            }
        }
    }

    private func refreshContent() {
        let mac = VolumeCapacityReader.readMacHomeVolume()
        let studio = workspaceModel.backupStudio
        let archivePath = workspaceModel.selectedBackupProfileID
            .flatMap { id in workspaceModel.backupProfiles.first { $0.id == id }?.destinationPath }
            ?? studio.destinationPath
        snapshot = DashboardSnapshotBuilder.build(
            macVolume: mac,
            archiveDestinationPath: archivePath,
            backupPhase: studio.phase,
            backupPlan: .empty,
            roots: workspaceModel.roots,
            profileActivities: workspaceModel.backupProfiles
        )
        profileStatuses = HomeDashboardBuilder.profileStatuses(
            profiles: workspaceModel.backupProfiles,
            previewFreshness: studio.previewFreshness,
            currentPlan: studio.plan
        )
    }
}