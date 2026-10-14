import Foundation

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case overview
    case explorer
    case fileTypes
    case intelligence
    case compare
    case reports

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .explorer: "Explorer"
        case .fileTypes: "File Types"
        case .intelligence: "Intelligence"
        case .compare: "Compare"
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
        case .reports: "doc.richtext"
        }
    }

    var isAvailable: Bool {
        switch self {
        case .overview, .explorer, .fileTypes, .intelligence, .compare: true
        case .reports: false
        }
    }

    var unavailableReason: String {
        switch self {
        case .intelligence, .compare: ""
        default: "Planned for a future release."
        }
    }
}
