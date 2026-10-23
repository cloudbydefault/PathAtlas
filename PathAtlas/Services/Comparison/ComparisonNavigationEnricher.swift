import Foundation

enum ComparisonNavigationEnricher {
    static func enrich(
        rows: [ComparisonRow],
        sideAIsSnapshot: Bool,
        sideBIsSnapshot: Bool,
        liveDatabase: SQLiteIndexDatabase?
    ) async throws -> [ComparisonRow] {
        guard sideAIsSnapshot || sideBIsSnapshot else { return rows }
        guard let liveDatabase else { return rows }

        var enriched: [ComparisonRow] = []
        enriched.reserveCapacity(rows.count)
        for row in rows {
            let sideAPresence = await presence(
                for: row.sideA,
                isSnapshotSide: sideAIsSnapshot,
                liveDatabase: liveDatabase
            )
            let sideBPresence = await presence(
                for: row.sideB,
                isSnapshotSide: sideBIsSnapshot,
                liveDatabase: liveDatabase
            )
            enriched.append(ComparisonRow(
                id: row.id,
                scopeRelativePath: row.scopeRelativePath,
                status: row.status,
                sideA: row.sideA,
                sideB: row.sideB,
                metadataDiffs: row.metadataDiffs,
                sideALivePresence: sideAPresence,
                sideBLivePresence: sideBPresence
            ))
        }
        return enriched
    }

    private static func presence(
        for reference: ComparisonNodeReference?,
        isSnapshotSide: Bool,
        liveDatabase: SQLiteIndexDatabase
    ) async -> ComparisonLivePresence {
        guard isSnapshotSide, let reference else { return .notApplicable }
        if (try? await liveDatabase.node(relativePath: reference.relativePath)) != nil {
            return .inCurrentIndex
        }
        return .historicalMetadataOnly
    }
}
