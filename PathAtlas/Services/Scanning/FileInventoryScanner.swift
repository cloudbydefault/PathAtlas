import Foundation
import os

struct FileInventoryScanOptions: Sendable {
    var includeHiddenFiles: Bool = true
    var followSymlinks: Bool = false
    var maxVisitedItems: Int = 2_000_000
    /// When true, skip descending into package directories (e.g. .app bundles).
    var skipPackageDescendants: Bool = true
}

enum FileInventoryScanError: LocalizedError, Sendable {
    case notAccessible
    case notDirectory
    case cancelled
    case visitLimitReached(limit: Int)

    var errorDescription: String? {
        switch self {
        case .notAccessible: "The location could not be read."
        case .notDirectory: "Inventory scan requires a folder root."
        case .cancelled: "Scan was cancelled."
        case .visitLimitReached(let limit): "Scan stopped after visiting \(limit) items (limit reached)."
        }
    }
}

actor FileInventoryScanner {
    private let logger = Logger(subsystem: "com.pathatlas.app", category: "scanner")
    private var activeRootID: UUID?

    func scan(
        rootURL: URL,
        rootID: UUID,
        isFileRoot: Bool,
        options: FileInventoryScanOptions = FileInventoryScanOptions(),
        progress: (@Sendable (Int, Double?) -> Void)? = nil
    ) async throws -> RootInventory {
        if let activeRootID, activeRootID != rootID {
            logger.debug("Replacing active scan for \(activeRootID.uuidString) with \(rootID.uuidString)")
        }
        activeRootID = rootID
        defer {
            if activeRootID == rootID { activeRootID = nil }
        }

        if isFileRoot {
            return try await scanSingleFile(at: rootURL, progress: progress)
        }
        return try await scanDirectory(at: rootURL, options: options, progress: progress)
    }

    func cancel(rootID: UUID) {
        if activeRootID == rootID {
            activeRootID = nil
        }
    }

    private func scanSingleFile(
        at url: URL,
        progress: (@Sendable (Int, Double?) -> Void)?
    ) async throws -> RootInventory {
        try Task.checkCancellation()
        progress?(1, 1.0)

        var inventory = RootInventory()
        inventory.scannedAt = Date()

        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .fileSizeKey,
            .totalFileAllocatedSizeKey,
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ]
        let values = try? url.resourceValues(forKeys: keys)
        if values?.isRegularFile == true {
            inventory.fileCount = 1
            inventory.logicalByteTotal = Int64(values?.fileSize ?? 0)
            inventory.allocatedByteTotal = Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
        } else {
            inventory.unreadableEntryCount = 1
        }
        return inventory
    }

    private func scanDirectory(
        at rootURL: URL,
        options: FileInventoryScanOptions,
        progress: (@Sendable (Int, Double?) -> Void)?
    ) async throws -> RootInventory {
        let fileManager = FileManager()
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: rootURL.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw FileInventoryScanError.notDirectory
        }
        guard fileManager.isReadableFile(atPath: rootURL.path) else {
            throw FileInventoryScanError.notAccessible
        }

        var inventory = RootInventory()
        inventory.scannedAt = Date()

        var visitedCanonicalPaths = Set<String>()
        visitedCanonicalPaths.insert(PathUtilities.standardizedPath(for: rootURL))

        let propertyKeys: [URLResourceKey] = [
            .isDirectoryKey,
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .isHiddenKey,
            .fileSizeKey,
            .totalFileAllocatedSizeKey,
            .isPackageKey,
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ]

        var stack: [URL] = [rootURL]
        var itemsVisited = 0
        inventory.directoryCount = 1 // root

        while let current = stack.popLast() {
            try Task.checkCancellation()
            itemsVisited += 1
            if itemsVisited > options.maxVisitedItems {
                throw FileInventoryScanError.visitLimitReached(limit: options.maxVisitedItems)
            }

            if itemsVisited % 500 == 0 {
                progress?(itemsVisited, nil)
                await Task.yield()
            }

            guard let children = try? fileManager.contentsOfDirectory(
                at: current,
                includingPropertiesForKeys: propertyKeys,
                options: options.includeHiddenFiles ? [] : [.skipsHiddenFiles]
            ) else {
                inventory.unreadableEntryCount += 1
                continue
            }

            for child in children {
                try Task.checkCancellation()

                let values: URLResourceValues
                do {
                    values = try child.resourceValues(forKeys: Set(propertyKeys))
                } catch {
                    inventory.unreadableEntryCount += 1
                    continue
                }

                if values.isSymbolicLink == true {
                    inventory.symlinkCount += 1
                    if options.followSymlinks {
                        if let canonical = PathUtilities.canonicalPath(for: child) {
                            if visitedCanonicalPaths.contains(canonical) {
                                continue
                            }
                            visitedCanonicalPaths.insert(canonical)
                        }
                    }
                    continue
                }

                if values.isDirectory == true {
                    inventory.directoryCount += 1
                    if options.skipPackageDescendants, values.isPackage == true {
                        continue
                    }
                    stack.append(child)
                } else if values.isRegularFile == true {
                    inventory.fileCount += 1
                    if isCloudPlaceholder(values) {
                        // Count but avoid treating placeholder size as authoritative.
                    }
                    let logical = Int64(values.fileSize ?? 0)
                    let allocated = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
                    inventory.logicalByteTotal += logical
                    inventory.allocatedByteTotal += allocated
                }
            }
        }

        progress?(itemsVisited, 1.0)
        return inventory
    }

    private func isCloudPlaceholder(_ values: URLResourceValues) -> Bool {
        guard values.isUbiquitousItem == true else { return false }
        if let status = values.ubiquitousItemDownloadingStatus {
            return status == .notDownloaded || status == .current
        }
        return false
    }
}
