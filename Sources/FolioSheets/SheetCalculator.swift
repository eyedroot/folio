import Foundation

public enum SheetCalculator {
  public static func calculate(_ inputs: [CellAddress: String]) -> [CellAddress: SheetValue] {
    let evaluator = Evaluator(inputs: inputs)
    var result: [CellAddress: SheetValue] = [:]
    result.reserveCapacity(inputs.count)
    for address in inputs.keys {
      result[address] = evaluator.cell(address, depth: 0)
    }
    return result
  }
}

private indirect enum Expression {
  case value(SheetValue)
  case reference(CellAddress)
  case range(CellAddress, CellAddress, wholeAxis: Bool = false)
  case unary(String, Expression)
  case binary(String, Expression, Expression)
  case function(String, [Expression])
}

private enum Token: Equatable {
  case number(Double)
  case text(String)
  case error(String)
  case identifier(String)
  case symbol(String)
  case end

  var axisLabel: String? {
    switch self {
    case .identifier(let text): return text
    case .number(let n) where n >= 1 && n <= Double(CellAddress.rowCount) && n.rounded() == n:
      return String(Int(n))
    default: return nil
    }
  }
}

private struct FormulaParser {
  private let characters: [Character]
  private var position = 0
  private var tokens: [Token] = []
  private var index = 0
  private var nodeCount = 0
  private static let maxNodes = 1024
  private static let maxDepth = 256

  init?(_ source: String) {
    guard source.utf8.count <= 8192 else { return nil }
    characters = Array(source)
  }

  mutating func parse() -> Expression? {
    guard lex(), let result = comparison(depth: 0), current == .end else { return nil }
    return result
  }

  private var current: Token { tokens[index] }

  private mutating func lex() -> Bool {
    while position < characters.count {
      let character = characters[position]
      if character.isWhitespace {
        position += 1
        continue
      }
      if character == "#" {
        let errors = ["#DIV/0!", "#VALUE!", "#REF!", "#NAME?", "#NUM!", "#N/A", "#NULL!"]
        guard
          let error = errors.first(where: { error in
            let remaining = characters.count - position
            return error.count <= remaining
              && String(characters[position..<(position + error.count)]).uppercased() == error
          })
        else { return false }
        position += error.count
        tokens.append(.error(error))
      } else if character == "\"" {
        position += 1
        var value = ""
        var closed = false
        while position < characters.count {
          let next = characters[position]
          position += 1
          if next == "\"" {
            if position < characters.count && characters[position] == "\"" {
              value.append("\"")
              position += 1
            } else {
              closed = true
              break
            }
          } else {
            value.append(next)
          }
        }
        guard closed else { return false }
        tokens.append(.text(value))
      } else if character.isASCII && (character.isNumber || character == ".") {
        let start = position
        var sawDecimal = false
        while position < characters.count {
          let next = characters[position]
          if next.isASCII && next.isNumber {
            position += 1
          } else if next == "." && !sawDecimal {
            sawDecimal = true
            position += 1
          } else {
            break
          }
        }
        if position < characters.count
          && (characters[position] == "e" || characters[position] == "E")
        {
          let exponent = position
          position += 1
          if position < characters.count
            && (characters[position] == "+" || characters[position] == "-")
          {
            position += 1
          }
          let digits = position
          while position < characters.count && characters[position].isASCII
            && characters[position].isNumber
          {
            position += 1
          }
          if digits == position { position = exponent }
        }
        guard let number = Double(String(characters[start..<position])), number.isFinite else {
          return false
        }
        tokens.append(.number(number))
      } else if character.isASCII && (character.isLetter || character == "_" || character == "$") {
        let start = position
        while position < characters.count {
          let next = characters[position]
          if next.isASCII
            && (next.isLetter || next.isNumber || next == "_" || next == "." || next == "$")
          {
            position += 1
          } else {
            break
          }
        }
        tokens.append(.identifier(String(characters[start..<position])))
      } else if "+-*/^&%=<>(),:".contains(character) {
        position += 1
        var symbol = String(character)
        if position < characters.count
          && ((character == "<" && (characters[position] == "=" || characters[position] == ">"))
            || (character == ">" && characters[position] == "="))
        {
          symbol.append(characters[position])
          position += 1
        }
        tokens.append(.symbol(symbol))
      } else {
        return false
      }
      if tokens.count > Self.maxNodes * 3 { return false }
    }
    tokens.append(.end)
    return true
  }

  private mutating func consume(_ symbol: String) -> Bool {
    guard current == .symbol(symbol) else { return false }
    index += 1
    return true
  }

  private mutating func node(_ expression: Expression, depth: Int) -> Expression? {
    nodeCount += 1
    guard nodeCount <= Self.maxNodes, depth <= Self.maxDepth else { return nil }
    return expression
  }

  private mutating func comparison(depth: Int) -> Expression? {
    guard var left = concatenation(depth: depth + 1) else { return nil }
    while case .symbol(let op) = current, ["=", "<>", "<", ">", "<=", ">="].contains(op) {
      index += 1
      guard let right = concatenation(depth: depth + 1),
        let next = node(.binary(op, left, right), depth: depth)
      else { return nil }
      left = next
    }
    return left
  }

  private mutating func concatenation(depth: Int) -> Expression? {
    guard var left = addition(depth: depth + 1) else { return nil }
    while consume("&") {
      guard let right = addition(depth: depth + 1),
        let next = node(.binary("&", left, right), depth: depth)
      else { return nil }
      left = next
    }
    return left
  }

  private mutating func addition(depth: Int) -> Expression? {
    guard var left = multiplication(depth: depth + 1) else { return nil }
    while case .symbol(let op) = current, op == "+" || op == "-" {
      index += 1
      guard let right = multiplication(depth: depth + 1),
        let next = node(.binary(op, left, right), depth: depth)
      else { return nil }
      left = next
    }
    return left
  }

  private mutating func multiplication(depth: Int) -> Expression? {
    guard var left = power(depth: depth + 1) else { return nil }
    while case .symbol(let op) = current, op == "*" || op == "/" {
      index += 1
      guard let right = power(depth: depth + 1),
        let next = node(.binary(op, left, right), depth: depth)
      else { return nil }
      left = next
    }
    return left
  }

  private mutating func power(depth: Int) -> Expression? {
    guard depth <= Self.maxDepth, var left = unary(depth: depth + 1) else { return nil }
    while consume("^") {
      guard let right = unary(depth: depth + 1),
        let next = node(.binary("^", left, right), depth: depth)
      else { return nil }
      left = next
    }
    return left
  }

  private mutating func unary(depth: Int) -> Expression? {
    guard depth <= Self.maxDepth else { return nil }
    if case .symbol(let op) = current, op == "+" || op == "-" {
      index += 1
      guard let operand = unary(depth: depth + 1) else { return nil }
      return node(.unary(op, operand), depth: depth)
    }
    guard var expression = primary(depth: depth + 1) else { return nil }
    while consume("%") {
      guard let next = node(.unary("%", expression), depth: depth) else { return nil }
      expression = next
    }
    return expression
  }

  private func looksLikeAddress(_ identifier: String) -> Bool {
    let characters = identifier.replacingOccurrences(of: "$", with: "")
    guard !characters.isEmpty, characters.utf8.count <= 32 else { return false }
    var sawLetter = false
    var sawDigit = false
    for character in characters {
      if character.isASCII && character.isLetter && !sawDigit {
        sawLetter = true
      } else if character.isASCII && character.isNumber && sawLetter {
        sawDigit = true
      } else {
        return false
      }
    }
    return sawLetter && sawDigit
  }

  private mutating func primary(depth: Int) -> Expression? {
    guard depth <= Self.maxDepth else { return nil }
    if index + 2 < tokens.count, tokens[index + 1] == .symbol(":"),
      let first = current.axisLabel, let last = tokens[index + 2].axisLabel,
      let whole = SheetAxisRange(first, last)
    {
      index += 3
      return node(.range(whole.first, whole.last, wholeAxis: true), depth: depth)
    }
    switch current {
    case .number(let number):
      index += 1
      return node(.value(.number(number)), depth: depth)
    case .text(let string):
      index += 1
      return node(.value(.text(string)), depth: depth)
    case .error(let error):
      index += 1
      return node(.value(.error(error)), depth: depth)
    case .identifier(let identifier):
      index += 1
      if consume("(") {
        var arguments: [Expression] = []
        if !consume(")") {
          repeat {
            guard arguments.count < 255, let argument = comparison(depth: depth + 1) else {
              return nil
            }
            arguments.append(argument)
          } while consume(",")
          guard consume(")") else { return nil }
        }
        return node(.function(identifier.uppercased(), arguments), depth: depth)
      }
      switch identifier.uppercased() {
      case "TRUE": return node(.value(.boolean(true)), depth: depth)
      case "FALSE": return node(.value(.boolean(false)), depth: depth)
      default: break
      }
      guard let address = CellAddress(identifier), address.isValid else {
        return node(.value(.error(looksLikeAddress(identifier) ? "#REF!" : "#NAME?")), depth: depth)
      }
      if consume(":") {
        guard case .identifier(let end) = current else { return nil }
        index += 1
        guard let other = CellAddress(end), other.isValid else {
          return node(.value(.error(looksLikeAddress(end) ? "#REF!" : "#NAME?")), depth: depth)
        }
        return node(.range(address, other), depth: depth)
      }
      return node(.reference(address), depth: depth)
    case .symbol("("):
      index += 1
      guard let result = comparison(depth: depth + 1), consume(")") else { return nil }
      return result
    default: return nil
    }
  }
}

private final class Evaluator {
  private let inputs: [CellAddress: String]
  private var values: [CellAddress: SheetValue] = [:]
  private var visiting: Set<CellAddress> = []
  private var budget = 0
  private var budgetExhausted = false
  private static let maximumDepth = 256
  private static let maximumRangeSize = 100_000
  private static let maximumOperations = 250_000

  init(inputs: [CellAddress: String]) { self.inputs = inputs }

  func cell(_ address: CellAddress, depth: Int) -> SheetValue {
    guard address.isValid else { return .error("#REF!") }
    if let value = values[address] { return value }
    if visiting.contains(address) { return .error("#CYCLE!") }
    guard depth <= Self.maximumDepth else {
      budgetExhausted = true
      return .error("#NUM!")
    }
    guard let raw = inputs[address], !raw.isEmpty else { return .blank }
    if depth == 0 {
      budget = Self.maximumOperations
      budgetExhausted = false
    }
    visiting.insert(address)
    defer { visiting.remove(address) }
    let result: SheetValue
    if raw.hasPrefix("'") {
      result = .text(String(raw.dropFirst()))
    } else if raw.hasPrefix("=") {
      if var parser = FormulaParser(String(raw.dropFirst())), let expression = parser.parse() {
        let value = evaluate(expression, depth: depth + 1)
        result = value == .blank ? .number(0) : value
      } else {
        result = .error("#VALUE!")
      }
    } else {
      let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      if trimmed.uppercased() == "TRUE" {
        result = .boolean(true)
      } else if trimmed.uppercased() == "FALSE" {
        result = .boolean(false)
      } else if trimmed.hasSuffix("%"), let number = Double(trimmed.dropLast()), number.isFinite {
        result = .number(number / 100)
      } else if let number = Double(trimmed), number.isFinite {
        result = .number(number)
      } else {
        result = .text(raw)
      }
    }
    if !budgetExhausted { values[address] = result }
    return result
  }

  private func evaluate(_ expression: Expression, depth: Int) -> SheetValue {
    guard depth <= Self.maximumDepth, budget > 0 else {
      budgetExhausted = true
      return .error("#NUM!")
    }
    budget -= 1
    switch expression {
    case .value(let value): return value
    case .reference(let address): return cell(address, depth: depth + 1)
    case .range: return .error("#VALUE!")
    case .unary(let op, let child):
      let value = evaluate(child, depth: depth + 1)
      if case .error = value { return value }
      guard let number = number(value) else { return .error("#VALUE!") }
      switch op {
      case "-": return finite(-number)
      case "%": return finite(number / 100)
      default: return finite(number)
      }
    case .binary(let op, let left, let right):
      let first = evaluate(left, depth: depth + 1)
      if case .error = first { return first }
      let second = evaluate(right, depth: depth + 1)
      if case .error = second { return second }
      if op == "&" {
        let left = display(first)
        let right = display(second)
        guard left.utf8.count <= 1_048_576, right.utf8.count <= 1_048_576 - left.utf8.count else {
          return .error("#VALUE!")
        }
        return .text(left + right)
      }
      if ["=", "<>", "<", ">", "<=", ">="].contains(op) {
        return .boolean(compare(first, second, op: op))
      }
      guard let a = number(first), let b = number(second) else { return .error("#VALUE!") }
      switch op {
      case "+": return finite(a + b)
      case "-": return finite(a - b)
      case "*": return finite(a * b)
      case "/": return b == 0 ? .error("#DIV/0!") : finite(a / b)
      case "^": return finite(Foundation.pow(a, b))
      default: return .error("#VALUE!")
      }
    case .function(let name, let arguments):
      return function(name, arguments, depth: depth + 1)
    }
  }

  private struct Positions: RandomAccessCollection {
    let start: CellAddress
    let columns: Int
    let size: Int
    let occupied: [CellAddress]?

    var startIndex: Int { 0 }
    var endIndex: Int { occupied?.count ?? size }
    subscript(index: Int) -> CellAddress {
      occupied?[index]
        ?? CellAddress(row: start.row + index / columns, column: start.column + index % columns)
    }
  }

  private func positions(
    _ first: CellAddress, _ last: CellAddress, wholeAxis: Bool,
    target: CellAddress? = nil
  ) -> Positions? {
    let start = CellAddress(row: min(first.row, last.row), column: min(first.column, last.column))
    let rows = abs(last.row - first.row) + 1
    let columns = abs(last.column - first.column) + 1
    let size = rows * columns
    if !wholeAxis {
      guard size <= Self.maximumRangeSize, size <= budget else {
        budgetExhausted = true
        return nil
      }
      return Positions(start: start, columns: columns, size: size, occupied: nil)
    }
    // An empty column has over a million positions. Visit only populated cells on either side of SUMIF.
    guard inputs.count <= budget else {
      budgetExhausted = true
      return nil
    }
    budget -= inputs.count
    var found = Set<CellAddress>()
    func inside(_ address: CellAddress) -> Bool {
      address.row >= start.row && address.row < start.row + rows
        && address.column >= start.column && address.column < start.column + columns
    }
    for address in inputs.keys {
      if inside(address) { found.insert(address) }
      if let target, target != start {
        let paired = CellAddress(
          row: address.row - target.row + start.row,
          column: address.column - target.column + start.column)
        if inside(paired) { found.insert(paired) }
      }
      guard found.count <= Self.maximumRangeSize, found.count <= budget else {
        budgetExhausted = true
        return nil
      }
    }
    return Positions(start: start, columns: columns, size: size, occupied: found.sorted())
  }

  private func function(_ name: String, _ arguments: [Expression], depth: Int) -> SheetValue {
    if name == "IF" {
      guard (2...3).contains(arguments.count) else { return .error("#VALUE!") }
      let value = evaluate(arguments[0], depth: depth + 1)
      if case .error = value { return value }
      guard let condition = truth(value) else { return .error("#VALUE!") }
      if condition { return evaluate(arguments[1], depth: depth + 1) }
      return arguments.count == 3 ? evaluate(arguments[2], depth: depth + 1) : .boolean(false)
    }
    if name == "IFERROR" {
      guard arguments.count == 2 else { return .error("#VALUE!") }
      let value = evaluate(arguments[0], depth: depth + 1)
      if case .error = value {
        if value == .error("#CYCLE!") || budgetExhausted { return value }
        return evaluate(arguments[1], depth: depth + 1)
      }
      return value
    }
    if ["SUMIF", "COUNTIF", "AVERAGEIF", "COUNTBLANK"].contains(name) {
      return conditional(name, arguments, depth: depth + 1)
    }
    if ["ABS", "INT", "NOT"].contains(name) {
      guard arguments.count == 1 else { return .error("#VALUE!") }
      let value = evaluate(arguments[0], depth: depth + 1)
      if case .error = value { return value }
      if name == "NOT" {
        guard let value = truth(value) else { return .error("#VALUE!") }
        return .boolean(!value)
      }
      guard let value = number(value) else { return .error("#VALUE!") }
      return finite(name == "ABS" ? abs(value) : floor(value))
    }
    if name == "AND" || name == "OR" {
      guard !arguments.isEmpty else { return .error("#VALUE!") }
      var result = name == "AND"
      var seen = false
      for argument in arguments {
        if case .range(let first, let last, let whole) = argument {
          guard let cells = positions(first, last, wholeAxis: whole) else { return .error("#NUM!") }
          for address in cells {
            budget -= 1
            let value = cell(address, depth: depth + 1)
            if case .error = value { return value }
            if case .text = value { continue }
            if value == .blank { continue }
            guard let condition = truth(value) else { return .error("#VALUE!") }
            seen = true
            result = name == "AND" ? result && condition : result || condition
          }
        } else {
          let value = evaluate(argument, depth: depth + 1)
          if case .error = value { return value }
          guard let condition = truth(value) else { return .error("#VALUE!") }
          seen = true
          result = name == "AND" ? result && condition : result || condition
        }
      }
      return seen ? .boolean(result) : .error("#VALUE!")
    }
    if ["ROUND", "ROUNDUP", "ROUNDDOWN"].contains(name) {
      guard arguments.count == 2 else { return .error("#VALUE!") }
      let value = evaluate(arguments[0], depth: depth + 1)
      if case .error = value { return value }
      let digitsValue = evaluate(arguments[1], depth: depth + 1)
      if case .error = digitsValue { return digitsValue }
      guard let valueNumber = number(value), let rawDigits = number(digitsValue),
        rawDigits.isFinite, rawDigits >= -308, rawDigits <= 308
      else { return .error("#NUM!") }
      let digits = rawDigits.rounded(.towardZero)
      let scale = Foundation.pow(10, digits)
      guard scale.isFinite, scale > 0, (valueNumber * scale).isFinite else {
        return .error("#NUM!")
      }
      let scaled = valueNumber * scale
      let rounded: Double
      switch name {
      case "ROUNDUP": rounded = scaled.rounded(scaled < 0 ? .down : .up)
      case "ROUNDDOWN": rounded = scaled.rounded(.towardZero)
      default: rounded = scaled.rounded()
      }
      return finite(rounded / scale)
    }
    guard ["SUM", "AVERAGE", "MIN", "MAX", "COUNT", "COUNTA", "PRODUCT"].contains(name) else {
      return .error("#NAME?")
    }
    guard !arguments.isEmpty else { return .error("#VALUE!") }
    var numbers: [Double] = []
    var nonblankCount = 0
    var failure: SheetValue?
    func collect(_ value: SheetValue, fromRange: Bool) {
      if case .error = value {
        if value == .error("#CYCLE!") {
          failure = value
        } else if !fromRange {
          failure = value
        } else if name == "COUNTA" {
          nonblankCount += 1
        } else if name != "COUNT" {
          failure = value
        }
        return
      }
      if value != .blank { nonblankCount += 1 }
      if case .number(let number) = value {
        numbers.append(number)
      } else if !fromRange && value != .blank {
        if let number = number(value) {
          numbers.append(number)
        } else if name != "COUNT" && name != "COUNTA" {
          failure = .error("#VALUE!")
        }
      }
    }
    for argument in arguments {
      if case .range(let first, let last, let whole) = argument {
        guard let cells = positions(first, last, wholeAxis: whole) else { return .error("#NUM!") }
        for address in cells {
          budget -= 1
          collect(cell(address, depth: depth + 1), fromRange: true)
          if budgetExhausted { return .error("#NUM!") }
          if let failure { return failure }
        }
      } else {
        let fromReference: Bool
        if case .reference = argument { fromReference = true } else { fromReference = false }
        collect(evaluate(argument, depth: depth + 1), fromRange: fromReference)
        if budgetExhausted { return .error("#NUM!") }
        if let failure { return failure }
      }
    }
    switch name {
    case "COUNT": return .number(Double(numbers.count))
    case "COUNTA": return .number(Double(nonblankCount))
    case "SUM": return finite(numbers.reduce(0, +))
    case "PRODUCT": return finite(numbers.isEmpty ? 0 : numbers.reduce(1, *))
    case "AVERAGE":
      return numbers.isEmpty
        ? .error("#DIV/0!") : finite(numbers.reduce(0, +) / Double(numbers.count))
    case "MIN": return .number(numbers.min() ?? 0)
    case "MAX": return .number(numbers.max() ?? 0)
    default: return .error("#NAME?")
    }
  }

  private func conditional(_ name: String, _ arguments: [Expression], depth: Int) -> SheetValue {
    guard name == "COUNTBLANK" ? arguments.count == 1 : (2...3).contains(arguments.count)
    else { return .error("#VALUE!") }
    if name == "COUNTIF" && arguments.count != 2 { return .error("#VALUE!") }
    func endpoints(_ expression: Expression) -> (CellAddress, CellAddress, Bool)? {
      switch expression {
      case .reference(let address): return (address, address, false)
      case .range(let first, let last, let whole): return (first, last, whole)
      default: return nil
      }
    }
    guard let (first, last, whole) = endpoints(arguments[0]) else { return .error("#VALUE!") }
    let startRow = min(first.row, last.row)
    let startColumn = min(first.column, last.column)
    let rows = abs(last.row - first.row) + 1
    let columns = abs(last.column - first.column) + 1
    var targetRow = startRow
    var targetColumn = startColumn
    if arguments.count == 3 {
      guard let (targetFirst, targetLast, _) = endpoints(arguments[2]) else {
        return .error("#VALUE!")
      }
      targetRow = min(targetFirst.row, targetLast.row)
      targetColumn = min(targetFirst.column, targetLast.column)
      guard targetRow <= CellAddress.rowCount - rows,
        targetColumn <= CellAddress.columnCount - columns
      else { return .error("#REF!") }
    }
    var operation = "="
    var criterion: SheetValue = .blank
    var pattern: [CriterionToken]?
    if name != "COUNTBLANK" {
      criterion = evaluate(arguments[1], depth: depth + 1)
      if case .error = criterion { return criterion }
      if criterion == .blank { criterion = .number(0) }
      if case .text(let text) = criterion {
        let prefix = ["<=", ">=", "<>", "<", ">", "="].first { text.hasPrefix($0) } ?? ""
        operation = prefix.isEmpty ? "=" : prefix
        let suffix = String(text.dropFirst(prefix.count))
        if let numeric = Double(suffix), numeric.isFinite {
          criterion = .number(numeric)
        } else if suffix.uppercased() == "TRUE" || suffix.uppercased() == "FALSE" {
          criterion = .boolean(suffix.uppercased() == "TRUE")
        } else {
          criterion = .text(suffix)
          if operation == "=" || operation == "<>" {
            budget -= suffix.utf16.count
            guard budget > 0 else {
              budgetExhausted = true
              return .error("#NUM!")
            }
            pattern = criterionPattern(suffix)
          }
        }
      }
    }
    let targetStart = CellAddress(row: targetRow, column: targetColumn)
    guard let cells = positions(first, last, wholeAxis: whole, target: targetStart) else {
      return .error("#NUM!")
    }
    let countsMissing =
      name == "COUNTBLANK"
      || (name == "COUNTIF"
        && matchesCriterion(.blank, criterion, operation: operation, pattern: pattern))
    var count = countsMissing ? cells.size - cells.count : 0
    var sum = 0.0
    for address in cells {
      guard budget > 0 else {
        budgetExhausted = true
        return .error("#NUM!")
      }
      budget -= 1
      let value = cell(address, depth: depth + 1)
      if budgetExhausted { return .error("#NUM!") }
      if value == .error("#CYCLE!") { return value }
      if name == "COUNTBLANK" {
        if value == .blank || value == .text("") { count += 1 }
        continue
      }
      if case .error = value { continue }
      let matches = matchesCriterion(value, criterion, operation: operation, pattern: pattern)
      if budgetExhausted { return .error("#NUM!") }
      guard matches else { continue }
      if name == "COUNTIF" {
        count += 1
        continue
      }
      let target = cell(
        CellAddress(
          row: targetRow + address.row - startRow,
          column: targetColumn + address.column - startColumn), depth: depth + 1)
      if case .error = target { return target }
      if case .number(let number) = target {
        sum += number
        count += 1
      }
    }
    if name == "COUNTIF" || name == "COUNTBLANK" { return .number(Double(count)) }
    if name == "AVERAGEIF" { return count == 0 ? .error("#DIV/0!") : finite(sum / Double(count)) }
    return finite(sum)
  }

  private enum CriterionToken {
    case character(Character)
    case anyCharacter, anySequence
  }

  private func criterionPattern(_ text: String) -> [CriterionToken] {
    let characters = Array(
      text.folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX")))
    var tokens = [CriterionToken]()
    var index = 0
    while index < characters.count {
      let character = characters[index]
      if character == "~", index + 1 < characters.count, "~?*".contains(characters[index + 1]) {
        index += 1
        tokens.append(.character(characters[index]))
      } else if character == "*" {
        if case .anySequence? = tokens.last {} else { tokens.append(.anySequence) }
      } else if character == "?" {
        tokens.append(.anyCharacter)
      } else {
        tokens.append(.character(character))
      }
      index += 1
    }
    return tokens
  }

  private func matchesCriterion(
    _ value: SheetValue, _ criterion: SheetValue, operation: String, pattern: [CriterionToken]?
  ) -> Bool {
    if case .text("") = criterion, operation == "=" || operation == "<>" {
      let blank = value == .blank || value == .text("")
      return operation == "=" ? blank : !blank
    }
    if case .text = criterion, let pattern, operation == "=" || operation == "<>" {
      guard case .text(let text) = value else { return false }
      budget -= text.utf16.count
      guard budget > 0 else {
        budgetExhausted = true
        return false
      }
      let characters = Array(
        text.folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX")))
      var character = 0
      var token = 0
      var star: Int?
      var afterStar = 0
      while character < characters.count {
        budget -= 1
        guard budget > 0 else {
          budgetExhausted = true
          return false
        }
        if token < pattern.count {
          switch pattern[token] {
          case .anyCharacter:
            character += 1
            token += 1
            continue
          case .character(let expected) where expected == characters[character]:
            character += 1
            token += 1
            continue
          case .anySequence:
            star = token
            token += 1
            afterStar = character
            continue
          default: break
          }
        }
        guard let previousStar = star else { return operation == "<>" }
        afterStar += 1
        character = afterStar
        token = previousStar + 1
      }
      while token < pattern.count {
        guard case .anySequence = pattern[token] else { return operation == "<>" }
        token += 1
      }
      return operation == "="
    }
    switch (value, criterion) {
    case (.number, .number), (.boolean, .boolean), (.text, .text):
      return compare(value, criterion, op: operation)
    case (.text(let text), .number(let expected)) where operation == "=":
      return Double(text) == expected
    default:
      return false
    }
  }

  private func finite(_ value: Double) -> SheetValue {
    value.isFinite ? .number(value) : .error("#NUM!")
  }

  private func number(_ value: SheetValue) -> Double? {
    switch value {
    case .number(let number): return number
    case .blank: return 0
    case .boolean(let value): return value ? 1 : 0
    case .text(let text): return Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
    case .error: return nil
    }
  }

  private func truth(_ value: SheetValue) -> Bool? {
    switch value {
    case .blank: return false
    case .boolean(let condition): return condition
    case .number(let number): return number != 0
    case .text(let string):
      if string.uppercased() == "TRUE" { return true }
      if string.uppercased() == "FALSE" { return false }
      return nil
    case .error: return nil
    }
  }

  private func display(_ value: SheetValue) -> String {
    switch value {
    case .blank: return ""
    case .number(let number):
      return String(format: "%.15g", locale: Locale(identifier: "en_US_POSIX"), number)
    case .text(let text): return text
    case .boolean(let value): return value ? "TRUE" : "FALSE"
    case .error(let message): return message
    }
  }

  private func compare(_ first: SheetValue, _ second: SheetValue, op: String) -> Bool {
    let comparison: ComparisonResult
    switch (first, second) {
    case (.text(let left), .text(let right)):
      comparison = left.compare(right, options: [.caseInsensitive])
    case (.blank, .text(let right)):
      comparison = "".compare(right, options: [.caseInsensitive])
    case (.text(let left), .blank):
      comparison = left.compare("", options: [.caseInsensitive])
    case (.boolean(let left), .boolean(let right)):
      comparison = left == right ? .orderedSame : left ? .orderedDescending : .orderedAscending
    case (.text, .number), (.boolean, .text), (.boolean, .number), (.boolean, .blank):
      comparison = .orderedDescending
    case (.number, .text), (.text, .boolean), (.number, .boolean), (.blank, .boolean):
      comparison = .orderedAscending
    default:
      let a = comparableNumber(first) ?? 0
      let b = comparableNumber(second) ?? 0
      comparison = a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
    }
    switch op {
    case "=": return comparison == .orderedSame
    case "<>": return comparison != .orderedSame
    case "<": return comparison == .orderedAscending
    case ">": return comparison == .orderedDescending
    case "<=": return comparison != .orderedDescending
    case ">=": return comparison != .orderedAscending
    default: return false
    }
  }

  private func comparableNumber(_ value: SheetValue) -> Double? {
    switch value {
    case .number(let number): return number
    case .blank: return 0
    case .boolean(let value): return value ? 1 : 0
    default: return nil
    }
  }
}
