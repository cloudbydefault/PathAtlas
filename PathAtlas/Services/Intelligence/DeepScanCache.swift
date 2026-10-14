import Foundation

struct DeepScanCache {
    func load(rootID: UUID, folderNodeID: Int64, buildToken: String, fileManager: FileManager = .default) throws -> DeepScanReport? {
        let url = try cacheURL(rootID: rootID, folderNodeID: folderNodeID, fileManager: fileManager)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        let report = try JSONDecoder().decode(DeepScanReport.self, from: Data(contentsOf: url))
        guard report.indexBuildToken == buildToken else { return nil }
        return report
    }

    func save(_ report: DeepScanReport, fileManager: FileManager = .default) throws {
        let url = try cacheURL(rootID: report.rootID, folderNodeID: report.folderNodeID, fileManager: fileManager)
        let dir = url.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: dir.path) {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        try JSONEncoder().encode(report).write(to: url, options: .atomic)
    }

    func remove(rootID: UUID, folderNodeID: Int64, fileManager: FileManager = .default) throws {
        let url = try cacheURL(rootID: rootID, folderNodeID: folderNodeID, fileManager: fileManager)
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }

    func removeAll(for rootID: UUID, fileManager: FileManager = .default) throws {
        let dir = try intelligenceRootDirectory(fileManager: fileManager)
            .appendingPathComponent(rootID.uuidString, isDirectory: true)
        guard fileManager.fileExists(atPath: dir.path) else { return }
        let contents = try fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        for file in contents where file.lastPathComponent.hasSuffix("-deep.json") {
            try fileManager.removeItem(at: file)
        }
    }

    private func cacheURL(rootID: UUID, folderNodeID: Int64, fileManager: FileManager) throws -> URL {
        try intelligenceRootDirectory(fileManager: fileManager)
            .appendingPathComponent(rootID.uuidString, isDirectory: true)
            .appendingPathComponent("\(folderNodeID)-deep.json", isDirectory: false)
    }

    private func intelligenceRootDirectory(fileManager: FileManager) throws -> URL {
        try PathAtlasStoragePaths.storageDirectory(fileManager: fileManager)
            .appendingPathComponent("intelligence", isDirectory: true)
    }
}
