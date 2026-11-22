import Foundation

enum BackupCopyEngineError: LocalizedError {
    case cancelled
    case copyFailed(String)
    case metadataUnsupported

    var errorDescription: String? {
        switch self {
        case .cancelled: "Copy cancelled."
        case .copyFailed(let path): "Copy failed: \(path)"
        case .metadataUnsupported: "Full metadata preservation is not available on this volume."
        }
    }
}

struct BackupCopyOptions: Sendable {
    var verifySHA256: Bool = false
    var treatPackagesAsDirectories: Bool = true
}

struct BackupCopyProgress: Sendable {
    var filePath: String
    var bytesCopied: Int64
}

enum BackupCopyEngine: Sendable {
  static func enumerateRelativePaths(
        sourceRoot: URL,
        fileManager: FileManager = .default
    ) throws -> [(relative: String, url: URL, kind: BackupItemKind)] {
        var result: [(String, URL, BackupItemKind)] = []
        let rootPath = PathUtilities.standardizedPath(for: sourceRoot)
        guard let enumerator = fileManager.enumerator(
            at: sourceRoot,
            includingPropertiesForKeys: [
                .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey,
                .fileSizeKey, .contentModificationDateKey, .isPackageKey
            ],
            options: [.skipsHiddenFiles]
        ) else {
            throw BackupCopyEngineError.copyFailed(rootPath)
        }
        while let item = enumerator.nextObject() as? URL {
            let rel = relativePath(from: sourceRoot, to: item)
            let values = try item.resourceValues(forKeys: [
                .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey
            ])
            let kind: BackupItemKind
            if values.isSymbolicLink == true {
                kind = .symlink
            } else if values.isPackage == true {
                kind = .package
            } else if values.isDirectory == true {
                kind = .directory
            } else {
                kind = .file
            }
            result.append((rel, item, kind))
        }
        return result
    }

    static func relativePath(from root: URL, to item: URL) -> String {
        let rootPath = PathUtilities.standardizedPath(for: root)
        let itemPath = PathUtilities.standardizedPath(for: item)
        if itemPath == rootPath { return "." }
        let prefix = rootPath + "/"
        guard itemPath.hasPrefix(prefix) else { return item.lastPathComponent }
        return String(itemPath.dropFirst(prefix.count))
    }

    static func copyFile(
        from source: URL,
        to destination: URL,
        options: BackupCopyOptions,
        fileManager: FileManager = .default,
        isCancelled: @Sendable () -> Bool
    ) throws -> Bool {
        if isCancelled() { throw BackupCopyEngineError.cancelled }
        let destDir = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: destDir, withIntermediateDirectories: true)
        let temp = destination.appendingPathExtension("pathatlas-partial")
        try? fileManager.removeItem(at: temp)
        let values = try source.resourceValues(forKeys: [.isSymbolicLinkKey])
        if values.isSymbolicLink == true {
            try fileManager.copyItem(at: source, to: temp)
        } else {
            try fileManager.copyItem(at: source, to: temp)
        }
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: temp, to: destination)
        if options.verifySHA256 {
            return try BackupVerificationService.verifyCopy(source: source, destination: destination)
        }
        return false
    }

    static func availableCapacity(at url: URL) -> Int64? {
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let cap = values.volumeAvailableCapacityForImportantUsage {
            return Int64(cap)
        }
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]),
           let cap = values.volumeAvailableCapacity {
            return Int64(cap)
        }
        return nil
    }
}
