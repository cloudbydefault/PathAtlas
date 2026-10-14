import Foundation

enum ComparisonPathMatcher {
    /// Unicode NFC + slash normalization; preserves path segment casing.
    static func matchKey(forScopeRelativePath path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let nfc = trimmed.precomposedStringWithCanonicalMapping
        var parts = nfc.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if parts.isEmpty { return "" }
        return parts.joined(separator: "/")
    }

    /// Maps an indexed `relative_path` into a path relative to the comparison anchor folder.
    static func scopeRelativePath(fullRelativePath: String, anchorRelativePath: String) -> String? {
        let full = fullRelativePath.precomposedStringWithCanonicalMapping
        let anchor = anchorRelativePath.precomposedStringWithCanonicalMapping

        if full.isEmpty { return nil }

        if anchor.isEmpty {
            return matchKey(forScopeRelativePath: full)
        }

        if full == anchor { return nil }

        let prefix = anchor.hasSuffix("/") ? anchor : anchor + "/"
        guard full.hasPrefix(prefix) else { return nil }
        let suffix = String(full.dropFirst(prefix.count))
        guard !suffix.isEmpty else { return nil }
        return matchKey(forScopeRelativePath: suffix)
    }
}
