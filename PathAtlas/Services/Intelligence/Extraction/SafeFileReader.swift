import Foundation

enum SafeFileReaderError: LocalizedError {
    case notFound
    case iCloudPlaceholder
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .notFound: "File is not available on disk."
        case .iCloudPlaceholder: "File is an iCloud placeholder and was not downloaded."
        case .unreadable(let detail): detail
        }
    }
}

enum SafeFileReader {
    static func readPrefix(
        at path: String,
        maxBytes: Int64,
        fileManager: FileManager = .default
    ) throws -> Data {
        let url = URL(fileURLWithPath: path)
        guard fileManager.fileExists(atPath: path) else {
            throw SafeFileReaderError.notFound
        }

        let resourceKeys: Set<URLResourceKey> = [
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey,
            .fileSizeKey
        ]
        let values = try url.resourceValues(forKeys: resourceKeys)
        if values.isUbiquitousItem == true {
            let status = values.ubiquitousItemDownloadingStatus
            if status != .current && status != .downloaded {
                throw SafeFileReaderError.iCloudPlaceholder
            }
        }

        let size = Int64(values.fileSize ?? 0)
        if size > maxBytes {
            throw SafeFileReaderError.unreadable("File exceeds the \(ByteFormatting.string(for: maxBytes)) Deep Scan limit.")
        }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: Int(maxBytes))
        guard let data else {
            throw SafeFileReaderError.unreadable("Could not read file data.")
        }
        return data
    }
}
