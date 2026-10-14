import Foundation

struct FolderIntelligenceCache {
    func load(rootID: UUID, nodeID: Int64, buildToken: String, fileManager: FileManager = .default) throws -> FolderIntelligenceReport? {
        let url = try cacheURL(rootID: rootID, nodeID: nodeID, fileManager: fileManager)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        let report = try JSONDecoder().decode(FolderIntelligenceReport.self, from: data)
        guard report.indexBuildToken == buildToken else { return nil }
        return report
    }

    func save(_ report: FolderIntelligenceReport, fileManager: FileManager = .default) throws {
        let url = try cacheURL(rootID: report.rootID, nodeID: report.nodeID, fileManager: fileManager)
        let dir = url.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: dir.path) {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let data = try JSONEncoder().encode(report)
        try data.write(to: url, options: .atomic)
    }

    func removeAll(for rootID: UUID, fileManager: FileManager = .default) throws {
        let dir = try intelligenceRootDirectory(fileManager: fileManager)
            .appendingPathComponent(rootID.uuidString, isDirectory: true)
        if fileManager.fileExists(atPath: dir.path) {
            try fileManager.removeItem(at: dir)
        }
    }

    private func cacheURL(rootID: UUID, nodeID: Int64, fileManager: FileManager) throws -> URL {
        try intelligenceRootDirectory(fileManager: fileManager)
            .appendingPathComponent(rootID.uuidString, isDirectory: true)
            .appendingPathComponent("\(nodeID).json", isDirectory: false)
    }

    private func intelligenceRootDirectory(fileManager: FileManager) throws -> URL {
        try PathAtlasStoragePaths.storageDirectory(fileManager: fileManager)
            .appendingPathComponent("intelligence", isDirectory: true)
    }
}
