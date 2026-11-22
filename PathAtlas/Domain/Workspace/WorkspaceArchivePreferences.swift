import Foundation

struct WorkspaceArchivePreferences: Codable, Sendable, Equatable {
    var destinationPath: String?

    static let empty = WorkspaceArchivePreferences(destinationPath: nil)
}