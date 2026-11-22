import Foundation

enum StorageProtectionReason: Equatable, Sendable {
    case pathAtlasData
    case backupArchiveRoot
    case backupDestination
    case backupJobActive
    case systemLocation
    case symbolicLink
    case notARegularFileOrDirectory
    case permissionDenied
    case volumeUnavailable
}

enum StorageCleanupError: LocalizedError, Equatable, Sendable {
    case nothingSelected
    case protected(StorageProtectionReason, path: String)
    case backupJobActive
    case trashFailed(path: String, message: String)

    var errorDescription: String? {
        switch self {
        case .nothingSelected: "Select at least one item to move to Trash."
        case .protected(let reason, let path):
            "“\(path)” cannot be moved: \(StorageCleanupService.protectionExplanation(reason))"
        case .backupJobActive:
            "A backup or restore is in progress. Wait until it finishes before cleanup."
        case .trashFailed(let path, let message):
            "Could not move “\(path)” to Trash: \(message)"
        }
    }
}

struct StorageCleanupOutcome: Sendable, Equatable {
    var moved: [String]
    var failures: [String]
    var logicalBytesEstimated: Int64
}

enum StorageCleanupService: Sendable {
    static func protectionExplanation(_ reason: StorageProtectionReason) -> String {
        switch reason {
        case .pathAtlasData: "PathAtlas indexes and workspace data are protected."
        case .backupArchiveRoot: "Backup archive libraries cannot be removed from here."
        case .backupDestination: "Active backup destination is protected."
        case .backupJobActive: "Backup job active."
        case .systemLocation: "System-managed location."
        case .symbolicLink: "Symbolic links must not be followed for Trash; remove the link itself only when explicitly supported."
        case .notARegularFileOrDirectory: "Only regular files and folders are supported."
        case .permissionDenied: "Permission denied."
        case .volumeUnavailable: "Volume unavailable."
        }
    }

    static func buildContext(
        backupDestinations: [String],
        backupJobActive: Bool,
        fileManager: FileManager = .default
    ) -> StorageCleanupContext {
        let storageRoot: String
        if let url = try? PathAtlasStoragePaths.storageDirectory(fileManager: fileManager) {
            storageRoot = PathUtilities.normalizedPath(url.path)
        } else {
            storageRoot = ""
        }
        return StorageCleanupContext(
            pathAtlasStorageRoot: storageRoot,
            backupDestinationPaths: backupDestinations.map { PathUtilities.normalizedPath($0) },
            backupJobActive: backupJobActive
        )
    }

    static func protectionReason(
        for url: URL,
        context: StorageCleanupContext,
        fileManager: FileManager = .default
    ) -> StorageProtectionReason? {
        if context.backupJobActive { return .backupJobActive }

        let path = PathUtilities.normalizedPath(url.path)

        if !context.pathAtlasStorageRoot.isEmpty,
           PathUtilities.path(path, isContainedIn: context.pathAtlasStorageRoot) {
            return .pathAtlasData
        }

        if path.contains("/.pathatlas-backup-studio") {
            return .backupArchiveRoot
        }

        for dest in context.backupDestinationPaths where !dest.isEmpty {
            if path == dest || PathUtilities.path(path, isContainedIn: dest) || PathUtilities.path(dest, isContainedIn: path) {
                return .backupDestination
            }
        }

        let blockedPrefixes = ["/System", "/usr", "/bin", "/sbin", "/var/db"]
        for prefix in blockedPrefixes where path == prefix || path.hasPrefix(prefix + "/") {
            return .systemLocation
        }

        if !fileManager.fileExists(atPath: path) {
            return .volumeUnavailable
        }

        if let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey]) {
            let isSymlink = values.isSymbolicLink == true
            let isDir = values.isDirectory == true
            let isFile = values.isRegularFile == true
            if !isSymlink && !isDir && !isFile {
                return .notARegularFileOrDirectory
            }
        }

        if !fileManager.isWritableFile(atPath: path) {
            return .permissionDenied
        }

        return nil
    }

    static func validateSelections(
        items: [StorageIndexedItem],
        context: StorageCleanupContext,
        fileManager: FileManager = .default
    ) -> [StorageCleanupError] {
        guard !items.isEmpty else { return [.nothingSelected] }
        if context.backupJobActive { return [.backupJobActive] }

        var errors: [StorageCleanupError] = []
        for item in items {
            let url = URL(fileURLWithPath: item.absolutePath, isDirectory: item.kind != .file)
            if let reason = protectionReason(for: url, context: context, fileManager: fileManager) {
                errors.append(.protected(reason, path: item.absolutePath))
            }
        }
        return errors
    }

    static func moveToTrash(
        items: [StorageIndexedItem],
        context: StorageCleanupContext,
        fileManager: FileManager = .default
    ) -> StorageCleanupBatchResult {
        let validation = validateSelections(items: items, context: context, fileManager: fileManager)
        if !validation.isEmpty { return .blocked(validation) }

        var moved: [String] = []
        var failures: [String] = []
        var logicalTotal: Int64 = 0

        for item in items {
            let url = URL(fileURLWithPath: item.absolutePath, isDirectory: item.kind != .file)
            do {
                try fileManager.trashItem(at: url, resultingItemURL: nil)
                moved.append(item.absolutePath)
                logicalTotal += item.logicalSize
            } catch {
                failures.append("\(item.absolutePath): \(error.localizedDescription)")
            }
        }

        if moved.isEmpty, !failures.isEmpty {
            return .blocked(failures.map { .trashFailed(path: $0, message: "") })
        }

        return .completed(StorageCleanupOutcome(moved: moved, failures: failures, logicalBytesEstimated: logicalTotal))
    }
}

enum StorageCleanupBatchResult: Sendable, Equatable {
    case completed(StorageCleanupOutcome)
    case blocked([StorageCleanupError])
}

struct StorageCleanupContext: Sendable, Equatable {
    let pathAtlasStorageRoot: String
    let backupDestinationPaths: [String]
    let backupJobActive: Bool
}