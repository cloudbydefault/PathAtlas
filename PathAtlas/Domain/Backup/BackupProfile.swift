import Foundation

struct BackupProfile: Codable, Identifiable, Sendable, Equatable {
    var id: UUID
    var name: String
    var sourcePath: String
    var sourceBookmarkData: Data?
    var destinationPath: String
    var destinationBookmarkData: Data?
    /// `volumeUUIDString` from URL resource values when destination was last confirmed.
    var destinationVolumeUUID: String?
    var preferredMode: BackupOperationMode
    var verifySHA256: Bool
    var lastCompletedAt: Date?
    var lastRunStatus: BackupProfileRunStatus?

    static func defaultName(sourceURL: URL, destinationURL: URL) -> String {
        let src = sourceURL.lastPathComponent.isEmpty ? "Source" : sourceURL.lastPathComponent
        let dst = destinationURL.lastPathComponent.isEmpty ? "Archive" : destinationURL.lastPathComponent
        return "\(src) → \(dst)"
    }
}

enum BackupProfileRunStatus: String, Codable, Sendable {
    case success
    case incomplete
    case failed
    case cancelled
}

enum BackupSyncWorkflowStep: Int, CaseIterable, Identifiable, Sendable {
    case source = 1
    case destination = 2
    case preview = 3
    case run = 4
    case result = 5

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .source: "Source"
        case .destination: "Destination"
        case .preview: "Preview"
        case .run: "Run"
        case .result: "Result"
        }
    }
}

struct VolumeIdentity: Equatable, Sendable {
    var volumeName: String?
    var volumeUUID: String?
    var isRemovable: Bool?
    var isReadable: Bool
}