import Foundation

extension ExtractedDocumentSummary {
    static func identityFields(for node: IndexedNodeRow, contentData: Data?) -> (
        indexedLogicalSize: Int64?,
        indexedModificationDate: Date?,
        contentFingerprint: String?
    ) {
        let fingerprint = contentData.map { ContentFingerprint.sha256Hex(of: $0) }
        return (node.logicalSize, node.modificationDate, fingerprint)
    }
}

extension DeepScanReport {
    enum CodingKeys: String, CodingKey {
        case rootID, folderNodeID, folderName, indexBuildToken, scanToken
        case startedAt, completedAt, isPartial, wasCancelled, completionStatus, failureMessage
        case options, stats, documents, verifiedContentFacts, contentEvidence
        case recognizedTechnologies, recognizedDependencies, enrichmentExplanation
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rootID = try c.decode(UUID.self, forKey: .rootID)
        folderNodeID = try c.decode(Int64.self, forKey: .folderNodeID)
        folderName = try c.decode(String.self, forKey: .folderName)
        indexBuildToken = try c.decode(String.self, forKey: .indexBuildToken)
        scanToken = try c.decode(String.self, forKey: .scanToken)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        completedAt = try c.decode(Date.self, forKey: .completedAt)
        isPartial = try c.decode(Bool.self, forKey: .isPartial)
        wasCancelled = try c.decode(Bool.self, forKey: .wasCancelled)
        failureMessage = try c.decodeIfPresent(String.self, forKey: .failureMessage)
        options = try c.decode(DeepScanOptions.self, forKey: .options)
        stats = try c.decode(DeepScanStats.self, forKey: .stats)
        documents = try c.decode([ExtractedDocumentSummary].self, forKey: .documents)
        verifiedContentFacts = try c.decode([String].self, forKey: .verifiedContentFacts)
        contentEvidence = try c.decode([FolderIntelligenceEvidence].self, forKey: .contentEvidence)
        recognizedTechnologies = try c.decode([String].self, forKey: .recognizedTechnologies)
        recognizedDependencies = try c.decode([String].self, forKey: .recognizedDependencies)
        enrichmentExplanation = try c.decodeIfPresent(String.self, forKey: .enrichmentExplanation)
        if let status = try c.decodeIfPresent(DeepScanCompletionStatus.self, forKey: .completionStatus) {
            completionStatus = status
        } else if wasCancelled {
            completionStatus = .cancelled
        } else if isPartial {
            completionStatus = .partial
        } else {
            completionStatus = .complete
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(rootID, forKey: .rootID)
        try c.encode(folderNodeID, forKey: .folderNodeID)
        try c.encode(folderName, forKey: .folderName)
        try c.encode(indexBuildToken, forKey: .indexBuildToken)
        try c.encode(scanToken, forKey: .scanToken)
        try c.encode(startedAt, forKey: .startedAt)
        try c.encode(completedAt, forKey: .completedAt)
        try c.encode(isPartial, forKey: .isPartial)
        try c.encode(wasCancelled, forKey: .wasCancelled)
        try c.encode(completionStatus, forKey: .completionStatus)
        try c.encodeIfPresent(failureMessage, forKey: .failureMessage)
        try c.encode(options, forKey: .options)
        try c.encode(stats, forKey: .stats)
        try c.encode(documents, forKey: .documents)
        try c.encode(verifiedContentFacts, forKey: .verifiedContentFacts)
        try c.encode(contentEvidence, forKey: .contentEvidence)
        try c.encode(recognizedTechnologies, forKey: .recognizedTechnologies)
        try c.encode(recognizedDependencies, forKey: .recognizedDependencies)
        try c.encodeIfPresent(enrichmentExplanation, forKey: .enrichmentExplanation)
    }
}
