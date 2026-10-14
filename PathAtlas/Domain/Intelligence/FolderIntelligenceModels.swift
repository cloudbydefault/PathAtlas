import Foundation

enum FolderPurposeCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case softwareDevelopment
    case pythonProject
    case powershellModules
    case swiftXcodeProject
    case nodeJavaScriptProject
    case photoCollection
    case videoMediaProject
    case documentCollection
    case archivesBackups
    case applicationResources
    case mixedPurpose
    case unknown

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .softwareDevelopment: "Software development"
        case .pythonProject: "Python project"
        case .powershellModules: "PowerShell modules & scripts"
        case .swiftXcodeProject: "Swift / Xcode project"
        case .nodeJavaScriptProject: "JavaScript / Node.js project"
        case .photoCollection: "Photo collection"
        case .videoMediaProject: "Video / media project"
        case .documentCollection: "Document collection"
        case .archivesBackups: "Archives & backups"
        case .applicationResources: "Application resources"
        case .mixedPurpose: "Mixed-purpose folder"
        case .unknown: "Unknown / insufficient evidence"
        }
    }
}

enum IntelligenceConfidence: String, Codable, Sendable {
    case high
    case moderate
    case low
    case insufficient

    var displayName: String {
        switch self {
        case .high: "High"
        case .moderate: "Moderate"
        case .low: "Low"
        case .insufficient: "Insufficient evidence"
        }
    }
}

struct FolderIntelligenceEvidence: Identifiable, Codable, Sendable, Hashable {
    var id: String { detail + (nodeID.map(String.init) ?? "") }
    let kind: String
    let detail: String
    let nodeID: Int64?
    let rootID: UUID
}

struct FolderCategoryScore: Codable, Sendable, Identifiable {
    var id: String { category.rawValue }
    let category: FolderPurposeCategory
    let score: Int
    let rationale: String
}

struct ExtensionHighlightRow: Codable, Sendable, Identifiable {
    var id: String { ext }
    let ext: String
    let fileCount: Int
    let logicalBytes: Int64
}

struct FolderIntelligenceReport: Codable, Sendable, Identifiable {
    var id: String { "\(rootID.uuidString)-\(nodeID)" }
    let rootID: UUID
    let nodeID: Int64
    let folderName: String
    let absolutePath: String
    let indexBuildToken: String
    let analyzedAt: Date
    let verifiedFacts: [String]
    let primaryCategory: FolderPurposeCategory
    let secondaryCategories: [FolderPurposeCategory]
    let categoryScores: [FolderCategoryScore]
    let inferredPurpose: String
    let explanation: String
    let uncertaintyNotes: [String]
    let confidence: IntelligenceConfidence
    let extensionHighlights: [ExtensionHighlightRow]
    let notablePaths: [FolderIntelligenceEvidence]
    let technologies: [String]
}

enum FolderIntelligencePhase: Equatable, Sendable {
    case idle
    case noSelection
    case indexNotReady
    case folderUnavailable
    case analyzing
    case complete
    case unknownClassification
    case failed(message: String)
}
