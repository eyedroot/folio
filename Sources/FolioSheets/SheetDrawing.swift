import CoreGraphics
import Foundation

public struct SheetChart: Equatable, Codable, Sendable {
  public enum Kind: String, CaseIterable, Codable, Sendable { case column, bar, line, pie }
  public var kind: Kind
  public var first: CellAddress
  public var last: CellAddress
  public var hasHeader: Bool
  public var hasCategories: Bool

  public init(
    kind: Kind, first: CellAddress, last: CellAddress, hasHeader: Bool, hasCategories: Bool
  ) {
    self.kind = kind
    self.first = first
    self.last = last
    self.hasHeader = hasHeader
    self.hasCategories = hasCategories
  }

  public var isValid: Bool {
    first.isValid && last.isValid && first.row + (hasHeader ? 1 : 0) <= last.row
      && first.column + (hasCategories ? 1 : 0) <= last.column
      && last.row - first.row < 10_000 && last.column - first.column < (hasCategories ? 9 : 8)
      && (last.row - first.row + 1) * (last.column - first.column + 1) <= 100_000
  }
}

public struct SheetDrawing: Identifiable, Equatable, Codable, Sendable {
  public enum Shape: String, CaseIterable, Codable, Sendable {
    case rect, roundRect, ellipse, triangle, diamond, line, arrow, textBox
  }
  public enum Content: Equatable, Codable, Sendable {
    case image(Data)
    case shape(Shape)
    case chart(SheetChart)
  }
  public private(set) var id: UUID
  public var content: Content
  public var frame: CGRect
  public var text: String
  public var fill: UInt32?
  public var stroke: UInt32?
  public var textColor: UInt32
  public var lineWidth: Double
  public var fontSize: Double

  public init(
    id: UUID = UUID(), content: Content, frame: CGRect, text: String = "",
    fill: UInt32? = nil, stroke: UInt32? = nil, textColor: UInt32 = 0x222222,
    lineWidth: Double = 1.5, fontSize: Double = 14
  ) {
    self.id = id
    self.content = content
    self.frame = frame
    self.text = text
    self.fill = fill
    self.stroke = stroke
    self.textColor = textColor
    self.lineWidth = lineWidth
    self.fontSize = fontSize
  }

  public func duplicate(offset: CGFloat = 16) -> SheetDrawing {
    var copy = self
    copy.id = UUID()
    copy.frame = frame.offsetBy(dx: offset, dy: offset)
    return copy
  }

  public var isValid: Bool {
    guard frame.origin.x >= 0, frame.origin.y >= 0, frame.maxX <= 10_000_000,
      frame.maxY <= 100_000_000, (1...10_000).contains(frame.size.width),
      (1...10_000).contains(frame.size.height), (0...12).contains(lineWidth),
      (6...96).contains(fontSize), (fill ?? 0) <= 0xFFFFFF, (stroke ?? 0) <= 0xFFFFFF,
      textColor <= 0xFFFFFF, text.utf16.count <= 32_767,
      !text.unicodeScalars.contains(where: { $0.value < 32 && ![9, 10, 13].contains($0.value) })
    else { return false }
    switch content {
    case .image(let png):
      return png.count <= 12 * 1024 * 1024 && png.starts(with: [137, 80, 78, 71, 13, 10, 26, 10])
    case .chart(let chart): return chart.isValid
    case .shape: return true
    }
  }
}
