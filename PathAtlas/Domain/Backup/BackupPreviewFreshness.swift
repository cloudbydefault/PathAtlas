import Foundation

struct BackupPreviewFreshness: Codable, Equatable, Sendable {
    var profileID: UUID
    var sourcePath: String
    var destinationPath: String
    var builtAt: Date
    var newCount: Int
    var changedCount: Int
    var bytesToTransfer: Int64

    func isValid(for profile: BackupProfile) -> Bool {
        profile.id == profileID
            && PathUtilities.normalizedPath(profile.sourcePath) == PathUtilities.normalizedPath(sourcePath)
            && PathUtilities.normalizedPath(profile.destinationPath) == PathUtilities.normalizedPath(destinationPath)
    }

    func matches(plan: BackupPlan) -> Bool {
        plan.newCount == newCount
            && plan.changedCount == changedCount
            && plan.bytesToTransfer == bytesToTransfer
    }
}