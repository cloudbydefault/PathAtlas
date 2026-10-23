import Foundation

enum ReportCSVFormatting {
    /// Escapes CSV fields and neutralizes spreadsheet formula injection.
    static func escapeField(_ value: String) -> String {
        var field = value
        if let first = field.first, first == "=" || first == "+" || first == "-" || first == "@" {
            field = "'" + field
        }
        if field.contains("\"") {
            field = field.replacingOccurrences(of: "\"", with: "\"\"")
        }
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            return "\"\(field)\""
        }
        return field
    }

    static func row(_ columns: [String]) -> String {
        columns.map(escapeField).joined(separator: ",")
    }
}
