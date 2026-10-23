import Foundation

/// Detects when PathAtlas.app is acting as the XCTest host (in-process unit tests).
/// UI tests launch a separate app instance without this environment variable.
enum PathAtlasTestRuntime {
    static var isUnitTestHost: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
