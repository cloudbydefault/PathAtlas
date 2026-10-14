import Foundation

enum EvidencePackagingProfile: String, Sendable, Comparable, CaseIterable {
    case standard
    case compact
    case minimal

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rank < rhs.rank
    }

    private var rank: Int {
        switch self {
        case .standard: 0
        case .compact: 1
        case .minimal: 2
        }
    }

    var maxStructuralFacts: Int {
        switch self {
        case .standard: 6
        case .compact: 4
        case .minimal: 2
        }
    }

    var maxFactCharacters: Int {
        switch self {
        case .standard: 140
        case .compact: 100
        case .minimal: 80
        }
    }

    var maxSnippets: Int {
        switch self {
        case .standard: 6
        case .compact: 4
        case .minimal: 2
        }
    }

    var maxSnippetCharacters: Int {
        switch self {
        case .standard: 120
        case .compact: 90
        case .minimal: 70
        }
    }

    var maxEvidenceIDsInPrompt: Int {
        switch self {
        case .standard: 14
        case .compact: 10
        case .minimal: 6
        }
    }

    var maxDependencies: Int {
        switch self {
        case .standard: 8
        case .compact: 5
        case .minimal: 3
        }
    }
}

enum ModelTokenBudget {
    /// Documented default for `SystemLanguageModel` on macOS 26 when `contextSize` is unavailable.
    static let fallbackContextSize = 4096
    /// Reserve for `@Generable` schema + structured output.
    static let structuredOutputReserve = 520
    /// Reserve for model response tokens.
    static let responseReserve = 720
    /// Safety margin for tokenizer mismatch.
    static let safetyMargin = 180

    static func maxPromptTokens(contextSize: Int) -> Int {
        max(
            600,
            contextSize - structuredOutputReserve - responseReserve - safetyMargin
        )
    }
}

struct AIPackagingDiagnostics: Sendable, Equatable {
    let profile: EvidencePackagingProfile
    let estimatedPromptTokens: Int
    let contextSize: Int
    let maxPromptTokens: Int
    let totalScannedDocuments: Int
    let includedSnippetCount: Int
    let includedEvidenceIDCount: Int
    let evidenceWasSampled: Bool
    let usedRetry: Bool
}

enum ModelTokenEstimator {
    static func estimateTokens(for text: String) -> Int {
        max(1, Int(ceil(Double(text.count) / 3.6)))
    }

    static func estimateTotalGenerationCost(
        instructions: String,
        prompt: String,
        contextSize: Int
    ) -> (promptTokens: Int, totalEstimated: Int, maxPrompt: Int) {
        let instructionTokens = estimateTokens(for: instructions)
        let promptTokens = estimateTokens(for: prompt)
        let maxPrompt = ModelTokenBudget.maxPromptTokens(contextSize: contextSize)
        let total = instructionTokens + promptTokens + ModelTokenBudget.structuredOutputReserve + ModelTokenBudget.responseReserve
        return (instructionTokens + promptTokens, total, maxPrompt)
    }
}

#if canImport(FoundationModels)
import FoundationModels

@available(macOS 26.0, *)
enum AppleModelTokenEstimator {
    static func contextSize() async -> Int {
        SystemLanguageModel.default.contextSize
    }

    static func measuredPromptTokens(prompt: String) async throws -> Int {
        if #available(macOS 26.4, *) {
            let model = SystemLanguageModel.default
            let instructionTokens = try await model.tokenCount(for: OnDeviceAIInstructions.text)
            let promptTokens = try await model.tokenCount(for: prompt)
            return instructionTokens + promptTokens
        }
        return ModelTokenEstimator.estimateTokens(for: OnDeviceAIInstructions.text + prompt)
    }
}
#endif
