import CryptoKit
import Foundation

enum BackupVerificationService: Sendable {
    static func sha256(fileURL: URL, fileManager: FileManager = .default) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func verifyCopy(source: URL, destination: URL) throws -> Bool {
        let a = try sha256(fileURL: source)
        let b = try sha256(fileURL: destination)
        return a == b
    }
}
