import XCTest
@testable import PathAtlas

@MainActor
final class FolderIntelligenceTests: XCTestCase {
    private func buildIndexedFixture(
        layout: (_ root: URL) throws -> Void
    ) async throws -> (rootID: UUID, database: SQLiteIndexDatabase, rootNodeID: Int64, temp: URL) {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("PathAtlasIntel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let rootURL = temp.appendingPathComponent("Root", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try layout(rootURL)

        let dbURL = temp.appendingPathComponent("index.sqlite")
        let database = SQLiteIndexDatabase(dbURL: dbURL, rootID: rootID)
        let build = try await IndexBuildScanner().buildIndex(
            rootURL: rootURL,
            rootID: rootID,
            rootDisplayName: "Root",
            isFileRoot: false,
            database: database
        )
        try await database.setIndexBuildToken("test-token")
        return (rootID, database, build.rootNodeID, temp)
    }

    func testPythonProjectClassification() async throws {
        let fixture = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("pyproject.toml").path, contents: Data())
            let src = root.appendingPathComponent("src", isDirectory: true)
            try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: src.appendingPathComponent("app.py").path, contents: Data("print()".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let report = try await FolderIntelligenceService.shared.analyze(
            rootID: fixture.rootID,
            nodeID: fixture.rootNodeID,
            database: fixture.database
        )
        XCTAssertTrue(report.categoryScores.contains { $0.category == .pythonProject })
        XCTAssertFalse(report.verifiedFacts.isEmpty)
        XCTAssertTrue(report.notablePaths.contains { $0.detail.contains("pyproject.toml") })
    }

    func testPowerShellModulesClassification() async throws {
        let fixture = try await buildIndexedFixture { root in
            let modules = root.appendingPathComponent("Modules", isDirectory: true)
            try FileManager.default.createDirectory(at: modules, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: modules.appendingPathComponent("Sample.psm1").path, contents: Data())
            FileManager.default.createFile(atPath: modules.appendingPathComponent("Sample.psd1").path, contents: Data())
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let modulesNode = try await fixture.database.search(query: "Modules").first { $0.name == "Modules" }
        XCTAssertNotNil(modulesNode)

        let report = try await FolderIntelligenceService.shared.analyze(
            rootID: fixture.rootID,
            nodeID: modulesNode!.id,
            database: fixture.database
        )
        XCTAssertEqual(report.primaryCategory, .powershellModules)
        XCTAssertTrue([.high, .moderate, .low].contains(report.confidence))
    }

    func testEmptyFolderIsUnknown() async throws {
        let fixture = try await buildIndexedFixture { root in
            let empty = root.appendingPathComponent("Empty", isDirectory: true)
            try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let emptyNode = try await fixture.database.search(query: "Empty").first { $0.name == "Empty" }
        let report = try await FolderIntelligenceService.shared.analyze(
            rootID: fixture.rootID,
            nodeID: emptyNode!.id,
            database: fixture.database
        )
        XCTAssertEqual(report.primaryCategory, .unknown)
        XCTAssertEqual(report.confidence, .insufficient)
    }

    func testCacheHitAndInvalidation() async throws {
        let fixture = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("package.json").path, contents: Data("{}".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let first = try await FolderIntelligenceService.shared.analyze(
            rootID: fixture.rootID,
            nodeID: fixture.rootNodeID,
            database: fixture.database
        )
        let second = try await FolderIntelligenceService.shared.analyze(
            rootID: fixture.rootID,
            nodeID: fixture.rootNodeID,
            database: fixture.database
        )
        XCTAssertEqual(first.analyzedAt, second.analyzedAt)

        try await fixture.database.setIndexBuildToken("new-token")
        let third = try await FolderIntelligenceService.shared.analyze(
            rootID: fixture.rootID,
            nodeID: fixture.rootNodeID,
            database: fixture.database
        )
        XCTAssertNotEqual(first.analyzedAt, third.analyzedAt)
    }

    func testPhotoCollectionByExtensionRatio() async throws {
        let fixture = try await buildIndexedFixture { root in
            for index in 0..<10 {
                FileManager.default.createFile(
                    atPath: root.appendingPathComponent("img\(index).jpg").path,
                    contents: Data(repeating: 0xFF, count: 100)
                )
            }
            FileManager.default.createFile(atPath: root.appendingPathComponent("readme.txt").path, contents: Data("x".utf8))
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let report = try await FolderIntelligenceService.shared.analyze(
            rootID: fixture.rootID,
            nodeID: fixture.rootNodeID,
            database: fixture.database
        )
        XCTAssertEqual(report.primaryCategory, .photoCollection)
    }

    func testManifestEvidenceIncludesNodeID() async throws {
        let fixture = try await buildIndexedFixture { root in
            FileManager.default.createFile(atPath: root.appendingPathComponent("Package.swift").path, contents: Data())
        }
        defer { try? FileManager.default.removeItem(at: fixture.temp) }

        let report = try await FolderIntelligenceService.shared.analyze(
            rootID: fixture.rootID,
            nodeID: fixture.rootNodeID,
            database: fixture.database
        )
        let manifestEvidence = report.notablePaths.first { $0.kind == "Manifest" }
        XCTAssertNotNil(manifestEvidence?.nodeID)
    }
}
