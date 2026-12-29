import FolioCore
import FolioEditor
import FolioSheets
import FolioStrings
import SwiftUI

struct RevisionCounts: Sendable, Equatable {
  let added: Int
  let removed: Int
}

struct RevisionDiff: Sendable {
  struct Block: Sendable {
    let kind: TextDiff.Kind
    let record: ReadingRecord
  }
  let lines: TextDiff
  let blocks: [Block]
  let workbook: WorkbookPreview?

  init(old: Data, new: Data, isWorkbook: Bool) throws {
    lines = try Self.diff(old: old, new: new, isWorkbook: isWorkbook)
    if isWorkbook {
      blocks = []
      workbook = try WorkbookPreview(old)
    } else {
      blocks = Self.blocks(old: try Self.text(old), new: try Self.text(new))
      workbook = nil
    }
  }

  static func counts(old: Data, new: Data, isWorkbook: Bool) throws -> RevisionCounts {
    let diff = try diff(old: old, new: new, isWorkbook: isWorkbook)
    return RevisionCounts(added: diff.added, removed: diff.removed)
  }

  private static func diff(old: Data, new: Data, isWorkbook: Bool) throws -> TextDiff {
    if old == new { return TextDiff(old: "", new: "") }
    return isWorkbook
      ? TextDiff(oldLines: try cells(old), newLines: try cells(new))
      : TextDiff(old: try text(old), new: try text(new))
  }

  private static func text(_ bytes: Data) throws -> String {
    let body = bytes.starts(with: [0xef, 0xbb, 0xbf]) ? bytes.dropFirst(3) : bytes[...]
    guard let text = String(data: Data(body), encoding: .utf8) else {
      throw VaultError.unsupportedEncoding
    }
    return text
  }

  private static func cells(_ bytes: Data) throws -> [String] {
    let sheets = try XLSXCodec.decode(bytes).sheets
    return sheets.flatMap { sheet in
      sheet.cells.sorted { $0.key < $1.key }.map { address, input in
        (sheets.count > 1 ? sheet.name + "!" : "") + address.description + "  " + input
      }
    }
  }

  private static func blocks(old: String, new: String) -> [Block] {
    func parse(_ text: String) -> (keys: [String], records: [ReadingRecord]) {
      let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      let records = ReadingDocument(text).records
      return (
        records.map { record in
          "\(String(describing: record.placement))\n"
            + lines[record.lines.clamped(to: 0..<lines.count)].joined(separator: "\n")
        }, records
      )
    }
    let before = parse(old)
    let after = parse(new)
    return TextDiff.steps(before.keys, after.keys).map { step in
      Block(
        kind: step.kind,
        record: step.new.map { after.records[$0] } ?? before.records[step.old!])
    }
  }
}

struct RevisionCountsLabel: View {
  let counts: RevisionCounts
  var body: some View {
    HStack(spacing: 5) {
      Text("+\(counts.added)").foregroundStyle(DiffColor.added)
      Text("−\(counts.removed)").foregroundStyle(DiffColor.removed)
    }
    .interfaceFont(11, weight: .semibold).monospacedDigit()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(L("Added: \(counts.added), removed: \(counts.removed)"))
  }
}

enum DiffColor {
  static let added = Color(nsColor: .systemGreen)
  static let removed = Color(nsColor: .systemRed)

  static func of(_ kind: TextDiff.Kind) -> Color {
    switch kind {
    case .same: .clear
    case .added: added
    case .removed: removed
    }
  }
}

struct DiffLinesView: View {
  let diff: TextDiff
  @Environment(\.noteTypography) private var typography
  @State private var opened = Set<Int>()

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        DiffRows(kinds: diff.lines.map(\.kind), context: 3, isText: true, opened: $opened) {
          index in
          line(diff.lines[index])
        }
      }.textSelection(.enabled)
    }
  }

  private func line(_ line: TextDiff.Line) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 0) {
      Text((line.new ?? line.old).map { String($0 + 1) } ?? "")
        .foregroundStyle(.tertiary).monospacedDigit().frame(width: 38, alignment: .trailing)
      Text(line.kind == .added ? "+" : line.kind == .removed ? "−" : " ")
        .foregroundStyle(DiffColor.of(line.kind)).frame(width: 22)
      Text(styled(line)).frame(maxWidth: .infinity, alignment: .leading)
    }
    .font(Font(typography.codeDetail))
    .padding(.vertical, 2).padding(.trailing, 8)
    .background(DiffColor.of(line.kind).opacity(line.kind == .same ? 0 : 0.1))
  }

  private func styled(_ line: TextDiff.Line) -> AttributedString {
    // An empty selectable text is laid out taller than a line.
    var text = AttributedString(line.text.isEmpty ? " " : line.text)
    if let changed = line.changed {
      let start = text.characters.index(text.startIndex, offsetBy: changed.lowerBound)
      let end = text.characters.index(start, offsetBy: changed.count)
      text[start..<end].backgroundColor = DiffColor.of(line.kind).opacity(0.28)
    }
    return text
  }
}

struct DiffBlocksView: View {
  let model: Workspace
  let session: NoteSession
  let blocks: [RevisionDiff.Block]
  @State private var opened = Set<Int>()

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        DiffRows(kinds: blocks.map(\.kind), context: 2, isText: false, opened: $opened) { index in
          let block = blocks[index]
          // A nonzero depth keeps checkboxes from editing the open note.
          ReadingPiece(model: model, session: session, record: block.record, depth: 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 14).padding(.trailing, 8)
            .background(DiffColor.of(block.kind).opacity(block.kind == .same ? 0 : 0.09))
            .overlay(alignment: .leading) { DiffColor.of(block.kind).frame(width: 3) }
            .accessibilityHint(
              block.kind == .added ? L("Added") : block.kind == .removed ? L("Removed") : "")
        }
      }
      .font(Font(model.preferences.typography.bodyFont))
      .lineSpacing(model.preferences.typography.lineSpacing)
    }
  }
}

private struct DiffRows<Item: View>: View {
  let kinds: [TextDiff.Kind]
  let context: Int
  let isText: Bool
  @Binding var opened: Set<Int>
  @ViewBuilder let item: (Int) -> Item

  private var rows: [DiffRow] {
    DiffRow.rows(kinds, context: context).flatMap { row -> [DiffRow] in
      if case .fold(let range) = row, opened.contains(range.lowerBound) {
        return range.map(DiffRow.item)
      }
      return [row]
    }
  }

  var body: some View {
    let rows = rows
    ForEach(rows.indices, id: \.self) { position in
      switch rows[position] {
      case .item(let index): item(index)
      case .fold(let range):
        Button {
          opened.insert(range.lowerBound)
        } label: {
          Label(
            isText
              ? L("Unchanged lines: \(range.count)") : L("Unchanged blocks: \(range.count)"),
            systemImage: "chevron.up.chevron.down"
          )
          .interfaceFont(11).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity).padding(.vertical, 5)
          .background(.primary.opacity(0.04)).contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.vertical, 3).help(L("Show these lines"))
      }
    }
  }
}
