import Foundation

enum AIEvidenceValidator {
    static func validateInterpretation(
        _ raw: FolderAIInterpretation,
        package: FolderEvidencePackage
    ) -> ValidatedFolderAIInterpretation {
        let (nav, dropped) = resolveReferences(raw.evidenceReferences, package: package)
        return ValidatedFolderAIInterpretation(
            rootID: package.rootID,
            folderNodeID: package.folderNodeID,
            generatedAt: Date(),
            purposeSummary: raw.purposeSummary,
            importantContents: raw.importantContents,
            technologies: raw.technologies,
            explorationStartingPoints: raw.explorationStartingPoints,
            limitations: raw.limitations,
            navigableEvidence: nav,
            droppedEvidenceReferences: dropped,
            evidenceSamplingNote: nil,
            packagingDiagnostics: nil
        )
    }

    static func validateAnswer(
        _ raw: FolderAIAnswerPayload,
        question: String,
        package: FolderEvidencePackage
    ) -> ValidatedFolderAIAnswer {
        let (nav, dropped) = resolveReferences(raw.evidenceReferences, package: package)
        return ValidatedFolderAIAnswer(
            rootID: package.rootID,
            folderNodeID: package.folderNodeID,
            question: question,
            answer: raw.answer,
            navigableEvidence: nav,
            limitations: raw.limitations,
            droppedEvidenceReferences: dropped,
            evidenceSamplingNote: nil,
            packagingDiagnostics: nil
        )
    }

    private static func resolveReferences(
        _ references: [String],
        package: FolderEvidencePackage
    ) -> ([FolderIntelligenceEvidence], [String]) {
        var nav: [FolderIntelligenceEvidence] = []
        var dropped: [String] = []
        let allowed = Set(package.evidenceItems.map(\.evidenceID))

        for ref in references {
            guard allowed.contains(ref), let nodeID = EvidenceID.parseNodeID(ref) else {
                dropped.append(ref)
                continue
            }
            guard let item = package.evidenceItems.first(where: { $0.evidenceID == ref }) else {
                dropped.append(ref)
                continue
            }
            nav.append(FolderIntelligenceEvidence(
                kind: "AI evidence",
                detail: item.relativePath,
                nodeID: nodeID,
                rootID: item.rootID
            ))
        }
        return (nav, dropped)
    }
}
