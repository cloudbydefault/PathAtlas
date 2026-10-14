import Foundation
import PDFKit

enum PlainTextContentExtractor {
    static let extensions: Set<String> = [
        "txt", "md", "markdown", "log", "csv", "tsv", "ini", "cfg", "conf", "env", "rst", "text"
    ]

    static func supports(extension ext: String, name: String) -> Bool {
        extensions.contains(ext) || name == "readme" || name.hasPrefix("readme.")
    }

    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        let ext = input.node.fileExtension?.lowercased() ?? ""
        let name = input.node.name.lowercased()
        guard supports(extension: ext, name: name) else { return nil }
        guard let text = ExtractionHelpers.utf8String(from: input.data) else { return nil }
        return ContentExtractionOutput(
            formatLabel: ext == "md" || ext == "markdown" ? "Markdown" : "Plain text",
            title: ExtractionHelpers.firstLineTitle(from: text) ?? input.node.name,
            snippet: ExtractionHelpers.snippet(from: text, maxChars: maxSnippetChars),
            metadataFields: ["characters": "\(text.count)"],
            technologies: [],
            dependencies: [],
            evidenceLocation: "start of file",
            extractedTextByteCount: text.utf8.count
        )
    }
}

enum PDFContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        guard let doc = PDFDocument(data: input.data) else { return nil }
        let pageCount = doc.pageCount
        var parts: [String] = []
        var pagesRead = 0
        for index in 0..<min(pageCount, 8) {
            guard let page = doc.page(at: index), let text = page.string else { continue }
            parts.append(text)
            pagesRead += 1
            if parts.joined().utf8.count > maxSnippetChars * 4 { break }
        }
        let combined = parts.joined(separator: "\n")
        let title = doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String
        return ContentExtractionOutput(
            formatLabel: "PDF",
            title: title ?? input.node.name,
            snippet: ExtractionHelpers.snippet(from: combined, maxChars: maxSnippetChars),
            metadataFields: [
                "pages": "\(pageCount)",
                "pagesRead": "\(pagesRead)"
            ],
            technologies: [],
            dependencies: [],
            evidenceLocation: pagesRead > 0 ? "pages 1–\(pagesRead)" : "document metadata",
            extractedTextByteCount: combined.utf8.count
        )
    }
}

enum JSONContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        guard let object = try? JSONSerialization.jsonObject(with: input.data) else {
            return nil
        }
        let pretty = (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]))
            .flatMap { ExtractionHelpers.utf8String(from: $0) } ?? ExtractionHelpers.utf8String(from: input.data) ?? ""
        var metadata: [String: String] = [:]
        var deps: [String] = []
        var tech: [String] = []
        if let dict = object as? [String: Any] {
            if let name = dict["name"] as? String { metadata["name"] = name }
            if let version = dict["version"] as? String { metadata["version"] = version }
            if let desc = dict["description"] as? String { metadata["description"] = ExtractionHelpers.snippet(from: desc, maxChars: 120) }
            if let dependencies = dict["dependencies"] as? [String: Any] {
                deps = Array(dependencies.keys.prefix(12))
                tech.append("Node.js")
            }
            if let devDeps = dict["devDependencies"] as? [String: Any] {
                deps.append(contentsOf: devDeps.keys.prefix(8))
            }
        }
        return ContentExtractionOutput(
            formatLabel: "JSON",
            title: metadata["name"] ?? input.node.name,
            snippet: ExtractionHelpers.snippet(from: pretty, maxChars: maxSnippetChars),
            metadataFields: metadata,
            technologies: tech,
            dependencies: deps,
            evidenceLocation: "parsed JSON keys",
            extractedTextByteCount: pretty.utf8.count
        )
    }
}

enum PlistContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        guard let object = try? PropertyListSerialization.propertyList(from: input.data, options: [], format: nil) else {
            return nil
        }
        let desc = String(describing: object)
        var metadata: [String: String] = [:]
        if let dict = object as? [String: Any] {
            if let bundle = dict["CFBundleName"] as? String { metadata["CFBundleName"] = bundle }
            if let id = dict["CFBundleIdentifier"] as? String { metadata["CFBundleIdentifier"] = id }
        }
        return ContentExtractionOutput(
            formatLabel: "Property list",
            title: metadata["CFBundleName"] ?? input.node.name,
            snippet: ExtractionHelpers.snippet(from: desc, maxChars: maxSnippetChars),
            metadataFields: metadata,
            technologies: [],
            dependencies: [],
            evidenceLocation: "plist keys",
            extractedTextByteCount: desc.utf8.count
        )
    }
}

enum XMLContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        guard let text = ExtractionHelpers.utf8String(from: input.data) else { return nil }
        return ContentExtractionOutput(
            formatLabel: "XML",
            title: input.node.name,
            snippet: ExtractionHelpers.snippet(from: text, maxChars: maxSnippetChars),
            metadataFields: [:],
            technologies: [],
            dependencies: [],
            evidenceLocation: "XML text",
            extractedTextByteCount: text.utf8.count
        )
    }
}

enum YAMLContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        guard let text = ExtractionHelpers.utf8String(from: input.data) else { return nil }
        var metadata: [String: String] = [:]
        for line in text.split(separator: "\n").prefix(40) {
            let s = String(line)
            if s.contains(":") {
                let parts = s.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                if parts.count == 2, ["name", "version", "description", "title"].contains(parts[0].lowercased()) {
                    metadata[parts[0]] = parts[1]
                }
            }
        }
        return ContentExtractionOutput(
            formatLabel: "YAML",
            title: metadata["name"] ?? metadata["title"] ?? input.node.name,
            snippet: ExtractionHelpers.snippet(from: text, maxChars: maxSnippetChars),
            metadataFields: metadata,
            technologies: [],
            dependencies: [],
            evidenceLocation: "YAML header keys",
            extractedTextByteCount: text.utf8.count
        )
    }
}

enum TOMLContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        guard let text = ExtractionHelpers.utf8String(from: input.data) else { return nil }
        var metadata: [String: String] = [:]
        for line in text.split(separator: "\n").prefix(50) {
            let s = String(line).trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("name"), s.contains("=") {
                metadata["name"] = s.split(separator: "=").last.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")) }
            }
            if s.hasPrefix("version"), s.contains("=") {
                metadata["version"] = s.split(separator: "=").last.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")) }
            }
        }
        return ContentExtractionOutput(
            formatLabel: "TOML",
            title: metadata["name"] ?? input.node.name,
            snippet: ExtractionHelpers.snippet(from: text, maxChars: maxSnippetChars),
            metadataFields: metadata.compactMapValues { $0 },
            technologies: text.contains("[tool.poetry]") || text.contains("[project]") ? ["Python"] : [],
            dependencies: [],
            evidenceLocation: "TOML fields",
            extractedTextByteCount: text.utf8.count
        )
    }
}

enum PythonConfigContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        guard let text = ExtractionHelpers.utf8String(from: input.data) else { return nil }
        let name = input.node.name.lowercased()
        var deps: [String] = []
        if name == "requirements.txt" {
            deps = text.split(separator: "\n")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !$0.hasPrefix("#") }
                .map { $0.split(separator: " ").first.map(String.init) ?? $0 }
                .prefix(20)
                .map { String($0) }
        }
        return ContentExtractionOutput(
            formatLabel: "Python configuration",
            title: input.node.name,
            snippet: ExtractionHelpers.snippet(from: text, maxChars: maxSnippetChars),
            metadataFields: ["file": input.node.name],
            technologies: ["Python"],
            dependencies: Array(deps),
            evidenceLocation: name == "requirements.txt" ? "requirement lines" : "config text",
            extractedTextByteCount: text.utf8.count
        )
    }
}

enum NodePackageContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        JSONContentExtractor.extract(input: input, maxSnippetChars: maxSnippetChars)
    }
}

enum SwiftProjectContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        guard let text = ExtractionHelpers.utf8String(from: input.data) else { return nil }
        var metadata: [String: String] = [:]
        if let nameRange = text.range(of: "name:\\s*\"([^\"]+)\"", options: .regularExpression) {
            metadata["name"] = String(text[nameRange]).replacingOccurrences(of: "name:", with: "").trimmingCharacters(in: CharacterSet(charactersIn: " \"\n"))
        }
        return ContentExtractionOutput(
            formatLabel: "Swift project",
            title: metadata["name"] ?? input.node.name,
            snippet: ExtractionHelpers.snippet(from: text, maxChars: maxSnippetChars),
            metadataFields: metadata,
            technologies: ["Swift"],
            dependencies: [],
            evidenceLocation: "Package.swift",
            extractedTextByteCount: text.utf8.count
        )
    }
}

enum PowerShellContentExtractor {
    static func extract(input: ContentExtractionInput, maxSnippetChars: Int) -> ContentExtractionOutput? {
        guard let text = ExtractionHelpers.utf8String(from: input.data) else { return nil }
        var metadata: [String: String] = [:]
        for line in text.split(separator: "\n").prefix(30) {
            let s = String(line).trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("@{") || s.hasPrefix("ModuleVersion") || s.contains("RootModule") {
                metadata["manifest"] = "detected"
            }
            if s.lowercased().hasPrefix("description") {
                metadata["description"] = s.split(separator: "=").last.map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: " \"'")) } ?? ""
            }
        }
        return ContentExtractionOutput(
            formatLabel: "PowerShell",
            title: input.node.name,
            snippet: ExtractionHelpers.snippet(from: text, maxChars: maxSnippetChars),
            metadataFields: metadata,
            technologies: ["PowerShell"],
            dependencies: [],
            evidenceLocation: "script/manifest text",
            extractedTextByteCount: text.utf8.count
        )
    }
}
