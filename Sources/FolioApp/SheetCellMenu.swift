import AppKit
import FolioCore
import FolioSheets
import FolioStrings
import SwiftUI

enum SheetBorderPreset: CaseIterable {
  case all, outside, inside, top, bottom, left, right, none

  var title: String {
    switch self {
    case .all: L("All Borders")
    case .outside: L("Outside Borders")
    case .inside: L("Inside Borders")
    case .top: L("Top Border")
    case .bottom: L("Bottom Border")
    case .left: L("Left Border")
    case .right: L("Right Border")
    case .none: L("No Border")
    }
  }

  var symbol: String {
    switch self {
    case .all: "square.grid.2x2"
    case .outside: "square"
    case .inside: "plus"
    case .top: "rectangle.topthird.inset.filled"
    case .bottom: "rectangle.bottomthird.inset.filled"
    case .left: "rectangle.leftthird.inset.filled"
    case .right: "rectangle.rightthird.inset.filled"
    case .none: "square.slash"
    }
  }

  func apply(
    to format: inout SheetFormat, at address: CellAddress, from first: CellAddress,
    to last: CellAddress, border: SheetBorder
  ) {
    if self == .none {
      format.borders = SheetBorders()
      return
    }
    func includes(_ side: SheetBorderPreset, outer: Bool) -> Bool {
      self == .all || (outer ? self == .outside || self == side : self == .inside)
    }
    if includes(.top, outer: address.row == first.row) { format.borders.top = border }
    if includes(.bottom, outer: address.row == last.row) { format.borders.bottom = border }
    if includes(.left, outer: address.column == first.column) { format.borders.left = border }
    if includes(.right, outer: address.column == last.column) { format.borders.right = border }
  }
}

extension SpreadsheetSession {
  func applyBorders(_ preset: SheetBorderPreset, border: SheetBorder = SheetBorder()) {
    let start = topLeft
    let end = bottomRight
    formatRange { format, address in
      preset.apply(to: &format, at: address, from: start, to: end, border: border)
    }
  }
}

extension SheetGridDocument {
  override func menu(for event: NSEvent) -> NSMenu? {
    let point = convert(event.locationInWindow, from: nil)
    guard let address = metrics.address(at: point), activeText?.hasMarkedText() != true else {
      return nil
    }
    window?.makeFirstResponder(self)
    if let id = drawingLayer.hit(at: point, in: self) {
      session.selectedDrawingID = id
      return drawingMenu()
    }
    session.selectedDrawingID = nil
    if !session.containsSelection(address) {
      session.select(address)
      selectionChanged()
    }
    let menu = NSMenu()
    menu.autoenablesItems = false
    menu.addItem(TableMenuItem(L("Cut"), symbol: "scissors") { [weak self] in self?.cut(nil) })
    menu.addItem(TableMenuItem(L("Copy"), symbol: "doc.on.doc") { [weak self] in self?.copy(nil) })
    menu.addItem(
      TableMenuItem(L("Paste"), symbol: "doc.on.clipboard") { [weak self] in self?.paste(nil) })
    menu.addItem(.separator())
    let session = self.session
    if session.supportsFormatting {
      menu.addItem(
        TableMenuItem(L("Cell Format"), symbol: "slider.horizontal.3") {
          session.showingFormat = true
        })
      let borders = NSMenu()
      borders.autoenablesItems = false
      for preset in SheetBorderPreset.allCases {
        borders.addItem(
          TableMenuItem(preset.title, symbol: preset.symbol) {
            session.applyBorders(preset)
          })
      }
      let borderItem = menu.addItem(withTitle: L("Borders"), action: nil, keyEquivalent: "")
      borderItem.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: nil)
      borderItem.submenu = borders
      let colors = NSMenu()
      colors.autoenablesItems = false
      colors.addItem(
        TableMenuItem(L("No Fill"), symbol: "slash.circle") {
          session.setFormat { $0.fill = nil }
        })
      for fill in TableFill.allCases {
        let rgb = fill.cellRGB
        let item = TableMenuItem(fill.title, symbol: "circle.fill") {
          session.setFormat { $0.fill = rgb }
        }
        item.image = item.image?.withSymbolConfiguration(
          NSImage.SymbolConfiguration(paletteColors: [NSColor(TableBorderColor.rgb(rgb).color)]))
        colors.addItem(item)
      }
      let colorItem = menu.addItem(withTitle: L("Cell Color"), action: nil, keyEquivalent: "")
      colorItem.image = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: nil)
      colorItem.submenu = colors
      menu.addItem(
        TableMenuItem(L("Clear Formatting"), symbol: "eraser") {
          session.setFormat { $0 = SheetFormat() }
        })
      menu.addItem(.separator())
    }
    menu.addItem(
      TableMenuItem(L("Clear Contents"), symbol: "delete.left") {
        session.clearSelection()
      })
    if session.supportsSheetStructure {
      menu.addItem(.separator())
      for axis in [SheetAxis.rows, .columns] {
        let rows = axis == .rows
        let count = session.selectedIndices(axis).count
        menu.addItem(
          TableMenuItem(
            rows ? L("Add Row Above") : L("Add Column to the Left"), symbol: "plus"
          ) {
            session.changeSelection(axis, inserting: true)
          })
        menu.addItem(
          TableMenuItem(
            rows ? L("Delete Rows (\(count))") : L("Delete Columns (\(count))"), symbol: "trash"
          ) {
            session.changeSelection(axis, inserting: false)
          })
      }
    }
    if session.supportsDrawings {
      menu.addItem(.separator())
      menu.addItem(
        TableMenuItem(L("Chart"), symbol: "chart.bar") {
          session.insertChart(.column)
        })
    }
    return menu
  }
}

extension TableFill {
  var cellRGB: UInt32 {
    switch self {
    case .red: 0xFAC9C6
    case .orange: 0xFFD6AD
    case .yellow: 0xFFEB9E
    case .green: 0xBDE8CD
    case .blue: 0xBFDEFF
    case .purple: 0xDFD2F7
    case .pink: 0xF9CEE4
    case .gray: 0xDCDDE1
    }
  }
}
