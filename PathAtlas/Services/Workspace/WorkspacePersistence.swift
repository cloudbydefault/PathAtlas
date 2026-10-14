import Foundation
import os

struct WorkspacePersistence: Sendable {
    private let logger = Logger(subsystem: "com.pathatlas.app", category: "persistence")
    private let fileName = "workspace.json"
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init() {
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    func storageURL(fileManager: FileManager = .default) throws -> URL {
        try PathAtlasStoragePaths.workspaceJSONURL(fileManager: fileManager)
    }

    func load(from url: URL? = nil, fileManager: FileManager = .default) throws -> WorkspaceSnapshot {
        let target = try url ?? storageURL(fileManager: fileManager)
        guard fileManager.fileExists(atPath: target.path) else {
            return WorkspaceSnapshot()
        }
        let data = try Data(contentsOf: target)
        return try decoder.decode(WorkspaceSnapshot.self, from: data)
    }

    func save(_ snapshot: WorkspaceSnapshot, to url: URL? = nil, fileManager: FileManager = .default) throws {
        let target = try url ?? storageURL(fileManager: fileManager)
        let data = try encoder.encode(snapshot)
        try data.write(to: target, options: [.atomic])
        logger.info("Saved workspace with \(snapshot.roots.count) roots")
    }
}
