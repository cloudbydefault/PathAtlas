import Foundation

enum StorageWorkspaceQueries: Sendable {
    static let defaultFileListLimit = 80
    static let defaultFolderListLimit = 40
    static let defaultApplicationLimit = 40

    static func mergeLargestFiles(
        roots: [WorkspaceRootState],
        indexStore: IndexDatabaseLookup,
        readyIDs: Set<UUID>,
        perRootLimit: Int = 60,
        totalLimit: Int = defaultFileListLimit
    ) async throws -> ([StorageIndexedItem], StorageListMeta) {
        var merged: [StorageIndexedItem] = []
        var seen = Set<String>()
        for root in roots where readyIDs.contains(root.id) && root.scanPhase == .completed {
            let db = try await indexStore.database(for: root.id)
            let files = try await db.largestFiles(limit: perRootLimit)
            for node in files {
                let path = PathUtilities.normalizedPath(node.absolutePath)
                if seen.insert(path).inserted {
                    merged.append(StorageIndexedItem(node: node))
                }
            }
        }
        merged.sort { $0.logicalSize > $1.logicalSize }
        let partial = merged.count > totalLimit
        let slice = Array(merged.prefix(totalLimit))
        let meta = StorageListMeta(
            shownCount: slice.count,
            isPartialList: partial || roots.count > 1,
            partialExplanation: "Showing top \(totalLimit) largest files from indexed folders — not every file on disk."
        )
        return (slice, meta)
    }

    static func mergeLargestFolders(
        roots: [WorkspaceRootState],
        indexStore: IndexDatabaseLookup,
        readyIDs: Set<UUID>,
        perRootLimit: Int = 20,
        totalLimit: Int = defaultFolderListLimit
    ) async throws -> ([LargestFolderRow], StorageListMeta) {
        var merged: [LargestFolderRow] = []
        var seen = Set<String>()
        for root in roots where readyIDs.contains(root.id) && root.scanPhase == .completed {
            let db = try await indexStore.database(for: root.id)
            let folders = try await db.largestDirectories(limit: perRootLimit)
            for folder in folders {
                let path = PathUtilities.normalizedPath(folder.absolutePath)
                if seen.insert(path).inserted {
                    merged.append(folder)
                }
            }
        }
        merged.sort { $0.subtreeLogicalSize > $1.subtreeLogicalSize }
        let partial = merged.count > totalLimit
        let slice = Array(merged.prefix(totalLimit))
        let meta = StorageListMeta(
            shownCount: slice.count,
            isPartialList: partial,
            partialExplanation: "Showing top \(totalLimit) largest indexed folders — not a full volume tree."
        )
        return (slice, meta)
    }

    static func mergeApplicationBundles(
        roots: [WorkspaceRootState],
        indexStore: IndexDatabaseLookup,
        readyIDs: Set<UUID>,
        perRootLimit: Int = 25,
        totalLimit: Int = defaultApplicationLimit
    ) async throws -> ([StorageIndexedItem], StorageListMeta) {
        var merged: [StorageIndexedItem] = []
        var seen = Set<String>()
        for root in roots where readyIDs.contains(root.id) && root.scanPhase == .completed {
            let db = try await indexStore.database(for: root.id)
            let apps = try await db.largestApplicationPackages(limit: perRootLimit)
            for row in apps {
                let path = PathUtilities.normalizedPath(row.absolutePath)
                if seen.insert(path).inserted {
                    merged.append(StorageIndexedItem(folder: row, kind: .package))
                }
            }
        }
        merged.sort { $0.logicalSize > $1.logicalSize }
        let slice = Array(merged.prefix(totalLimit))
        let meta = StorageListMeta(
            shownCount: slice.count,
            isPartialList: merged.count > totalLimit,
            partialExplanation: "Application sizes use indexed bundle metadata (logical subtree). APFS clones and shared frameworks may reduce recoverable space."
        )
        return (slice, meta)
    }
}