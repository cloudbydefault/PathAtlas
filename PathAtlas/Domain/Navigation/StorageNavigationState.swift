import Foundation

enum StoragePanel: String, CaseIterable, Identifiable, Sendable {
    case overview
    case volumes
    case categories
    case largestFiles
    case folders
    case applications
    case cleanup

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .volumes: "Volumes"
        case .categories: "File types"
        case .largestFiles: "Large files"
        case .folders: "Large folders"
        case .applications: "Applications"
        case .cleanup: "Cleanup"
        }
    }

    var symbolName: String {
        switch self {
        case .overview: "chart.pie.fill"
        case .volumes: "externaldrive.fill"
        case .categories: "doc.badge.ellipsis"
        case .largestFiles: "doc.fill"
        case .folders: "folder.fill"
        case .applications: "app.fill"
        case .cleanup: "trash"
        }
    }
}

struct StorageNavigationState: Sendable, Equatable {
    var panel: StoragePanel = .overview
    var sortOrder: StorageSortOrder = .sizeDescending
    var searchQuery: String = ""
    var selectedItemIDs: Set<String> = []
    var detailItemID: String?
    var returnPanel: StoragePanel?
    var pendingReturnFromExplorer: Bool = false
    var selectedExtensionFilter: String?
}