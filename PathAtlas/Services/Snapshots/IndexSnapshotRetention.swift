import Foundation

enum IndexSnapshotRetention {
    /// Returns snapshot IDs to remove after keeping the newest `limit` entries.
    static func overflowSnapshotIDs(
        sortedNewestFirst: [UUID],
        retentionLimit: Int
    ) -> [UUID] {
        guard sortedNewestFirst.count > retentionLimit else { return [] }
        return Array(sortedNewestFirst.suffix(from: retentionLimit))
    }
}
