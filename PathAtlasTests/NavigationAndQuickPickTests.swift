import XCTest
@testable import PathAtlas

final class NavigationAndQuickPickTests: XCTestCase {
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testCanonicalIconDiffersFromLegacyArchive() throws {
        let master = repoRoot.appendingPathComponent("PathAtlas/Assets/AppIcon-1024.png")
        let legacy = repoRoot.appendingPathComponent("archive/icon-artwork/AppIcon-1024-legacy-pre-newicon.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacy.path), "Legacy icon archive must be preserved")
        let masterData = try Data(contentsOf: master)
        let legacyData = try Data(contentsOf: legacy)
        XCTAssertNotEqual(masterData, legacyData, "New canonical icon should differ from archived legacy")
        XCTAssertGreaterThan(masterData.count, legacyData.count)
    }

    func testBrandMarkImagesetPresent() {
        let brand = repoRoot.appendingPathComponent("PathAtlas/Assets.xcassets/BrandMark.imageset/brand128.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: brand.path))
    }

    @MainActor
    func testQuickPickSetsSourceWithoutStartingJob() {
        let model = WorkspaceModel()
        let folders = StandardUserFolderDiscovery.discover()
        guard let folder = folders.first(where: \.isUsable), let url = folder.url else {
            XCTSkip("No standard folder")
            return
        }
        let beforeScans = model.roots.filter { $0.scanPhase.isActive }.count
        model.registerBackupSource(url: url)
        XCTAssertEqual(
            PathUtilities.normalizedPath(model.backupStudio.sourcePath),
            PathUtilities.standardizedPath(for: url)
        )
        XCTAssertFalse(model.isBackupJobActive)
        XCTAssertEqual(model.backupStudio.phase, .idle)
        XCTAssertEqual(model.roots.filter { $0.scanPhase.isActive }.count, beforeScans)
    }

    @MainActor
    func testSidebarIndexedSectionDefaultsCollapsed() {
        let model = WorkspaceModel()
        XCTAssertFalse(model.sidebarIndexedFoldersExpanded)
    }

    @MainActor
    func testSidebarExpansionPersistsInSnapshot() throws {
        let model = WorkspaceModel()
        model.setSidebarIndexedFoldersExpanded(true)
        let snapshot = WorkspaceSnapshot(
            roots: [],
            sidebarIndexedFoldersExpanded: true
        )
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(WorkspaceSnapshot.self, from: data)
        XCTAssertEqual(decoded.sidebarIndexedFoldersExpanded, true)
    }

    @MainActor
    func testOpenRootInExplorerPreservesRoot() {
        let model = WorkspaceModel()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasNav-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        model.addURL(temp, startScanImmediately: false)
        guard let id = model.roots.first?.id else {
            XCTFail("missing root")
            return
        }
        model.openRootInExplorer(id)
        XCTAssertEqual(model.selectedSection, .explorer)
        XCTAssertEqual(model.selectedRootID, id)
        XCTAssertEqual(model.explorer.focusedRootID, id)
    }
}