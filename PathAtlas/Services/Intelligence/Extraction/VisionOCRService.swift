import Foundation

#if canImport(Vision)
import Vision
import AppKit
#endif

struct OCRTextResult: Sendable {
    let formatLabel: String
    let snippet: String
    let metadata: [String: String]
    let evidenceLocation: String
}

enum VisionOCRService {
    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif", "bmp", "webp"]

    static func recognizeTextIfEnabled(for node: IndexedNodeRow, options: DeepScanOptions) async -> OCRTextResult? {
        guard options.enableOCR else { return nil }
        guard let ext = node.fileExtension?.lowercased(), imageExtensions.contains(ext) else { return nil }
        #if canImport(Vision)
        return await recognizeMacOS(path: node.absolutePath, maxChars: options.limits.maxSnippetCharacters)
        #else
        return nil
        #endif
    }

    #if canImport(Vision)
    private static func recognizeMacOS(path: String, maxChars: Int) async -> OCRTextResult? {
        guard let image = NSImage(contentsOfFile: path),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                guard error == nil, let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: nil)
                    return
                }
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                let text = lines.joined(separator: "\n")
                guard !text.isEmpty else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: OCRTextResult(
                    formatLabel: "Image (OCR)",
                    snippet: ExtractionHelpers.snippet(from: text, maxChars: maxChars),
                    metadata: ["lines": "\(lines.count)"],
                    evidenceLocation: "OCR text regions"
                ))
            }
            request.recognitionLevel = .fast
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: nil)
            }
        }
    }
    #endif
}
