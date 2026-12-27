import XCTest

@testable import FolioApp

@MainActor final class FolderDragTests: XCTestCase {
  func testDropRejectsSelfDescendantsAndCurrentParent() {
    XCTAssertFalse(FolderDrop.accepts(source: "Work", destination: ""))
    XCTAssertFalse(FolderDrop.accepts(source: "Work", destination: "Work"))
    XCTAssertFalse(FolderDrop.accepts(source: "Work", destination: "Work/Meetings"))
    XCTAssertFalse(FolderDrop.accepts(source: "Work/Meetings", destination: "Work"))
    XCTAssertFalse(FolderDrop.accepts(source: "", destination: "Work"))
    XCTAssertTrue(FolderDrop.accepts(source: "Work", destination: "Workshop"))
    XCTAssertTrue(FolderDrop.accepts(source: "Work/Meetings", destination: ""))
    XCTAssertTrue(FolderDrop.accepts(source: "Work/Meetings", destination: "Personal"))
  }

  func testDropComparesUnicodeNormalizedPaths() {
    let source = "회의/계획".decomposedStringWithCanonicalMapping
    XCTAssertFalse(FolderDrop.accepts(source: source, destination: "회의"))
    XCTAssertFalse(FolderDrop.accepts(source: source, destination: "회의/계획/상세"))
  }
}
