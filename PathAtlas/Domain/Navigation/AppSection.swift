import Foundation

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case backupSync
    case explorer
    case storage
    case historyReports

    // Embedded tools (not in primary sidebar; routed programmatically)
    case fileTypes
    case intelligence

    var id: String { rawValue }

    static var primaryNavigation: [AppSection] {
        [.dashboard, .backupSync, .explorer, .storage, .historyReports]
    }

    var title: String {
        switch self {
        case .dashboard: "Home"
        case .backupSync: "Backup & Sync"
        case .explorer: "Explorer"
        case .storage: "Storage"
        case .historyReports: "History"
        case .fileTypes: "File Types"
        case .intelligence: "Intelligence"
        }
    }

    var subtitle: String {
        switch self {
        case .dashboard: "Status & quick actions"
        case .backupSync: "Archive your Mac"
        case .explorer: "Folders & inventories"
        case .storage: "What uses space"
        case .historyReports: "Versions & reports"
        case .fileTypes: "Extensions"
        case .intelligence: "Folder understanding"
        }
    }

    var symbolName: String {
        switch self {
        case .dashboard: "house.fill"
        case .backupSync: "externaldrive.fill.badge.checkmark"
        case .explorer: "folder.fill"
        case .storage: "chart.pie.fill"
        case .historyReports: "clock.arrow.circlepath"
        case .fileTypes: "doc.badge.gearshape"
        case .intelligence: "sparkles"
        }
    }

    var isAvailable: Bool {
        switch self {
        case .dashboard, .backupSync, .explorer, .storage, .historyReports, .fileTypes, .intelligence:
            true
        }
    }

    var unavailableReason: String {
        "This section is not available."
    }
}