import XCTest
@testable import PathAtlas

final class OverlapDetectorTests: XCTestCase {
    func testDetectsNestedAndIdenticalRoots() {
        let a = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let b = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let c = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!

        let roots = [
            RootPathDescriptor(id: a, path: "/Volumes/Projects"),
            RootPathDescriptor(id: b, path: "/Volumes/Projects/App"),
            RootPathDescriptor(id: c, path: "/Volumes/Archive")
        ]

        let overlaps = OverlapDetector.findOverlaps(in: roots)
        XCTAssertEqual(overlaps.count, 1)
        XCTAssertEqual(overlaps.first?.rootA, a)
        XCTAssertEqual(overlaps.first?.rootB, b)
        XCTAssertEqual(overlaps.first?.relationship, .aContainsB)
    }

    func testDetectsIdenticalPaths() {
        let a = UUID()
        let b = UUID()
        let overlaps = OverlapDetector.findOverlaps(in: [
            RootPathDescriptor(id: a, path: "/tmp/same"),
            RootPathDescriptor(id: b, path: "/tmp/same/")
        ])
        XCTAssertEqual(overlaps.count, 1)
        XCTAssertEqual(overlaps.first?.relationship, .identical)
    }
}
