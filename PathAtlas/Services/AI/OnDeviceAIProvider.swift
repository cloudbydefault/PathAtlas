import Foundation

protocol OnDeviceAIProvider: Sendable {
    func availability() async -> AIModelAvailability
    func generateExplanation(package: FolderEvidencePackage) async throws -> FolderAIInterpretation
    func answerQuestion(_ question: String, package: FolderEvidencePackage) async throws -> FolderAIAnswerPayload
}

enum OnDeviceAIProviderFactory {
    /// Override in unit tests for deterministic behavior.
    nonisolated(unsafe) static var testingProvider: (any OnDeviceAIProvider)?

    static func makeProvider() -> any OnDeviceAIProvider {
        if let testingProvider {
            return testingProvider
        }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return AppleOnDeviceAIProvider()
        }
        #endif
        return UnavailableOnDeviceAIProvider(reason: "On-device Apple Intelligence requires macOS 26 or later.")
    }
}

struct UnavailableOnDeviceAIProvider: OnDeviceAIProvider {
    let reason: String

    func availability() async -> AIModelAvailability {
        .unavailable(reason: reason)
    }

    func generateExplanation(package: FolderEvidencePackage) async throws -> FolderAIInterpretation {
        throw OnDeviceAIError.modelUnavailable(reason)
    }

    func answerQuestion(_ question: String, package: FolderEvidencePackage) async throws -> FolderAIAnswerPayload {
        throw OnDeviceAIError.modelUnavailable(reason)
    }
}

enum OnDeviceAIError: LocalizedError {
    case modelUnavailable(String)
    case contextTooLarge
    case generationFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .modelUnavailable(let reason): reason
        case .contextTooLarge: "The evidence package is too large for on-device generation."
        case .generationFailed(let detail): detail
        case .cancelled: "Generation was cancelled."
        }
    }
}
