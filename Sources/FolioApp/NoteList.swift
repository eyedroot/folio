import FolioCore
import FolioStrings
import SwiftUI

struct NoteListLayout {
  /// `scale` is how much taller a line is than at the standard interface font.
  static func rowHeight(
    previewLines: Int, showsFolderPaths: Bool = false, scale: Double = 1
  ) -> Double {
    // Of each part only the text grows with the font, not the space around it.
    let lines = 32 + Double(previewLines) * 15 + (showsFolderPaths ? 15 : 0)
    return 60 + Double(previewLines) * 18 + (showsFolderPaths ? 24 : 0)
      + (lines * (scale - 1)).rounded(.up)
  }
  let rowHeight: Double
  private let badgeHeight: Double
  private let scale: Double
  enum Content {
    case header(String, first: Bool)
    case note(NoteSummary)
  }
  struct Slot: Identifiable {
    let id: String
    let y: Double
    let height: Double
    let ordinal: Int
    let content: Content
  }
  private let sections: [NoteSection]
  private let starts: [Double]
  private let ordinals: [Int]
  let height: Double

  init(
    _ sections: [NoteSection], previewLines: Int = 2, showsFolderPaths: Bool = false,
    scale: Double = 1
  ) {
    rowHeight = Self.rowHeight(
      previewLines: previewLines, showsFolderPaths: showsFolderPaths, scale: scale)
    let extra = rowHeight - Self.rowHeight(previewLines: previewLines, scale: scale)
    badgeHeight = extra
    self.scale = scale
    self.sections = sections
    var y = 0.0
    var starts = [Double]()
    var ordinals = [Int]()
    var ordinal = 0
    for (index, section) in sections.enumerated() {
      starts.append(y)
      ordinals.append(ordinal)
      let header = Self.headerHeight(section, first: index == 0, scale: scale)
      y += header
      y += Double(section.notes.count) * rowHeight - Double(section.directCounts.last ?? 0) * extra
      ordinal += section.notes.count + (header > 0 ? 1 : 0)
    }
    self.starts = starts
    self.ordinals = ordinals
    height = y
  }

  static func headerHeight(_ section: NoteSection, first: Bool, scale: Double = 1) -> Double {
    // Only the title, 17 points tall, grows with the font.
    section.id.isEmpty ? 0 : (first ? 50 : 68) + (17 * (scale - 1)).rounded(.up)
  }

  private func start(of row: Int, in section: NoteSection) -> Double {
    let direct = section.directCounts.isEmpty ? 0 : section.directCounts[row]
    return Double(row) * rowHeight - Double(direct) * badgeHeight
  }

  func slots(from top: Double, to bottom: Double) -> [Slot] {
    var result = [Slot]()
    for (index, section) in sections.enumerated() {
      let start = starts[index]
      let header = Self.headerHeight(section, first: index == 0, scale: scale)
      let rows = start + header
      let end = rows + self.start(of: section.notes.count, in: section)
      guard end > top, start < bottom else { continue }
      if header > 0, rows > top {
        result.append(
          Slot(
            id: "section:" + section.id, y: start, height: header, ordinal: ordinals[index],
            content: .header(section.id, first: index == 0)))
      }
      var first = max(0, Int((top - rows) / rowHeight))
      if badgeHeight > 0, !section.directCounts.isEmpty {
        var limit = section.notes.count
        while first < limit {
          let mid = (first + limit) / 2
          if rows + self.start(of: mid + 1, in: section) <= top {
            first = mid + 1
          } else {
            limit = mid
          }
        }
      }
      var y = rows + self.start(of: first, in: section)
      for row in first..<section.notes.count {
        guard y < bottom else { break }
        let note = section.notes[row]
        let next = rows + self.start(of: row + 1, in: section)
        result.append(
          Slot(
            id: note.path, y: y, height: next - y,
            ordinal: ordinals[index] + (header > 0 ? 1 : 0) + row, content: .note(note)))
        y = next
      }
    }
    return result
  }

  func frame(of path: String) -> (y: Double, height: Double)? {
    for (index, section) in sections.enumerated() {
      if let row = section.notes.firstIndex(where: { $0.path == path }) {
        let rows = starts[index] + Self.headerHeight(section, first: index == 0, scale: scale)
        let y = start(of: row, in: section)
        return (rows + y, start(of: row + 1, in: section) - y)
      }
    }
    return nil
  }

  // Nil when the row is already in view.
  func offset(revealing path: String, current: Double, viewport: Double) -> Double? {
    guard let (y, height) = frame(of: path) else { return nil }
    if y < current { return y }
    let bottom = y + height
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
    let showsFolderPaths = NoteFolderPath.showsPaths(
      enabled: model.preferences.showFolderPaths, scope: model.filter,
      folderCounts: model.rows.folderCounts)
    let layout = NoteListLayout(
      sections, previewLines: model.preferences.previewLines, showsFolderPaths: showsFolderPaths,
      scale: model.preferences.interfaceFont.lineScale)
    let pageHeight = layout.rowHeight
    GeometryReader { geometry in
      let viewport = Double(geometry.size.height)
      let top = Double(page - 1) * pageHeight
      let bottom = top + viewport + pageHeight * 3
      let neighbors = layout.slots(from: top, to: bottom + layout.rowHeight)
      let slots = neighbors.filter { $0.y < bottom }
      let poolSize = max(Int(ceil(viewport / pageHeight)) + 4, slots.count)
      let selectedIndex =
        model.listSelection.paths == nil
        ? neighbors.firstIndex(where: { $0.id == model.focusedPane.current }) : nil
      let aboveSelection: String? = selectedIndex.flatMap { index in
        guard index > 0, case .note = neighbors[index - 1].content else { return nil }
        return neighbors[index - 1].id
      }
      ScrollView {
        ZStack(alignment: .topLeading) {
          ForEach(slots.map { RecycledSlot(slot: $0, poolSize: poolSize) }) { item in
            let slot = item.slot
            Group {
              switch slot.content {
              case .header(let title, let first): NoteSectionHeader(title: title, first: first)
              case .note(let note):
                NoteRow(
                  model: model, note: note, showsDivider: note.path != aboveSelection,
                  showsFolderPaths: showsFolderPaths, rowHeight: slot.height
                )
                .frame(height: slot.height)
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
      .onChange(of: NoteListPosition(model: model, rowHeight: layout.rowHeight), initial: true) {
        _, selection in
        page = max(0, Int(scroll.y / pageHeight))
        guard let path = selection.cursor,
          let target = layout.offset(revealing: path, current: scroll.y, viewport: viewport)
        else { return }
        position.scrollTo(y: target)
      }
    }
  }
}

struct RecycledSlot: Identifiable {
  let slot: NoteListLayout.Slot
  let poolSize: Int
  var id: Int { slot.ordinal % poolSize }
}

struct NoteListPosition: Equatable {
  let cursor: String?
  let scope: FolderScope
  let rowHeight: Double
  let reselection: Int

  @MainActor init(model: Workspace, rowHeight: Double = 0) {
    cursor = model.listCursor.flatMap { model.rows.all[$0] == nil ? nil : $0 }
    scope = model.filter
    reselection = model.scopeReselection
    self.rowHeight = rowHeight
  }
}

enum NoteFolderPath {
  /// A subfolder without notes, such as one for attachments, would leave an empty line in every row.
  static func showsPaths(
    enabled: Bool, scope: FolderScope, folderCounts: [String: Int]
  ) -> Bool {
    guard enabled else { return false }
    guard case .folder(let path) = scope else { return true }
    let prefix = path + "/"
    return folderCounts.contains { $0.value > 0 && $0.key.hasPrefix(prefix) }
  }

  static func label(folder: String, scope: FolderScope, vaultName: String) -> String? {
    if case .folder(let path) = scope {
      if folder == path { return nil }
      let prefix = path + "/"
      if folder.hasPrefix(prefix) { return String(folder.dropFirst(prefix.count)) }
    }
    return folder.isEmpty ? vaultName : folder
  }

  static func candidates(_ folder: String) -> [String] {
    let components = folder.split(separator: "/").map(String.init)
    guard let last = components.last else { return [folder] }
    if components.count == 1 { return [last] }
    var choices = [components.joined(separator: " › ")]
    if components.count > 2 {
      choices.append("… › " + components.suffix(2).joined(separator: " › "))
    }
    choices.append("… › " + last)
    choices.append(last)
    return choices
  }
}

struct NoteSectionHeader: View {
  let title: String
  let first: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 5) {
        if title == L("Pinned") { Image(systemName: "pin").interfaceFont(11) }
        Text(title)
      }.interfaceFont(14, weight: .bold).foregroundStyle(.primary)
        .padding(.leading, 12).padding(.top, first ? 12 : 30).padding(.bottom, 11)
      Divider().padding(.bottom, 9)
    }
  }
}
