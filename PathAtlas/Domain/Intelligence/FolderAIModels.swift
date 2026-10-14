import Foundation

enum AIModelAvailability: Equatable, Sendable {
    case checking
    case available
    case unavailable(reason: String)
}

enum AIGenerationPhase: Equatable, Sendable {
    case idle
    case preparingEvidence
    case generating
    case complete
    case cancelled
    case failed(message: String)
}

struct FolderEvidenceItem: Codable, Sendable, Identifiable, Hashable {
    var id: String { evidenceID }
    let evidenceID: String
    let nodeID: Int64
    let rootID: UUID
    let relativePath: String
    let kind: String
    let detail: String
}

struct FolderEvidencePackage: Sendable {
    let rootID: UUID
    let folderNodeID: Int64
    let folderName: String
    let indexBuildToken: String
    let structuralSummary: String
    let primaryCategory: String
    let verifiedFacts: [String]
    let deepScanComplete: Bool
    let deepScanStatus: String
    let extractedSnippets: [(evidenceID: String, path: String, snippet: String)]
    let technologies: [String]
    let dependencies: [String]
    let evidenceItems: [FolderEvidenceItem]
    let packagingProfile: EvidencePackagingProfile
    let totalScannedDocuments: Int
    let includedSnippetCount: Int
    let evidenceWasSampled: Bool
    let totalSubtreeFiles: Int
}

struct FolderAIInterpretation: Sendable, Equatable {
    let purposeSummary: String
    let importantContents: [String]
    let technologies: [String]
    let explorationStartingPoints: [String]
    let evidenceReferences: [String]
    let limitations: String
}

struct ValidatedFolderAIInterpretation: Sendable, Identifiable, Equatable {
    var id: String { "\(rootID)-\(folderNodeID)-\(generatedAt.timeIntervalSince1970)" }
    let rootID: UUID
    let folderNodeID: Int64
    let generatedAt: Date
    let purposeSummary: String
    let importantContents: [String]
    let technologies: [String]
    let explorationStartingPoints: [String]
    let limitations: String
    let navigableEvidence: [FolderIntelligenceEvidence]
    let droppedEvidenceReferences: [String]
    let evidenceSamplingNote: String?
    let packagingDiagnostics: AIPackagingDiagnostics?
}

struct ValidatedFolderAIAnswer: Sendable, Identifiable, Equatable {
    var id: String { "\(rootID)-\(folderNodeID)-\(question.hashValue)" }
    let rootID: UUID
    let folderNodeID: Int64
    let question: String
    let answer: String
    let navigableEvidence: [FolderIntelligenceEvidence]
    let limitations: String
    let droppedEvidenceReferences: [String]
    let evidenceSamplingNote: String?
    let packagingDiagnostics: AIPackagingDiagnostics?
}

struct FolderAIAnswerPayload: Sendable, Equatable {
    let answer: String
    let evidenceReferences: [String]
    let limitations: String
}
