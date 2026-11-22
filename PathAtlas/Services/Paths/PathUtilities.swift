import Foundation

enum PathUtilities {
    /// Normalizes a filesystem path for stable comparison (no trailing slash, standardized separators).
    static func normalizedPath(_ path: String) -> String {
        var cleaned = path.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasSuffix("/"), cleaned.count > 1 {
            cleaned.removeLast()
        }
        return cleaned
    }

    /// Returns a standardized path using URL normalization when possible.
    static func standardizedPath(for url: URL) -> String {
        let standardized = url.standardizedFileURL
        return normalizedPath(standardized.path)
    }

    /// True when `candidate` is the same path or nested inside `root`.
    static func relativePath(from root: String, to target: String) -> String {
        let normRoot = normalizedPath(root)
        let normTarget = normalizedPath(target)
        if normTarget == normRoot { return "." }
        let prefix = normRoot + "/"
        guard normTarget.hasPrefix(prefix) else {
            return (normTarget as NSString).lastPathComponent
        }
        return String(normTarget.dropFirst(prefix.count))
    }

    static func path(_ candidate: String, isContainedIn root: String) -> Bool {
        let normCandidate = normalizedPath(candidate)
        let normRoot = normalizedPath(root)
        if normCandidate == normRoot { return true }
        let prefix = normRoot + "/"
        return normCandidate.hasPrefix(prefix)
    }

    /// Returns the path extension in lowercase without dot, or nil when absent.
    static func fileExtension(for path: String) -> String? {
        let ext = (path as NSString).pathExtension
        guard !ext.isEmpty else { return nil }
        return ext.lowercased()
    }

    /// Resolves symlinks for loop detection; returns nil when resolution fails.
    static func canonicalPath(for url: URL, fileManager: FileManager = .default) -> String? {
        let resolved = url.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: resolved.path, isDirectory: &isDirectory) else {
            return nil
        }
        return normalizedPath(resolved.path)
    }
}
