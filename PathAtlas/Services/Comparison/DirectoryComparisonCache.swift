import Foundation

actor DirectoryComparisonCache {
    private var storage: [String: DirectoryComparisonResult] = [:]
    private let maxEntries = 12

    func result(for key: String) -> DirectoryComparisonResult? {
        storage[key]
    }

    func store(_ result: DirectoryComparisonResult) {
        storage[result.cacheKey] = result
        if storage.count > maxEntries {
            let oldest = storage.min(by: { $0.value.generatedAt < $1.value.generatedAt })?.key
            if let oldest { storage.removeValue(forKey: oldest) }
        }
    }

    func invalidate(rootID: UUID) {
        storage = storage.filter { _, value in
            value.sideA.rootID != rootID && value.sideB.rootID != rootID
        }
    }

    static func cacheKey(sideA: DirectoryComparisonSide, sideB: DirectoryComparisonSide) -> String {
        [
            sideA.rootID.uuidString,
            String(sideA.nodeID),
            sideA.snapshotID?.uuidString ?? "live",
            sideA.indexBuildToken ?? "none",
            sideB.rootID.uuidString,
            String(sideB.nodeID),
            sideB.snapshotID?.uuidString ?? "live",
            sideB.indexBuildToken ?? "none"
        ].joined(separator: "|")
    }
}
