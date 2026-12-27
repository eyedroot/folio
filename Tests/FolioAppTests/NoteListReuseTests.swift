import FolioCore
import XCTest

@testable import FolioApp

final class NoteListReuseTests: XCTestCase {
  func testRecycledSlotsStayUniqueAndAreReusedAcrossSections() {
    func notes(_ prefix: String, _ count: Int) -> [NoteSummary] {
      (0..<count).map {
        NoteSummary(path: "\(prefix)\($0).md", title: "", preview: "", modified: .distantPast)
      }
    }
    let layout = NoteListLayout([
      NoteSection(id: "Today", notes: notes("a", 5)),
      NoteSection(id: "Earlier", notes: notes("b", 10_000)),
    ])
    let first = layout.slots(from: 0, to: 1500)
    let second = layout.slots(from: 6000, to: 7500)
    let firstIDs = first.map { RecycledSlot(slot: $0, poolSize: 64).id }
    let secondIDs = second.map { RecycledSlot(slot: $0, poolSize: 64).id }
    XCTAssertEqual(Set(firstIDs).count, firstIDs.count)
    XCTAssertEqual(Set(secondIDs).count, secondIDs.count)
    XCTAssertFalse(Set(firstIDs).isDisjoint(with: Set(secondIDs)))
  }
}
