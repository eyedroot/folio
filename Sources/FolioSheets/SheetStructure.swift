import Foundation

public enum SheetAxis: Equatable, Sendable {
  case rows, columns
}

public enum SheetStructureError: Error, Equatable, Sendable {
  case invalidRange, overflow, chartSource
}

extension Worksheet {
  public mutating func change(_ axis: SheetAxis, at index: Int, count: Int, inserting: Bool) throws
  {
    let limit = axis == .rows ? CellAddress.rowCount : CellAddress.columnCount
    guard index >= 0, index < limit, count > 0, count <= limit - index else {
      throw SheetStructureError.invalidRange
    }
    let change = AxisChange(axis: axis, index: index, count: count, inserting: inserting)
    var nextCells: [CellAddress: String] = [:]
    var nextStyles: [CellAddress: Int] = [:]
    var nextWidths: [Int: Double] = [:]
    var nextHeights: [Int: Double] = [:]
    for (address, input) in cells {
      guard address.isValid else { throw SheetStructureError.invalidRange }
      if let destination = try change.address(address) {
        nextCells[destination] = try change.formula(input)
      }
    }
    for (address, style) in styles {
      guard address.isValid else { throw SheetStructureError.invalidRange }
      if let destination = try change.address(address) { nextStyles[destination] = style }
    }
    for (column, width) in columnWidths {
      guard (0..<CellAddress.columnCount).contains(column) else {
        throw SheetStructureError.invalidRange
      }
      if axis == .columns {
        if let destination = try change.coordinate(column) { nextWidths[destination] = width }
      } else {
        nextWidths[column] = width
      }
    }
    for (row, height) in rowHeights {
      guard (0..<CellAddress.rowCount).contains(row) else {
        throw SheetStructureError.invalidRange
      }
      if axis == .rows {
        if let destination = try change.coordinate(row) { nextHeights[destination] = height }
      } else {
        nextHeights[row] = height
      }
    }
    var nextDrawings = drawings
    for index in drawings.indices {
      guard case .chart(var chart) = drawings[index].content else { continue }
      guard let (first, last) = try change.range(chart.first, chart.last) else {
        throw SheetStructureError.chartSource
      }
      if !inserting, try change.address(chart.first) == nil {
        if axis == .rows { chart.hasHeader = false } else { chart.hasCategories = false }
      }
      chart.first = first
      chart.last = last
      guard chart.isValid else { throw SheetStructureError.chartSource }
      nextDrawings[index].content = .chart(chart)
    }
    drawings = nextDrawings
    cells = nextCells
    styles = nextStyles
    columnWidths = nextWidths
    rowHeights = nextHeights
  }
}

private struct AxisChange {
  let axis: SheetAxis
  let index: Int
  let count: Int
  let inserting: Bool

  var limit: Int { axis == .rows ? CellAddress.rowCount : CellAddress.columnCount }

  func coordinate(_ value: Int) throws -> Int? {
    if inserting {
      guard value >= index else { return value }
      guard value < limit - count else { throw SheetStructureError.overflow }
      return value + count
    }
    if value < index { return value }
    return value < index + count ? nil : value - count
  }

  func component(_ address: CellAddress) -> Int {
    axis == .rows ? address.row : address.column
  }

  func replaceComponent(_ address: CellAddress, with value: Int) -> CellAddress {
    axis == .rows
      ? CellAddress(row: value, column: address.column)
      : CellAddress(row: address.row, column: value)
  }

  func address(_ address: CellAddress) throws -> CellAddress? {
    try coordinate(component(address)).map { replaceComponent(address, with: $0) }
  }

  func range(_ first: CellAddress, _ last: CellAddress) throws -> (CellAddress, CellAddress)? {
    let a = component(first)
    let b = component(last)
    let low = min(a, b)
    let high = max(a, b)
    let newLow: Int
    let newHigh: Int
    if inserting {
      newLow = try coordinate(low)!
      newHigh = try coordinate(high)!
    } else {
      let end = index + count
      guard low < index || high >= end else { return nil }
      newLow = low < index ? low : low >= end ? low - count : index
      newHigh = high < index ? high : high >= end ? high - count : index - 1
    }
    return (
      replaceComponent(first, with: a <= b ? newLow : newHigh),
      replaceComponent(last, with: a <= b ? newHigh : newLow)
    )
  }

  func formula(_ input: String) throws -> String {
    guard input.hasPrefix("=") else { return input }
    let source = input as NSString
    let output = NSMutableString(string: input)
    guard let tokens = FormulaReferences.structuralTokens(in: input) else {
      throw SheetStructureError.invalidRange
    }
    for token in tokens.reversed() {
      if let wholeAxis = token.wholeAxis, wholeAxis != axis { continue }
      let raw = source.substring(with: token.range)
      let replacement: String
      if let last = token.last {
        guard let changed = try range(token.first, last) else {
          output.replaceCharacters(in: token.range, with: "#REF!")
          continue
        }
        let pieces = raw.components(separatedBy: ":")
        guard pieces.count == 2 else { throw SheetStructureError.invalidRange }
        replacement =
          render(pieces[0], from: token.first, to: changed.0) + ":"
          + render(pieces[1], from: last, to: changed.1)
      } else if let changed = try address(token.first) {
        replacement = render(raw, from: token.first, to: changed)
      } else {
        replacement = "#REF!"
      }
      if raw != replacement { output.replaceCharacters(in: token.range, with: replacement) }
    }
    return output as String
  }

  private func render(_ raw: String, from old: CellAddress, to next: CellAddress) -> String {
    guard old != next else { return raw }
    var characters = Array(raw)
    guard let firstLetter = characters.firstIndex(where: { $0.isASCII && $0.isLetter }) else {
      guard axis == .rows, let first = characters.firstIndex(where: \.isNumber),
        let last = characters.lastIndex(where: \.isNumber)
      else { return raw }
      characters.replaceSubrange(first...last, with: String(next.row + 1))
      return String(characters)
    }
    var endLetter = firstLetter
    while endLetter < characters.count && characters[endLetter].isASCII
      && characters[endLetter].isLetter
    { endLetter += 1 }
    if axis == .columns {
      let original = String(characters[firstLetter..<endLetter])
      var label = CellAddress.columnLabel(next.column)
      if original == original.lowercased() { label = label.lowercased() }
      characters.replaceSubrange(firstLetter..<endLetter, with: label)
    } else {
      var startRow = endLetter
      if startRow < characters.count && characters[startRow] == "$" { startRow += 1 }
      var endRow = startRow
      while endRow < characters.count && characters[endRow].isASCII
        && characters[endRow].isNumber
      { endRow += 1 }
      characters.replaceSubrange(startRow..<endRow, with: String(next.row + 1))
    }
    return String(characters)
  }
}
