import Foundation

enum ExplorerSummaryService: Sendable {
    static func load(
        root: WorkspaceRootState,
        database: SQLiteIndexDatabase
    ) async throws -> ExplorerFolderSummary {
        let inventory = try await database.inventorySummary()
        let extensions = try await database.extensionAggregates(limit: 8)
        let rootNodeID = try await database.rootNodeID()
        var largestFolders = try await database.largestDirectories(limit: 12)
        if let rootNodeID {
            largestFolders = largestFolders.filter { $0.id != rootNodeID }
        }
        largestFolders = Array(largestFolders.prefix(8))
        let largestFiles = try await database.largestFiles(limit: 10)

        var warnings: [String] = []
        if root.scanPhase != .completed {
            warnings.append("Scan status: \(root.scanPhase.displayName). Totals may be incomplete.")
        }
        let unreadable = root.inventory.unreadableEntryCount
        if unreadable > 0 {
            warnings.append("\(unreadable) paths could not be read during the scan.")
        }
        if root.availability != .available {
            warnings.append(root.lastErrorMessage ?? root.availability.displayName)
        }

        let label = root.record.displayName
        return ExplorerFolderSummary(
            rootID: root.id,
            displayName: label,
            folderLabel: label,
            fileCount: inventory.fileCount,
            directoryCount: inventory.directoryCount,
            symlinkCount: inventory.symlinkCount,
            logicalBytes: inventory.logicalByteTotal,
            allocatedBytes: inventory.allocatedByteTotal,
            unreadableEntryCount: unreadable,
            scannedAt: root.inventory.scannedAt,
            isScanComplete: root.scanPhase == .completed,
            scanPhaseLabel: root.scanPhase.displayName,
            topExtensions: extensions,
            largestFolders: largestFolders,
            largestFiles: largestFiles,
            warnings: warnings
        )
    }
}