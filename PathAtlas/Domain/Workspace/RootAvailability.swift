import Foundation

enum RootAvailability: String, Codable, Sendable, Equatable {
    case unknown
    case available
    case missing
    case accessDenied
    case notDirectory

    var displayName: String {
        switch self {
        case .unknown: "Unknown"
        case .available: "Available"
        case .missing: "Missing"
        case .accessDenied: "Access Denied"
        case .notDirectory: "Not a Folder"
        }
    }
}
