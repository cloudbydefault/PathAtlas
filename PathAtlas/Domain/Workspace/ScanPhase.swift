import Foundation

enum ScanPhase: Equatable, Sendable {
    case idle
    case queued
    case scanning(itemsVisited: Int, progressHint: Double?)
    case completed
    case failed(message: String)
    case cancelled

    var isActive: Bool {
        switch self {
        case .queued, .scanning: true
        default: false
        }
    }

    var displayName: String {
        switch self {
        case .idle: "Not Scanned"
        case .queued: "Queued"
        case .scanning: "Scanning"
        case .completed: "Complete"
        case .failed: "Failed"
        case .cancelled: "Cancelled"
        }
    }
}
