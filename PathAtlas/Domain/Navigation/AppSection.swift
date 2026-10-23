import Foundation

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case overview
    case explorer
    case fileTypes
    case intelligence
    case compare
    case timeline
    case reports

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .explorer: "Explorer"
        case .fileTypes: "File Types"
        case .intelligence: "Intelligence"
        case .compare: "Compare"
        case .timeline: "Timeline"
        case .reports: "Reports"
        }
    }

    var symbolName: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .explorer: "folder"
        case .fileTypes: "doc.badge.gearshape"
        case .intelligence: "sparkles"
        case .compare: "arrow.left.arrow.right"
        case .timeline: "clock.arrow.circlepath"
        case .reports: "doc.richtext"
        }
    }

    var isAvailable: Bool {
        switch self {
        case .overview, .explorer, .fileTypes, .intelligence, .compare, .timeline, .reports: true
        }
    }

    var unavailableReason: String {
        switch self {
        case .intelligence, .compare, .timeline: ""
        default: "Planned for a future release."
        }
    }
}
