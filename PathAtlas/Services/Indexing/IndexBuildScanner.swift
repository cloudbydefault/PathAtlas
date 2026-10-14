import Foundation
import os

struct IndexBuildResult: Sendable {
    let inventory: RootInventory
    let rootNodeID: Int64
}

actor IndexBuildScanner {
    private let logger = Logger(subsystem: "com.pathatlas.app", category: "index-scan")

    func buildIndex(
        rootURL: URL,
        rootID: UUID,
        rootDisplayName: String,
        isFileRoot: Bool,
        database: SQLiteIndexDatabase,
        options: FileInventoryScanOptions = FileInventoryScanOptions(),
        progress: (@Sendable (Int, Double?) -> Void)? = nil
    ) async throws -> IndexBuildResult {
        try await database.open()
        try await database.clearAllNodes()

        if isFileRoot {
            return try await buildSingleFileIndex(
                fileURL: rootURL,
                rootDisplayName: rootDisplayName,
                database: database,
                progress: progress
            )
        }

        return try await buildDirectoryIndex(
            rootURL: rootURL,
            rootDisplayName: rootDisplayName,
            database: database,
            options: options,
            progress: progress
        )
    }

    private func buildSingleFileIndex(
        fileURL: URL,
        rootDisplayName: String,
        database: SQLiteIndexDatabase,
        progress: (@Sendable (Int, Double?) -> Void)?
    ) async throws -> IndexBuildResult {
        try Task.checkCancellation()
        progress?(1, 1.0)

        let keys: Set<URLResourceKey> = [
            .isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .contentModificationDateKey
        ]
        let values = try? fileURL.resourceValues(forKeys: keys)
        let rootNodeID = try await database.insertNode(
            parentID: nil,
            name: rootDisplayName,
            relativePath: "",
            absolutePath: PathUtilities.standardizedPath(for: fileURL),
            kind: .directory,
            fileExtension: nil,
            logicalSize: 0,
            allocatedSize: 0,
            modificationDate: nil
        )

        var inventory = RootInventory()
        if values?.isRegularFile == true {
            let logical = Int64(values?.fileSize ?? 0)
            let allocated = Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
            _ = try await database.insertNode(
                parentID: rootNodeID,
                name: fileURL.lastPathComponent,
                relativePath: fileURL.lastPathComponent,
                absolutePath: PathUtilities.standardizedPath(for: fileURL),
                kind: .file,
                fileExtension: PathUtilities.fileExtension(for: fileURL.path),
                logicalSize: logical,
                allocatedSize: allocated,
                modificationDate: values?.contentModificationDate
            )
            inventory.fileCount = 1
            inventory.directoryCount = 1
            inventory.logicalByteTotal = logical
            inventory.allocatedByteTotal = allocated
        } else {
            inventory.unreadableEntryCount = 1
            inventory.directoryCount = 1
        }

        try await database.updateDirectoryRollup(
            nodeID: rootNodeID,
            directChildCount: inventory.fileCount,
            subtreeFileCount: inventory.fileCount,
            subtreeDirectoryCount: 0,
            subtreeLogicalSize: inventory.logicalByteTotal,
            subtreeAllocatedSize: inventory.allocatedByteTotal
        )
        inventory.scannedAt = Date()
        return IndexBuildResult(inventory: inventory, rootNodeID: rootNodeID)
    }

    private func buildDirectoryIndex(
        rootURL: URL,
        rootDisplayName: String,
        database: SQLiteIndexDatabase,
        options: FileInventoryScanOptions,
        progress: (@Sendable (Int, Double?) -> Void)?
    ) async throws -> IndexBuildResult {
        let fileManager = FileManager()
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: rootURL.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw FileInventoryScanError.notDirectory
        }
        guard fileManager.isReadableFile(atPath: rootURL.path) else {
            throw FileInventoryScanError.notAccessible
        }

        let propertyKeys: [URLResourceKey] = [
            .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey,
            .fileSizeKey, .totalFileAllocatedSizeKey, .isPackageKey, .contentModificationDateKey
        ]

        let rootPath = PathUtilities.standardizedPath(for: rootURL)
        let rootNodeID = try await database.insertNode(
            parentID: nil,
            name: rootDisplayName,
            relativePath: "",
            absolutePath: rootPath,
            kind: .directory,
            fileExtension: nil,
            logicalSize: 0,
            allocatedSize: 0,
            modificationDate: try? rootURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        )

        var inventory = RootInventory()
        inventory.directoryCount = 1
        var stack: [URL] = [rootURL]
        var itemsVisited = 0
        var nodeIDByPath: [String: Int64] = [rootPath: rootNodeID]

        while let current = stack.popLast() {
            try Task.checkCancellation()
            itemsVisited += 1
            if itemsVisited > options.maxVisitedItems {
                throw FileInventoryScanError.visitLimitReached(limit: options.maxVisitedItems)
            }
            if itemsVisited % 400 == 0 {
                progress?(itemsVisited, nil)
                await Task.yield()
            }

            let currentPath = PathUtilities.standardizedPath(for: current)
            guard let parentNodeID = nodeIDByPath[currentPath] else { continue }

            guard let children = try? fileManager.contentsOfDirectory(
                at: current,
                includingPropertiesForKeys: propertyKeys,
                options: options.includeHiddenFiles ? [] : [.skipsHiddenFiles]
            ) else {
                inventory.unreadableEntryCount += 1
                continue
            }

            let relativePrefix: String = {
                if current == rootURL { return "" }
                var suffix = String(currentPath.dropFirst(rootPath.count))
                if suffix.hasPrefix("/") { suffix.removeFirst() }
                return suffix
            }()

            for child in children {
                try Task.checkCancellation()

                let values: URLResourceValues
                do {
                    values = try child.resourceValues(forKeys: Set(propertyKeys))
                } catch {
                    inventory.unreadableEntryCount += 1
                    continue
                }

                let childRelative = relativePrefix.isEmpty
                    ? child.lastPathComponent
                    : "\(relativePrefix)/\(child.lastPathComponent)"
                let childAbsolute = PathUtilities.standardizedPath(for: child)

                if values.isSymbolicLink == true {
                    inventory.symlinkCount += 1
                    _ = try await database.insertNode(
                        parentID: parentNodeID,
                        name: child.lastPathComponent,
                        relativePath: childRelative,
                        absolutePath: childAbsolute,
                        kind: .symlink,
                        fileExtension: nil,
                        logicalSize: 0,
                        allocatedSize: 0,
                        modificationDate: values.contentModificationDate
                    )
                    continue
                }

                if values.isDirectory == true {
                    inventory.directoryCount += 1
                    let isPackage = values.isPackage == true
                    let kind: IndexedNodeKind = isPackage ? .package : .directory
                    let dirNodeID = try await database.insertNode(
                        parentID: parentNodeID,
                        name: child.lastPathComponent,
                        relativePath: childRelative,
                        absolutePath: childAbsolute,
                        kind: kind,
                        fileExtension: nil,
                        logicalSize: 0,
                        allocatedSize: 0,
                        modificationDate: values.contentModificationDate
                    )
                    nodeIDByPath[childAbsolute] = dirNodeID
                    if !(options.skipPackageDescendants && isPackage) {
                        stack.append(child)
                    }
                } else if values.isRegularFile == true {
                    inventory.fileCount += 1
                    let logical = Int64(values.fileSize ?? 0)
                    let allocated = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
                    inventory.logicalByteTotal += logical
                    inventory.allocatedByteTotal += allocated
                    _ = try await database.insertNode(
                        parentID: parentNodeID,
                        name: child.lastPathComponent,
                        relativePath: childRelative,
                        absolutePath: childAbsolute,
                        kind: .file,
                        fileExtension: PathUtilities.fileExtension(for: child.path),
                        logicalSize: logical,
                        allocatedSize: allocated,
                        modificationDate: values.contentModificationDate
                    )
                }
            }
        }

        try await recomputeDirectoryRollups(database: database)
        let summary = try await database.inventorySummary()
        inventory = summary
        inventory.scannedAt = Date()
        progress?(itemsVisited, 1.0)
        return IndexBuildResult(inventory: inventory, rootNodeID: rootNodeID)
    }

    private func recomputeDirectoryRollups(database: SQLiteIndexDatabase) async throws {
        let allNodes = try await database.fetchFlatNodeRollupSource()
        let childrenByParent = Dictionary(grouping: allNodes.filter { $0.parentID != nil }, by: { $0.parentID! })

        func rollup(_ nodeID: Int64) -> (files: Int, dirs: Int, logical: Int64, allocated: Int64) {
            let children = childrenByParent[nodeID] ?? []
            var files = 0
            var dirs = 0
            var logical: Int64 = 0
            var allocated: Int64 = 0
            for child in children {
                switch child.kind {
                case .file:
                    files += 1
                    logical += child.logicalSize
                    allocated += child.allocatedSize
                case .directory, .package:
                    dirs += 1
                    let nested = rollup(child.id)
                    files += nested.files
                    dirs += nested.dirs
                    logical += nested.logical
                    allocated += nested.allocated
                case .symlink:
                    break
                }
            }
            return (files, dirs, logical, allocated)
        }

        for node in allNodes where node.kind == .directory || node.kind == .package {
            let stats = rollup(node.id)
            let directCount = childrenByParent[node.id]?.count ?? 0
            try await database.updateDirectoryRollup(
                nodeID: node.id,
                directChildCount: directCount,
                subtreeFileCount: stats.files,
                subtreeDirectoryCount: stats.dirs,
                subtreeLogicalSize: stats.logical,
                subtreeAllocatedSize: stats.allocated
            )
        }
    }
}
