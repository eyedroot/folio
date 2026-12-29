import FolioSheets
import FolioStrings
import SwiftUI

struct WorkbookPreview: Sendable {
  struct Sheet: Sendable {
    let name: String
    let columnCount: Int
    let rows: [[String]]
    let truncated: Bool
  }
  static let rowLimit = 60
  static let columnLimit = 12
  let sheets: [Sheet]

  init(_ bytes: Data) throws {
    let book = try XLSXCodec.decode(bytes)
    sheets = book.sheets.map { sheet in
      let lastRow = sheet.cells.keys.lazy.map(\.row).max() ?? -1
      let lastColumn = sheet.cells.keys.lazy.map(\.column).max() ?? -1
      let rowCount = min(Self.rowLimit, lastRow + 1)
      let columnCount = min(Self.columnLimit, lastColumn + 1)
      let values = SheetCalculator.calculate(sheet.cells)
      let rows = (0..<rowCount).map { row in
        (0..<columnCount).map { column in
          let address = CellAddress(row: row, column: column)
          let style = book.usesFolioStyles ? sheet.styles[address] ?? 0 : 0
          return book.format(for: style).display(values[address] ?? .blank)
        }
      }
      return Sheet(
        name: sheet.name, columnCount: columnCount, rows: rows,
        truncated: lastRow >= rowCount || lastColumn >= columnCount)
    }
  }
}

struct WorkbookPreviewView: View {
  let preview: WorkbookPreview
  @State private var selected = 0

  var body: some View {
    let sheet = preview.sheets[min(selected, preview.sheets.count - 1)]
    VStack(alignment: .leading, spacing: 10) {
      if preview.sheets.count > 1 {
        Picker(L("Worksheet"), selection: $selected) {
          ForEach(preview.sheets.indices, id: \.self) { Text(preview.sheets[$0].name).tag($0) }
        }.fixedSize()
      }
      if sheet.rows.isEmpty {
        Text(L("This worksheet is empty.")).foregroundStyle(.secondary).interfaceFont(.callout)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView([.vertical, .horizontal]) {
          LazyVStack(alignment: .leading, spacing: 0) {
            line("", cells: (0..<sheet.columnCount).map(CellAddress.columnLabel), header: true)
            ForEach(sheet.rows.indices, id: \.self) { row in
              line(String(row + 1), cells: sheet.rows[row], header: false)
            }
          }.frame(width: CGFloat(sheet.columnCount) * 110 + 38, alignment: .leading)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        if sheet.truncated {
          Text(
            L(
              "Shows the first \(WorkbookPreview.rowLimit) rows and \(WorkbookPreview.columnLimit) columns."
            )
          )
          .interfaceFont(.caption).foregroundStyle(.secondary)
        }
      }
    }
  }

  private func line(_ number: String, cells: [String], header: Bool) -> some View {
    HStack(spacing: 0) {
      Text(number).frame(width: 38, height: 24).foregroundStyle(.secondary)
        .background(.primary.opacity(0.04))
      ForEach(cells.indices, id: \.self) { column in
        Text(cells[column]).lineLimit(1).padding(.horizontal, 6)
          .frame(width: 110, height: 24, alignment: header ? .center : .leading)
          .foregroundStyle(header ? .secondary : .primary)
          .background(.primary.opacity(header ? 0.04 : 0))
          .overlay(alignment: .leading) { Divider() }
      }
    }.interfaceFont(12).overlay(alignment: .bottom) { Divider() }
  }
}
