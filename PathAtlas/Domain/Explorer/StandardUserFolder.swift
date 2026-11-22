import Foundation

enum StandardUserFolderKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case desktop
    case documents
    case downloads
    case pictures
    case movies
    case music

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .desktop: String(localized: "Desktop", comment: "Standard user folder")
        case .documents: String(localized: "Documents", comment: "Standard user folder")
        case .downloads: String(localized: "Downloads", comment: "Standard user folder")
        case .pictures: String(localized: "Pictures", comment: "Standard user folder")
        case .movies: String(localized: "Movies", comment: "Standard user folder")
        case .music: String(localized: "Music", comment: "Standard user folder")
        }
    }

    var symbolName: String {
        switch self {
        case .desktop: "menubar.dock.rectangle"
        case .documents: "doc.text"
        case .downloads: "arrow.down.circle"
        case .pictures: "photo.on.rectangle"
        case .movies: "film"
        case .music: "music.note"
        }
    }

    var searchPath: FileManager.SearchPathDirectory? {
        switch self {
        case .desktop: .desktopDirectory
        case .documents: .documentDirectory
        case .downloads: .downloadsDirectory
        case .pictures: .picturesDirectory
        case .movies: .moviesDirectory
        case .music: .musicDirectory
        }
    }
}

enum StandardFolderAvailability: Equatable, Sendable {
    case available
    case missing
    case notReadable
}

enum StandardFolderIndexStatus: Equatable, Sendable {
    case notIndexed
    case scanning
    case ready(scannedAt: Date)
    case unavailable(String)
}

struct StandardUserFolder: Identifiable, Equatable, Sendable {
    var kind: StandardUserFolderKind
    var url: URL?
    var standardizedPath: String
    var availability: StandardFolderAvailability

    var id: String { kind.id }

    var isUsable: Bool {
        availability == .available && url != nil && !standardizedPath.isEmpty
    }
}

enum StandardUserFolderDiscovery: Sendable {
    static func discover(fileManager: FileManager = .default) -> [StandardUserFolder] {
        StandardUserFolderKind.allCases.map { kind in
            resolve(kind: kind, fileManager: fileManager)
        }
    }

    static func homeDirectoryURL(fileManager: FileManager = .default) -> URL {
        fileManager.homeDirectoryForCurrentUser
    }

    private static func resolve(kind: StandardUserFolderKind, fileManager: FileManager) -> StandardUserFolder {
        guard let directory = kind.searchPath else {
            return StandardUserFolder(kind: kind, url: nil, standardizedPath: "", availability: .missing)
        }
        guard let url = fileManager.urls(for: directory, in: .userDomainMask).first else {
            return StandardUserFolder(kind: kind, url: nil, standardizedPath: "", availability: .missing)
        }
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return StandardUserFolder(kind: kind, url: nil, standardizedPath: "", availability: .missing)
        }
        guard fileManager.isReadableFile(atPath: url.path) else {
            let path = PathUtilities.standardizedPath(for: url)
            return StandardUserFolder(kind: kind, url: url, standardizedPath: path, availability: .notReadable)
        }
        let path = PathUtilities.standardizedPath(for: url)
        return StandardUserFolder(kind: kind, url: url, standardizedPath: path, availability: .available)
    }
}