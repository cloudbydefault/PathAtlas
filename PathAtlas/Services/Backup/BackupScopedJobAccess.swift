import Foundation

enum BackupScopedJobAccessError: LocalizedError {
    case inaccessibleSource
    case inaccessibleDestination

    var errorDescription: String? {
        switch self {
        case .inaccessibleSource: "PathAtlas cannot access the source folder. Choose it again to grant permission."
        case .inaccessibleDestination: "PathAtlas cannot access the destination. Choose it again to grant permission."
        }
    }
}

final class BackupScopedJobAccess {
    private let bookmarks = SecurityScopedBookmarkService()
    private var held: [(url: URL, granted: Bool)] = []

    func resolveSource(path: String, bookmarkData: Data?) throws -> URL {
        let url = try resolve(path: path, bookmarkData: bookmarkData, label: .inaccessibleSource)
        return url
    }

    func resolveDestination(path: String, bookmarkData: Data?) throws -> URL {
        try resolve(path: path, bookmarkData: bookmarkData, label: .inaccessibleDestination)
    }

    func end() {
        for entry in held where entry.granted {
            bookmarks.stopAccess(for: entry.url)
        }
        held.removeAll()
    }

    deinit {
        end()
    }

    private enum AccessLabel {
        case inaccessibleSource
        case inaccessibleDestination
    }

    private func resolve(path: String, bookmarkData: Data?, label: AccessLabel) throws -> URL {
        if let bookmarkData {
            let resolved = try bookmarks.resolveBookmark(bookmarkData)
            held.append((resolved.url, resolved.accessGranted))
            return resolved.url
        }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw label == .inaccessibleSource ? BackupScopedJobAccessError.inaccessibleSource : BackupScopedJobAccessError.inaccessibleDestination
        }
        let granted = url.startAccessingSecurityScopedResource()
        held.append((url, granted))
        return url
    }
}