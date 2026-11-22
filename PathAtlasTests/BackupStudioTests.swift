import XCTest
@testable import PathAtlas

final class BackupStudioTests: XCTestCase {
    private var tempRoot: URL!

    override func setUp() async throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasBackupTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    func testPathSafetyRejectsNestedDestination() {
        let source = tempRoot.appendingPathComponent("src", isDirectory: true)
        let dest = source.appendingPathComponent("dest", isDirectory: true)
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        XCTAssertThrowsError(try BackupPathSafety.validateCopyEndpoints(source: source, destination: dest))
    }

    func testCopySingleFile() throws {
        let srcDir = tempRoot.appendingPathComponent("copy-once", isDirectory: true)
        let dstDir = tempRoot.appendingPathComponent("copy-dest", isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dstDir, withIntermediateDirectories: true)
        let file = srcDir.appendingPathComponent("hello.txt")
        try Data("hello".utf8).write(to: file)
        let destFile = dstDir.appendingPathComponent("hello.txt")
        let verified = try BackupCopyEngine.copyFile(
            from: file,
            to: destFile,
            options: BackupCopyOptions(verifySHA256: true),
            fileManager: .default
        ) { false }
        XCTAssertTrue(verified)
        XCTAssertEqual(try Data(contentsOf: destFile), Data("hello".utf8))
    }

    func testUnicodeFilenameCopy() throws {
        let srcDir = tempRoot.appendingPathComponent("unicode-src", isDirectory: true)
        let dstDir = tempRoot.appendingPathComponent("unicode-dst", isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dstDir, withIntermediateDirectories: true)
        let name = "文件-📁.txt"
        let file = srcDir.appendingPathComponent(name)
        try Data("uni".utf8).write(to: file)
        _ = try BackupCopyEngine.copyFile(from: file, to: dstDir.appendingPathComponent(name), options: BackupCopyOptions(), fileManager: .default) { false }
        XCTAssertTrue(FileManager.default.fileExists(atPath: dstDir.appendingPathComponent(name).path))
    }

    func testIncrementalTwoVersionsManualScenario() async throws {
        let source = tempRoot.appendingPathComponent("uat-source", isDirectory: true)
        let sub = source.appendingPathComponent("Subfolder", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data("common".utf8).write(to: source.appendingPathComponent("common.txt"))
        try Data("changed v1".utf8).write(to: source.appendingPathComponent("changed.txt"))
        try Data("only v1".utf8).write(to: source.appendingPathComponent("only-original.txt"))
        try Data("# doc".utf8).write(to: sub.appendingPathComponent("document.md"))

        let dest = tempRoot.appendingPathComponent("backup-dest", isDirectory: true)
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let service = BackupService()
        let (s1, m1) = try await service.runIncremental(source: source, destinationRoot: dest, verify: true) { _ in }
        XCTAssertTrue(m1.isComplete)
        XCTAssertGreaterThan(s1.copiedFiles, 0)

        try FileManager.default.removeItem(at: source.appendingPathComponent("only-original.txt"))
        try Data("new".utf8).write(to: source.appendingPathComponent("new.txt"))
        try Data("changed v2".utf8).write(to: source.appendingPathComponent("changed.txt"))

        let (s2, m2) = try await service.runIncremental(source: source, destinationRoot: dest, verify: true) { _ in }
        XCTAssertTrue(m2.isComplete)
        XCTAssertGreaterThan(m2.entries.filter { $0.removedFromSource }.count, 0)

        let studio = BackupPathSafety.studioRoot(under: dest)
        let key = BackupPathSafety.sourceKey(for: source.path)
        let v1Dir = BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: key, version: 1)
        let v2Dir = BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: key, version: 2)
        let man1 = try BackupManifestStore.loadManifest(versionDir: v1Dir)
        let man2 = try BackupManifestStore.loadManifest(versionDir: v2Dir)
        XCTAssertTrue(man1.isComplete && man2.isComplete)

        let restore1 = dest.appendingPathComponent("restore-v1", isDirectory: true)
        let restore2 = dest.appendingPathComponent("restore-v2", isDirectory: true)
        let sum1 = try BackupRestoreService.runRestore(
            manifest: man1, versionDir: v1Dir, studioRoot: studio, sourceKey: key,
            destination: restore1, selectedPaths: nil, restoreEntireVersion: true,
            conflict: .replace, verify: true
        )
        XCTAssertGreaterThan(sum1.copiedFiles, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: restore1.appendingPathComponent("only-original.txt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: restore1.appendingPathComponent("new.txt").path))

        let sum2 = try BackupRestoreService.runRestore(
            manifest: man2, versionDir: v2Dir, studioRoot: studio, sourceKey: key,
            destination: restore2, selectedPaths: nil, restoreEntireVersion: true,
            conflict: .replace, verify: true
        )
        XCTAssertGreaterThan(sum2.copiedFiles, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: restore2.appendingPathComponent("new.txt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: restore2.appendingPathComponent("only-original.txt").path))
        XCTAssertEqual(try String(contentsOf: restore2.appendingPathComponent("changed.txt")), "changed v2")

        // Source must remain unchanged by backup.
        XCTAssertEqual(try String(contentsOf: source.appendingPathComponent("changed.txt")), "changed v2")
    }

    func testSHA256MismatchDetected() throws {
        let a = tempRoot.appendingPathComponent("a.bin")
        let b = tempRoot.appendingPathComponent("b.bin")
        try Data([1, 2, 3]).write(to: a)
        try Data([1, 2, 4]).write(to: b)
        XCTAssertFalse(try BackupVerificationService.verifyCopy(source: a, destination: b))
    }

    func testResumeSkipsValidatedPayload() async throws {
        let source = tempRoot.appendingPathComponent("resume-source", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("a".utf8).write(to: source.appendingPathComponent("done.txt"))
        try Data("b".utf8).write(to: source.appendingPathComponent("todo.txt"))

        let dest = tempRoot.appendingPathComponent("resume-dest", isDirectory: true)
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let service = BackupService()
        let studio = BackupPathSafety.studioRoot(under: dest)
        let key = BackupPathSafety.sourceKey(for: source.path)
        let versionDir = BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: key, version: 1)
        let payload = BackupManifestStore.payloadDirectory(versionDir: versionDir)
        try FileManager.default.createDirectory(at: payload.appendingPathComponent("done.txt").deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("a".utf8).write(to: payload.appendingPathComponent("done.txt"))
        let digest = try BackupVerificationService.sha256(fileURL: source.appendingPathComponent("done.txt"))
        let manifest = BackupManifest(
            version: 1,
            sourcePath: source.path,
            destinationRoot: dest.path,
            completedAt: nil,
            entries: [
                BackupManifestEntry(
                    relativePath: "done.txt",
                    itemKind: .file,
                    size: 1,
                    modificationDate: nil,
                    contentSHA256: digest,
                    inlineRelativePath: "done.txt",
                    contentRef: nil,
                    removedFromSource: false
                )
            ],
            isComplete: false
        )
        try BackupManifestStore.saveManifest(manifest, versionDir: versionDir)
        let journal = BackupResumeJournal(
            jobID: UUID(),
            mode: .incremental,
            version: 1,
            completedRelativePaths: ["done.txt"],
            pendingRelativePaths: ["todo.txt"],
            failedRelativePaths: [],
            lastUpdated: Date(),
            isComplete: false
        )
        try BackupManifestStore.saveJournal(journal, versionDir: versionDir)

        let (summary, finished) = try await service.runIncremental(source: source, destinationRoot: dest, verify: true) { _ in }
        XCTAssertTrue(finished.isComplete)
        XCTAssertEqual(summary.copiedFiles, 1)
        XCTAssertGreaterThanOrEqual(summary.skippedFiles, 1)
    }

    func testCorruptManifestRejected() throws {
        let dir = tempRoot.appendingPathComponent("bad-manifest", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: BackupManifestStore.manifestURL(versionDir: dir))
        XCTAssertThrowsError(try BackupManifestStore.loadManifest(versionDir: dir))
    }

    func testCompletedVersionPayloadsUnchangedAfterLaterIncremental() async throws {
        let source = tempRoot.appendingPathComponent("immutable-src", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("v1-only".utf8).write(to: source.appendingPathComponent("stable.txt"))

        let dest = tempRoot.appendingPathComponent("immutable-dest", isDirectory: true)
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let service = BackupService()

        _ = try await service.runIncremental(source: source, destinationRoot: dest, verify: true) { _ in }

        let studio = BackupPathSafety.studioRoot(under: dest)
        let key = BackupPathSafety.sourceKey(for: source.path)
        let v1Dir = BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: key, version: 1)
        let v1ManifestURL = BackupManifestStore.manifestURL(versionDir: v1Dir)
        let v1PayloadURL = BackupManifestStore.payloadDirectory(versionDir: v1Dir).appendingPathComponent("stable.txt")
        let manifestDigest = try BackupVerificationService.sha256(fileURL: v1ManifestURL)
        let payloadDigest = try BackupVerificationService.sha256(fileURL: v1PayloadURL)

        try Data("changed".utf8).write(to: source.appendingPathComponent("rotating.txt"))
        _ = try await service.runIncremental(source: source, destinationRoot: dest, verify: true) { _ in }
        try Data("again".utf8).write(to: source.appendingPathComponent("rotating.txt"))
        _ = try await service.runIncremental(source: source, destinationRoot: dest, verify: true) { _ in }

        XCTAssertEqual(try BackupVerificationService.sha256(fileURL: v1ManifestURL), manifestDigest)
        XCTAssertEqual(try BackupVerificationService.sha256(fileURL: v1PayloadURL), payloadDigest)
        XCTAssertEqual(try String(contentsOf: v1PayloadURL), "v1-only")
    }

    func testIncompleteManifestRejectedForRestore() throws {
        let studio = tempRoot.appendingPathComponent("studio", isDirectory: true)
        let versionDir = tempRoot.appendingPathComponent("v0001", isDirectory: true)
        try FileManager.default.createDirectory(at: versionDir, withIntermediateDirectories: true)
        let manifest = BackupManifest(
            version: 1,
            sourcePath: "/src",
            destinationRoot: "/dst",
            completedAt: nil,
            entries: [],
            isComplete: false
        )
        try BackupManifestStore.saveManifest(manifest, versionDir: versionDir)
        XCTAssertThrowsError(
            try BackupRestoreService.runRestore(
                manifest: manifest,
                versionDir: versionDir,
                studioRoot: studio,
                sourceKey: "key",
                destination: tempRoot.appendingPathComponent("restore", isDirectory: true),
                selectedPaths: nil,
                restoreEntireVersion: true,
                conflict: .replace,
                verify: false
            )
        ) { error in
            XCTAssertTrue(error is BackupManifestStoreError)
        }
    }
}
