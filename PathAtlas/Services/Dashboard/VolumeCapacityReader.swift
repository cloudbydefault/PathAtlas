import Foundation

enum VolumeCapacityReader: Sendable {
    static func read(for url: URL, fileManager: FileManager = .default) -> VolumeCapacityInfo {
        guard fileManager.fileExists(atPath: url.path) else {
            return VolumeCapacityInfo(volumeName: nil, totalBytes: nil, availableBytes: nil, isReadable: false)
        }
        do {
            let keys: Set<URLResourceKey> = [
                .volumeNameKey,
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
                .isVolumeKey
            ]
            let values = try url.resourceValues(forKeys: keys)
            let total = values.volumeTotalCapacity.map { Int64($0) }
            let available = values.volumeAvailableCapacityForImportantUsage
                .map { Int64($0) }
                ?? values.volumeAvailableCapacity.map { Int64($0) }
            let readable = total != nil && available != nil
            return VolumeCapacityInfo(
                volumeName: values.volumeName ?? url.lastPathComponent,
                totalBytes: total,
                availableBytes: available,
                isReadable: readable
            )
        } catch {
            return VolumeCapacityInfo(volumeName: url.lastPathComponent, totalBytes: nil, availableBytes: nil, isReadable: false)
        }
    }

    static func readMacHomeVolume(fileManager: FileManager = .default) -> VolumeCapacityInfo {
        read(for: fileManager.homeDirectoryForCurrentUser, fileManager: fileManager)
    }
}