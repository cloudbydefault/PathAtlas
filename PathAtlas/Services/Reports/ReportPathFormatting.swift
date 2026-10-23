import Foundation

enum ReportPathFormatting {
    static func isHiddenPath(_ relativePath: String, name: String) -> Bool {
        if name.hasPrefix(".") { return true }
        return relativePath.split(separator: "/").contains { $0.hasPrefix(".") && $0 != ".." }
    }

    static func displayPath(
        relativePath: String,
        absolutePath: String,
        privacy: ReportPrivacyOptions
    ) -> String {
        if privacy.includeAbsolutePaths {
            return absolutePath
        }
        if relativePath.isEmpty { return "." }
        return relativePath
    }
}
