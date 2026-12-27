import AppKit
import FolioSheets
import ImageIO

@MainActor final class SheetDrawingLayer {
  enum Corner: CaseIterable { case topLeft, topRight, bottomLeft, bottomRight }

  private final class Thumbnail: NSObject {
    let source: Data
    let image: NSImage?
    init(source: Data, image: NSImage?) {
      self.source = source
      self.image = image
    }
  }

  private let images = NSCache<NSUUID, Thumbnail>()
  private var pending: [UUID: Task<Void, Never>] = [:]
  private var documentID: String?
  private var preview: SheetDrawing?
  private let handleSize: CGFloat = 8

  init() {
    images.countLimit = 64
    images.totalCostLimit = 24 * 1024 * 1024
  }

  func draw(in grid: SheetGridDocument, dirtyRect: NSRect) {
    refreshDocument(grid.session.id)
    for item in grid.session.sheet.drawings {
      let drawing = preview.flatMap { $0.id == item.id ? $0 : nil } ?? item
      guard drawing.frame.insetBy(dx: -8, dy: -8).intersects(dirtyRect) else { continue }
      switch drawing.content {
      case .image(let data):
        if let image = thumbnail(data, drawing: drawing, grid: grid) {
          image.draw(
            in: drawing.frame, from: .zero, operation: .sourceOver, fraction: 1,
            respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        } else {
          NSColor.controlBackgroundColor.setFill()
          drawing.frame.fill()
        }
      case .shape(let shape):
        drawShape(shape, drawing: drawing)
      case .chart(let chart):
        SheetChartDrawing.draw(
          chart, title: drawing.text, values: grid.session.values, in: drawing.frame,
          accent: grid.accent)
      }
      if grid.session.selectedDrawingID == drawing.id {
        drawHandles(drawing.frame, accent: grid.accent)
      }
    }
  }

  func hit(at point: NSPoint, in grid: SheetGridDocument) -> UUID? {
    if let id = grid.session.selectedDrawingID,
      let item = grid.session.sheet.drawings.first(where: { $0.id == id }),
      corner(at: point, frame: item.frame) != nil
    {
      return id
    }
    for drawing in grid.session.sheet.drawings.reversed() {
      if contains(point, drawing: drawing) { return drawing.id }
    }
    return nil
  }

  func mouseDown(with event: NSEvent, in grid: SheetGridDocument) -> Bool {
    let point = grid.convert(event.locationInWindow, from: nil)
    guard let id = hit(at: point, in: grid),
      let original = grid.session.sheet.drawings.first(where: { $0.id == id })
    else { return false }
    let selected = grid.session.selectedDrawingID == id
    let handle = selected ? corner(at: point, frame: original.frame) : nil
    grid.session.selectedDrawingID = id
    grid.window?.makeFirstResponder(grid)
    grid.needsDisplay = true
    if event.clickCount > 1 {
      grid.session.editDrawing(id)
      return true
    }
    guard let window = grid.window else { return true }
    var candidate = original
    var cancelled = false
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .keyDown]) {
      if next.type == .keyDown {
        if next.keyCode == 53 {
          cancelled = true
          break
        }
        continue
      }
      if next.type == .leftMouseUp { break }
      grid.autoscroll(with: next)
      let target = grid.convert(next.locationInWindow, from: nil)
      if let handle {
        let keepRatio: Bool
        if case .image = original.content { keepRatio = true } else { keepRatio = false }
        let minimum: NSSize
        if case .chart = original.content {
          minimum = NSSize(width: 100, height: 80)
        } else {
          minimum = NSSize(width: 12, height: 12)
        }
        candidate.frame = Self.resizedFrame(
          original.frame, corner: handle, to: target, preserveAspect: keepRatio, minimum: minimum)
      } else {
        let x = min(
          10_000_000 - original.frame.width, max(0, original.frame.minX + target.x - point.x))
        let y = min(
          100_000_000 - original.frame.height, max(0, original.frame.minY + target.y - point.y))
        candidate.frame.origin = NSPoint(x: x, y: y)
      }
      preview = candidate
      grid.needsDisplay = true
      window.displayIfNeeded()
    }
    preview = nil
    if !cancelled && candidate != original && candidate.isValid {
      grid.session.updateDrawing(candidate)
    }
    grid.needsDisplay = true
    return true
  }

  static func resizedFrame(
    _ frame: NSRect, corner: Corner, to point: NSPoint, preserveAspect: Bool, minimum: NSSize
  ) -> NSRect {
    let left = corner == .topLeft || corner == .bottomLeft
    let top = corner == .topLeft || corner == .topRight
    let fixedX = left ? frame.maxX : frame.minX
    let fixedY = top ? frame.maxY : frame.minY
    let maxWidth = min(10_000, left ? fixedX : 10_000_000 - fixedX)
    let maxHeight = min(10_000, top ? fixedY : 100_000_000 - fixedY)
    let minWidth = min(maxWidth, max(1, minimum.width))
    let minHeight = min(maxHeight, max(1, minimum.height))
    var width = min(maxWidth, max(minWidth, left ? fixedX - point.x : point.x - fixedX))
    var height = min(maxHeight, max(minHeight, top ? fixedY - point.y : point.y - fixedY))
    if preserveAspect, frame.width > 0, frame.height > 0 {
      let minimumScale = max(minWidth / frame.width, minHeight / frame.height)
      let maximumScale = min(maxWidth / frame.width, maxHeight / frame.height)
      let requested = max(width / frame.width, height / frame.height)
      let scale = min(maximumScale, max(minimumScale, requested))
      width = frame.width * scale
      height = frame.height * scale
    }
    return NSRect(
      x: left ? fixedX - width : fixedX, y: top ? fixedY - height : fixedY,
      width: width, height: height)
  }

  private func refreshDocument(_ id: String) {
    guard documentID != id else { return }
    for task in pending.values { task.cancel() }
    pending.removeAll()
    images.removeAllObjects()
    documentID = id
    preview = nil
  }

  private func thumbnail(_ data: Data, drawing: SheetDrawing, grid: SheetGridDocument) -> NSImage? {
    let id = drawing.id
    let key = id as NSUUID
    if let cached = images.object(forKey: key), cached.source == data { return cached.image }
    images.removeObject(forKey: key)
    guard pending[id] == nil, pending.count < 4 else { return nil }
    let expectedDocument = documentID
    let maxPixels = min(1024, max(256, max(drawing.frame.width, drawing.frame.height) * 2))
    pending[id] = Task { @MainActor [weak self, weak grid] in
      let decoded = await Task.detached(priority: .utility) { () -> CGImage? in
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        let thumbnailOptions: [CFString: Any] = [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: Int(maxPixels),
          kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary)
      }.value
      guard !Task.isCancelled, let self, let grid, self.documentID == expectedDocument else {
        return
      }
      self.pending[id] = nil
      if let decoded {
        let image = NSImage(cgImage: decoded, size: .zero)
        let bytes = decoded.bytesPerRow * decoded.height
        self.images.setObject(
          Thumbnail(source: data, image: image), forKey: key, cost: bytes)
      } else {
        self.images.setObject(Thumbnail(source: data, image: nil), forKey: key, cost: 1)
      }
      grid.needsDisplay = true
    }
    return nil
  }

  private func corner(at point: NSPoint, frame: NSRect) -> Corner? {
    Corner.allCases.first { handleRect($0, frame: frame).insetBy(dx: -3, dy: -3).contains(point) }
  }

  private func handleRect(_ corner: Corner, frame: NSRect) -> NSRect {
    let x = (corner == .topLeft || corner == .bottomLeft) ? frame.minX : frame.maxX
    let y = (corner == .topLeft || corner == .topRight) ? frame.minY : frame.maxY
    return NSRect(
      x: x - handleSize / 2, y: y - handleSize / 2, width: handleSize, height: handleSize)
  }

  private func drawHandles(_ frame: NSRect, accent: NSColor) {
    accent.setStroke()
    let outline = NSBezierPath(rect: frame)
    outline.lineWidth = 1.5
    outline.stroke()
    for corner in Corner.allCases {
      let rect = handleRect(corner, frame: frame)
      NSColor.textBackgroundColor.setFill()
      rect.fill()
      accent.setStroke()
      NSBezierPath(rect: rect).stroke()
    }
  }

  private func contains(_ point: NSPoint, drawing: SheetDrawing) -> Bool {
    guard drawing.frame.insetBy(dx: -8, dy: -8).contains(point) else { return false }
    switch drawing.content {
    case .image, .chart:
      return drawing.frame.contains(point)
    case .shape(let shape):
      if shape == .textBox { return drawing.frame.contains(point) }
      let path = shapePath(shape, in: drawing.frame)
      if drawing.fill != nil && path.contains(point) { return true }
      if !drawing.text.isEmpty && drawing.frame.insetBy(dx: 6, dy: 6).contains(point) {
        return true
      }
      let stroked = path.cgPath.copy(
        strokingWithWidth: max(10, drawing.lineWidth + 6),
        lineCap: .round, lineJoin: .round, miterLimit: 10)
      return stroked.contains(point)
    }
  }

  private func shapePath(_ shape: SheetDrawing.Shape, in rect: NSRect) -> NSBezierPath {
    switch shape {
    case .rect, .textBox: return NSBezierPath(rect: rect)
    case .roundRect:
      return NSBezierPath(
        roundedRect: rect, xRadius: min(14, rect.width / 4), yRadius: min(14, rect.height / 4))
    case .ellipse: return NSBezierPath(ovalIn: rect)
    case .line, .arrow:
      let path = NSBezierPath()
      path.move(to: NSPoint(x: rect.minX, y: rect.minY))
      path.line(to: NSPoint(x: rect.maxX, y: rect.maxY))
      return path
    case .triangle:
      let path = NSBezierPath()
      path.move(to: NSPoint(x: rect.midX, y: rect.minY))
      path.line(to: NSPoint(x: rect.maxX, y: rect.maxY))
      path.line(to: NSPoint(x: rect.minX, y: rect.maxY))
      path.close()
      return path
    case .diamond:
      let path = NSBezierPath()
      path.move(to: NSPoint(x: rect.midX, y: rect.minY))
      path.line(to: NSPoint(x: rect.maxX, y: rect.midY))
      path.line(to: NSPoint(x: rect.midX, y: rect.maxY))
      path.line(to: NSPoint(x: rect.minX, y: rect.midY))
      path.close()
      return path
    }
  }

  private func drawShape(_ shape: SheetDrawing.Shape, drawing: SheetDrawing) {
    let path = shapePath(shape, in: drawing.frame)
    if let fill = drawing.fill, shape != .line, shape != .arrow {
      color(fill).setFill()
      path.fill()
    }
    if let stroke = drawing.stroke {
      color(stroke).setStroke()
      path.lineWidth = drawing.lineWidth
      path.stroke()
      if shape == .arrow {
        let a = NSPoint(x: drawing.frame.minX, y: drawing.frame.minY)
        let b = NSPoint(x: drawing.frame.maxX, y: drawing.frame.maxY)
        let angle = atan2(b.y - a.y, b.x - a.x)
        let length: CGFloat = max(8, drawing.lineWidth * 4)
        let arrow = NSBezierPath()
        arrow.move(to: b)
        arrow.line(
          to: NSPoint(x: b.x - length * cos(angle - 0.45), y: b.y - length * sin(angle - 0.45)))
        arrow.move(to: b)
        arrow.line(
          to: NSPoint(x: b.x - length * cos(angle + 0.45), y: b.y - length * sin(angle + 0.45)))
        arrow.lineWidth = drawing.lineWidth
        arrow.stroke()
      }
    }
    if !drawing.text.isEmpty {
      let rect = drawing.frame.insetBy(dx: 6, dy: 6)
      guard rect.width > 0, rect.height > 0 else { return }
      NSGraphicsContext.saveGraphicsState()
      NSBezierPath(rect: drawing.frame).addClip()
      let paragraph = NSMutableParagraphStyle()
      paragraph.lineBreakMode = .byWordWrapping
      (drawing.text as NSString).draw(
        with: rect, options: [.usesLineFragmentOrigin],
        attributes: [
          .font: NSFont.systemFont(ofSize: drawing.fontSize),
          .foregroundColor: color(drawing.textColor), .paragraphStyle: paragraph,
        ])
      NSGraphicsContext.restoreGraphicsState()
    }
  }

  private func color(_ value: UInt32) -> NSColor {
    NSColor(
      srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
      blue: CGFloat(value & 255) / 255, alpha: 1)
  }
}
