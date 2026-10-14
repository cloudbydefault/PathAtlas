import CryptoKit
import Foundation

enum ContentFingerprint {
    static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).compactMap { String(format: "%02x", $0) }.joined()
    }
}
