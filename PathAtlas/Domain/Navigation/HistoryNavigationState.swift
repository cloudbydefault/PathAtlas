import Foundation

enum HistoryPrimaryTab: String, CaseIterable, Identifiable, Sendable {
    case backups
    case changes
    case reports

    var id: String { rawValue }

    var title: String {
        switch self {
        case .backups: "Backups"
        case .changes: "Changes"
        case .reports: "Reports"
        }
    }

    var symbolName: String {
        switch self {
        case .backups: "externaldrive.fill.badge.checkmark"
        case .changes: "arrow.triangle.branch"
        case .reports: "doc.richtext"
        }
    }
}

enum HistoryChangesTab: String, CaseIterable, Identifiable, Sendable {
    case compare
    case timeline

    var id: String { rawValue }

    var title: String {
        switch self {
        case .compare: "Compare folders"
        case .timeline: "Structure timeline"
        }
    }
}

struct HistoryNavigationState: Sendable, Equatable {
    var primaryTab: HistoryPrimaryTab = .backups
    var changesTab: HistoryChangesTab = .compare
    var preselectedReportCategory: ReportCategory?
    var selectedProfileID: UUID?
    var selectedBackupSourceKey: String?
    var selectedBackupVersion: Int?
}