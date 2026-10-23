import Foundation
import os

struct DirectoryComparisonRequest: Sendable {
    let sideA: DirectoryComparisonSide
    let sideB: DirectoryComparisonSide
}

actor DirectoryComparisonService {
    static let shared = DirectoryComparisonService()

    private let cache = DirectoryComparisonCache()
    private let logger = Logger(subsystem: "com.pathatlas.app", category: "directory-compare")
    private var activeTask: Task<DirectoryComparisonResult, Error>?

    func cancelActiveComparison() {
        activeTask?.cancel()
        activeTask = nil
    }

    func compare(
        request: DirectoryComparisonRequest,
        resolver: ComparisonDatabaseResolver,
        useCache: Bool = true,
        progress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> DirectoryComparisonResult {
        if let existing = activeTask {
            existing.cancel()
        }

        let cacheKey = DirectoryComparisonCache.cacheKey(sideA: request.sideA, sideB: request.sideB)
        if useCache, let cached = await cache.result(for: cacheKey) {
            return cached
        }

        let task = Task {
            try await self.runComparison(request: request, resolver: resolver, cacheKey: cacheKey, progress: progress)
        }
        activeTask = task
        defer { activeTask = nil }
        return try await task.value
    }

    func invalidateCache(forRootID rootID: UUID) async {
        await cache.invalidate(rootID: rootID)
    }

    private func runComparison(
        request: DirectoryComparisonRequest,
        resolver: ComparisonDatabaseResolver,
        cacheKey: String,
        progress: (@Sendable (Double, String) -> Void)?
    ) async throws -> DirectoryComparisonResult {
        let started = Date()
        var warnings: [String] = sideWarnings(for: request.sideA, label: "A")
        warnings.append(contentsOf: sideWarnings(for: request.sideB, label: "B"))

        if request.sideA.rootID == request.sideB.rootID, request.sideA.nodeID == request.sideB.nodeID {
            warnings.append("Side A and Side B reference the same indexed folder.")
        }

        progress?(0.05, "Loading Side A…")
        try Task.checkCancellation()
        let dbA = try await resolver.database(for: request.sideA)
        let entriesA = try await loadEntries(
            database: dbA,
            side: request.sideA,
            progressWeight: 0.45,
            baseProgress: 0.05,
            progress: progress
        )

        progress?(0.52, "Loading Side B…")
        try Task.checkCancellation()
        let dbB = try await resolver.database(for: request.sideB)
        let entriesB = try await loadEntries(
            database: dbB,
            side: request.sideB,
            progressWeight: 0.43,
            baseProgress: 0.52,
            progress: progress
        )

        progress?(0.96, "Diffing…")
        try Task.checkCancellation()
        var (rows, summary) = DirectoryComparisonEngine.buildRows(entriesA: entriesA, entriesB: entriesB)

        if request.sideA.isHistoricalSnapshot || request.sideB.isHistoricalSnapshot {
            warnings.append("Historical snapshots preserve indexed metadata only. PathAtlas is not a backup tool and cannot recover removed file contents.")
            if request.sideA.rootID == request.sideB.rootID {
                let liveDB = try? await resolver.liveDatabase(for: request.sideA.rootID)
                rows = try await ComparisonNavigationEnricher.enrich(
                    rows: rows,
                    sideAIsSnapshot: request.sideA.isHistoricalSnapshot,
                    sideBIsSnapshot: request.sideB.isHistoricalSnapshot,
                    liveDatabase: liveDB
                )
            }
        }

        if warnings.contains(where: { $0.contains("incomplete") || $0.contains("failed") || $0.contains("unavailable") }) {
            warnings.append("Comparison uses indexed metadata only; results may be incomplete until both sides finish scanning.")
        }
        warnings.append("Matching entries are not verified byte-identical—only indexed metadata was compared.")

        let result = DirectoryComparisonResult(
            sideA: request.sideA,
            sideB: request.sideB,
            statsA: stats(from: entriesA),
            statsB: stats(from: entriesB),
            summary: summary,
            rows: rows,
            warnings: warnings,
            generatedAt: Date(),
            cacheKey: cacheKey,
            durationSeconds: Date().timeIntervalSince(started)
        )

        await cache.store(result)
        progress?(1.0, "Complete")
        logger.info("Comparison finished rows=\(rows.count) duration=\(result.durationSeconds, privacy: .public)s")
        return result
    }

    private func loadEntries(
        database: SQLiteIndexDatabase,
        side: DirectoryComparisonSide,
        progressWeight: Double,
        baseProgress: Double,
        progress: (@Sendable (Double, String) -> Void)?
    ) async throws -> [String: ComparisonIndexEntry] {
        guard side.indexIsComplete else {
            throw DirectoryComparisonError.sideNotReady(side.folderDisplayName)
        }

        guard try await database.hasIndexContent() else {
            throw DirectoryComparisonError.missingIndex(side.rootDisplayName)
        }

        var map: [String: ComparisonIndexEntry] = [:]
        var count = 0

        var itemIndex = 0
        try await database.forEachComparisonSubtreeRecord(under: side.nodeID) { record in
            itemIndex += 1
            if itemIndex % 256 == 0, Task.isCancelled {
                throw CancellationError()
            }
            guard let scopePath = ComparisonPathMatcher.scopeRelativePath(
                fullRelativePath: record.relativePath,
                anchorRelativePath: side.anchorRelativePath
            ) else { return }

            let key = ComparisonPathMatcher.matchKey(forScopeRelativePath: scopePath)
            if map[key] != nil {
                // Duplicate keys after normalization — keep first (case-sensitive path segments preserved in display).
                return
            }

            map[key] = ComparisonIndexEntry(
                matchKey: key,
                scopeRelativePath: scopePath,
                nodeID: record.id,
                rootID: side.rootID,
                absolutePath: record.absolutePath,
                relativePath: record.relativePath,
                name: record.name,
                kind: record.kind,
                logicalSize: record.logicalSize,
                allocatedSize: record.allocatedSize,
                modificationDate: record.modificationDate,
                fileExtension: record.fileExtension
            )
            count += 1
            if count % 800 == 0 {
                progress?(baseProgress + progressWeight * 0.9, "Indexed \(count) entries…")
            }
        }
        return map
    }

    private func stats(from entries: [String: ComparisonIndexEntry]) -> ComparisonSideStats {
        var stats = ComparisonSideStats()
        for entry in entries.values {
            DirectoryComparisonEngine.accumulateStats(into: &stats, entry: entry)
        }
        return stats
    }

    private func sideWarnings(for side: DirectoryComparisonSide, label: String) -> [String] {
        var items: [String] = []
        if side.availabilitySummary != "Available" {
            items.append("Side \(label) root is \(side.availabilitySummary.lowercased()).")
        }
        if !side.indexIsComplete {
            items.append("Side \(label) index scan is incomplete (\(side.scanPhaseSummary)).")
        }
        if side.indexBuildToken == nil {
            items.append("Side \(label) is missing an index build token; cache invalidation may be unreliable.")
        }
        if side.isHistoricalSnapshot {
            items.append("Side \(label) (\(side.sourceDisplayName)) is a read-only historical snapshot.")
        }
        return items
    }
}

extension DirectoryComparisonService {
    func compare(
        request: DirectoryComparisonRequest,
        liveLookup: some IndexDatabaseLookup,
        snapshotStore: IndexSnapshotStore = .shared,
        useCache: Bool = true,
        progress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> DirectoryComparisonResult {
        let resolver = ComparisonDatabaseResolver(liveLookup: liveLookup, snapshotStore: snapshotStore)
        return try await compare(request: request, resolver: resolver, useCache: useCache, progress: progress)
    }

    func compare(
        request: DirectoryComparisonRequest,
        indexStore: IndexStore,
        useCache: Bool = true,
        progress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> DirectoryComparisonResult {
        try await compare(
            request: request,
            liveLookup: indexStore,
            snapshotStore: .shared,
            useCache: useCache,
            progress: progress
        )
    }
}

enum DirectoryComparisonError: LocalizedError {
    case sideNotReady(String)
    case missingIndex(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .sideNotReady(let name): "“\(name)” does not have a completed index scan yet."
        case .missingIndex(let root): "No SQLite index found for “\(root)”."
        case .cancelled: "Comparison was cancelled."
        }
    }
}
