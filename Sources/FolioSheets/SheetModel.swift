import Foundation

public struct CellAddress: Hashable, Sendable, Comparable, CustomStringConvertible {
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

public struct SheetFormat: Equatable, Sendable {
  public enum Number: Int, CaseIterable, Sendable { case automatic, number, percent, currency }
  public enum Alignment: Int, CaseIterable, Sendable { case automatic, left, center, right }
  public var bold: Bool
  public var italic: Bool
  public var number: Number
  public var alignment: Alignment
  public static let count = 64

  public init(index: Int = 0) {
    let value = (0..<Self.count).contains(index) ? index : 0
    bold = value & 1 != 0
    italic = value & 2 != 0
    number = Number(rawValue: (value >> 2) & 3) ?? .automatic
    alignment = Alignment(rawValue: value >> 4) ?? .automatic
  }

  public var index: Int {
    (bold ? 1 : 0) | (italic ? 2 : 0) | (number.rawValue << 2) | (alignment.rawValue << 4)
  }
}

public struct Worksheet: Sendable {
  public var name: String
  public var cells: [CellAddress: String]
  public var styles: [CellAddress: Int] = [:]
  public var columnWidths: [Int: Double] = [:]
  var partPath = ""
  var originalCells: [CellAddress: String] = [:]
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
  var parts: [String: Data] = [:]
  var originalSheetNames: [String] = []
  var originalSheetPaths: [String] = []
  var originalUsesFolioStyles = true

  public init(sheets: [Worksheet] = [Worksheet(name: "Sheet1")]) {
    self.sheets = sheets
  }
}
