import Foundation

enum ExplorerSortOrder: String, CaseIterable, Identifiable, Sendable {
    case nameAscending
    case nameDescending
    case sizeDescending
    case sizeAscending
    case dateDescending
    case dateAscending

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nameAscending: "Name (A–Z)"
        case .nameDescending: "Name (Z–A)"
        case .sizeDescending: "Size (Largest)"
        case .sizeAscending: "Size (Smallest)"
        case .dateDescending: "Date (Newest)"
        case .dateAscending: "Date (Oldest)"
        }
    }

    var sqlClause: String {
        switch self {
        case .nameAscending: "name COLLATE NOCASE ASC"
        case .nameDescending: "name COLLATE NOCASE DESC"
        case .sizeDescending: "subtree_logical_size DESC, name COLLATE NOCASE ASC"
        case .sizeAscending: "subtree_logical_size ASC, name COLLATE NOCASE ASC"
        case .dateDescending: "modification_date DESC, name COLLATE NOCASE ASC"
        case .dateAscending: "modification_date ASC, name COLLATE NOCASE ASC"
        }
    }

    var fileListSQLClause: String {
        switch self {
        case .nameAscending: "name COLLATE NOCASE ASC"
        case .nameDescending: "name COLLATE NOCASE DESC"
        case .sizeDescending: "logical_size DESC, name COLLATE NOCASE ASC"
        case .sizeAscending: "logical_size ASC, name COLLATE NOCASE ASC"
        case .dateDescending: "modification_date DESC, name COLLATE NOCASE ASC"
        case .dateAscending: "modification_date ASC, name COLLATE NOCASE ASC"
        }
    }
}
