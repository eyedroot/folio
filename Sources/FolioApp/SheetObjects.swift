import AppKit
import FolioCore
import FolioSheets
import FolioStrings
import ImageIO
import UniformTypeIdentifiers

extension SheetDrawing.Shape {
  var title: String {
    switch self {
    case .rect: L("Rectangle")
    case .roundRect: L("Rounded Rectangle")
    case .ellipse: L("Ellipse")
    case .triangle: L("Triangle")
    case .diamond: L("Diamond")
    case .line: L("Line")
    case .arrow: L("Arrow")
    case .textBox: L("Text Box")
    }
  }

  var symbol: String {
    switch self {
    case .rect: "rectangle"
    case .roundRect: "rectangle.roundedtop"
    case .ellipse: "oval"
    case .triangle: "triangle"
    case .diamond: "diamond"
    case .line: "line.diagonal"
    case .arrow: "arrow.up.right"
    case .textBox: "textformat"
    }
  }

  var isLine: Bool { self == .line || self == .arrow }
}

extension SheetChart.Kind {
  var title: String {
    switch self {
    case .column: L("Column Chart")
    case .bar: L("Bar Chart")
    case .line: L("Line Chart")
    case .pie: L("Pie Chart")
    }
  }

  var symbol: String {
    switch self {
    case .column: "chart.bar"
    case .bar: "chart.bar.xaxis"
    case .line: "chart.xyaxis.line"
    case .pie: "chart.pie"
    }
  }
}

extension SheetDrawing {
  var title: String {
    switch content {
    case .chart(let chart): chart.kind.title
    case .shape(let shape): shape.title
    case .image: L("Image")
    }
  }
}

enum SheetImageSource: Sendable {
  case file(URL)
  case bytes(Data)

  private static let limit = 12 * 1024 * 1024

  @concurrent func prepare() async throws -> (Data, CGSize) {
    let data: Data
    switch self {
    case .file(let url):
      guard url.isFileURL,
        (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
        let input = try? FileHandle(forReadingFrom: url)
      else {
        throw VaultError.io(L("This image format cannot be read."))
      }
      defer { try? input.close() }
      data = try input.read(upToCount: Self.limit + 1) ?? Data()
    case .bytes(let bytes): data = bytes
    }
    guard data.count <= Self.limit else {
      throw VaultError.io(L("Images must be 12 MiB or smaller."))
    }
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let type = CGImageSourceGetType(source), UTType(type as String)?.conforms(to: .image) == true,
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceShouldCacheImmediately: true,
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: 4096,
        ] as CFDictionary)
    else { throw VaultError.io(L("This image format cannot be read.")) }
    let output = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        output as CFMutableData, UTType.png.identifier as CFString, 1, nil)
    else { throw VaultError.io(L("This image format cannot be read.")) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
      throw VaultError.io(L("This image format cannot be read."))
    }
    guard output.length <= Self.limit else {
      throw VaultError.io(L("Images must be 12 MiB or smaller."))
    }
    return (output as Data, CGSize(width: image.width, height: image.height))
  }

  @MainActor static func read(from board: NSPasteboard) -> SheetImageSource? {
    if let url = NSURL(from: board) as URL?, url.isFileURL,
      let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image)
    {
      return .file(url)
    }
    if let bytes = board.data(forType: .png) ?? board.data(forType: .tiff) { return .bytes(bytes) }
    return nil
  }
}

extension Workspace {
  func chooseSheetImage() async {
    guard let session = spreadsheet, session.supportsDrawings, !switching else { return }
    let sheetID = session.sheet.id
    do {
      guard let url = try await chooseImage(), session === spreadsheet, !switching,
        session.sheet.id == sheetID
      else { return }
      await session.insertImage(.file(url))
    } catch {
      if session === spreadsheet { session.notice = message(for: error) }
    }
  }
}

extension SpreadsheetSession {
  func insertImage(_ source: SheetImageSource, at point: CGPoint? = nil) async {
    guard supportsDrawings else { return }
    let sheetID = sheet.id
    let currentGrid = grid
    do {
      let (data, size) = try await source.prepare()
      guard !Task.isCancelled, sheet.id == sheetID, grid === currentGrid,
        currentGrid == nil || currentGrid?.window != nil
      else { return }
      let scale = min(1, 360 / size.width, 270 / size.height)
      let display = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
      var frame = objectFrame(size: display)
      if let point { frame.origin = CGPoint(x: max(0, point.x), y: max(0, point.y)) }
      updateDrawing(SheetDrawing(content: .image(data), frame: frame))
      focusObject()
    } catch {
      if sheet.id == sheetID { notice = message(for: error) }
    }
  }

  func insertShape(_ shape: SheetDrawing.Shape) {
    guard supportsDrawings else { return }
    let size = CGSize(width: 172, height: shape.isLine ? 64 : shape == .textBox ? 52 : 100)
    let object = SheetDrawing(
      content: .shape(shape), frame: objectFrame(size: size),
      fill: shape.isLine ? nil : (shape == .textBox ? 0xFFFFFF : 0xC9EAE2),
      stroke: shape == .textBox ? nil : 0x187B68,
      lineWidth: shape.isLine ? 3 : 1.5)
    if shape == .textBox {
      drawingEditor = object
    } else {
      updateDrawing(object)
      focusObject()
    }
  }

  func insertChart(_ kind: SheetChart.Kind) {
    guard supportsDrawings else { return }
    guard commitFormula() else { return }
    let start = topLeft
    let end = bottomRight
    guard end.row - start.row < 10_000, end.column - start.column < 9 else {
      notice = L("A chart supports up to 8 data series and 10,000 rows.")
      return
    }
    let labels = (start.column...end.column).compactMap {
      values[CellAddress(row: start.row, column: $0)]
    }
    let hasHeader =
      start.row < end.row && !labels.isEmpty
      && labels.allSatisfy {
        if case .text = $0 { return true }
        return false
      }
    let hasCategories =
      start.column < end.column
      && (start.row + (hasHeader ? 1 : 0)...end.row).contains {
        if case .text = values[CellAddress(row: $0, column: start.column)] { return true }
        return false
      }
    let chart = SheetChart(
      kind: kind, first: start, last: end, hasHeader: hasHeader, hasCategories: hasCategories)
    guard chart.isValid else {
      notice = L("A chart supports up to 8 data series and 10,000 rows.")
      return
    }
    guard let data = chart.data(values: values),
      data.series.contains(where: { $0.values.contains(where: { $0 != nil }) })
    else {
      notice = L("Select a range with numbers to create a chart.")
      return
    }
    let size = CGSize(width: 400, height: 250)
    let item = SheetDrawing(content: .chart(chart), frame: objectFrame(size: size, beside: true))
    updateDrawing(item)
    focusObject()
  }

  func focusObject() {
    guard let grid, let item = selectedDrawing else { return }
    grid.window?.makeFirstResponder(grid)
    grid.scrollToVisible(item.frame.insetBy(dx: -6, dy: -6))
  }

  private func objectFrame(size: CGSize, beside: Bool = false) -> CGRect {
    let viewport = grid?.visibleRect ?? CGRect(x: 0, y: 0, width: 640, height: 480)
    let start = grid?.metrics.cellRect(topLeft) ?? .zero
    let end = grid?.metrics.cellRect(bottomRight) ?? .zero
    var point = start.origin
    if beside {
      if end.maxX + size.width + 20 < viewport.maxX {
        point.x = end.maxX + 12
      } else {
        point.y = end.maxY + 12
      }
    }
    let inset: CGFloat = 8
    point.x = max(viewport.minX + inset, min(point.x, viewport.maxX - size.width - inset))
    point.y = max(viewport.minY + inset, min(point.y, viewport.maxY - size.height - inset))
    return CGRect(origin: point, size: size)
  }
}

extension SheetGridDocument {
  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard session.supportsDrawings, activeText?.hasMarkedText() != true,
      SheetImageSource.read(from: sender.draggingPasteboard) != nil
    else { return [] }
    return .copy
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard session.supportsDrawings, activeText?.hasMarkedText() != true,
      let source = SheetImageSource.read(from: sender.draggingPasteboard)
    else { return false }
    let point = convert(sender.draggingLocation, from: nil)
    window?.makeFirstResponder(self)
    Task { [weak session] in await session?.insertImage(source, at: point) }
    return true
  }

  func drawingMenu() -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    guard let item = session.selectedDrawing else { return menu }
    let session = self.session
    menu.addItem(
      TableMenuItem(L("Edit"), symbol: "slider.horizontal.3") {
        session.editDrawing(item.id)
      })
    menu.addItem(
      TableMenuItem(L("Cut"), symbol: "scissors") { session.copy(to: .general, cut: true) })
    menu.addItem(TableMenuItem(L("Copy"), symbol: "doc.on.doc") { session.copy(to: .general) })
    menu.addItem(
      TableMenuItem(L("Duplicate"), symbol: "plus.square.on.square") {
        session.duplicateDrawing()
      })
    menu.addItem(.separator())
    menu.addItem(
      TableMenuItem(L("Bring to Front"), symbol: "square.3.layers.3d.top.filled") {
        session.reorderDrawing(toFront: true)
      })
    menu.addItem(
      TableMenuItem(L("Send to Back"), symbol: "square.3.layers.3d.bottom.filled") {
        session.reorderDrawing(toFront: false)
      })
    menu.addItem(.separator())
    menu.addItem(TableMenuItem(L("Delete"), symbol: "trash") { session.removeDrawing() })
    return menu
  }
}
