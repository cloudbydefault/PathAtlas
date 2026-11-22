import Foundation

struct ExplorerClipboardSummaryResult: Equatable, Sendable {
    var text: String
    var truncated: Bool
    var omittedDetail: String?
}

enum ExplorerClipboardSummaryBuilder: Sendable {
    static let maxCharacters = 24_000

    static func build(
        summary: ExplorerFolderSummary,
        pathSamples: [String],
        intelligencePurpose: String?,
        includeAbsolutePaths: Bool = false
    ) -> ExplorerClipboardSummaryResult {
        var lines: [String] = []
        lines.append("# PathAtlas folder summary")
        lines.append("")
        lines.append("## Folder")
        lines.append("- Name: \(summary.displayName)")
        if includeAbsolutePaths {
            lines.append("- Path: \(summary.folderLabel)")
        }
        lines.append("- Scan: \(summary.scanPhaseLabel)\(summary.isScanComplete ? " (complete)" : " (may be incomplete)")")
        if let scanned = summary.scannedAt {
            lines.append("- Last analyzed: \(scanned.formatted(date: .abbreviated, time: .shortened))")
        }
        lines.append("")
        lines.append("## Counts")
        lines.append("- Files: \(summary.fileCount)")
        lines.append("- Folders: \(summary.directoryCount)")
        lines.append("- Symbolic links: \(summary.symlinkCount)")
        lines.append("- Logical size: \(ByteCountFormatter.string(fromByteCount: summary.logicalBytes, countStyle: .file))")
        if summary.allocatedBytes > 0 {
            lines.append("- Allocated on disk: \(ByteCountFormatter.string(fromByteCount: summary.allocatedBytes, countStyle: .file))")
        }
        lines.append("")
        if !summary.topExtensions.isEmpty {
            lines.append("## Common file types")
            for ext in summary.topExtensions.prefix(12) {
                let label = ext.extensionKey == "(none)" ? "no extension" : ".\(ext.extensionKey)"
                lines.append("- \(label): \(ext.fileCount) files, \(ByteCountFormatter.string(fromByteCount: ext.logicalBytes, countStyle: .file))")
            }
            lines.append("")
        }
        if !summary.largestFolders.isEmpty {
            lines.append("## Largest subfolders")
            for folder in summary.largestFolders.prefix(10) {
                let path = includeAbsolutePaths ? folder.absolutePath : folder.name
                lines.append("- \(path): \(folder.subtreeFileCount) files, \(ByteCountFormatter.string(fromByteCount: folder.subtreeLogicalSize, countStyle: .file))")
            }
            lines.append("")
        }
        if !summary.largestFiles.isEmpty {
            lines.append("## Largest files")
            for file in summary.largestFiles.prefix(10) {
                let path = includeAbsolutePaths ? file.absolutePath : file.relativePath
                lines.append("- \(path) (\(ByteCountFormatter.string(fromByteCount: file.logicalSize, countStyle: .file)))")
            }
            lines.append("")
        }
        if !pathSamples.isEmpty {
            lines.append("## Folder tree (sample paths, relative)")
            for path in pathSamples.prefix(40) {
                lines.append("- \(path)")
            }
            if pathSamples.count > 40 {
                lines.append("- … \(pathSamples.count - 40) more paths in index (use Export Inventory for the full list)")
            }
            lines.append("")
        }
        if let intelligencePurpose, !intelligencePurpose.isEmpty {
            lines.append("## Structural understanding (cached)")
            lines.append(intelligencePurpose)
            lines.append("")
        }
        if !summary.warnings.isEmpty {
            lines.append("## Notes")
            for warning in summary.warnings {
                lines.append("- \(warning)")
            }
            lines.append("")
        }
        lines.append("For every file path, use PathAtlas → Export Inventory (CSV or JSON).")
        lines.append("This summary was copied locally; nothing was sent online automatically.")

        var text = lines.joined(separator: "\n")
        var truncated = false
        var omitted: String?
        if text.count > maxCharacters {
            text = String(text.prefix(maxCharacters)) + "\n\n… Output truncated at \(maxCharacters.formatted()) characters."
            truncated = true
            omitted = "Clipboard summary was truncated for size."
        }
        return ExplorerClipboardSummaryResult(text: text, truncated: truncated, omittedDetail: omitted)
    }
}