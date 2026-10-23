import AppKit
import Foundation

enum ReportPDFExporter {
    @MainActor
    static func export(html: String, pageWidth: CGFloat = 612, pageHeight: CGFloat = 792) -> Data {
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: pageWidth - 72, height: pageHeight))
        textView.isEditable = false
        textView.isSelectable = true
        if let attributed = htmlToAttributedString(html) {
            textView.textStorage?.setAttributedString(attributed)
        } else {
            textView.string = plainText(from: html)
        }
        textView.sizeToFit()
        let usedHeight = max(textView.frame.height, pageHeight)
        textView.frame = NSRect(x: 0, y: 0, width: pageWidth - 72, height: usedHeight)
        return textView.dataWithPDF(inside: NSRect(x: 0, y: 0, width: pageWidth, height: usedHeight + 72))
    }

    private static func htmlToAttributedString(_ html: String) -> NSAttributedString? {
        guard let data = html.data(using: .utf8) else { return nil }
        let options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.html,
            .characterEncoding: String.Encoding.utf8.rawValue
        ]
        return try? NSAttributedString(data: data, options: options, documentAttributes: nil)
    }

    private static func plainText(from html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>", with: "\n", options: .regularExpression)
    }
}
