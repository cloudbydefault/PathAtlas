import Foundation

enum WorkspaceAggregateCalculator {
    /// Assigns each absolute file path to the most specific workspace root path that contains it.
    static func preferredRootID(for absolutePath: String, roots: [(id: UUID, path: String)]) -> UUID? {
        let normalizedFile = PathUtilities.normalizedPath(absolutePath)
        let candidates = roots.filter { PathUtilities.path(normalizedFile, isContainedIn: $0.path) }
        return candidates.max(by: { $0.path.count < $1.path.count })?.id
    }

    static func compute(
        roots: [WorkspaceRootState],
        indexStore: IndexStore
    ) async throws -> WorkspaceAggregateStats {
        let availableRoots = roots.filter { $0.availability == .available && $0.scanPhase == .completed }
        let rootPaths: [(id: UUID, path: String, name: String)] = availableRoots.compactMap { root in
            guard let path = root.resolvedPath else { return nil }
            return (root.id, PathUtilities.normalizedPath(path), root.record.displayName)
        }

        var stats = WorkspaceAggregateStats()
        var extensionMap: [String: (count: Int, logical: Int64, allocated: Int64)] = [:]
        var seenPaths = Set<String>()
        var excluded = 0
        var largest: [LargestFolderRow] = []

        for root in availableRoots {
            let db = try await indexStore.database(for: root.id)
            let summary = try await db.inventorySummary()

            stats.rootBreakdowns.append(RootBreakdownRow(
                id: root.id,
                displayName: root.record.displayName,
                path: root.resolvedPath ?? "—",
                fileCount: summary.fileCount,
                directoryCount: summary.directoryCount,
                logicalBytes: summary.logicalByteTotal,
                allocatedBytes: summary.allocatedByteTotal,
                contributesToWorkspaceTotal: true,
                overlapNote: root.overlapWarning
            ))

            largest.append(contentsOf: try await db.largestDirectories(limit: 8))

            let files = try await db.allFilePaths()
            for file in files {
                let path = PathUtilities.normalizedPath(file.absolutePath)
                guard let owner = preferredRootID(for: path, roots: rootPaths.map { ($0.id, $0.path) }) else {
                    continue
                }
                if owner != root.id {
                    excluded += 1
                    continue
                }
                if seenPaths.contains(path) {
                    excluded += 1
                    continue
                }
                seenPaths.insert(path)
                stats.totalFiles += 1
                stats.totalLogicalBytes += file.logicalSize
                stats.totalAllocatedBytes += file.allocatedSize

                var bucket = extensionMap[file.extensionKey] ?? (0, 0, 0)
                bucket.count += 1
                bucket.logical += file.logicalSize
                bucket.allocated += file.allocatedSize
                extensionMap[file.extensionKey] = bucket
            }
        }

        stats.deduplicatedPathCount = seenPaths.count
        stats.excludedOverlapPaths = excluded
        stats.totalDirectories = availableRoots.reduce(0) { $0 + $1.inventory.directoryCount }

        stats.extensionDistribution = extensionMap.map { key, value in
            ExtensionAggregateRow(
                extensionKey: key,
                fileCount: value.count,
                logicalBytes: value.logical,
                allocatedBytes: value.allocated
            )
        }
        .sorted { $0.logicalBytes > $1.logicalBytes }

        stats.largestFolders = largest
            .sorted { $0.subtreeLogicalSize > $1.subtreeLogicalSize }
            .prefix(12)
            .map { $0 }

        return stats
    }
}
