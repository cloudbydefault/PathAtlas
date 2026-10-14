import Foundation
import os

struct ResolvedBookmark: Sendable {
    let url: URL
    let path: String
    /// When true, caller must call stopAccessing when finished.
    let accessGranted: Bool
}

enum BookmarkError: LocalizedError {
    case creationFailed
    case resolutionFailed
    case staleBookmark

    var errorDescription: String? {
        switch self {
        case .creationFailed: "Could not create a security-scoped bookmark for this location."
        case .resolutionFailed: "Could not resolve the saved bookmark."
        case .staleBookmark: "The saved bookmark is no longer valid."
        }
    }
}

struct SecurityScopedBookmarkService: Sendable {
    private let logger = Logger(subsystem: "com.pathatlas.app", category: "bookmarks")

    func createBookmark(for url: URL) throws -> Data {
        do {
            return try url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        } catch {
            logger.error("Bookmark creation failed: \(error.localizedDescription, privacy: .public)")
            throw BookmarkError.creationFailed
        }
    }

    func resolveBookmark(_ data: Data) throws -> ResolvedBookmark {
        var isStale = false
        do {
            let url = try URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            if isStale {
                logger.warning("Resolved stale bookmark for \(url.path, privacy: .public)")
            }
            let accessGranted = url.startAccessingSecurityScopedResource()
            if !accessGranted {
                logger.warning("Could not start security scope for \(url.path, privacy: .public)")
            }
            return ResolvedBookmark(
                url: url,
                path: PathUtilities.standardizedPath(for: url),
                accessGranted: accessGranted
            )
        } catch {
            logger.error("Bookmark resolution failed: \(error.localizedDescription, privacy: .public)")
            throw BookmarkError.resolutionFailed
        }
    }

    func stopAccess(for url: URL) {
        url.stopAccessingSecurityScopedResource()
    }
}
