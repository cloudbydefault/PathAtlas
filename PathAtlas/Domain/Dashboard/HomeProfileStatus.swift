import Foundation

enum HomeDestinationConnection: Equatable, Sendable {
    case connected(volumeName: String?)
    case disconnected
    case needsTrustConfirmation
}

struct HomeProfileFreshPreview: Equatable, Sendable {
    var newCount: Int
    var changedCount: Int
    var unchangedCount: Int
    var removedCount: Int
    var builtAt: Date
}

struct HomeProfileStatus: Identifiable, Equatable, Sendable {
    var id: UUID { profile.id }
    var profile: BackupProfile
    var sourceExists: Bool
    var destinationConnection: HomeDestinationConnection
    var destinationFreeBytes: Int64?
    var freshPreview: HomeProfileFreshPreview?
}