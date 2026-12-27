import FolioCore
import FolioStrings
import SwiftUI

struct NoteListLayout {
  /// The title and the date, then one line of 18 points for each line of preview.
  static func rowHeight(previewLines: Int) -> Double { 60 + Double(previewLines) * 18 }
  let rowHeight: Double
  enum Content {
    case header(String, first: Bool)
    case note(NoteSummary)
  }
  struct Slot: Identifiable {
    let id: String
    let y: Double
    let content: Content
  }
  private let sections: [NoteSection]
  private let starts: [Double]
  let height: Double

  init(_ sections: [NoteSection], previewLines: Int = 2) {
    rowHeight = Self.rowHeight(previewLines: previewLines)
    self.sections = sections
    var y = 0.0
    var starts = [Double]()
    for (index, section) in sections.enumerated() {
      starts.append(y)
      y += Self.headerHeight(section, first: index == 0)
      y += Double(section.notes.count) * rowHeight
    }
    self.starts = starts
    height = y
  }

  static func headerHeight(_ section: NoteSection, first: Bool) -> Double {
    section.id.isEmpty ? 0 : first ? 50 : 68
  }

  func slots(from top: Double, to bottom: Double) -> [Slot] {
    var result = [Slot]()
    for (index, section) in sections.enumerated() {
      let start = starts[index]
      let header = Self.headerHeight(section, first: index == 0)
      let rows = start + header
      let end = rows + Double(section.notes.count) * rowHeight
      guard end > top, start < bottom else { continue }
      if header > 0, rows > top {
        result.append(
          Slot(
            id: "section:" + section.id, y: start,
            content: .header(section.id, first: index == 0)))
      }
      let first = max(0, Int((top - rows) / rowHeight))
      let last = min(section.notes.count, Int(((bottom - rows) / rowHeight).rounded(.up)))
      guard first < last else { continue }
      for row in first..<last {
        let note = section.notes[row]
        result.append(
          Slot(id: note.path, y: rows + Double(row) * rowHeight, content: .note(note)))
      }
    }
    return result
  }

  func position(of path: String) -> Double? {
    for (index, section) in sections.enumerated() {
      if let row = section.notes.firstIndex(where: { $0.path == path }) {
        return starts[index] + Self.headerHeight(section, first: index == 0)
          + Double(row) * rowHeight
      }
    }
    return nil
  }

  // Nil when the row is already in view.
  func offset(revealing y: Double, current: Double, viewport: Double) -> Double? {
    if y < current { return y }
    let bottom = y + rowHeight
    return bottom > current + viewport ? bottom - viewport : nil
  }
}

// LazyVStack keeps every row it passes when it jumps to a distant note, which costs hundreds of
// megabytes in a large vault. Rows here exist only near the viewport.
struct NoteList: View {
  let model: Workspace
  let sections: [NoteSection]
  @State private var position = ScrollPosition()
  @State private var page = 0
  @State private var scroll = ScrollOffset()

  private final class ScrollOffset { var y = 0.0 }

  var body: some View {
    let layout = NoteListLayout(sections, previewLines: model.preferences.previewLines)
    let pageHeight = layout.rowHeight * 4
    let aboveSelection =
      model.listSelection.paths == nil ? pathAbove(model.current, in: sections) : nil
    GeometryReader { geometry in
      let viewport = Double(geometry.size.height)
      let top = Double(page - 1) * pageHeight
      ScrollView {
        ZStack(alignment: .topLeading) {
          ForEach(layout.slots(from: top, to: top + viewport + pageHeight * 3)) { slot in
            Group {
              switch slot.content {
              case .header(let title, let first): NoteSectionHeader(title: title, first: first)
              case .note(let note):
                NoteRow(model: model, note: note, showsDivider: note.path != aboveSelection)
                  .frame(height: layout.rowHeight)
              }
            }.offset(y: slot.y)
          }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: layout.height, alignment: .topLeading)
        .padding(.horizontal, 10).padding(.bottom, 12)
      }
      .scrollPosition($position)
      .accessibilityIdentifier("notes-scroll")
      .onScrollGeometryChange(for: Double.self) {
        Double($0.contentOffset.y + $0.contentInsets.top)
      } action: { _, offset in
        scroll.y = offset
        let next = max(0, Int(offset / pageHeight))
        if next != page { page = next }
      }
      .onChange(of: model.listCursor, initial: true) { _, path in
        guard let path, let y = layout.position(of: path),
          let target = layout.offset(revealing: y, current: scroll.y, viewport: viewport)
        else { return }
        position.scrollTo(y: target)
      }
    }
  }
}

struct NoteSectionHeader: View {
  let title: String
  let first: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 5) {
        if title == L("Pinned") { Image(systemName: "pin").font(.system(size: 11)) }
        Text(title)
      }.font(.system(size: 14, weight: .bold)).foregroundStyle(.primary)
        .padding(.leading, 12).padding(.top, first ? 12 : 30).padding(.bottom, 11)
      Divider().padding(.bottom, 9)
    }
  }
}
