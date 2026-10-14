import XCTest

final class ExplorerSmokeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testExplorerNavigationDoesNotTerminateApp() throws {
        let app = XCUIApplication()
        let isolatedStorage = NSTemporaryDirectory() + "PathAtlasUITestStorage-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: isolatedStorage, withIntermediateDirectories: true)
        app.launchEnvironment["PATHATLAS_STORAGE_ROOT"] = isolatedStorage
        app.launch()

        XCTAssertTrue(app.waitForExistence(timeout: 8))

        let explorer = app.staticTexts["Explorer"].firstMatch
        if explorer.waitForExistence(timeout: 5) {
            explorer.click()
        } else {
            let explorerLink = app.buttons["Explorer"].firstMatch
            XCTAssertTrue(explorerLink.waitForExistence(timeout: 5))
            explorerLink.click()
        }

        sleep(2)
        XCTAssertTrue(app.exists, "PathAtlas should remain running after selecting Explorer")

        let overview = app.staticTexts["Overview"].firstMatch
        if overview.waitForExistence(timeout: 3) {
            overview.click()
            sleep(1)
        }
        XCTAssertTrue(app.exists, "PathAtlas should remain running after returning to Overview")
    }
}
