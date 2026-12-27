import Foundation

public struct FormulaReference: Equatable, Sendable {
  public let range: NSRange
  public let first: CellAddress
  public let last: CellAddress?
  let wholeAxis: SheetAxis?
}

struct SheetAxisRange {
  let first: CellAddress
  let last: CellAddress
  let axis: SheetAxis

  init?(_ start: String, _ end: String) {
    func label(_ text: String) -> String {
      text.hasPrefix("$") ? String(text.dropFirst()) : text
    }
    let a = label(start)
    let b = label(end)
    guard !a.isEmpty, !b.isEmpty, a.utf8.count <= 7, b.utf8.count <= 7 else { return nil }
    if a.allSatisfy({ $0.isASCII && $0.isLetter }), b.allSatisfy({ $0.isASCII && $0.isLetter }),
      let left = CellAddress(a + "1"), let right = CellAddress(b + String(CellAddress.rowCount))
    {
      axis = .columns
      first = left
      last = right
    } else if a.allSatisfy({ $0.isASCII && $0.isNumber }),
      b.allSatisfy({ $0.isASCII && $0.isNumber }),
      let top = CellAddress("A" + a),
      let bottom = CellAddress(CellAddress.columnLabel(CellAddress.columnCount - 1) + b)
    {
      axis = .rows
      first = top
      last = bottom
    } else {
      return nil
    }
  }
}

public enum FormulaReferences {
  public static func isIncomplete(_ formula: String) -> Bool {
    guard formula.hasPrefix("=") else { return false }
    var quotes: Character?
    var depth = 0
    var last: Character = "="
    for character in formula.dropFirst() where !character.isWhitespace {
      last = character
      if let quote = quotes {
        if character == quote { quotes = nil }
      } else if character == "\"" || character == "'" {
        quotes = character
      } else if character == "(" {
        depth += 1
      } else if character == ")" {
        depth -= 1
        if depth < 0 { return true }
      }
    }
    return quotes != nil || depth != 0 || "=+-*/^&<>,:".contains(last)
  }

  private struct Part {
    let range: NSRange
    let address: CellAddress
    let columnLocked: Bool
    let rowLocked: Bool
    var wholeAxis: SheetAxis?
  }

  public static func tokens(in formula: String) -> [FormulaReference] {
    structuralTokens(in: formula) ?? []
  }

  static func structuralTokens(in formula: String) -> [FormulaReference]? {
    guard let parts = parts(in: formula) else { return nil }
    let text = formula as NSString
    var result: [FormulaReference] = []
    var index = 0
    while index < parts.count {
      let first = parts[index]
      if index + 1 < parts.count {
        let last = parts[index + 1]
        let gap = NSRange(
          location: NSMaxRange(first.range), length: last.range.location - NSMaxRange(first.range))
        if text.substring(with: gap).trimmingCharacters(in: .whitespacesAndNewlines) == ":" {
          result.append(
            FormulaReference(
              range: NSRange(
                location: first.range.location,
                length: NSMaxRange(last.range) - first.range.location),
              first: first.address, last: last.address, wholeAxis: first.wholeAxis))
          index += 2
          continue
        }
      }
      result.append(
        FormulaReference(range: first.range, first: first.address, last: nil, wholeAxis: nil))
      index += 1
    }
    return result
  }

  public static func translated(_ formula: String, rows: Int, columns: Int) -> String? {
    guard formula.hasPrefix("="), rows != 0 || columns != 0 else { return formula }
    guard let parts = parts(in: formula) else { return nil }
    let source = formula as NSString
    let output = NSMutableString(string: formula)
    for part in parts.reversed() {
      let (row, rowOverflow) = part.address.row.addingReportingOverflow(
        part.rowLocked || part.wholeAxis == .columns ? 0 : rows)
      let (column, columnOverflow) = part.address.column.addingReportingOverflow(
        part.columnLocked || part.wholeAxis == .rows ? 0 : columns)
      let moved = CellAddress(row: row, column: column)
      let replacement: String
      if !rowOverflow && !columnOverflow && moved.isValid {
        let columnText = (part.columnLocked ? "$" : "") + CellAddress.columnLabel(column)
        let rowText = (part.rowLocked ? "$" : "") + String(row + 1)
        switch part.wholeAxis {
        case .columns: replacement = columnText
        case .rows: replacement = rowText
        case nil: replacement = columnText + rowText
        }
      } else {
        replacement = "#REF!"
      }
      if source.substring(with: part.range) != replacement {
        output.replaceCharacters(in: part.range, with: replacement)
      }
    }
    return output as String
  }

  public static func toggleAbsolute(in formula: String, at offset: Int) -> (
    text: String, range: NSRange
  )? {
    let matches = parts(in: formula) ?? []
    guard
      let part = matches.first(where: {
        offset >= $0.range.location && offset <= NSMaxRange($0.range)
      })
    else {
      return nil
    }
    if let axis = part.wholeAxis {
      let label =
        axis == .columns
        ? CellAddress.columnLabel(part.address.column) : String(part.address.row + 1)
      let locked = axis == .columns ? part.columnLocked : part.rowLocked
      return ((locked ? "" : "$") + label, part.range)
    }
    let locks: (Bool, Bool)
    switch (part.columnLocked, part.rowLocked) {
    case (false, false): locks = (true, true)
    case (true, true): locks = (false, true)
    case (false, true): locks = (true, false)
    case (true, false): locks = (false, false)
    }
    let replacement =
      (locks.0 ? "$" : "") + CellAddress.columnLabel(part.address.column)
      + (locks.1 ? "$" : "") + String(part.address.row + 1)
    return (replacement, part.range)
  }

  private static func parts(in formula: String) -> [Part]? {
    let source = formula as NSString
    let count = source.length
    guard count > 0, source.character(at: 0) == 61 else { return [] }
    func letter(_ c: unichar) -> Bool { (65...90).contains(c) || (97...122).contains(c) }
    func digit(_ c: unichar) -> Bool { (48...57).contains(c) }
    func identifier(_ c: unichar) -> Bool {
      letter(c) || digit(c) || c == 95 || c == 46 || c == 36 || c >= 128
    }
    func whitespace(_ c: unichar) -> Bool { c == 32 || c == 9 || c == 10 || c == 13 }
    var result: [Part] = []
    var position = 1
    while position < count {
      let c = source.character(at: position)
      if c == 34 {
        position += 1
        while position < count {
          if source.character(at: position) == 34 {
            position += 1
            if position < count && source.character(at: position) == 34 {
              position += 1
            } else {
              break
            }
          } else {
            position += 1
          }
        }
        continue
      }
      if c == 35 {
        let errors = ["#DIV/0!", "#VALUE!", "#REF!", "#NAME?", "#NUM!", "#N/A", "#NULL!"]
        if let error = errors.first(where: { error in
          let length = (error as NSString).length
          return length <= count - position
            && source.substring(with: NSRange(location: position, length: length)).uppercased()
              == error
        }) {
          position += (error as NSString).length
          if position < count && identifier(source.character(at: position)) { return nil }
          continue
        }
      }
      // Sheet-qualified and structured references need their own grammar before they can be moved.
      if c == 33 || c == 39 || c == 91 || c == 93 { return nil }
      if c == 58 {
        var leftEnd = position
        while leftEnd > 1 && whitespace(source.character(at: leftEnd - 1)) { leftEnd -= 1 }
        var leftStart = leftEnd
        while leftStart > 1 && identifier(source.character(at: leftStart - 1)) { leftStart -= 1 }
        var rightStart = position + 1
        while rightStart < count && whitespace(source.character(at: rightStart)) { rightStart += 1 }
        var rightEnd = rightStart
        while rightEnd < count && identifier(source.character(at: rightEnd)) { rightEnd += 1 }
        let left = NSRange(location: leftStart, length: leftEnd - leftStart)
        let right = NSRange(location: rightStart, length: rightEnd - rightStart)
        let a = source.substring(with: left)
        let b = source.substring(with: right)
        if let range = SheetAxisRange(a, b) {
          guard result.last.map({ NSMaxRange($0.range) <= leftStart }) ?? true else { return nil }
          func endpoint(_ label: String, at rangeInText: NSRange, address: CellAddress) -> Part {
            let locked = label.hasPrefix("$")
            return Part(
              range: rangeInText, address: address,
              columnLocked: range.axis == .columns && locked,
              rowLocked: range.axis == .rows && locked, wholeAxis: range.axis)
          }
          result.append(endpoint(a, at: left, address: range.first))
          result.append(endpoint(b, at: right, address: range.last))
          position = rightEnd
        } else {
          guard CellAddress(a) != nil, CellAddress(b) != nil else { return nil }
          position += 1
        }
        continue
      }
      if digit(c) || (c == 46 && position + 1 < count && digit(source.character(at: position + 1)))
      {
        position += 1
        while position < count
          && (digit(source.character(at: position)) || source.character(at: position) == 46)
        { position += 1 }
        if position < count
          && (source.character(at: position) == 69 || source.character(at: position) == 101)
        {
          let exponent = position
          position += 1
          if position < count
            && (source.character(at: position) == 43 || source.character(at: position) == 45)
          {
            position += 1
          }
          let digits = position
          while position < count && digit(source.character(at: position)) { position += 1 }
          if position == digits { position = exponent }
        }
        continue
      }
      if letter(c) || c == 36 || c == 95 || c >= 128 {
        let start = position
        position += 1
        while position < count && identifier(source.character(at: position)) { position += 1 }
        var next = position
        while next < count && whitespace(source.character(at: next)) { next += 1 }
        let range = NSRange(location: start, length: position - start)
        let candidate = source.substring(with: range)
        if next < count && source.character(at: next) == 40 {
          if candidate.uppercased() == "INDIRECT" { return nil }
          continue
        }
        guard let address = CellAddress(candidate) else { continue }
        let columnLocked = candidate.hasPrefix("$")
        let rest = columnLocked ? String(candidate.dropFirst()) : candidate
        let letters = rest.prefix { $0.isASCII && $0.isLetter }
        let rowLocked = rest.dropFirst(letters.count).hasPrefix("$")
        result.append(
          Part(range: range, address: address, columnLocked: columnLocked, rowLocked: rowLocked))
        continue
      }
      position += 1
    }
    return result
  }
}
