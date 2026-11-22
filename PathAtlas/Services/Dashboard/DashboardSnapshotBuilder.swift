import Foundation

enum DashboardSnapshotBuilder: Sendable {
    static func build(
        macVolume: VolumeCapacityInfo,
        archiveDestinationPath: String,
        backupPhase: BackupJobPhase,
        backupPlan: BackupPlan,
        roots: [WorkspaceRootState],
        profileActivities: [BackupProfile] = [],
        fileManager: FileManager = .default
    ) -> DashboardSnapshot {
        let archiveURL: URL? = archiveDestinationPath.isEmpty
            ? nil
            : URL(fileURLWithPath: archiveDestinationPath, isDirectory: true)

        let archiveVolume: VolumeCapacityInfo
        let connection: ArchiveConnectionStatus
        var lastCompleted: Date?
        var incomplete = false
        var sourceCount = 0

        if let archiveURL {
            if fileManager.fileExists(atPath: archiveURL.path) {
                archiveVolume = VolumeCapacityReader.read(for: archiveURL, fileManager: fileManager)
                if archiveVolume.isReadable {
                    connection = .connected
                } else {
                    connection = .notConnected(path: archiveDestinationPath)
                }
                let studio = BackupPathSafety.studioRoot(under: archiveURL)
                if let catalog = try? BackupManifestStore.loadCatalog(studioRoot: studio, fileManager: fileManager) {
                    sourceCount = catalog.sources.count
                    let completedDates = catalog.sources.flatMap(\.versions)
                        .filter(\.isComplete)
                        .compactMap(\.completedAt)
                    lastCompleted = completedDates.max()
                    for source in catalog.sources {
                        if (try? BackupManifestStore.findResumableVersion(
                            studioRoot: studio,
                            sourceKey: source.sourceKey,
                            fileManager: fileManager
                        )) != nil {
                            incomplete = true
                            break
                        }
                    }
                }
            } else {
                archiveVolume = VolumeCapacityInfo(volumeName: nil, totalBytes: nil, availableBytes: nil, isReadable: false)
                connection = .notConnected(path: archiveDestinationPath)
            }
        } else {
            archiveVolume = VolumeCapacityInfo(volumeName: nil, totalBytes: nil, availableBytes: nil, isReadable: false)
            connection = .notConfigured
        }

        let archiveSummary = ArchiveStatusSummary(
            connection: connection,
            volume: archiveVolume,
            lastCompletedArchiveAt: lastCompleted,
            hasIncompleteBackup: incomplete,
            sourceCount: sourceCount
        )

        let backupActivity: DashboardBackupActivity = {
            switch backupPhase {
            case .running:
                return .running
            case .failed(let message):
                return .needsAttention(message: message)
            case .completed:
                if let lastCompleted {
                    return .lastSuccess(lastCompleted)
                }
                return .idle
            case .cancelled:
                return .needsAttention(message: "The last archive update was cancelled.")
            default:
                if incomplete {
                    return .needsAttention(message: "An archive update did not finish. You can resume in Backup & Sync.")
                }
                if let lastCompleted {
                    return .lastSuccess(lastCompleted)
                }
                return .idle
            }
        }()

        let analyzed = roots.filter { $0.scanPhase == .completed }.count

        var activity: [DashboardActivityItem] = []
        for profile in profileActivities.sorted(by: { ($0.lastCompletedAt ?? .distantPast) > ($1.lastCompletedAt ?? .distantPast) }).prefix(4) {
            let subtitle: String = {
                if let date = profile.lastCompletedAt {
                    return "Last success \(date.formatted(date: .abbreviated, time: .shortened))"
                }
                switch profile.lastRunStatus {
                case .incomplete, .cancelled: return "Last run incomplete"
                case .failed: return "Last run failed"
                default: return "No completed run yet"
                }
            }()
            activity.append(DashboardActivityItem(
                id: profile.id.uuidString,
                title: profile.name,
                subtitle: subtitle,
                symbolName: "arrow.triangle.2.circlepath"
            ))
        }
        for root in roots where root.scanPhase == .completed {
            activity.append(DashboardActivityItem(
                id: root.id.uuidString,
                title: "Analyzed “\(root.record.displayName)”",
                subtitle: "Ready in Explorer",
                symbolName: "doc.text.magnifyingglass"
            ))
        }
        if let lastCompleted {
            activity.insert(
                DashboardActivityItem(
                    id: "archive-last",
                    title: "Archive update completed",
                    subtitle: lastCompleted.formatted(date: .abbreviated, time: .shortened),
                    symbolName: "externaldrive.fill.badge.checkmark"
                ),
                at: 0
            )
        }
        if incomplete {
            activity.insert(
                DashboardActivityItem(
                    id: "archive-incomplete",
                    title: "Archive update needs attention",
                    subtitle: "Open Backup & Sync to resume",
                    symbolName: "exclamationmark.arrow.circlepath"
                ),
                at: 0
            )
        }

        return DashboardSnapshot(
            macVolume: macVolume,
            archive: archiveSummary,
            backupActivity: backupActivity,
            pendingPreviewAvailable: false,
            pendingNew: 0,
            pendingChanged: 0,
            analyzedRootCount: analyzed,
            activity: Array(activity.prefix(8))
        )
    }
}