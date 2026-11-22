import XCTest

final class AppIconResourceTests: XCTestCase {
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testAppIconCatalogContains1024Slot() throws {
        let iconset = repoRoot
            .appendingPathComponent("PathAtlas/Assets.xcassets/AppIcon.appiconset")
        let contents = iconset.appendingPathComponent("Contents.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: contents.path))
        let data = try Data(contentsOf: contents)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("512x512") && text.contains("2x"))
        let png1024 = iconset.appendingPathComponent("icon_512x512@2x.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: png1024.path))
        XCTAssertGreaterThan(try Data(contentsOf: png1024).count, 10_000)
    }

    func testSourceMasterIconExists() {
        let master = repoRoot.appendingPathComponent("PathAtlas/Assets/AppIcon-1024.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: master.path))
    }

    func testLegacyIconArchivePreserved() {
        let legacy = repoRoot.appendingPathComponent("archive/icon-artwork/AppIcon-1024-legacy-pre-newicon.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacy.path))
    }

    func testAppIconRegistrationSourceExists() {
        let path = repoRoot.appendingPathComponent("PathAtlas/App/AppIconRegistration.swift")
        XCTAssertTrue(FileManager.default.fileExists(atPath: path.path))
        let text = (try? String(contentsOf: path, encoding: .utf8)) ?? ""
        XCTAssertTrue(text.contains("AppIcon.icns"))
        XCTAssertFalse(text.contains("NSWorkspace.shared.icon(forFile:"))
    }

    func testProjectDeclaresAppIconName() throws {
        let projectYML = repoRoot.appendingPathComponent("project.yml")
        let text = try String(contentsOf: projectYML, encoding: .utf8)
        XCTAssertTrue(text.contains("ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon"))
        XCTAssertTrue(text.contains("INFOPLIST_KEY_CFBundleIconName: AppIcon"))
        XCTAssertTrue(text.contains("compile-app-icon-icns.sh"))
    }
}