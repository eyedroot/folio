import FolioCore
import FolioStrings
import SwiftUI

enum TableBorderScope: CaseIterable {
  case cells, table, outside, inside

  var title: String {
    switch self {
    case .cells: L("Selected Cells")
    case .table: L("Entire Table")
    case .outside: L("Outside Borders")
    case .inside: L("Inside Borders")
    }
  }
}

extension TableBorderColor {
  var color: Color {
    switch self {
    case .ink: .primary
    case .palette(let fill): fill.color
    case .rgb(let rgb):
      Color(
        .sRGB, red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
        blue: Double(rgb & 255) / 255)
    }
  }

  var title: String {
    switch self {
    case .ink: L("Text Color")
    case .palette(let fill): fill.title
    case .rgb(let rgb): String(format: "#%06X", rgb)
    }
  }

  init?(custom color: Color) {
    guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
    func component(_ value: CGFloat) -> UInt32 {
      UInt32((min(1, max(0, value)) * 255).rounded())
    }
    self = .rgb(
      component(rgb.redComponent) << 16 | component(rgb.greenComponent) << 8
        | component(rgb.blueComponent))
  }
}

struct TableBorderSummary {
  let first: TableBorder
  var mixedColor = false
  var mixedWidth = false

  mutating func include(_ border: TableBorder) {
    mixedColor = mixedColor || first.color != border.color
    mixedWidth = mixedWidth || first.width != border.width
  }
}

@MainActor @Observable
final class TableBorderEdit: Identifiable {
  let target: TableSelection
  var scope: TableBorderScope
  private(set) var format: TableFormat

  init(_ target: TableSelection, scope: TableBorderScope) {
    self.target = target
    self.scope = scope
    format = target.format
  }

  var summary: TableBorderSummary {
    switch scope {
    case .outside: return TableBorderSummary(first: format.outerBorder)
    case .inside: return TableBorderSummary(first: format.innerBorder)
    case .table:
      var result = TableBorderSummary(first: format.outerBorder)
      result.include(format.innerBorder)
      return result
    case .cells:
      let area = target.area
      var result = TableBorderSummary(first: format.border(at: area.origin))
      guard format.canSetBorder(in: area) else { return result }
      for row in area.rowRange {
        for column in area.columnRange {
          result.include(format.border(at: TableCell(row, column)))
          if result.mixedColor && result.mixedWidth { return result }
        }
      }
      return result
    }
  }

  func setColor(_ color: TableBorderColor?) {
    change {
      $0.color = color
      if color != nil, $0.width == 0 { $0.width = nil }
    }
  }

  func setWidth(_ width: Double?) {
    change { $0.width = width }
  }

  func reset() {
    if scope == .cells {
      format.clearCellBorders(in: target.area)
    } else {
      change { $0 = TableBorder() }
    }
  }

  private func change(_ edit: (inout TableBorder) -> Void) {
    var next = format
    switch scope {
    case .table:
      edit(&next.outerBorder)
      edit(&next.innerBorder)
    case .outside: edit(&next.outerBorder)
    case .inside: edit(&next.innerBorder)
    case .cells: next.updateBorders(in: target.area, edit)
    }
    format = next
  }

  @discardableResult
  func apply(to block: inout VisualBlock) -> Bool {
    guard block.tableFormat == target.format, block.table?.rowCount == target.rowCount,
      block.table?.columnCount == target.columnCount
    else { return false }
    return block.setTableFormat(format)
  }
}
