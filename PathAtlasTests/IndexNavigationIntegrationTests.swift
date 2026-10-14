import XCTest
@testable import PathAtlas

@MainActor
final class IndexNavigationIntegrationTests: XCTestCase {
    func testNavigateToNestedFolderUsesStableIDs() async throws {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("PathAtlasNav-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        let rootURL = temp.appendingPathComponent("Documents", isDirectory: true)
        let ps = rootURL.appendingPathComponent("PowerShell", isDirectory: true)
        let modules = ps.appendingPathComponent("Modules", isDirectory: true)
        try FileManager.default.createDirectory(at: modules, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: modules.appendingPathComponent("Sample.psm1").path, contents: Data("x".utf8))

        let dbURL = temp.appendingPathComponent("index.sqlite")
        let database = SQLiteIndexDatabase(dbURL: dbURL, rootID: rootID)
        let scanner = IndexBuildScanner()
        let build = try await scanner.buildIndex(
            rootURL: rootURL,
            rootID: rootID,
            rootDisplayName: "Documents",
            isFileRoot: false,
            database: database
        )

        let modulesNode = try await database.search(query: "Modules").first { $0.name == "Modules" }
        XCTAssertNotNil(modulesNode)

        let chain = try await database.ancestorChain(of: modulesNode!.id)
        let expand = IndexNavigationPlanner.expansionAncestorIDs(in: chain, targetID: modulesNode!.id)
        XCTAssertTrue(expand.contains(build.rootNodeID))
        XCTAssertEqual(modulesNode!.id, chain.last?.id)
    }

    func testWorkspaceExtensionMergeDedupesPaths() async throws {
        let rootID = UUID()
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("PathAtlasExt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        let rootURL = temp
        FileManager.default.createFile(atPath: rootURL.appendingPathComponent("one.txt").path, contents: Data("a".utf8))
        FileManager.default.createFile(atPath: rootURL.appendingPathComponent("two.txt").path, contents: Data("bb".utf8))

        let dbURL = temp.appendingPathComponent("index.sqlite")
        let database = SQLiteIndexDatabase(dbURL: dbURL, rootID: rootID)
        _ = try await IndexBuildScanner().buildIndex(
            rootURL: rootURL,
            rootID: rootID,
            rootDisplayName: "Root",
            isFileRoot: false,
            database: database
        )

        let txtFiles = try await database.files(withExtension: "txt")
        XCTAssertEqual(txtFiles.count, 2)
    }
}
