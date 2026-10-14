import Foundation

actor ContentExtractionService {
    static let shared = ContentExtractionService()

    func extractDocument(
        node: IndexedNodeRow,
        options: DeepScanOptions
    ) async throws -> ExtractedDocumentSummary {
        let limits = options.limits
        guard ContentExtractorRegistry.isPotentiallySupported(node: node) else {
            return unsupportedSummary(node: node, reason: nil)
        }

        let data: Data
        do {
            data = try SafeFileReader.readPrefix(at: node.absolutePath, maxBytes: limits.maxFileBytes)
        } catch SafeFileReaderError.iCloudPlaceholder {
            return skippedSummary(node: node, reason: .iCloudPlaceholder, message: "iCloud placeholder")
        } catch SafeFileReaderError.notFound {
            return failedSummary(node: node, message: "File not found on disk")
        } catch {
            return failedSummary(node: node, message: error.localizedDescription)
        }

        if options.enableOCR, let ocr = await VisionOCRService.recognizeTextIfEnabled(for: node, options: options) {
            let identity = ExtractedDocumentSummary.identityFields(for: node, contentData: data)
            return ExtractedDocumentSummary(
                nodeID: node.id,
                fileName: node.name,
                relativePath: node.relativePath,
                status: .scanned,
                formatLabel: ocr.formatLabel,
                title: node.name,
                snippet: ocr.snippet,
                metadataFields: ocr.metadata,
                technologies: [],
                dependencies: [],
                evidenceLocation: ocr.evidenceLocation,
                skipReason: nil,
                errorMessage: nil,
                indexedLogicalSize: identity.indexedLogicalSize,
                indexedModificationDate: identity.indexedModificationDate,
                contentFingerprint: identity.contentFingerprint
            )
        }

        let input = ContentExtractionInput(node: node, data: data, options: options)
        guard let output = routeExtraction(input: input, maxSnippetChars: limits.maxSnippetCharacters) else {
            return unsupportedSummary(node: node, reason: nil)
        }

        let identity = ExtractedDocumentSummary.identityFields(for: node, contentData: data)
        return ExtractedDocumentSummary(
            nodeID: node.id,
            fileName: node.name,
            relativePath: node.relativePath,
            status: .scanned,
            formatLabel: output.formatLabel,
            title: output.title,
            snippet: output.snippet,
            metadataFields: output.metadataFields,
            technologies: output.technologies,
            dependencies: output.dependencies,
            evidenceLocation: output.evidenceLocation,
            skipReason: nil,
            errorMessage: nil,
            indexedLogicalSize: identity.indexedLogicalSize,
            indexedModificationDate: identity.indexedModificationDate,
            contentFingerprint: identity.contentFingerprint
        )
    }

    private func routeExtraction(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        let name = input.node.name.lowercased()
        let ext = input.node.fileExtension?.lowercased() ?? ""

        if name == "package.json" || name == "package-lock.json" {
            return NodePackageContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars)
        }
        if name == "pyproject.toml" || name == "requirements.txt" || name == "setup.py" {
            return PythonConfigContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars)
        }
        if name == "package.swift" {
            return SwiftProjectContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars)
        }
        if ext == "pdf" { return PDFContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars) }
        if ext == "json" { return JSONContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars) }
        if ext == "plist" { return PlistContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars) }
        if ext == "xml" { return XMLContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars) }
        if ext == "yaml" || ext == "yml" { return YAMLContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars) }
        if ext == "toml" { return TOMLContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars) }
        if ext == "psd1" || ext == "psm1" || ext == "ps1" {
            return PowerShellContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars)
        }
        return PlainTextContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars)
    }

    private func unsupportedSummary(node: IndexedNodeRow, reason: DeepScanSkipReason?) -> ExtractedDocumentSummary {
        ExtractedDocumentSummary(
            nodeID: node.id,
            fileName: node.name,
            relativePath: node.relativePath,
            status: .unsupported,
            formatLabel: node.fileExtension ?? "unknown",
            title: nil,
            snippet: nil,
            metadataFields: [:],
            technologies: [],
            dependencies: [],
            evidenceLocation: nil,
            skipReason: reason,
            errorMessage: nil,
            indexedLogicalSize: node.logicalSize,
            indexedModificationDate: node.modificationDate,
            contentFingerprint: nil
        )
    }

    private func skippedSummary(node: IndexedNodeRow, reason: DeepScanSkipReason, message: String) -> ExtractedDocumentSummary {
        ExtractedDocumentSummary(
            nodeID: node.id,
            fileName: node.name,
            relativePath: node.relativePath,
            status: .skipped,
            formatLabel: node.fileExtension ?? "unknown",
            title: nil,
            snippet: nil,
            metadataFields: [:],
            technologies: [],
            dependencies: [],
            evidenceLocation: nil,
            skipReason: reason,
            errorMessage: message,
            indexedLogicalSize: node.logicalSize,
            indexedModificationDate: node.modificationDate,
            contentFingerprint: nil
        )
    }

    private func failedSummary(node: IndexedNodeRow, message: String) -> ExtractedDocumentSummary {
        ExtractedDocumentSummary(
            nodeID: node.id,
            fileName: node.name,
            relativePath: node.relativePath,
            status: .failed,
            formatLabel: node.fileExtension ?? "unknown",
            title: nil,
            snippet: nil,
            metadataFields: [:],
            technologies: [],
            dependencies: [],
            evidenceLocation: nil,
            skipReason: nil,
            errorMessage: message,
            indexedLogicalSize: node.logicalSize,
            indexedModificationDate: node.modificationDate,
            contentFingerprint: nil
        )
    }
}
