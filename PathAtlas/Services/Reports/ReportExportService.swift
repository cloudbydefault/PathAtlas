import Foundation

enum ReportExportService {
    static func writeAtomically(data: Data, to destinationURL: URL) throws {
        let fileManager = FileManager.default
        let parent = destinationURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: parent.path) {
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        }
        let temp = parent.appendingPathComponent(".pathatlas-report-\(UUID().uuidString).partial")
        try data.write(to: temp, options: .atomic)
        if fileManager.fileExists(atPath: destinationURL.path) {
            // NSSavePanel normally prevents silent overwrite; replace only when caller confirmed.
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.moveItem(at: temp, to: destinationURL)
    }
}
