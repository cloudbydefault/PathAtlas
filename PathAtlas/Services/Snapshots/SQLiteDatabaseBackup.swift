import Foundation
import SQLite3

enum SQLiteDatabaseBackup {
    /// Copies a SQLite database using the online backup API (`sqlite3_backup_*`).
    /// Connections stay open until `sqlite3_backup_finish` completes successfully.
    static func backup(from sourceURL: URL, to destinationURL: URL) throws {
        let fileManager = FileManager.default
        let parent = destinationURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: parent.path) {
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        }

        let tempURL = destinationURL.deletingLastPathComponent()
            .appendingPathComponent(".snapshot-\(UUID().uuidString).partial.sqlite")

        if fileManager.fileExists(atPath: tempURL.path) {
            try fileManager.removeItem(at: tempURL)
        }

        var sourceHandle: OpaquePointer?
        var destinationHandle: OpaquePointer?

        func closeConnections() {
            if let destinationHandle {
                sqlite3_close(destinationHandle)
            }
            if let sourceHandle {
                sqlite3_close(sourceHandle)
            }
        }

        func discardPartial() {
            try? fileManager.removeItem(at: tempURL)
        }

        let sourceFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        let openSource = sqlite3_open_v2(sourceURL.path, &sourceHandle, sourceFlags, nil)
        guard openSource == SQLITE_OK, let sourceHandle else {
            throw IndexSnapshotError.backupFailed("open source (\(openSource)): \(errorMessage(sourceHandle))")
        }

        let destFlags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let openDest = sqlite3_open_v2(tempURL.path, &destinationHandle, destFlags, nil)
        guard openDest == SQLITE_OK, let destinationHandle else {
            sqlite3_close(sourceHandle)
            throw IndexSnapshotError.backupFailed("open destination (\(openDest)): \(errorMessage(destinationHandle))")
        }

        sqlite3_busy_timeout(sourceHandle, 5_000)
        sqlite3_busy_timeout(destinationHandle, 5_000)

        let backup = sqlite3_backup_init(destinationHandle, "main", sourceHandle, "main")
        guard let backup else {
            closeConnections()
            discardPartial()
            throw IndexSnapshotError.backupFailed("backup_init: \(errorMessage(destinationHandle))")
        }

        var retries = 0
        while true {
            let stepCode = sqlite3_backup_step(backup, 512)
            if stepCode == SQLITE_DONE { break }
            if stepCode == SQLITE_OK { continue }
            if stepCode == SQLITE_BUSY || stepCode == SQLITE_LOCKED {
                retries += 1
                if retries > 500 {
                    _ = sqlite3_backup_finish(backup)
                    closeConnections()
                    discardPartial()
                    throw IndexSnapshotError.backupFailed("backup_step timed out (\(stepCode))")
                }
                Thread.sleep(forTimeInterval: 0.005)
                continue
            }
            _ = sqlite3_backup_finish(backup)
            closeConnections()
            discardPartial()
            throw IndexSnapshotError.backupFailed("backup_step failed (\(stepCode)): \(errorMessage(destinationHandle))")
        }

        let finishCode = sqlite3_backup_finish(backup)
        if finishCode != SQLITE_OK {
            closeConnections()
            discardPartial()
            throw IndexSnapshotError.backupFailed("backup_finish failed (\(finishCode)): \(errorMessage(destinationHandle))")
        }

        guard sqlite3_exec(
            destinationHandle,
            "PRAGMA journal_mode=DELETE; PRAGMA synchronous=FULL;",
            nil,
            nil,
            nil
        ) == SQLITE_OK else {
            closeConnections()
            discardPartial()
            throw IndexSnapshotError.backupFailed("journal/synchronous pragma: \(errorMessage(destinationHandle))")
        }

        sqlite3_close(destinationHandle)
        sqlite3_close(sourceHandle)

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.moveItem(at: tempURL, to: destinationURL)
    }

    private static func errorMessage(_ db: OpaquePointer?) -> String {
        guard let db else { return "unknown" }
        return String(cString: sqlite3_errmsg(db))
    }
}
