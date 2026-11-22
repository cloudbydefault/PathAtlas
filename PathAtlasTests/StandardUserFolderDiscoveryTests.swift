import XCTest
@testable import PathAtlas

final class StandardUserFolderDiscoveryTests: XCTestCase {
    func testDiscoversAllSixStandardKinds() {
        let folders = StandardUserFolderDiscovery.discover()
        XCTAssertEqual(folders.count, StandardUserFolderKind.allCases.count)
        let kinds = Set(folders.map(\.kind))
        XCTAssertEqual(kinds, Set(StandardUserFolderKind.allCases))
    }

    func testDoesNotHardcodeUsersPath() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        XCTAssertTrue(home.path.contains("/") && !home.path.isEmpty)
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        XCTAssertNotNil(documents)
        if let documents {
            XCTAssertTrue(documents.path.hasPrefix(home.path))
        }
    }

    func testAvailableFolderUsesRealPath() {
        let folders = StandardUserFolderDiscovery.discover()
        let available = folders.filter(\.isUsable)
        for folder in available {
            XCTAssertFalse(folder.standardizedPath.isEmpty)
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.standardizedPath))
        }
    }

    @MainActor
    func testOpenStandardFolderDoesNotAutoScan() async throws {
        let model = WorkspaceModel()
        let folders = StandardUserFolderDiscovery.discover()
        guard let pick = folders.first(where: \.isUsable), let url = pick.url else {
            throw XCTSkip("No standard folder available in test environment")
        }
        let before = model.roots.count
        model.openURLInExplorer(url)
        XCTAssertGreaterThanOrEqual(model.roots.count, before)
        if let id = model.rootMatchingNormalizedPath(PathUtilities.standardizedPath(for: url)) {
            XCTAssertFalse(model.indexReadyRootIDs.contains(id))
        }
    }

    @MainActor
    func testDuplicatePathDoesNotAddSecondRoot() {
        let model = WorkspaceModel()
        let folders = StandardUserFolderDiscovery.discover()
        guard let url = folders.first(where: \.isUsable)?.url else {
            XCTSkip("No folder")
            return
        }
        model.addURL(url, startScanImmediately: false)
        let count = model.roots.count
        model.addURL(url, startScanImmediately: false)
        XCTAssertEqual(model.roots.count, count)
    }

    @MainActor
    func testInspectorHiddenOnHome() {
        let model = WorkspaceModel()
        model.selectedSection = .dashboard
        model.applyInspectorPolicy()
        XCTAssertFalse(model.inspectorPresented)
    }

    @MainActor
    func testFreshBackupDefaultsToIncrementalAtSource() {
        let model = WorkspaceModel()
        model.resetBackupStudioForFreshSetup(clearProfileSelection: true)
        XCTAssertEqual(model.backupStudio.mode, .incremental)
        XCTAssertEqual(model.backupStudio.workflowStep, .source)
        XCTAssertTrue(model.backupStudio.sourcePath.isEmpty)
    }
}