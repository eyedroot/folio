import AppKit
import FolioSheets

extension SheetFormat {
  var cellFont: NSFont {
    let size = CGFloat(fontSize == 11 && fontName == "Calibri" ? 13 : fontSize)
    var font =
      fontName == "Calibri"
      ? NSFont.systemFont(ofSize: size)
      : (NSFont(name: fontName, size: size) ?? NSFont.systemFont(ofSize: size))
    if bold { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
    if italic { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
    return font
  }
}

extension SheetGridDocument {
  func drawCellContents(in dirtyRect: NSRect, editing: CellAddress?) {
    let rows = metrics.visibleRows(in: dirtyRect)
    let columns = metrics.visibleColumns(in: dirtyRect)
    guard !rows.isEmpty, !columns.isEmpty else { return }
    for row in rows {
      for column in columns {
        let address = CellAddress(row: row, column: column)
        if let fill = session.format(at: address).fill {
          sheetColor(fill).setFill()
          metrics.cellRect(address).fill()
        }
      }
    }
    NSColor.separatorColor.setStroke()
    let grid = NSBezierPath()
    grid.lineWidth = 0.5
    for column in columns.lowerBound...columns.upperBound {
      let x = metrics.offsets[column] + 0.25
      grid.move(to: NSPoint(x: x, y: dirtyRect.minY))
      grid.line(to: NSPoint(x: x, y: dirtyRect.maxY))
    }
    for row in rows.lowerBound...rows.upperBound {
      let y = metrics.rowOffset(row) + 0.25
      grid.move(to: NSPoint(x: dirtyRect.minX, y: y))
      grid.line(to: NSPoint(x: dirtyRect.maxX, y: y))
    }
    grid.stroke()
    for row in rows {
      for column in columns {
        let address = CellAddress(row: row, column: column)
        let format = session.format(at: address)
        let cell = metrics.cellRect(address)
        if address != editing {
          let value = session.display(at: address)
          if !value.isEmpty { drawCellText(value, at: address, in: cell, format: format) }
        }
        drawCellBorder(
          format.borders.top, from: NSPoint(x: cell.minX, y: cell.minY),
          to: NSPoint(x: cell.maxX, y: cell.minY))
        drawCellBorder(
          format.borders.bottom, from: NSPoint(x: cell.minX, y: cell.maxY),
          to: NSPoint(x: cell.maxX, y: cell.maxY))
        drawCellBorder(
          format.borders.left, from: NSPoint(x: cell.minX, y: cell.minY),
          to: NSPoint(x: cell.minX, y: cell.maxY))
        drawCellBorder(
          format.borders.right, from: NSPoint(x: cell.maxX, y: cell.minY),
          to: NSPoint(x: cell.maxX, y: cell.maxY))
      }
    }
  }

  private func sheetColor(_ rgb: UInt32) -> NSColor {
    NSColor(
      srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
      blue: CGFloat(rgb & 255) / 255, alpha: 1)
  }

  private func drawCellText(
    _ value: String, at address: CellAddress, in cell: NSRect, format: SheetFormat
  ) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = format.wrap ? .byWordWrapping : .byTruncatingTail
    switch format.alignment {
    case .left: paragraph.alignment = .left
    case .center: paragraph.alignment = .center
    case .right: paragraph.alignment = .right
    case .automatic:
      if case .number = session.values[address] {
        paragraph.alignment = .right
      } else {
        paragraph.alignment = .left
      }
    }
    let color: NSColor
    if let explicit = format.textColor {
      color = sheetColor(explicit)
    } else if let fill = format.fill {
      let red = Double((fill >> 16) & 255)
      let green = Double((fill >> 8) & 255)
      let blue = Double(fill & 255)
      color = 0.299 * red + 0.587 * green + 0.114 * blue < 140 ? .white : .black
    } else {
      color = .labelColor
    }
    var attributes: [NSAttributedString.Key: Any] = [
      .font: format.cellFont, .foregroundColor: color, .paragraphStyle: paragraph,
    ]
    if format.underline { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
    if format.strikethrough { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
    let available = cell.insetBy(dx: 7, dy: 3)
    let measured = (value as NSString).boundingRect(
      with: NSSize(width: available.width, height: .greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin], attributes: attributes)
    let height = min(available.height, ceil(measured.height))
    let y: CGFloat
    switch format.vertical {
    case .top: y = available.minY
    case .center: y = available.midY - height / 2
    case .bottom: y = available.maxY - height
    }
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: cell.insetBy(dx: 1, dy: 1)).addClip()
    (value as NSString).draw(
      with: NSRect(x: available.minX, y: y, width: available.width, height: height),
      options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes)
    NSGraphicsContext.restoreGraphicsState()
  }

  private func drawCellBorder(_ border: SheetBorder?, from start: NSPoint, to end: NSPoint) {
    guard let border else { return }
    let path = NSBezierPath()
    path.move(to: start)
    path.line(to: end)
    switch border.line {
    case .thin, .dashed, .dotted, .double: path.lineWidth = 1
    case .medium: path.lineWidth = 2
    case .thick: path.lineWidth = 3
    }
    if border.line == .dashed { path.setLineDash([4, 3], count: 2, phase: 0) }
    if border.line == .dotted { path.setLineDash([1, 2], count: 2, phase: 0) }
    (border.color.map(sheetColor) ?? .labelColor).setStroke()
    path.stroke()
    if border.line == .double {
      let second = NSBezierPath()
      let delta = start.x == end.x ? NSPoint(x: 2, y: 0) : NSPoint(x: 0, y: 2)
      second.move(to: NSPoint(x: start.x + delta.x, y: start.y + delta.y))
      second.line(to: NSPoint(x: end.x + delta.x, y: end.y + delta.y))
      second.lineWidth = 1
      second.stroke()
    }
  }
}
