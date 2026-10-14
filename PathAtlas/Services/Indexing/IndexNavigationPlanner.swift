import Foundation

struct ExplorerNavigationTarget: Codable, Sendable, Equatable, Hashable {
    let rootID: UUID
    let nodeID: Int64
}

enum ExtensionFilterScope: Equatable, Sendable {
    case workspace
    case root(UUID)
}

enum IndexNavigationPlanner {
    /// IDs of ancestors that must be expanded to reveal `targetID` (excluding the target itself).
    static func expansionAncestorIDs(in chain: [IndexedNodeRow], targetID: Int64) -> [Int64] {
        guard let targetIndex = chain.firstIndex(where: { $0.id == targetID }) else {
            return chain.dropLast().map(\.id)
        }
        return chain.prefix(upTo: targetIndex).map(\.id)
    }

    static func rootID(forAbsolutePath path: String, roots: [(id: UUID, path: String)]) -> UUID? {
        let normalized = PathUtilities.normalizedPath(path)
        let matches = roots.filter { PathUtilities.path(normalized, isContainedIn: $0.path) }
        return matches.max(by: { $0.path.count < $1.path.count })?.id
    }
}
