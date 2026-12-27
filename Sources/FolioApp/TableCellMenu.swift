import AppKit
import FolioCore
import FolioStrings
import SwiftUI

@MainActor
extension TableSelection {
  func menu(
    perform: @escaping (TableCommand) -> Void, inspect: @escaping (TableBorderScope?) -> Void
  ) -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    func add(_ command: TableCommand) {
      let item = TableMenuItem(title(command), symbol: command.symbol) { perform(command) }
      item.isEnabled = canPerform(command)
      menu.addItem(item)
    }
    add(.addRowAbove)
    add(.addRowBelow)
    add(.addColumnLeft)
    add(.addColumnRight)
    menu.addItem(.separator())
    if area.rows > 1 || area.columns > 1 {
      add(.merge)
      add(.unmerge)
    } else {
      add(.mergeRight)
      add(.mergeDown)
    }

    let colors = NSMenu()
    colors.autoenablesItems = false
    let (current, uniform) = fillState
    for fill in [nil] + TableFill.allCases.map(Optional.some) {
      let item = TableMenuItem(
        fill?.title ?? L("No Fill"), symbol: TableCommand.fill(fill).symbol
      ) {
        perform(.fill(fill))
      }
      if let fill {
        let palette = NSImage.SymbolConfiguration(paletteColors: [NSColor(fill.color)])
        item.image = item.image?.withSymbolConfiguration(palette)
      }
      item.state = uniform && current == fill ? .on : .off
      colors.addItem(item)
      if fill == nil { colors.addItem(.separator()) }
    }
    let colorItem = menu.addItem(withTitle: L("Cell Color"), action: nil, keyEquivalent: "")
    colorItem.image = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: nil)
    colorItem.submenu = colors
    let cellBorders = TableMenuItem(L("Cell Borders…"), symbol: "square") { inspect(.cells) }
    cellBorders.isEnabled = format.canSetBorder(in: area)
    menu.addItem(cellBorders)
    menu.addItem(TableMenuItem(L("Table Borders…"), symbol: "tablecells") { inspect(.table) })

    let alignment = NSMenu()
    alignment.autoenablesItems = false
    for choice in [nil] + MediaAlignment.allCases.map(Optional.some) {
      let item = TableMenuItem(
        choice?.name ?? L("Default"), symbol: TableCommand.align(choice).symbol
      ) {
        perform(.align(choice))
      }
      item.isEnabled = canPerform(.align(choice))
      item.state = isAligned(choice) ? .on : .off
      alignment.addItem(item)
    }
    let alignmentItem = menu.addItem(withTitle: L("Cell alignment"), action: nil, keyEquivalent: "")
    alignmentItem.image = NSImage(systemSymbolName: "text.alignleft", accessibilityDescription: nil)
    alignmentItem.submenu = alignment
    menu.addItem(TableMenuItem(L("Edit table"), symbol: "slider.horizontal.3") { inspect(nil) })
    menu.addItem(.separator())
    add(.deleteRows)
    add(.deleteColumns)
    return menu
  }
}

@MainActor private final class TableMenuItem: NSMenuItem {
  private let handler: () -> Void

  init(_ title: String, symbol: String, action: @escaping () -> Void) {
    handler = action
    super.init(title: title, action: #selector(invoke), keyEquivalent: "")
    target = self
    image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
  }

  @available(*, unavailable)
  required init(coder: NSCoder) { fatalError() }

  @objc private func invoke() {
    if isEnabled { handler() }
  }
}

// NSTextView serves the text. The padding and gaps between merged values use the same menu.
struct TableCellBackground: NSViewRepresentable {
  let select: () -> Void
  let menu: () -> NSMenu?
  let register: (NSView) -> Void
  let pointer: (NSEvent) -> Bool

  func makeNSView(context: Context) -> Surface { Surface() }
  func updateNSView(_ view: Surface, context: Context) {
    view.actions = self
    register(view)
  }

  final class Surface: NSView {
    var actions: TableCellBackground?
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
      if actions?.pointer(event) != true { actions?.select() }
    }
    override func mouseDragged(with event: NSEvent) { _ = actions?.pointer(event) }
    override func mouseUp(with event: NSEvent) { _ = actions?.pointer(event) }
    override func menu(for event: NSEvent) -> NSMenu? { actions?.menu() }
  }
}
