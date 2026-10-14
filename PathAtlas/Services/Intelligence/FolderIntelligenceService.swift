import Foundation

enum FolderIntelligenceServiceError: LocalizedError {
    case nodeNotFound
    case notAnalyzableKind

    var errorDescription: String? {
        switch self {
        case .nodeNotFound: "The selected item is not in the index."
        case .notAnalyzableKind: "Intelligence applies to folders and packages."
        }
    }
}

actor FolderIntelligenceService {
    static let shared = FolderIntelligenceService()
    private let cache = FolderIntelligenceCache()

    func analyze(
        rootID: UUID,
        nodeID: Int64,
        database: SQLiteIndexDatabase,
        forceRefresh: Bool = false
    ) async throws -> FolderIntelligenceReport {
        let token = try await database.indexBuildToken() ?? ""
        if !forceRefresh, let cached = try cache.load(rootID: rootID, nodeID: nodeID, buildToken: token) {
            return cached
        }

        guard let node = try await database.node(id: nodeID) else {
            throw FolderIntelligenceServiceError.nodeNotFound
        }
        guard node.kind == .directory || node.kind == .package else {
            throw FolderIntelligenceServiceError.notAnalyzableKind
        }

        let breakdown = try await database.subtreeExtensionBreakdown(under: nodeID)
        let children = try await database.directChildNames(parentID: nodeID)
        let manifests = try await database.findFilesNamedInSubtree(
            under: nodeID,
            names: FolderIntelligenceManifests.allManifestFilenames
        )

        let context = FolderIntelligenceAnalysisContext(
            rootID: rootID,
            node: node,
            indexBuildToken: token,
            extensionBreakdown: breakdown,
            directChildren: children,
            manifestHits: manifests
        )
        let report = FolderIntelligenceAnalyzer.analyze(context)
        try cache.save(report)
        return report
    }

    func purgeCache(for rootID: UUID) throws {
        try cache.removeAll(for: rootID)
        try DeepScanCache().removeAll(for: rootID)
    }
}
