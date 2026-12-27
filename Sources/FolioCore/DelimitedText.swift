public struct DelimitedText: Sendable {
  public enum ParseError: Error {
    case invalidFormat
    case tooLarge
  }

  public let rows: [[String]]
  public let columnCount: Int

  public init(_ text: String, separator: Character) throws {
    guard separator != "\"", separator != "\n", separator != "\r", separator != "\r\n" else {
      throw ParseError.invalidFormat
    }
    var rows: [[String]] = []
    var row: [String] = []
    var field = ""
    var quoted = false
    var closedQuote = false
    var cellCount = 0
    var columnCount = 0
    var index = text.startIndex

    func appendField() throws {
      guard row.count < 256, cellCount < 200_000 else { throw ParseError.tooLarge }
      row.append(field)
      field = ""
      cellCount += 1
      closedQuote = false
    }

    func appendRow() {
      columnCount = max(columnCount, row.count)
      rows.append(row)
      row = []
    }

    while index < text.endIndex {
      let character = text[index]
      let next = text.index(after: index)
      if quoted {
        if character == "\"" {
          if next < text.endIndex && text[next] == "\"" {
            field.append("\"")
            index = text.index(after: next)
            continue
          }
          quoted = false
          closedQuote = true
        } else {
          field.append(character)
        }
      } else if character == separator {
        try appendField()
      } else if character == "\n" || character == "\r" || character == "\r\n" {
        try appendField()
        appendRow()
      } else if character == "\"" && field.isEmpty && !closedQuote {
        quoted = true
      } else {
        guard !closedQuote && character != "\"" else { throw ParseError.invalidFormat }
        field.append(character)
      }
      index = next
    }
    guard !quoted else { throw ParseError.invalidFormat }
    if !row.isEmpty || !field.isEmpty || closedQuote || text.isEmpty {
      try appendField()
      appendRow()
    }
    self.rows = rows
    self.columnCount = columnCount
  }
}
