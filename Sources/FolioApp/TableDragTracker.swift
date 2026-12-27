import AppKit
import FolioCore

@MainActor
final class TableDragTracker {
  static func expanded(_ initial: TableSpan, merges: [TableSpan]) -> TableSpan {
    var area = initial
    var previous: TableSpan
    repeat {
      previous = area
      for merge in merges
      where area.rowRange.overlaps(merge.rowRange)
        && area.columnRange.overlaps(merge.columnRange)
      {
        area = area.encompassing(merge)
      }
    } while area != previous
    return area
  }

  private final class WeakView {
    weak var value: NSView?
    init(_ value: NSView) { self.value = value }
  }

  private var cells: [TableCell: WeakView] = [:]
  private(set) var anchorBeforeFocus: TableCell?

  // NSWindow can move focus to the new text field before it delivers the Shift-click.
  func rememberAnchor(_ cell: TableCell) {
    anchorBeforeFocus = cell
    Task { @MainActor [weak self] in self?.anchorBeforeFocus = nil }
  }

  func register(_ view: NSView, for cell: TableCell) {
    cells[cell] = WeakView(view)
  }

  func frame(of cell: TableCell, in view: NSView) -> CGRect? {
    guard let surface = cells[cell]?.value, let window = surface.window, window === view.window
    else { return nil }
    return surface.convert(surface.bounds, to: view)
  }

  var horizontalScrollView: NSScrollView? {
    guard let scroll = cells[TableCell(0, 0)]?.value?.enclosingScrollView,
      let document = scroll.documentView, document.frame.width > scroll.contentView.bounds.width
    else { return nil }
    return scroll
  }

  func cell(at event: NSEvent) -> TableCell? {
    guard let window = event.window else { return nil }
    for (cell, reference) in cells {
      guard let view = reference.value, view.window === window,
        view.bounds.intersection(view.visibleRect).contains(
          view.convert(event.locationInWindow, from: nil))
      else { continue }
      return cell
    }
    return nil
  }
}
