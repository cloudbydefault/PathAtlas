import Foundation

enum DirectoryComparisonEngine {
    static func buildRows(
        entriesA: [String: ComparisonIndexEntry],
        entriesB: [String: ComparisonIndexEntry]
    ) -> (rows: [ComparisonRow], summary: ComparisonSummary) {
        var keys = Set(entriesA.keys)
        keys.formUnion(entriesB.keys)

        var summary = ComparisonSummary()
        var rows: [ComparisonRow] = []
        rows.reserveCapacity(keys.count)

        for key in keys.sorted() {
            let a = entriesA[key]
            let b = entriesB[key]
            let scopePath = a?.scopeRelativePath ?? b?.scopeRelativePath ?? key

            let (status, diffs): (ComparisonEntryStatus, [ComparisonMetadataField]) = {
                switch (a, b) {
                case (.some(let left), .some(let right)):
                    return classify(left: left, right: right)
                case (.some, .none):
                    return (.onlyInA, [])
                case (.none, .some):
                    return (.onlyInB, [])
                case (.none, .none):
                    return (.unknown, [])
                }
            }()

            switch status {
            case .matching: summary.matching += 1
            case .metadataDiffers: summary.metadataDiffers += 1
            case .typeDiffers: summary.typeDiffers += 1
            case .onlyInA: summary.onlyInA += 1
            case .onlyInB: summary.onlyInB += 1
            case .unknown: summary.unknown += 1
            }

            rows.append(ComparisonRow(
                id: key,
                scopeRelativePath: scopePath,
                status: status,
                sideA: a?.reference,
                sideB: b?.reference,
                metadataDiffs: diffs
            ))
        }

        return (rows, summary)
    }

    static func accumulateStats(into stats: inout ComparisonSideStats, entry: ComparisonIndexEntry) {
        stats.totalEntries += 1
        switch entry.kind {
        case .file:
            stats.fileCount += 1
            stats.logicalBytes += entry.logicalSize
        case .directory:
            stats.directoryCount += 1
        case .symlink:
            stats.symlinkCount += 1
        case .package:
            stats.packageCount += 1
        }
    }

    private static func classify(
        left: ComparisonIndexEntry,
        right: ComparisonIndexEntry
    ) -> (ComparisonEntryStatus, [ComparisonMetadataField]) {
        var diffs: [ComparisonMetadataField] = []
        if left.kind != right.kind {
            diffs.append(.kind)
            return (.typeDiffers, diffs)
        }
        if left.logicalSize != right.logicalSize { diffs.append(.logicalSize) }
        if left.allocatedSize != right.allocatedSize { diffs.append(.allocatedSize) }
        if !datesEqual(left.modificationDate, right.modificationDate) { diffs.append(.modificationDate) }
        if left.fileExtension != right.fileExtension { diffs.append(.fileExtension) }
        if diffs.isEmpty { return (.matching, []) }
        return (.metadataDiffers, diffs)
    }

    private static func datesEqual(_ a: Date?, _ b: Date?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case (.some(let left), .some(let right)):
            abs(left.timeIntervalSinceReferenceDate - right.timeIntervalSinceReferenceDate) < 0.5
        default: false
        }
    }
}
