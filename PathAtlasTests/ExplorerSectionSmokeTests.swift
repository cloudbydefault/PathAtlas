import AppKit
import SwiftUI
import XCTest
@testable import PathAtlas

/// Hosts Explorer UI in-process to verify section switching does not trap the run loop.
@MainActor
final class ExplorerSectionSmokeTests: XCTestCase {
    func testExplorerViewBuildsWithIndexedFixtureRoot() async throws {
        let storage = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasTestStorage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: storage) }
        setenv("PATHATLAS_STORAGE_ROOT", storage.path, 1)
        defer { unsetenv("PATHATLAS_STORAGE_ROOT") }

        let tempRoot = storage.appendingPathComponent("PathAtlasExplorerSmoke-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let sample = tempRoot.appendingPathComponent("sample.txt")
        try Data("fixture".utf8).write(to: sample)

        let model = WorkspaceModel()
        model.addURLsFromOpenPanel([tempRoot])

        // Wait briefly for scan/index kickoff (empty workspace path still builds Explorer chrome).
        try await Task.sleep(for: .milliseconds(300))

        model.selectedSection = .explorer

        let view = ExplorerView().environment(model)
        let hosting = NSHostingView(rootView: view.frame(width: 900, height: 600))
        hosting.layoutSubtreeIfNeeded()

        model.selectedSection = .dashboard
        hosting.layoutSubtreeIfNeeded()

        model.selectedSection = .explorer
        hosting.layoutSubtreeIfNeeded()

        XCTAssertEqual(model.selectedSection, .explorer)
        XCTAssertNotNil(hosting)
    }

    func testExportSetupSheetHostsWithoutTrap() async throws {
        let storage = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasExportSheet-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: storage) }
        setenv("PATHATLAS_STORAGE_ROOT", storage.path, 1)
        defer { unsetenv("PATHATLAS_STORAGE_ROOT") }

        let model = WorkspaceModel()
        let rootID = UUID()
        model.presentExplorerInventoryExportSetup(rootID: rootID)
        XCTAssertTrue(model.explorerInventoryExport.isSetupSheetPresented)

        let sheet = ExplorerInventoryExportSetupSheet().environment(model)
        let hosting = NSHostingView(rootView: sheet.frame(width: 520, height: 400))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertNotNil(hosting)
    }
}
