import Foundation

enum ExtractionHelpers {
    static func utf8String(from data: Data) -> String? {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
    }

    static func snippet(from text: String, maxChars: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxChars else { return trimmed }
        let index = trimmed.index(trimmed.startIndex, offsetBy: maxChars)
        return String(trimmed[..<index]) + "…"
    }

    static func firstLineTitle(from text: String) -> String? {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmingCharacters(in: .whitespaces)
        guard let line, !line.isEmpty, line.count <= 120 else { return nil }
        if line.hasPrefix("#") {
            return line.trimmingCharacters(in: CharacterSet(charactersIn: "# ")).nilIfEmpty
        }
        return line.nilIfEmpty
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
