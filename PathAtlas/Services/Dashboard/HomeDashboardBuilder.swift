import Foundation

enum HomeDashboardBuilder: Sendable {
    static func profileStatuses(
        profiles: [BackupProfile],
        previewFreshness: BackupPreviewFreshness?,
        currentPlan: BackupPlan,
        fileManager: FileManager = .default
    ) -> [HomeProfileStatus] {
        profiles.map { profile in
            status(
                for: profile,
                previewFreshness: previewFreshness,
                currentPlan: currentPlan,
                fileManager: fileManager
            )
        }
    }

    static func status(
        for profile: BackupProfile,
        previewFreshness: BackupPreviewFreshness?,
        currentPlan: BackupPlan,
        fileManager: FileManager = .default
    ) -> HomeProfileStatus {
        let sourceExists = fileManager.fileExists(atPath: profile.sourcePath)
        let destURL = URL(fileURLWithPath: profile.destinationPath, isDirectory: true)
        let destExists = fileManager.fileExists(atPath: destURL.path)

        let connection: HomeDestinationConnection
        var freeBytes: Int64?

        if !destExists {
            connection = .disconnected
        } else {
            let trust = BackupDestinationTrust.evaluate(
                destinationURL: destURL,
                savedVolumeUUID: profile.destinationVolumeUUID,
                fileManager: fileManager
            )
            if case .needsConfirmation = trust {
                connection = .needsTrustConfirmation
            } else {
                let vol = VolumeCapacityReader.read(for: destURL, fileManager: fileManager)
                freeBytes = vol.availableBytes
                let name = vol.volumeName ?? VolumeIdentityReader.identity(for: destURL).volumeName
                connection = vol.isReadable || destExists
                    ? .connected(volumeName: name)
                    : .disconnected
            }
        }

        let freshPreview: HomeProfileFreshPreview? = {
            guard let freshness = previewFreshness,
                  freshness.isValid(for: profile),
                  !currentPlan.entries.isEmpty,
                  freshness.matches(plan: currentPlan) else {
                return nil
            }
            return HomeProfileFreshPreview(
                newCount: currentPlan.newCount,
                changedCount: currentPlan.changedCount,
                unchangedCount: currentPlan.unchangedCount,
                removedCount: currentPlan.removedCount,
                builtAt: freshness.builtAt
            )
        }()

        return HomeProfileStatus(
            profile: profile,
            sourceExists: sourceExists,
            destinationConnection: connection,
            destinationFreeBytes: freeBytes,
            freshPreview: freshPreview
        )
    }
}