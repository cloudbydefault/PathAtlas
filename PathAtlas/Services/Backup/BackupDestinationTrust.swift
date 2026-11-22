import Foundation

enum BackupDestinationTrustLevel: Equatable, Sendable {
    case trusted
    case needsConfirmation(reason: String)
}

enum BackupDestinationTrust: Sendable {
    /// Path alone is not proof of identity — compare volume UUID when available.
    static func evaluate(
        destinationURL: URL,
        savedVolumeUUID: String?,
        fileManager: FileManager = .default
    ) -> BackupDestinationTrustLevel {
        let studio = BackupPathSafety.studioRoot(under: destinationURL)
        let catalogURL = BackupManifestStore.catalogURL(studioRoot: studio)
        let hasExistingArchive = fileManager.fileExists(atPath: catalogURL.path)
        let currentUUID = VolumeIdentityReader.identity(for: destinationURL, fileManager: fileManager).volumeUUID
        return evaluateIdentity(
            destinationExists: fileManager.fileExists(atPath: destinationURL.path),
            savedVolumeUUID: savedVolumeUUID,
            currentVolumeUUID: currentUUID,
            hasExistingArchive: hasExistingArchive
        )
    }

    static func evaluateIdentity(
        destinationExists: Bool,
        savedVolumeUUID: String?,
        currentVolumeUUID: String?,
        hasExistingArchive: Bool
    ) -> BackupDestinationTrustLevel {
        guard destinationExists else {
            return .needsConfirmation(reason: "The destination folder is not available. Reconnect or choose a new location.")
        }

        if let saved = savedVolumeUUID, let currentUUID = currentVolumeUUID {
            if saved != currentUUID {
                if hasExistingArchive {
                    return .needsConfirmation(
                        reason: "This folder is on a different volume than your saved archive. Confirm you want to use it, or choose another destination to avoid mixing unrelated archives."
                    )
                }
                return .needsConfirmation(
                    reason: "This location appears to be on a different drive than before. Confirm this is the correct destination."
                )
            }
            return .trusted
        }

        if savedVolumeUUID == nil, currentVolumeUUID == nil, hasExistingArchive {
            return .needsConfirmation(
                reason: "PathAtlas found an existing archive here but could not verify the drive identity. Confirm this is your archive."
            )
        }

        if savedVolumeUUID != nil, currentVolumeUUID == nil {
            return .needsConfirmation(
                reason: "This drive’s identity could not be read. Confirm you selected the correct destination."
            )
        }

        return .trusted
    }
}