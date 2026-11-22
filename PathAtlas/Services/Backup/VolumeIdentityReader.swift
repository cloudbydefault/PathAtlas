import Foundation

enum VolumeIdentityReader: Sendable {
    static func identity(for url: URL, fileManager: FileManager = .default) -> VolumeIdentity {
        guard fileManager.fileExists(atPath: url.path) else {
            return VolumeIdentity(volumeName: nil, volumeUUID: nil, isRemovable: nil, isReadable: false)
        }
        do {
            let keys: Set<URLResourceKey> = [
                .volumeNameKey,
                .volumeUUIDStringKey,
                .volumeIsRemovableKey,
                .volumeTotalCapacityKey
            ]
            let values = try url.resourceValues(forKeys: keys)
            return VolumeIdentity(
                volumeName: values.volumeName,
                volumeUUID: values.volumeUUIDString,
                isRemovable: values.volumeIsRemovable,
                isReadable: values.volumeTotalCapacity != nil
            )
        } catch {
            return VolumeIdentity(volumeName: url.lastPathComponent, volumeUUID: nil, isRemovable: nil, isReadable: false)
        }
    }
}