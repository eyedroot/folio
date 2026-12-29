import AppKit
import FolioCore
import FolioEditor
import SwiftUI

struct CSVDocumentView: View {
  let text: String
  let table: DelimitedText?

  var body: some View {
    if let table {
      DelimitedTableView(text: text, table: table)
    } else {
      PlainTextView(text: text)
    }
  }
}

private struct PlainTextView: NSViewRepresentable {
  let text: String

  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.drawsBackground = false
    let view = NSTextView(usingTextLayoutManager: true)
    view.isEditable = false
    view.isSelectable = true
    view.isRichText = false
    view.usesFindBar = true
    view.drawsBackground = false
    view.font = context.environment.noteTypography.codeDetail
    view.textColor = .textColor
    view.textContainerInset = NSSize(width: NoteTypography.horizontalInset, height: 30)
    view.isVerticallyResizable = true
    view.isHorizontallyResizable = false
    view.autoresizingMask = [.width]
    view.textContainer?.widthTracksTextView = true
    scroll.documentView = view
    view.string = text
    return scroll
  }

  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let view = scroll.documentView as? NSTextView else { return }
    if view.string != text { view.string = text }
    let font = context.environment.noteTypography.codeDetail
    if view.font != font { view.font = font }
  }

  static func dismantleNSView(_ scroll: NSScrollView, coordinator: ()) {
    (scroll.documentView as? NSTextView)?.releaseTextSystem()
  }
}

private struct DelimitedTableView: NSViewRepresentable {
  let text: String
  let table: DelimitedText

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.hasHorizontalScroller = true
    scroll.autohidesScrollers = true
    scroll.borderType = .noBorder
    let view = NSTableView()
    view.dataSource = context.coordinator
    view.delegate = context.coordinator
    view.usesAlternatingRowBackgroundColors = true
    view.rowHeight = 27
    view.allowsMultipleSelection = true
    view.allowsColumnReordering = false
    view.gridStyleMask = [.solidVerticalGridLineMask, .solidHorizontalGridLineMask]
    view.columnAutoresizingStyle = .noColumnAutoresizing
    scroll.documentView = view
    context.coordinator.update(view, text: text, table: table)
    return scroll
  }

  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let view = scroll.documentView as? NSTableView else { return }
    context.coordinator.update(view, text: text, table: table)
  }

  @MainActor final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private var source: String?
    private var rows: [[String]] = []

    func update(_ view: NSTableView, text: String, table: DelimitedText) {
      guard source != text || rows != table.rows else { return }
      source = text
      rows = table.rows
      for column in view.tableColumns { view.removeTableColumn(column) }
      let rowHeader = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("row"))
      rowHeader.title = ""
      rowHeader.width = 54
      view.addTableColumn(rowHeader)
      for index in 0..<table.columnCount {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(String(index)))
        column.title = columnName(index)
        column.width = 140
        view.addTableColumn(column)
      }
      view.reloadData()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
      -> NSView?
    {
      guard let identifier = tableColumn?.identifier else { return nil }
      let cell =
        (tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTextField)
        ?? NSTextField(labelWithString: "")
      cell.identifier = identifier
      cell.lineBreakMode = .byTruncatingTail
      if identifier.rawValue == "row" {
        cell.stringValue = String(row + 1)
        cell.textColor = .secondaryLabelColor
        cell.alignment = .right
      } else if let column = Int(identifier.rawValue) {
        cell.stringValue = column < rows[row].count ? rows[row][column] : ""
        cell.isSelectable = true
        cell.toolTip = cell.stringValue
        cell.textColor = .labelColor
        cell.alignment = .left
      }
      return cell
    }

    private func columnName(_ index: Int) -> String {
      var number = index + 1
      var name = ""
      while number > 0 {
        number -= 1
        name.insert(Character(UnicodeScalar(65 + number % 26)!), at: name.startIndex)
        number /= 26
      }
      return name
    }
  }
}
