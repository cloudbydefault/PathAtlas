import CryptoKit
import Foundation

enum BackupPathSafetyError: LocalizedError {
    case sourceInsideDestination
    case destinationInsideSource
    case samePath
    case destinationEscape(String)
    case invalidDestination
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .sourceInsideDestination:
            "The destination lies inside the source folder."
        case .destinationInsideSource:
            "The source lies inside the destination folder."
        case .samePath:
            "Source and destination cannot be the same path."
        case .destinationEscape(let path):
            "Unsafe symlink path escapes the destination: \(path)"
        case .invalidDestination:
            "The destination is not accessible."
        case .unreadable(let path):
            "Cannot read: \(path)"
        }
    }
}

enum BackupPathSafety: Sendable {
    private static let studioFolderName = ".pathatlas-backup-studio"

    static func studioRoot(under destination: URL) -> URL {
        destination.appendingPathComponent(studioFolderName, isDirectory: true)
    }

    static func validateCopyEndpoints(source: URL, destination: URL, fileManager: FileManager = .default) throws {
        let src = PathUtilities.standardizedPath(for: source)
        let dst = PathUtilities.standardizedPath(for: destination)
        if src == dst { throw BackupPathSafetyError.samePath }
        if PathUtilities.path(dst, isContainedIn: src) { throw BackupPathSafetyError.sourceInsideDestination }
        if PathUtilities.path(src, isContainedIn: dst) { throw BackupPathSafetyError.destinationInsideSource }
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: dst, isDirectory: &isDir) else {
            throw BackupPathSafetyError.invalidDestination
        }
    }

    static func resolveWithinDestination(_ target: URL, destinationRoot: URL, fileManager: FileManager = .default) throws -> URL {
        let resolved = target.standardizedFileURL
        let root = destinationRoot.standardizedFileURL
        let rootPath = PathUtilities.standardizedPath(for: root)
        let targetPath = PathUtilities.standardizedPath(for: resolved)
        guard PathUtilities.path(targetPath, isContainedIn: rootPath) else {
            throw BackupPathSafetyError.destinationEscape(targetPath)
        }
        if !fileManager.isWritableFile(atPath: rootPath) {
            throw BackupPathSafetyError.invalidDestination
        }
        return resolved
    }

    static func sourceKey(for sourcePath: String) -> String {
        let norm = PathUtilities.normalizedPath(sourcePath)
        let digest = SHA256Utility.hashString(norm)
        return String(digest.prefix(16))
    }
}

private enum SHA256Utility {
    static func hashString(_ value: String) -> String {
        let digest = SHA256.hash(data: Data(value.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
