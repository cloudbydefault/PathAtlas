import Foundation
import Observation

@MainActor
@Observable
final class ComparisonResultsController {
    var filter: ComparisonFilterTab = .all
    var searchText: String = ""
    var sortKey: ComparisonSortKey = .path
    var sortAscending: Bool = true
    var pageIndex: Int = 0
    let pageSize: Int = 150

    private(set) var source: DirectoryComparisonResult?

    func bind(_ result: DirectoryComparisonResult?) {
        source = result
        pageIndex = 0
    }

    var filteredRows: [ComparisonRow] {
        guard let source else { return [] }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var rows = source.rows.filter { row in
            switch filter {
            case .all: true
            case .onlyInA: row.status == .onlyInA
            case .onlyInB: row.status == .onlyInB
            case .changed: row.status == .metadataDiffers || row.status == .typeDiffers
            case .matching: row.status == .matching
            }
        }
        if !query.isEmpty {
            rows = rows.filter { $0.scopeRelativePath.lowercased().contains(query) }
        }
        rows.sort { lhs, rhs in
            let ordered: Bool
            switch sortKey {
            case .path:
                ordered = lhs.scopeRelativePath.localizedStandardCompare(rhs.scopeRelativePath) == .orderedAscending
            case .size:
                let left = lhs.sideA?.logicalSize ?? lhs.sideB?.logicalSize ?? 0
                let right = rhs.sideA?.logicalSize ?? rhs.sideB?.logicalSize ?? 0
                ordered = left < right
            case .status:
                ordered = lhs.status.rawValue < rhs.status.rawValue
            }
            return sortAscending ? ordered : !ordered
        }
        return rows
    }

    var totalFilteredCount: Int { filteredRows.count }

    var pageCount: Int {
        max(1, Int(ceil(Double(totalFilteredCount) / Double(pageSize))))
    }

    var pageRows: [ComparisonRow] {
        let start = pageIndex * pageSize
        guard start < filteredRows.count else { return [] }
        return Array(filteredRows[start..<min(start + pageSize, filteredRows.count)])
    }

    func resetFilters() {
        filter = .all
        searchText = ""
        sortKey = .path
        sortAscending = true
        pageIndex = 0
    }
}
