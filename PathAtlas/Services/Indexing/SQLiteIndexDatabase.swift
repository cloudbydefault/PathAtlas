import Foundation
import SQLite3
import os

enum IndexDatabaseError: LocalizedError {
    case openFailed(String)
    case execFailed(String)
    case prepareFailed(String)

    var errorDescription: String? {
        switch self {
        case .openFailed(let message): "Could not open index database: \(message)"
        case .execFailed(let message): "Index database error: \(message)"
        case .prepareFailed(let message): "Index query failed: \(message)"
        }
    }
}

actor SQLiteIndexDatabase {
    private var db: OpaquePointer?
    private let dbURL: URL
    private let rootID: UUID
    private let readOnly: Bool
    private let logger = Logger(subsystem: "com.pathatlas.app", category: "index-db")

    init(dbURL: URL, rootID: UUID, readOnly: Bool = false) {
        self.dbURL = dbURL
        self.rootID = rootID
        self.readOnly = readOnly
    }

    func open() throws {
        if db != nil { return }
        var handle: OpaquePointer?
        let flags = readOnly
            ? (SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX)
            : (SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX)
        let code = sqlite3_open_v2(dbURL.path, &handle, flags, nil)
        guard code == SQLITE_OK, let handle else {
            throw IndexDatabaseError.openFailed(String(cString: sqlite3_errmsg(handle)))
        }
        db = handle
        guard !readOnly else { return }
        try exec("""
        CREATE TABLE IF NOT EXISTS meta (
            key TEXT PRIMARY KEY NOT NULL,
            value TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS nodes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            root_id TEXT NOT NULL,
            parent_id INTEGER,
            name TEXT NOT NULL,
            relative_path TEXT NOT NULL,
            absolute_path TEXT NOT NULL,
            kind INTEGER NOT NULL,
            extension TEXT,
            logical_size INTEGER NOT NULL DEFAULT 0,
            allocated_size INTEGER NOT NULL DEFAULT 0,
            modification_date REAL,
            direct_child_count INTEGER NOT NULL DEFAULT 0,
            subtree_file_count INTEGER NOT NULL DEFAULT 0,
            subtree_directory_count INTEGER NOT NULL DEFAULT 0,
            subtree_logical_size INTEGER NOT NULL DEFAULT 0,
            subtree_allocated_size INTEGER NOT NULL DEFAULT 0,
            UNIQUE(root_id, relative_path)
        );
        CREATE INDEX IF NOT EXISTS idx_nodes_parent ON nodes(root_id, parent_id);
        CREATE INDEX IF NOT EXISTS idx_nodes_extension ON nodes(root_id, extension);
        CREATE INDEX IF NOT EXISTS idx_nodes_kind ON nodes(root_id, kind);
        CREATE INDEX IF NOT EXISTS idx_nodes_abs ON nodes(absolute_path);
        CREATE INDEX IF NOT EXISTS idx_nodes_relative ON nodes(root_id, relative_path);
        """)
        try setMeta("root_id", rootID.uuidString)
    }

    /// Idempotent index for large inventory exports (existing indexes, no rescan).
    func ensureExportQueryIndexes() throws {
        try open()
        try exec("CREATE INDEX IF NOT EXISTS idx_nodes_relative ON nodes(root_id, relative_path);")
    }

    func close() {
        if let db {
            sqlite3_close(db)
            self.db = nil
        }
    }

    func clearAllNodes() throws {
        try exec("DELETE FROM nodes;")
    }

    func hasIndexContent() throws -> Bool {
        try open()
        return try nodeCount() > 0
    }

    func nodeCount() throws -> Int {
        try open()
        let sql = "SELECT COUNT(*) FROM nodes WHERE root_id = ?;"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int64(statement, 0))
    }

    func insertNode(
        parentID: Int64?,
        name: String,
        relativePath: String,
        absolutePath: String,
        kind: IndexedNodeKind,
        fileExtension: String?,
        logicalSize: Int64,
        allocatedSize: Int64,
        modificationDate: Date?
    ) throws -> Int64 {
        try open()
        let sql = """
        INSERT INTO nodes (
            root_id, parent_id, name, relative_path, absolute_path, kind, extension,
            logical_size, allocated_size, modification_date
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }

        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        if let parentID {
            sqlite3_bind_int64(statement, 2, parentID)
        } else {
            sqlite3_bind_null(statement, 2)
        }
        SQLiteHelpers.bindText(statement, 3, name)
        SQLiteHelpers.bindText(statement, 4, relativePath)
        SQLiteHelpers.bindText(statement, 5, absolutePath)
        sqlite3_bind_int(statement, 6, Int32(kind.rawValue))
        if let fileExtension {
            SQLiteHelpers.bindText(statement, 7, fileExtension)
        } else {
            sqlite3_bind_null(statement, 7)
        }
        sqlite3_bind_int64(statement, 8, logicalSize)
        sqlite3_bind_int64(statement, 9, allocatedSize)
        if let modificationDate {
            sqlite3_bind_double(statement, 10, modificationDate.timeIntervalSinceReferenceDate)
        } else {
            sqlite3_bind_null(statement, 10)
        }

        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw IndexDatabaseError.execFailed(errorMessage)
        }
        return sqlite3_last_insert_rowid(db)
    }

    func updateDirectoryRollup(
        nodeID: Int64,
        directChildCount: Int,
        subtreeFileCount: Int,
        subtreeDirectoryCount: Int,
        subtreeLogicalSize: Int64,
        subtreeAllocatedSize: Int64
    ) throws {
        try open()
        let sql = """
        UPDATE nodes SET
            direct_child_count = ?,
            subtree_file_count = ?,
            subtree_directory_count = ?,
            subtree_logical_size = ?,
            subtree_allocated_size = ?
        WHERE id = ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(directChildCount))
        sqlite3_bind_int(statement, 2, Int32(subtreeFileCount))
        sqlite3_bind_int(statement, 3, Int32(subtreeDirectoryCount))
        sqlite3_bind_int64(statement, 4, subtreeLogicalSize)
        sqlite3_bind_int64(statement, 5, subtreeAllocatedSize)
        sqlite3_bind_int64(statement, 6, nodeID)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw IndexDatabaseError.execFailed(errorMessage)
        }
    }

    func rootNodeID() throws -> Int64? {
        try open()
        return try querySingleNodeID(parentID: nil)
    }

    func node(relativePath: String) throws -> IndexedNodeRow? {
        try open()
        let sql = "SELECT * FROM nodes WHERE root_id = ? AND relative_path = ? LIMIT 1;"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        SQLiteHelpers.bindText(statement, 2, relativePath)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return row(from: statement)
    }

    func node(id: Int64) throws -> IndexedNodeRow? {
        try open()
        let sql = "SELECT * FROM nodes WHERE id = ? LIMIT 1;"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int64(statement, 1, id)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return row(from: statement)
    }

    func children(of parentID: Int64, sort: ExplorerSortOrder) throws -> [IndexedNodeRow] {
        try open()
        let sql = """
        SELECT * FROM nodes
        WHERE root_id = ? AND parent_id = ?
        ORDER BY \(sort.fileListSQLClause);
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        sqlite3_bind_int64(statement, 2, parentID)
        return collectRows(from: statement)
    }

    func files(withExtension ext: String, limit: Int = 5000) throws -> [IndexedNodeRow] {
        try open()
        let sql = """
        SELECT * FROM nodes
        WHERE root_id = ? AND kind = ? AND COALESCE(extension, '(none)') = ?
        ORDER BY logical_size DESC, name COLLATE NOCASE ASC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        sqlite3_bind_int(statement, 2, Int32(IndexedNodeKind.file.rawValue))
        SQLiteHelpers.bindText(statement, 3, ext)
        sqlite3_bind_int(statement, 4, Int32(limit))
        return collectRows(from: statement)
    }

    func search(query: String, limit: Int = 200) throws -> [IndexedNodeRow] {
        try open()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let pattern = "%\(trimmed.replacingOccurrences(of: "%", with: "\\%"))%"
        let sql = """
        SELECT * FROM nodes
        WHERE root_id = ?
          AND (name LIKE ? ESCAPE '\\' OR relative_path LIKE ? ESCAPE '\\' OR absolute_path LIKE ? ESCAPE '\\')
        ORDER BY kind DESC, name COLLATE NOCASE ASC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        SQLiteHelpers.bindText(statement, 2, pattern)
        SQLiteHelpers.bindText(statement, 3, pattern)
        SQLiteHelpers.bindText(statement, 4, pattern)
        sqlite3_bind_int(statement, 5, Int32(limit))
        return collectRows(from: statement)
    }

    func inventorySummary() throws -> RootInventory {
        try open()
        var inventory = RootInventory()
        inventory.fileCount = try scalarInt(
            "SELECT COUNT(*) FROM nodes WHERE root_id = '\(rootID.uuidString)' AND kind = \(IndexedNodeKind.file.rawValue);"
        )
        inventory.directoryCount = try scalarInt(
            "SELECT COUNT(*) FROM nodes WHERE root_id = '\(rootID.uuidString)' AND kind IN (\(IndexedNodeKind.directory.rawValue), \(IndexedNodeKind.package.rawValue));"
        )
        inventory.symlinkCount = try scalarInt(
            "SELECT COUNT(*) FROM nodes WHERE root_id = '\(rootID.uuidString)' AND kind = \(IndexedNodeKind.symlink.rawValue);"
        )
        inventory.logicalByteTotal = try scalarInt64(
            "SELECT COALESCE(SUM(logical_size), 0) FROM nodes WHERE root_id = '\(rootID.uuidString)' AND kind = \(IndexedNodeKind.file.rawValue);"
        )
        inventory.allocatedByteTotal = try scalarInt64(
            "SELECT COALESCE(SUM(allocated_size), 0) FROM nodes WHERE root_id = '\(rootID.uuidString)' AND kind = \(IndexedNodeKind.file.rawValue);"
        )
        inventory.scannedAt = Date()
        return inventory
    }

    func extensionAggregates(limit: Int = 500) throws -> [ExtensionAggregateRow] {
        try open()
        let sql = """
        SELECT COALESCE(extension, '(none)') AS ext,
               COUNT(*) AS cnt,
               COALESCE(SUM(logical_size), 0) AS logical_sum,
               COALESCE(SUM(allocated_size), 0) AS allocated_sum
        FROM nodes
        WHERE root_id = ? AND kind = ?
        GROUP BY ext
        ORDER BY logical_sum DESC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        sqlite3_bind_int(statement, 2, Int32(IndexedNodeKind.file.rawValue))
        sqlite3_bind_int(statement, 3, Int32(limit))

        var rows: [ExtensionAggregateRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let ext = SQLiteHelpers.stringColumn(statement, 0)
            let count = Int(sqlite3_column_int(statement, 1))
            let logical = sqlite3_column_int64(statement, 2)
            let allocated = sqlite3_column_int64(statement, 3)
            rows.append(ExtensionAggregateRow(
                extensionKey: ext,
                fileCount: count,
                logicalBytes: logical,
                allocatedBytes: allocated
            ))
        }
        return rows
    }

    func largestFiles(limit: Int = 25) throws -> [IndexedNodeRow] {
        try open()
        let sql = """
        SELECT * FROM nodes
        WHERE root_id = ? AND kind = ?
        ORDER BY logical_size DESC, name COLLATE NOCASE ASC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        sqlite3_bind_int(statement, 2, Int32(IndexedNodeKind.file.rawValue))
        sqlite3_bind_int(statement, 3, Int32(limit))
        return collectRows(from: statement)
    }

    func relativePathSamples(limit: Int = 60) throws -> [String] {
        try open()
        let sql = """
        SELECT relative_path FROM nodes
        WHERE root_id = ?
        ORDER BY relative_path COLLATE NOCASE ASC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        sqlite3_bind_int(statement, 2, Int32(limit))
        var paths: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            paths.append(SQLiteHelpers.stringColumn(statement, 0))
        }
        return paths
    }

    func largestApplicationPackages(limit: Int = 25) throws -> [LargestFolderRow] {
        try open()
        let sql = """
        SELECT id, name, absolute_path, subtree_file_count, subtree_logical_size
        FROM nodes
        WHERE root_id = ? AND kind = ? AND name LIKE '%.app'
        ORDER BY subtree_logical_size DESC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        sqlite3_bind_int(statement, 2, Int32(IndexedNodeKind.package.rawValue))
        sqlite3_bind_int(statement, 3, Int32(limit))

        var rows: [LargestFolderRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(LargestFolderRow(
                id: sqlite3_column_int64(statement, 0),
                rootID: rootID,
                name: SQLiteHelpers.stringColumn(statement, 1),
                absolutePath: SQLiteHelpers.stringColumn(statement, 2),
                subtreeFileCount: Int(sqlite3_column_int(statement, 3)),
                subtreeLogicalSize: sqlite3_column_int64(statement, 4)
            ))
        }
        return rows
    }

    func largestDirectories(limit: Int = 15) throws -> [LargestFolderRow] {
        try open()
        let sql = """
        SELECT id, name, absolute_path, subtree_file_count, subtree_logical_size
        FROM nodes
        WHERE root_id = ? AND kind IN (?, ?)
        ORDER BY subtree_logical_size DESC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        sqlite3_bind_int(statement, 2, Int32(IndexedNodeKind.directory.rawValue))
        sqlite3_bind_int(statement, 3, Int32(IndexedNodeKind.package.rawValue))
        sqlite3_bind_int(statement, 4, Int32(limit))

        var rows: [LargestFolderRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(LargestFolderRow(
                id: sqlite3_column_int64(statement, 0),
                rootID: rootID,
                name: SQLiteHelpers.stringColumn(statement, 1),
                absolutePath: SQLiteHelpers.stringColumn(statement, 2),
                subtreeFileCount: Int(sqlite3_column_int(statement, 3)),
                subtreeLogicalSize: sqlite3_column_int64(statement, 4)
            ))
        }
        return rows
    }

    func allFilePaths() throws -> [(absolutePath: String, logicalSize: Int64, allocatedSize: Int64, extensionKey: String)] {
        try open()
        let sql = """
        SELECT absolute_path, logical_size, allocated_size, COALESCE(extension, '(none)')
        FROM nodes WHERE root_id = ? AND kind = ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        sqlite3_bind_int(statement, 2, Int32(IndexedNodeKind.file.rawValue))

        var rows: [(String, Int64, Int64, String)] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append((
                SQLiteHelpers.stringColumn(statement, 0),
                sqlite3_column_int64(statement, 1),
                sqlite3_column_int64(statement, 2),
                SQLiteHelpers.stringColumn(statement, 3)
            ))
        }
        return rows
    }

    func fetchFlatNodeRollupSource() throws -> [IndexRollupNode] {
        try open()
        let sql = "SELECT id, parent_id, kind, logical_size, allocated_size FROM nodes WHERE root_id = ?;"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)

        var rows: [IndexRollupNode] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let parentColumn = sqlite3_column_type(statement, 1)
            rows.append(IndexRollupNode(
                id: sqlite3_column_int64(statement, 0),
                parentID: parentColumn == SQLITE_NULL ? nil : sqlite3_column_int64(statement, 1),
                kind: IndexedNodeKind(rawValue: Int(sqlite3_column_int(statement, 2))) ?? .file,
                logicalSize: sqlite3_column_int64(statement, 3),
                allocatedSize: sqlite3_column_int64(statement, 4)
            ))
        }
        return rows
    }

    func ancestorChain(of nodeID: Int64) throws -> [IndexedNodeRow] {
        var chain: [IndexedNodeRow] = []
        var currentID: Int64? = nodeID
        while let id = currentID, let node = try node(id: id) {
            chain.insert(node, at: 0)
            currentID = node.parentID
        }
        return chain
    }

    // MARK: - Intelligence queries (metadata only)

    func metaValue(for key: String) throws -> String? {
        try open()
        let sql = "SELECT value FROM meta WHERE key = ? LIMIT 1;"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, key)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return SQLiteHelpers.stringColumn(statement, 0)
    }

    func setIndexBuildToken(_ token: String) throws {
        try setMeta("index_build_token", token)
    }

    func indexBuildToken() throws -> String? {
        try metaValue(for: "index_build_token")
    }

    func subtreeExtensionBreakdown(under nodeID: Int64, limit: Int = 40) throws -> [(ext: String, fileCount: Int, logicalBytes: Int64)] {
        try open()
        let sql = """
        WITH RECURSIVE subtree(id) AS (
            SELECT ?
            UNION ALL
            SELECT n.id FROM nodes n
            INNER JOIN subtree s ON n.parent_id = s.id
            WHERE n.root_id = ?
        )
        SELECT COALESCE(extension, '(none)'), COUNT(*), SUM(logical_size)
        FROM nodes
        WHERE root_id = ? AND kind = ? AND id IN (SELECT id FROM subtree)
        GROUP BY extension
        ORDER BY COUNT(*) DESC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int64(statement, 1, nodeID)
        SQLiteHelpers.bindText(statement, 2, rootID.uuidString)
        SQLiteHelpers.bindText(statement, 3, rootID.uuidString)
        sqlite3_bind_int(statement, 4, Int32(IndexedNodeKind.file.rawValue))
        sqlite3_bind_int(statement, 5, Int32(limit))

        var rows: [(String, Int, Int64)] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append((
                SQLiteHelpers.stringColumn(statement, 0),
                Int(sqlite3_column_int(statement, 1)),
                sqlite3_column_int64(statement, 2)
            ))
        }
        return rows
    }

    func directChildNames(parentID: Int64, limit: Int = 80) throws -> [(name: String, kind: IndexedNodeKind)] {
        try open()
        let sql = """
        SELECT name, kind FROM nodes
        WHERE root_id = ? AND parent_id = ?
        ORDER BY name COLLATE NOCASE
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        sqlite3_bind_int64(statement, 2, parentID)
        sqlite3_bind_int(statement, 3, Int32(limit))

        var rows: [(String, IndexedNodeKind)] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let kind = IndexedNodeKind(rawValue: Int(sqlite3_column_int(statement, 1))) ?? .file
            rows.append((SQLiteHelpers.stringColumn(statement, 0), kind))
        }
        return rows
    }

    func subtreeIndexedFiles(under nodeID: Int64, limit: Int = 10_000) throws -> [IndexedNodeRow] {
        try open()
        let sql = """
        WITH RECURSIVE subtree(id) AS (
            SELECT ?
            UNION ALL
            SELECT n.id FROM nodes n
            INNER JOIN subtree s ON n.parent_id = s.id
            WHERE n.root_id = ?
        )
        SELECT id FROM nodes
        WHERE root_id = ? AND kind = ? AND id IN (SELECT id FROM subtree)
        ORDER BY logical_size ASC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int64(statement, 1, nodeID)
        SQLiteHelpers.bindText(statement, 2, rootID.uuidString)
        SQLiteHelpers.bindText(statement, 3, rootID.uuidString)
        sqlite3_bind_int(statement, 4, Int32(IndexedNodeKind.file.rawValue))
        sqlite3_bind_int(statement, 5, Int32(limit))

        var ids: [Int64] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            ids.append(sqlite3_column_int64(statement, 0))
        }
        return try ids.compactMap { try node(id: $0) }
    }

    struct ComparisonSubtreeRecord: Sendable {
        let id: Int64
        let relativePath: String
        let absolutePath: String
        let name: String
        let kind: IndexedNodeKind
        let logicalSize: Int64
        let allocatedSize: Int64
        let modificationDate: Date?
        let fileExtension: String?
    }

    /// Indexed entries under `anchorNodeID`, excluding the anchor row (inventory / comparison).
    /// Uses indexed `relative_path` prefix or O(1) full-root totals — not a recursive CTE.
    func countComparisonSubtreeRecords(under anchorNodeID: Int64) throws -> Int {
        let scope = try resolveExportSubtreeScope(anchorNodeID: anchorNodeID)
        try ensureExportQueryIndexes()
        try open()
        let sql: String
        if scope.isIndexedRoot {
            sql = "SELECT COUNT(*) FROM nodes WHERE root_id = ? AND id != ?;"
        } else {
            sql = """
            SELECT COUNT(*) FROM nodes
            WHERE root_id = ? AND id != ? AND relative_path LIKE ? ESCAPE '\\';
            """
        }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        var bind: Int32 = 1
        SQLiteHelpers.bindText(statement, bind, rootID.uuidString)
        bind += 1
        sqlite3_bind_int64(statement, bind, anchorNodeID)
        bind += 1
        if !scope.isIndexedRoot {
            SQLiteHelpers.bindText(statement, bind, scope.descendantPathLikePattern)
        }
        guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int(statement, 0))
    }

    func sampleComparisonSubtreeRecords(under anchorNodeID: Int64, limit: Int = 40) throws -> [ComparisonSubtreeRecord] {
        var rows: [ComparisonSubtreeRecord] = []
        try forEachComparisonSubtreeRecord(under: anchorNodeID) { record in
            if rows.count >= limit { return }
            rows.append(record)
        }
        return rows
    }

    func forEachComparisonSubtreeRecord(
        under anchorNodeID: Int64,
        batchSize: Int = 512,
        handler: (ComparisonSubtreeRecord) throws -> Void
    ) throws {
        try ensureExportQueryIndexes()
        try forEachExportSubtreeDepthFirst(under: anchorNodeID, batchSize: batchSize, handler: handler)
    }

    func exportSubtreeScan(
        under anchorNodeID: Int64,
        batchSize: Int = 512,
        isCancelled: @Sendable () -> Bool = { false },
        handler: @Sendable (ComparisonSubtreeRecord) throws -> Void
    ) async throws {
        try ensureExportQueryIndexes()
        try open()
        guard try node(id: anchorNodeID) != nil else { return }
        var stack: [Int64] = []
        let topLevel = try children(of: anchorNodeID, sort: .nameAscending)
        for child in topLevel.reversed() {
            stack.append(child.id)
        }
        var processedInBatch = 0
        while let nodeID = stack.popLast() {
            if isCancelled() { throw ReportError.cancelled }
            try Task.checkCancellation()
            guard let row = try node(id: nodeID) else { continue }
            let record = ComparisonSubtreeRecord(
                id: row.id,
                relativePath: row.relativePath,
                absolutePath: row.absolutePath,
                name: row.name,
                kind: row.kind,
                logicalSize: row.logicalSize,
                allocatedSize: row.allocatedSize,
                modificationDate: row.modificationDate,
                fileExtension: row.fileExtension
            )
            try handler(record)
            processedInBatch += 1
            if row.kind == .directory || row.kind == .package {
                let children = try children(of: row.id, sort: .nameAscending)
                for child in children.reversed() {
                    stack.append(child.id)
                }
            }
            if processedInBatch >= batchSize {
                processedInBatch = 0
                await Task.yield()
            }
        }
    }

    /// Depth-first walk using `parent_id` index — first row without a full-tree sort or recursive CTE.
    func forEachExportSubtreeDepthFirst(
        under anchorNodeID: Int64,
        batchSize: Int = 512,
        handler: (ComparisonSubtreeRecord) throws -> Void
    ) throws {
        try open()
        guard try node(id: anchorNodeID) != nil else { return }
        var stack: [Int64] = []
        let topLevel = try children(of: anchorNodeID, sort: .nameAscending)
        for child in topLevel.reversed() {
            stack.append(child.id)
        }
        var processed = 0
        while let nodeID = stack.popLast() {
            guard let row = try node(id: nodeID) else { continue }
            let record = ComparisonSubtreeRecord(
                id: row.id,
                relativePath: row.relativePath,
                absolutePath: row.absolutePath,
                name: row.name,
                kind: row.kind,
                logicalSize: row.logicalSize,
                allocatedSize: row.allocatedSize,
                modificationDate: row.modificationDate,
                fileExtension: row.fileExtension
            )
            try handler(record)
            processed += 1
            if row.kind == .directory || row.kind == .package {
                let children = try children(of: row.id, sort: .nameAscending)
                for child in children.reversed() {
                    stack.append(child.id)
                }
            }
            if processed % batchSize == 0 {
                // Cooperative cancellation — caller should yield between batches.
            }
        }
    }

    /// Milliseconds until the first export row is delivered (performance tests).
    func measureExportFirstRowLatencyMs(under anchorNodeID: Int64) throws -> Double {
        let start = CFAbsoluteTimeGetCurrent()
        do {
            try forEachExportSubtreeDepthFirst(under: anchorNodeID, batchSize: 1) { _ in
                throw ExportProbe.stopAfterFirstRow
            }
        } catch ExportProbe.stopAfterFirstRow {
            return (CFAbsoluteTimeGetCurrent() - start) * 1000
        }
        return (CFAbsoluteTimeGetCurrent() - start) * 1000
    }

    private enum ExportProbe: Error {
        case stopAfterFirstRow
    }

    private struct ExportSubtreeScope {
        let anchorNodeID: Int64
        let isIndexedRoot: Bool
        let descendantPathLikePattern: String
    }

    private func resolveExportSubtreeScope(anchorNodeID: Int64) throws -> ExportSubtreeScope {
        try open()
        guard let anchor = try node(id: anchorNodeID) else {
            return ExportSubtreeScope(
                anchorNodeID: anchorNodeID,
                isIndexedRoot: false,
                descendantPathLikePattern: ""
            )
        }
        let isRoot = anchor.parentID == nil
        let pattern: String
        if isRoot {
            pattern = ""
        } else {
            pattern = Self.likeDescendantPattern(for: anchor.relativePath)
        }
        return ExportSubtreeScope(
            anchorNodeID: anchorNodeID,
            isIndexedRoot: isRoot,
            descendantPathLikePattern: pattern
        )
    }

    private static func likeDescendantPattern(for relativePath: String) -> String {
        let escaped = relativePath
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
        return escaped + "/%"
    }

    func findFilesNamedInSubtree(under nodeID: Int64, names: [String], limit: Int = 24) throws -> [IndexedNodeRow] {
        guard !names.isEmpty else { return [] }
        try open()
        let placeholders = names.map { _ in "?" }.joined(separator: ", ")
        let sql = """
        WITH RECURSIVE subtree(id) AS (
            SELECT ?
            UNION ALL
            SELECT n.id FROM nodes n
            INNER JOIN subtree s ON n.parent_id = s.id
            WHERE n.root_id = ?
        )
        SELECT id FROM nodes
        WHERE root_id = ? AND kind = ? AND id IN (SELECT id FROM subtree)
          AND name IN (\(placeholders))
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        var bindIndex: Int32 = 1
        sqlite3_bind_int64(statement, bindIndex, nodeID); bindIndex += 1
        SQLiteHelpers.bindText(statement, bindIndex, rootID.uuidString); bindIndex += 1
        SQLiteHelpers.bindText(statement, bindIndex, rootID.uuidString); bindIndex += 1
        sqlite3_bind_int(statement, bindIndex, Int32(IndexedNodeKind.file.rawValue)); bindIndex += 1
        for name in names {
            SQLiteHelpers.bindText(statement, bindIndex, name)
            bindIndex += 1
        }
        sqlite3_bind_int(statement, bindIndex, Int32(limit))

        var ids: [Int64] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            ids.append(sqlite3_column_int64(statement, 0))
        }
        return try ids.compactMap { try node(id: $0) }
    }

    // MARK: - Private

    private func querySingleNodeID(parentID: Int64?) throws -> Int64? {
        let sql: String
        if parentID == nil {
            sql = "SELECT id FROM nodes WHERE root_id = ? AND parent_id IS NULL LIMIT 1;"
        } else {
            sql = "SELECT id FROM nodes WHERE root_id = ? AND parent_id = ? LIMIT 1;"
        }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, rootID.uuidString)
        if let parentID {
            sqlite3_bind_int64(statement, 2, parentID)
        }
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return sqlite3_column_int64(statement, 0)
    }

    private func row(from statement: OpaquePointer?) -> IndexedNodeRow {
        let parentColumn = sqlite3_column_type(statement, 2)
        let parentID: Int64? = parentColumn == SQLITE_NULL ? nil : sqlite3_column_int64(statement, 2)
        return IndexedNodeRow(
            id: sqlite3_column_int64(statement, 0),
            rootID: UUID(uuidString: SQLiteHelpers.stringColumn(statement, 1)) ?? rootID,
            parentID: parentID,
            name: SQLiteHelpers.stringColumn(statement, 3),
            relativePath: SQLiteHelpers.stringColumn(statement, 4),
            absolutePath: SQLiteHelpers.stringColumn(statement, 5),
            kind: IndexedNodeKind(rawValue: Int(sqlite3_column_int(statement, 6))) ?? .file,
            fileExtension: SQLiteHelpers.optionalStringColumn(statement, 7),
            logicalSize: sqlite3_column_int64(statement, 8),
            allocatedSize: sqlite3_column_int64(statement, 9),
            modificationDate: SQLiteHelpers.dateColumn(statement, 10),
            directChildCount: Int(sqlite3_column_int(statement, 11)),
            subtreeFileCount: Int(sqlite3_column_int(statement, 12)),
            subtreeDirectoryCount: Int(sqlite3_column_int(statement, 13)),
            subtreeLogicalSize: sqlite3_column_int64(statement, 14),
            subtreeAllocatedSize: sqlite3_column_int64(statement, 15)
        )
    }

    private func collectRows(from statement: OpaquePointer?) -> [IndexedNodeRow] {
        var rows: [IndexedNodeRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(row(from: statement))
        }
        return rows
    }

    private func exec(_ sql: String) throws {
        try open()
        var errorMessage: UnsafeMutablePointer<CChar>?
        let code = sqlite3_exec(db, sql, nil, nil, &errorMessage)
        guard code == SQLITE_OK else {
            let message = errorMessage.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(errorMessage)
            throw IndexDatabaseError.execFailed(message)
        }
    }

    private func scalarInt(_ sql: String) throws -> Int {
        Int(try scalarInt64(sql))
    }

    private func scalarInt64(_ sql: String) throws -> Int64 {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
        return sqlite3_column_int64(statement, 0)
    }

    private func setMeta(_ key: String, _ value: String) throws {
        let sql = "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?);"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexDatabaseError.prepareFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        SQLiteHelpers.bindText(statement, 1, key)
        SQLiteHelpers.bindText(statement, 2, value)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw IndexDatabaseError.execFailed(errorMessage)
        }
    }

    private var errorMessage: String {
        String(cString: sqlite3_errmsg(db))
    }

    /// Fast flat inventory seeding for large export regression tests (metadata only).
    func seedSyntheticFlatFileInventory(
        under parentNodeID: Int64,
        absoluteRootPath: String,
        fileCount: Int
    ) async throws {
        try open()
        try exec("PRAGMA synchronous = OFF;")
        try exec("PRAGMA journal_mode = MEMORY;")
        let root = rootID.uuidString
        let ref = Date().timeIntervalSinceReferenceDate
        let escapedRoot = absoluteRootPath.replacingOccurrences(of: "'", with: "''")
        let batchSize = 5_000
        var offset = 0
        while offset < fileCount {
            let take = min(batchSize, fileCount - offset)
            let start = offset + 1
            let end = offset + take
            let sql = """
            WITH RECURSIVE cnt(x) AS (
                SELECT \(start) UNION ALL SELECT x + 1 FROM cnt WHERE x < \(end)
            )
            INSERT INTO nodes (
                root_id, parent_id, name, relative_path, absolute_path, kind, extension,
                logical_size, allocated_size, modification_date
            )
            SELECT
                '\(root)',
                \(parentNodeID),
                'file-' || x || '.txt',
                'batch-' || (x / 1000) || '/file-' || x || '.txt',
                '\(escapedRoot)/batch-' || (x / 1000) || '/file-' || x || '.txt',
                \(IndexedNodeKind.file.rawValue),
                'txt',
                4,
                4096,
                \(ref)
            FROM cnt;
            """
            try exec(sql)
            offset += take
        }
    }
}
