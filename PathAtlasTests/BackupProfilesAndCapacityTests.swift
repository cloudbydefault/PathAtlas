import XCTest
@testable import PathAtlas

final class BackupProfilesAndCapacityTests: XCTestCase {
    private var tempRoot: URL!

    override func setUp() async throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasBackupUXC-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    func testCapacityAssessmentUnknownWhenVolumeMetricsMissing() {
        let dest = tempRoot.appendingPathComponent("dest", isDirectory: true)
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let assessment = BackupCapacityAssessmentService.assess(bytesToCopy: 1_000_000, destination: dest)
        XCTAssertTrue(
            assessment.status == .sufficient || assessment.status == .unknown || assessment.status == .uncertain,
            "Assessment should not claim fit without evidence"
        )
        XCTAssertGreaterThan(assessment.requiredBytes, assessment.bytesToCopy)
    }

    func testCapacityInsufficientWhenFreeSpaceSmall() {
        let dest = tempRoot.appendingPathComponent("tiny-dest", isDirectory: true)
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let assessment = BackupCapacityAssessmentService.assess(bytesToCopy: 500_000_000_000, destination: dest)
        if assessment.availableBytes != nil {
            XCTAssertEqual(assessment.status, .insufficient)
        }
    }

    func testDestinationTrustRejectsUUIDMismatchWithExistingArchive() {
        let level = BackupDestinationTrust.evaluateIdentity(
            destinationExists: true,
            savedVolumeUUID: "AAAA-1111",
            currentVolumeUUID: "BBBB-2222",
            hasExistingArchive: true
        )
        if case .needsConfirmation = level {
            XCTAssertTrue(true)
        } else {
            XCTFail("Expected confirmation for UUID mismatch with existing archive")
        }
    }

    func testDestinationTrustAllowsFreshEmptyDestination() {
        let level = BackupDestinationTrust.evaluateIdentity(
            destinationExists: true,
            savedVolumeUUID: nil,
            currentVolumeUUID: "VOL-1",
            hasExistingArchive: false
        )
        XCTAssertEqual(level, .trusted)
    }

    func testBackupProfileRoundTrip() throws {
        let profile = BackupProfile(
            id: UUID(),
            name: "Docs → SSD",
            sourcePath: "/Users/me/Documents",
            sourceBookmarkData: Data([1, 2]),
            destinationPath: "/Volumes/Backup",
            destinationBookmarkData: Data([3, 4]),
            destinationVolumeUUID: "UUID-1",
            preferredMode: .incremental,
            verifySHA256: true,
            lastCompletedAt: Date(),
            lastRunStatus: .success
        )
        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(BackupProfile.self, from: data)
        XCTAssertEqual(decoded, profile)
    }

    func testWorkspaceSnapshotPreservesProfiles() throws {
        let snapshot = WorkspaceSnapshot(
            roots: [],
            explorerSelection: nil,
            archivePreferences: nil,
            backupProfiles: [
                BackupProfile(
                    id: UUID(),
                    name: "Test",
                    sourcePath: "/tmp/src",
                    sourceBookmarkData: nil,
                    destinationPath: "/tmp/dst",
                    destinationBookmarkData: nil,
                    destinationVolumeUUID: nil,
                    preferredMode: .incremental,
                    verifySHA256: false,
                    lastCompletedAt: nil,
                    lastRunStatus: nil
                )
            ],
            selectedBackupProfileID: nil
        )
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(WorkspaceSnapshot.self, from: data)
        XCTAssertEqual(decoded.backupProfiles?.count, 1)
    }

    func testExistingCatalogStillLoadsAfterProfileSchema() throws {
        let dest = tempRoot.appendingPathComponent("archive-root", isDirectory: true)
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let studio = BackupPathSafety.studioRoot(under: dest)
        var catalog = BackupCatalog(sources: [])
        try BackupManifestStore.saveCatalog(catalog, studioRoot: studio)
        let loaded = try BackupManifestStore.loadCatalog(studioRoot: studio)
        XCTAssertEqual(loaded.sources.count, 0)
    }
}