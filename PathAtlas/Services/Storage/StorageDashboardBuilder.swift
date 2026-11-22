import Foundation

enum StorageDashboardBuilder: Sendable {
    static func build(
        roots: [WorkspaceRootState],
        readyIDs: Set<UUID>,
        workspaceStats: WorkspaceAggregateStats,
        indexStore: IndexDatabaseLookup,
        fileManager: FileManager = .default
    ) async throws -> StorageDashboardSnapshot {
        let macVolume = VolumeCapacityReader.readMacHomeVolume(fileManager: fileManager)
        let mounts = MountedVolumeDiscovery.list(fileManager: fileManager)

        var disclaimers = [
            "Indexed sizes sum logical file metadata from folders you analyzed. They are not a complete picture of the whole volume.",
            "Logical size may exceed recoverable space (APFS clones, hard links, sparse files, shared packages).",
            "Moving items to Trash uses estimated logical size; freed disk space may differ."
        ]

        let incompleteRootCount = roots.filter { !readyIDs.contains($0.id) || $0.scanPhase != .completed }.count
        let analyzedRootCount = roots.filter { readyIDs.contains($0.id) && $0.scanPhase == .completed }.count

        if incompleteRootCount > 0 {
            disclaimers.append("\(incompleteRootCount) workspace folder(s) are not fully indexed — totals may change after scanning.")
        }

        let volumeMap = indexedBytesByMount(roots: roots, readyIDs: readyIDs, mounts: mounts)

        var volumeBreakdowns: [StorageVolumeBreakdown] = []
        for mount in mounts {
            let indexed = volumeMap[mount.mountPath] ?? (logical: 0, allocated: 0, files: 0, roots: 0, lastScan: nil, complete: true)
            volumeBreakdowns.append(
                StorageVolumeBreakdown(
                    mountPath: mount.mountPath,
                    volumeName: mount.volumeName,
                    capacity: mount.capacity,
                    indexedLogicalBytes: indexed.logical,
                    indexedAllocatedBytes: indexed.allocated,
                    indexedFileCount: indexed.files,
                    analyzedFolderCount: indexed.roots,
                    lastScannedAt: indexed.lastScan,
                    allScansComplete: indexed.complete
                )
            )
        }

        let (largestFiles, filesMeta) = try await StorageWorkspaceQueries.mergeLargestFiles(
            roots: roots,
            indexStore: indexStore,
            readyIDs: readyIDs
        )
        let (largestFolders, foldersMeta) = try await StorageWorkspaceQueries.mergeLargestFolders(
            roots: roots,
            indexStore: indexStore,
            readyIDs: readyIDs
        )
        let (applications, appsMeta) = try await StorageWorkspaceQueries.mergeApplicationBundles(
            roots: roots,
            indexStore: indexStore,
            readyIDs: readyIDs
        )

        let categories = workspaceStats.extensionDistribution.map {
            StorageCategoryRow(
                key: $0.extensionKey,
                label: $0.extensionKey == "(none)" ? "No extension" : ".\($0.extensionKey)",
                fileCount: $0.fileCount,
                logicalBytes: $0.logicalBytes,
                allocatedBytes: $0.allocatedBytes
            )
        }

        return StorageDashboardSnapshot(
            builtAt: Date(),
            macVolume: macVolume,
            volumeBreakdowns: volumeBreakdowns,
            workspaceStats: workspaceStats,
            largestFiles: largestFiles,
            largestFilesMeta: filesMeta,
            largestFolders: largestFolders,
            largestFoldersMeta: foldersMeta,
            applicationBundles: applications,
            applicationsMeta: appsMeta,
            categories: categories,
            disclaimers: disclaimers,
            incompleteRootCount: incompleteRootCount,
            analyzedRootCount: analyzedRootCount
        )
    }

    private static func indexedBytesByMount(
        roots: [WorkspaceRootState],
        readyIDs: Set<UUID>,
        mounts: [MountedVolumeSummary]
    ) -> [String: (logical: Int64, allocated: Int64, files: Int, roots: Int, lastScan: Date?, complete: Bool)] {
        var map: [String: (Int64, Int64, Int, Int, Date?, Bool)] = [:]
        let sortedMounts = mounts.sorted { $0.mountPath.count > $1.mountPath.count }

        for root in roots where readyIDs.contains(root.id) {
            guard let path = root.resolvedPath else { continue }
            let normalized = PathUtilities.normalizedPath(path)
            guard let mount = sortedMounts.first(where: { PathUtilities.path(normalized, isContainedIn: $0.mountPath) }) else {
                continue
            }
            var entry = map[mount.mountPath] ?? (0, 0, 0, 0, nil, true)
            entry.0 += root.inventory.logicalByteTotal
            entry.1 += root.inventory.allocatedByteTotal
            entry.2 += root.inventory.fileCount
            entry.3 += 1
            if let scanned = root.inventory.scannedAt {
                if let existing = entry.4 {
                    entry.4 = max(existing, scanned)
                } else {
                    entry.4 = scanned
                }
            }
            if root.scanPhase != .completed {
                entry.5 = false
            }
            map[mount.mountPath] = entry
        }
        return map
    }
}