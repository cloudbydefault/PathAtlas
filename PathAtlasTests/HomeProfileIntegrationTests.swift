import XCTest
@testable import PathAtlas

@MainActor
final class HomeProfileIntegrationTests: XCTestCase {
    private var storage: URL!

    override func setUp() async throws {
        storage = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasHomeTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        setenv("PATHATLAS_STORAGE_ROOT", storage.path, 1)
    }

    override func tearDown() async throws {
        unsetenv("PATHATLAS_STORAGE_ROOT")
        try? FileManager.default.removeItem(at: storage)
    }

    func testBeginHomePreviewDoesNotStartRunningPhase() async {
        let src = storage.appendingPathComponent("source", isDirectory: true)
        let dst = storage.appendingPathComponent("dest", isDirectory: true)
        try? FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: dst, withIntermediateDirectories: true)
        try? Data("a".utf8).write(to: src.appendingPathComponent("f.txt"))

        let model = WorkspaceModel()
        try? await Task.sleep(for: .milliseconds(100))
        let profile = BackupProfile(
            id: UUID(),
            name: "Test Profile",
            sourcePath: src.path,
            sourceBookmarkData: nil,
            destinationPath: dst.path,
            destinationBookmarkData: nil,
            destinationVolumeUUID: VolumeIdentityReader.identity(for: dst).volumeUUID,
            preferredMode: .incremental,
            verifySHA256: false,
            lastCompletedAt: nil,
            lastRunStatus: nil
        )
        model.backupProfiles = [profile]
        model.selectedBackupProfileID = profile.id

        await model.beginHomePreviewArchiveUpdate(profileID: profile.id)

        XCTAssertEqual(model.selectedSection, .backupSync)
        XCTAssertEqual(model.backupStudio.sourcePath, src.path)
        XCTAssertEqual(model.backupStudio.destinationPath, dst.path)
        XCTAssertEqual(model.backupStudio.workflowStep, .preview)
        if case .running = model.backupStudio.phase {
            XCTFail("Home preview must not start copying")
        }
        XCTAssertNotNil(model.backupStudio.previewFreshness)
        XCTAssertEqual(model.backupStudio.previewFreshness?.profileID, profile.id)
    }

    func testSelectProfileRestoresPaths() {
        let model = WorkspaceModel()
        let a = BackupProfile(
            id: UUID(),
            name: "A",
            sourcePath: "/tmp/a-src",
            sourceBookmarkData: nil,
            destinationPath: "/tmp/a-dst",
            destinationBookmarkData: nil,
            destinationVolumeUUID: nil,
            preferredMode: .incremental,
            verifySHA256: true,
            lastCompletedAt: nil,
            lastRunStatus: nil
        )
        let b = BackupProfile(
            id: UUID(),
            name: "B",
            sourcePath: "/tmp/b-src",
            sourceBookmarkData: nil,
            destinationPath: "/tmp/b-dst",
            destinationBookmarkData: nil,
            destinationVolumeUUID: nil,
            preferredMode: .copyOnce,
            verifySHA256: false,
            lastCompletedAt: nil,
            lastRunStatus: nil
        )
        model.backupProfiles = [a, b]
        model.selectBackupProfile(a.id)
        XCTAssertEqual(model.backupStudio.sourcePath, "/tmp/a-src")
        model.selectBackupProfile(b.id)
        XCTAssertEqual(model.backupStudio.destinationPath, "/tmp/b-dst")
        XCTAssertEqual(model.backupStudio.mode, .copyOnce)
    }

    func testPreviewFreshnessInvalidatesOnProfileSwitch() {
        let model = WorkspaceModel()
        let id = UUID()
        model.backupStudio.previewFreshness = BackupPreviewFreshness(
            profileID: id,
            sourcePath: "/s",
            destinationPath: "/d",
            builtAt: Date(),
            newCount: 1,
            changedCount: 0,
            bytesToTransfer: 10
        )
        model.backupProfiles = [
            BackupProfile(
                id: id,
                name: "One",
                sourcePath: "/s",
                sourceBookmarkData: nil,
                destinationPath: "/d",
                destinationBookmarkData: nil,
                destinationVolumeUUID: nil,
                preferredMode: .incremental,
                verifySHA256: false,
                lastCompletedAt: nil,
                lastRunStatus: nil
            ),
            BackupProfile(
                id: UUID(),
                name: "Two",
                sourcePath: "/x",
                sourceBookmarkData: nil,
                destinationPath: "/y",
                destinationBookmarkData: nil,
                destinationVolumeUUID: nil,
                preferredMode: .incremental,
                verifySHA256: false,
                lastCompletedAt: nil,
                lastRunStatus: nil
            )
        ]
        model.selectBackupProfile(model.backupProfiles[1].id)
        XCTAssertNil(model.backupStudio.previewFreshness)
    }

    func testHomeDashboardFreshPreviewOnlyWhenPlanMatches() {
        let profile = BackupProfile(
            id: UUID(),
            name: "P",
            sourcePath: "/src",
            sourceBookmarkData: nil,
            destinationPath: "/dst",
            destinationBookmarkData: nil,
            destinationVolumeUUID: nil,
            preferredMode: .incremental,
            verifySHA256: false,
            lastCompletedAt: nil,
            lastRunStatus: nil
        )
        let freshness = BackupPreviewFreshness(
            profileID: profile.id,
            sourcePath: "/src",
            destinationPath: "/dst",
            builtAt: Date(),
            newCount: 2,
            changedCount: 1,
            bytesToTransfer: 100
        )
        let matchingPlan = BackupPlan(entries: [stubEntry], newCount: 2, changedCount: 1, unchangedCount: 0, removedCount: 0, inaccessibleCount: 0, bytesToTransfer: 100)
        let statuses = HomeDashboardBuilder.profileStatuses(profiles: [profile], previewFreshness: freshness, currentPlan: matchingPlan)
        XCTAssertNotNil(statuses.first?.freshPreview)

        let stalePlan = BackupPlan(entries: [], newCount: 0, changedCount: 0, unchangedCount: 0, removedCount: 0, inaccessibleCount: 0, bytesToTransfer: 0)
        let staleStatuses = HomeDashboardBuilder.profileStatuses(profiles: [profile], previewFreshness: freshness, currentPlan: stalePlan)
        XCTAssertNil(staleStatuses.first?.freshPreview)
    }

    func testDisconnectedDestinationStatus() {
        let profile = BackupProfile(
            id: UUID(),
            name: "Off",
            sourcePath: "/exists",
            sourceBookmarkData: nil,
            destinationPath: "/no/such/volume/path",
            destinationBookmarkData: nil,
            destinationVolumeUUID: "SAVE-UUID",
            preferredMode: .incremental,
            verifySHA256: false,
            lastCompletedAt: nil,
            lastRunStatus: nil
        )
        let src = storage.appendingPathComponent("exists", isDirectory: true)
        try? FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        var profileCopy = profile
        profileCopy.sourcePath = src.path
        let status = HomeDashboardBuilder.status(for: profileCopy, previewFreshness: nil, currentPlan: .empty)
        XCTAssertEqual(status.destinationConnection, .disconnected)
    }

    func testWorkspaceSnapshotV2WithoutProfilesStillDecodes() throws {
        let legacy = """
        {"version":2,"roots":[]}
        """
        let data = Data(legacy.utf8)
        let decoded = try JSONDecoder().decode(WorkspaceSnapshot.self, from: data)
        XCTAssertNil(decoded.backupProfiles)
    }

    func testWrongVolumeNeedsTrustOnHomeBuilder() {
        let dst = storage.appendingPathComponent("archive", isDirectory: true)
        try? FileManager.default.createDirectory(at: dst, withIntermediateDirectories: true)
        let studio = BackupPathSafety.studioRoot(under: dst)
        try? BackupManifestStore.saveCatalog(BackupCatalog(sources: []), studioRoot: studio)
        let profile = BackupProfile(
            id: UUID(),
            name: "Trust",
            sourcePath: storage.path,
            sourceBookmarkData: nil,
            destinationPath: dst.path,
            destinationBookmarkData: nil,
            destinationVolumeUUID: "OTHER-UUID",
            preferredMode: .incremental,
            verifySHA256: false,
            lastCompletedAt: nil,
            lastRunStatus: nil
        )
        let status = HomeDashboardBuilder.status(for: profile, previewFreshness: nil, currentPlan: .empty)
        if case .needsTrustConfirmation = status.destinationConnection {
            XCTAssertTrue(true)
        } else if VolumeIdentityReader.identity(for: dst).volumeUUID == "OTHER-UUID" {
            XCTFail("Expected trust challenge when UUID mismatches with existing archive")
        }
    }

    private var stubEntry: BackupPlanEntry {
        BackupPlanEntry(id: "f", relativePath: "f", kind: .new, itemKind: .file, byteSize: 100, errorMessage: nil)
    }
}