import Foundation

struct MountedVolumeSummary: Identifiable, Sendable, Equatable {
    var id: String { mountPath }
    let mountPath: String
    let volumeName: String
    let capacity: VolumeCapacityInfo
    let identity: VolumeIdentity
}

enum MountedVolumeDiscovery: Sendable {
    static func list(fileManager: FileManager = .default) -> [MountedVolumeSummary] {
        guard let urls = fileManager.mountedVolumeURLs(
            includingResourceValuesForKeys: [.volumeNameKey, .volumeIsRemovableKey],
            options: [.skipHiddenVolumes]
        ) else {
            return []
        }
        return urls.map { url in
            let path = PathUtilities.standardizedPath(for: url)
            let capacity = VolumeCapacityReader.read(for: url, fileManager: fileManager)
            let identity = VolumeIdentityReader.identity(for: url, fileManager: fileManager)
            let name = identity.volumeName ?? url.lastPathComponent
            return MountedVolumeSummary(mountPath: path, volumeName: name, capacity: capacity, identity: identity)
        }
        .sorted { $0.volumeName.localizedCaseInsensitiveCompare($1.volumeName) == .orderedAscending }
    }
}