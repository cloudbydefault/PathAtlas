import XCTest
@testable import PathAtlas

final class DashboardSnapshotBuilderTests: XCTestCase {
    func testMacVolumeReadableFromHome() {
        let volume = VolumeCapacityReader.readMacHomeVolume()
        XCTAssertTrue(volume.isReadable, "Home volume should expose capacity on test Mac")
        XCTAssertNotNil(volume.totalBytes)
        XCTAssertNotNil(volume.availableBytes)
    }

    func testSnapshotWithoutArchiveIsNotConfigured() {
        let snapshot = DashboardSnapshotBuilder.build(
            macVolume: VolumeCapacityReader.readMacHomeVolume(),
            archiveDestinationPath: "",
            backupPhase: .idle,
            backupPlan: .empty,
            roots: []
        )
        if case .notConfigured = snapshot.archive.connection {
            // expected
        } else {
            XCTFail("Expected not configured archive")
        }
    }

    func testArchivePreferencesRoundTripInWorkspaceSnapshot() throws {
        let snapshot = WorkspaceSnapshot(
            roots: [],
            explorerSelection: nil,
            archivePreferences: WorkspaceArchivePreferences(destinationPath: "/Volumes/Archive")
        )
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(WorkspaceSnapshot.self, from: data)
        XCTAssertEqual(decoded.archivePreferences?.destinationPath, "/Volumes/Archive")
    }
}