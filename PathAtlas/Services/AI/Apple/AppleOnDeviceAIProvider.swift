import Foundation

#if canImport(FoundationModels)
import FoundationModels

@available(macOS 26.0, *)
@Generable
struct GeneratedFolderInterpretation {
    @Guide(description: "One or two sentences; interpretation only, not verified fact.")
    var purposeSummary: String
    var importantContents: [String]
    var technologies: [String]
    var explorationStartingPoints: [String]
    @Guide(description: "Evidence IDs from ALLOWED EVIDENCE IDS only, format node:123")
    var evidenceReferences: [String]
    var limitations: String
}

@available(macOS 26.0, *)
@Generable
struct GeneratedFolderAnswer {
    var answer: String
    @Guide(description: "Evidence IDs from ALLOWED EVIDENCE IDS only, format node:123")
    var evidenceReferences: [String]
    var limitations: String
}

@available(macOS 26.0, *)
struct AppleOnDeviceAIProvider: OnDeviceAIProvider {
    static let trustedInstructions = OnDeviceAIInstructions.text

    func availability() async -> AIModelAvailability {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return .available
        case .unavailable(let reason):
            return .unavailable(reason: Self.describe(reason))
        @unknown default:
            return .unavailable(reason: "Apple Intelligence is not available.")
        }
    }

    func generateExplanation(package: FolderEvidencePackage) async throws -> FolderAIInterpretation {
        try await ensureAvailable()
        let prompt = EvidencePackageBuilder.promptText(from: package)
        let response = try await respondFresh(prompt: prompt, type: GeneratedFolderInterpretation.self)
        let g = response
        return FolderAIInterpretation(
            purposeSummary: g.purposeSummary,
            importantContents: g.importantContents,
            technologies: g.technologies,
            explorationStartingPoints: g.explorationStartingPoints,
            evidenceReferences: g.evidenceReferences,
            limitations: g.limitations
        )
    }

    func answerQuestion(_ question: String, package: FolderEvidencePackage) async throws -> FolderAIAnswerPayload {
        try await ensureAvailable()
        let prompt = EvidencePackageBuilder.promptText(from: package, question: question)
        let g = try await respondFresh(prompt: prompt, type: GeneratedFolderAnswer.self)
        return FolderAIAnswerPayload(
            answer: g.answer,
            evidenceReferences: g.evidenceReferences,
            limitations: g.limitations
        )
    }

    private func respondFresh<T: Generable>(prompt: String, type: T.Type) async throws -> T {
        let options = GenerationOptions(maximumResponseTokens: 640)
        do {
            let session = LanguageModelSession(model: .default, instructions: Self.trustedInstructions)
            let response = try await session.respond(to: prompt, generating: type, options: options)
            return response.content
        } catch {
            if isContextOverflow(error) {
                throw OnDeviceAIError.contextTooLarge
            }
            throw OnDeviceAIError.generationFailed(error.localizedDescription)
        }
    }

    private func ensureAvailable() async throws {
        switch await availability() {
        case .available: return
        case .checking: throw OnDeviceAIError.modelUnavailable("Model availability is still being checked.")
        case .unavailable(let reason): throw OnDeviceAIError.modelUnavailable(reason)
        }
    }

    private func isContextOverflow(_ error: Error) -> Bool {
        let description = String(describing: error).lowercased()
        return description.contains("exceededcontextwindowsize")
            || description.contains("context window")
            || description.contains("contextsizeexceeded")
    }

    private static func describe(_ reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible: "This device is not eligible for Apple Intelligence."
        case .appleIntelligenceNotEnabled: "Apple Intelligence is disabled in System Settings."
        case .modelNotReady: "The on-device language model is not ready yet."
        @unknown default: "Apple Intelligence is unavailable."
        }
    }
}
#endif
