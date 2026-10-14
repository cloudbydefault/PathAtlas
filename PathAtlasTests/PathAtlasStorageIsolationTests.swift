import XCTest
@testable import PathAtlas

final class PathAtlasStorageIsolationTests: XCTestCase {
    func testXCTestProcessUsesIsolatedStorageDirectory() throws {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil else {
            throw XCTSkip("Runs under xcodebuild test only")
        }
        let dir = try PathAtlasStoragePaths.storageDirectory()
        XCTAssertTrue(dir.path.contains("PathAtlasTestStorage"), dir.path)
        XCTAssertFalse(dir.path.contains("Application Support"), "Tests must not write to user Application Support")
    }

    func testExplicitStorageRootOverride() throws {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasStorageOverride-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        setenv("PATHATLAS_STORAGE_ROOT", temp.path, 1)
        defer { unsetenv("PATHATLAS_STORAGE_ROOT") }

        let resolved = try PathAtlasStoragePaths.storageDirectory()
        XCTAssertEqual(resolved.standardizedFileURL.path, temp.standardizedFileURL.path)
    }

    func testSmokeFixtureNameDetection() {
        XCTAssertTrue(PathAtlasStoragePaths.isTestFixtureDisplayName("PathAtlasExplorerSmoke-7C0ABC"))
        XCTAssertFalse(PathAtlasStoragePaths.isTestFixtureDisplayName("Documents"))
    }
}
