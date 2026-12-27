import Foundation

public struct CellAddress: Hashable, Sendable, Comparable, CustomStringConvertible, Codable {
  public static let rowCount = 1_048_576
  public static let columnCount = 16_384
  public let row: Int
  public let column: Int

  public init(row: Int, column: Int) {
    self.row = row
    self.column = column
  }

  public init?(_ a1: String) {
    guard a1.utf8.count <= 12 else { return nil }
    var bytes = a1.utf8[...]
    if bytes.first == 36 { bytes = bytes.dropFirst() }
    var x = 0
    while let c = bytes.first, (65...90).contains(c) || (97...122).contains(c) {
      x = x * 26 + Int(c & 31)
      guard x <= Self.columnCount else { return nil }
      bytes = bytes.dropFirst()
    }
    if bytes.first == 36 { bytes = bytes.dropFirst() }
    guard x > 0, !bytes.isEmpty, bytes.first != 48 else { return nil }
    var y = 0
    for c in bytes {
      guard (48...57).contains(c) else { return nil }
      y = y * 10 + Int(c - 48)
      guard y <= Self.rowCount else { return nil }
    }
    self.init(row: y - 1, column: x - 1)
  }

  public var isValid: Bool {
    (0..<Self.rowCount).contains(row) && (0..<Self.columnCount).contains(column)
  }

  public static func endpoints(_ label: String) -> (first: CellAddress, last: CellAddress)? {
    let parts = label.trimmingCharacters(in: .whitespaces)
      .split(separator: ":", omittingEmptySubsequences: false)
    guard (1...2).contains(parts.count), let first = CellAddress(String(parts[0])),
      let last = CellAddress(String(parts[parts.count - 1]))
    else { return nil }
    return (first, last)
  }

  public static func columnLabel(_ zeroBased: Int) -> String {
    guard (0..<columnCount).contains(zeroBased) else { return "" }
    var x = zeroBased + 1
    var letters = [UInt8]()
    while x > 0 {
      x -= 1
      letters.append(UInt8(x % 26) + 65)
      x /= 26
    }
    return String(decoding: letters.reversed(), as: UTF8.self)
  }

  public var description: String {
    isValid ? Self.columnLabel(column) + String(row + 1) : "#REF!"
  }

  public static func < (lhs: Self, rhs: Self) -> Bool {
    (lhs.row, lhs.column) < (rhs.row, rhs.column)
  }
}

public enum SheetValue: Equatable, Sendable {
  case blank
  case number(Double)
  case text(String)
  case boolean(Bool)
  case error(String)
}

public struct SheetBorder: Hashable, Codable, Sendable {
  public enum Line: String, CaseIterable, Codable, Sendable {
    case thin, medium, thick, dashed, dotted, double
  }

  public var line: Line
  public var color: UInt32?

  public init(line: Line = .thin, color: UInt32? = nil) {
    self.line = line
    self.color = color
  }
}

public struct SheetBorders: Hashable, Codable, Sendable {
  public var top: SheetBorder?
  public var bottom: SheetBorder?
  public var left: SheetBorder?
  public var right: SheetBorder?

  public init() {}
}

public struct SheetFormat: Hashable, Codable, Sendable {
  public enum Number: Int, CaseIterable, Codable, Sendable {
    case automatic, number, percent, currency, integer, date, time, dateTime, scientific

    var xlsxFormatID: Int {
      switch self {
      case .automatic: 0
      case .number: 4
      case .percent: 10
      case .currency: 164
      case .integer: 3
      case .date: 14
      case .time: 21
      case .dateTime: 22
      case .scientific: 11
      }
    }
  }
  public enum Alignment: Int, CaseIterable, Codable, Sendable {
    case automatic, left, center, right
  }
  public enum Vertical: String, CaseIterable, Codable, Sendable {
    case top, center, bottom
  }
  public var fontName = "Calibri"
  public var fontSize = 11
  public var underline = false
  public var strikethrough = false
  public var textColor: UInt32?
  public var fill: UInt32?
  public var borders = SheetBorders()
  public var vertical: Vertical = .bottom
  public var wrap = false
  public var bold: Bool
  public var italic: Bool
  public var number: Number
  public var alignment: Alignment
  public static let count = 64

  public var isValid: Bool {
    let colors = [
      fill, textColor, borders.left?.color, borders.right?.color,
      borders.top?.color, borders.bottom?.color,
    ]
    return colors.allSatisfy { ($0 ?? 0) <= 0xFFFFFF }
      && (6...72).contains(fontSize) && !fontName.isEmpty && fontName.utf16.count <= 64
      && fontName.rangeOfCharacter(from: .controlCharacters) == nil
  }

  public init(index: Int = 0) {
    let value = (0..<Self.count).contains(index) ? index : 0
    bold = value & 1 != 0
    italic = value & 2 != 0
    number = Number(rawValue: (value >> 2) & 3) ?? .automatic
    alignment = Alignment(rawValue: value >> 4) ?? .automatic
  }

  public var index: Int {
    (bold ? 1 : 0) | (italic ? 2 : 0) | ((number.rawValue & 3) << 2) | (alignment.rawValue << 4)
  }
}

public struct Worksheet: Sendable {
  public let id = UUID()
  public var name: String
  public var cells: [CellAddress: String]
  public var styles: [CellAddress: Int] = [:]
  public var columnWidths: [Int: Double] = [:]
  public var drawings: [SheetDrawing] = []
  var originalDrawings: [SheetDrawing] = []
  var drawingPartPath: String?
  public internal(set) var hasForeignDrawing = false
  public var rowHeights: [Int: Double] = [:]
  var originalRowHeights: [Int: Double] = [:]
  var partPath = ""
  var originalCells: [CellAddress: String] = [:]
  var richSharedCells: Set<CellAddress> = []
  var originalStyles: [CellAddress: Int] = [:]
  var originalColumnWidths: [Int: Double] = [:]

  public init(name: String, cells: [CellAddress: String] = [:]) {
    self.name = name
    self.cells = cells
  }
}

public struct Workbook: Sendable {
  public var sheets: [Worksheet]
  public var usesFolioStyles = true
  // The first 64 indexes stay compatible with workbooks saved before custom formatting.
  var formats = (0..<SheetFormat.count).map(SheetFormat.init(index:))
  var originalFormatCount = SheetFormat.count
  var customIndexes: [SheetFormat: Int] = [:]

  public func format(for index: Int) -> SheetFormat {
    formats.indices.contains(index) ? formats[index] : SheetFormat()
  }

  public mutating func styleIndex(for format: SheetFormat) -> Int {
    if formats[format.index] == format { return format.index }
    if let known = customIndexes[format] { return known }
    let next = formats.count
    formats.append(format)
    customIndexes[format] = next
    return next
  }

  var parts: [String: Data] = [:]
  var originalSheetNames: [String] = []
  var originalSheetPaths: [String] = []
  var removedOriginalSheets: [String: Worksheet] = [:]
  var originalUsesFolioStyles = true
  var sheetStructureEditable: Bool?

  public init(sheets: [Worksheet] = [Worksheet(name: "Sheet1")]) {
    self.sheets = sheets
  }
}
