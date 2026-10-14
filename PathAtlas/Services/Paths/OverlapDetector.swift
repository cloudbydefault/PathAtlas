import Foundation

struct RootPathDescriptor: Sendable, Equatable {
    let id: UUID
    let path: String
}

enum OverlapDetector {
    struct Overlap: Equatable, Sendable {
        let rootA: UUID
        let rootB: UUID
        let relationship: Relationship

        enum Relationship: String, Sendable {
            case identical
            case aContainsB
            case bContainsA
        }
    }

    /// Finds overlapping relationships among roots (identical or nested paths).
    static func findOverlaps(in roots: [RootPathDescriptor]) -> [Overlap] {
        var overlaps: [Overlap] = []
        let sorted = roots.sorted { $0.path.count < $1.path.count }

        for i in 0..<sorted.count {
            for j in (i + 1)..<sorted.count {
                let a = sorted[i]
                let b = sorted[j]
                let pathA = PathUtilities.normalizedPath(a.path)
                let pathB = PathUtilities.normalizedPath(b.path)

                if pathA == pathB {
                    overlaps.append(Overlap(rootA: a.id, rootB: b.id, relationship: .identical))
                } else if PathUtilities.path(b.path, isContainedIn: a.path) {
                    overlaps.append(Overlap(rootA: a.id, rootB: b.id, relationship: .aContainsB))
                } else if PathUtilities.path(a.path, isContainedIn: b.path) {
                    overlaps.append(Overlap(rootA: a.id, rootB: b.id, relationship: .bContainsA))
                }
            }
        }
        return overlaps
    }

    static func warningMessage(for overlap: Overlap, paths: [UUID: String]) -> String {
        let pathA = paths[overlap.rootA] ?? "?"
        let pathB = paths[overlap.rootB] ?? "?"
        switch overlap.relationship {
        case .identical:
            return "Duplicate root: \(pathA)"
        case .aContainsB:
            return "\(pathA) contains nested root \(pathB)"
        case .bContainsA:
            return "\(pathB) contains nested root \(pathA)"
        }
    }
}
