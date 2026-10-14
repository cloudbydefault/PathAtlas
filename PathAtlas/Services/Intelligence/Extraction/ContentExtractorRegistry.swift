import Foundation

struct ContentExtractionInput: Sendable {
    let node: IndexedNodeRow
    let data: Data
    let options: DeepScanOptions
}

struct ContentExtractionOutput: Sendable {
    let formatLabel: String
    let title: String?
    let snippet: String
    let metadataFields: [String: String]
    let technologies: [String]
    let dependencies: [String]
    let evidenceLocation: String?
    let extractedTextByteCount: Int
}

enum ContentExtractorRegistry {
    static func isPotentiallySupported(node: IndexedNodeRow) -> Bool {
        let name = node.name.lowercased()
        let ext = node.fileExtension?.lowercased() ?? ""
        if PlainTextContentExtractor.supports(extension: ext, name: name) { return true }
        if ["pdf", "json", "plist", "xml", "yaml", "yml", "toml", "psd1", "psm1", "ps1"].contains(ext) { return true }
        if FolderIntelligenceManifests.allManifestFilenames.map({ $0.lowercased() }).contains(name) { return true }
        return false
    }
}
