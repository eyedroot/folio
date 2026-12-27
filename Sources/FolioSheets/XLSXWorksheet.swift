import Foundation

extension Worksheet {
  // Swift compares canonically equivalent strings as equal, but the file must keep the entered bytes.
  func inputChanged(at address: CellAddress) -> Bool {
    switch (cells[address], originalCells[address]) {
    case (.none, .none): false
    case (.some(let input), .some(let original)): !input.utf8.elementsEqual(original.utf8)
    default: true
    }
  }

  var inputsChanged: Bool {
    cells.count != originalCells.count || cells.keys.contains(where: inputChanged)
  }
}

extension XLSXCodec {
  static func isFolioStyles(_ bytes: Data) throws -> Bool {
    let document = try document(bytes)
    guard let root = document.rootElement(), let styles = first(root, "cellStyles") else {
      return false
    }
    return children(styles, "cellStyle").contains { attribute($0, "name") == "Folio" }
  }

  static func readSharedStrings(_ bytes: Data) throws -> (values: [String], rich: Set<Int>) {
    let document = try document(bytes)
    guard let root = document.rootElement(), root.localName == "sst" else {
      throw XLSXError.invalidFile
    }
    let elements = children(root, "si")
    guard elements.count <= maxCells else { throw XLSXError.tooLarge }
    return (
      elements.map { stringContents($0) },
      Set(
        elements.enumerated().compactMap {
          children($0.element, "r").isEmpty ? nil : $0.offset
        })
    )
  }

  static func stringContents(_ element: XMLElement) -> String {
    var result = ""
    func collect(_ element: XMLElement, depth: Int) {
      guard depth < 64 else { return }
      if element.localName == "t" {
        result += element.stringValue ?? ""
        return
      }
      if element.localName == "rPh" { return }
      for node in element.children ?? [] {
        if let child = node as? XMLElement { collect(child, depth: depth + 1) }
      }
    }
    collect(element, depth: 0)
    return result
  }

  static func rawText(_ text: String) -> String {
    if text.hasPrefix("=") || text.hasPrefix("'") || Double(text) != nil
      || numericPercent(text) != nil || text.uppercased() == "TRUE" || text.uppercased() == "FALSE"
    {
      return "'" + text
    }
    return text
  }

  static func numericPercent(_ text: String) -> Double? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.hasSuffix("%"), let number = Double(trimmed.dropLast()), number.isFinite else {
      return nil
    }
    return number / 100
  }

  static func readSheet(
    _ data: Data, shared: [String], rich: Set<Int> = [], allowEmptyFormula: Bool = false
  ) throws -> Worksheet {
    let xml = try document(data)
    guard let root = xml.rootElement(), root.localName == "worksheet",
      let dataElement = first(root, "sheetData")
    else { throw XLSXError.invalidFile }
    var sheet = Worksheet(name: "Sheet1")
    sheet.hasForeignDrawing = first(root, "drawing") != nil
    var count = 0
    for row in children(dataElement, "row") {
      if let rawHeight = attribute(row, "ht") {
        guard let number = attribute(row, "r").flatMap(Int.init),
          (1...CellAddress.rowCount).contains(number), let height = Double(rawHeight),
          height.isFinite, (0...409.5).contains(height), sheet.rowHeights[number - 1] == nil
        else { throw XLSXError.invalidFile }
        sheet.rowHeights[number - 1] = height / pointsPerPixel
      }
      for cell in children(row, "c") {
        count += 1
        guard count <= maxCells else { throw XLSXError.tooLarge }
        guard let coordinate = attribute(cell, "r"), let address = CellAddress(coordinate),
          sheet.cells[address] == nil, sheet.styles[address] == nil
        else { throw XLSXError.invalidFile }
        if let styleString = attribute(cell, "s") {
          guard let style = Int(styleString), style >= 0, style <= 65_535 else {
            throw XLSXError.invalidFile
          }
          if style != 0 { sheet.styles[address] = style }
        }
        if let formula = first(cell, "f") {
          let formulaType = attribute(formula, "t") ?? "normal"
          let source = formula.stringValue ?? ""
          // Older Folio versions could commit "=" as an empty formula on a reference click.
          guard formulaType == "normal", !source.isEmpty || allowEmptyFormula else {
            throw XLSXError.unsupportedFile
          }
          sheet.cells[address] = "=" + source
          continue
        }
        let type = attribute(cell, "t") ?? "n"
        let value = first(cell, "v")?.stringValue ?? ""
        switch type {
        case "n":
          if !value.isEmpty {
            guard let number = Double(value), number.isFinite else { throw XLSXError.invalidFile }
            sheet.cells[address] = value
          }
        case "s":
          guard let index = Int(value), shared.indices.contains(index) else {
            throw XLSXError.invalidFile
          }
          sheet.cells[address] = rawText(shared[index])
          if rich.contains(index) { sheet.richSharedCells.insert(address) }
        case "inlineStr":
          guard let inline = first(cell, "is") else { throw XLSXError.invalidFile }
          sheet.cells[address] = rawText(stringContents(inline))
        case "str", "d": sheet.cells[address] = rawText(value)
        case "b":
          guard value == "0" || value == "1" else { throw XLSXError.invalidFile }
          sheet.cells[address] = value == "1" ? "TRUE" : "FALSE"
        case "e": sheet.cells[address] = rawText(value)
        default: throw XLSXError.unsupportedFile
        }
      }
    }
    if let cols = first(root, "cols") {
      for column in children(cols, "col") {
        guard let firstValue = attribute(column, "min").flatMap(Int.init),
          let lastValue = attribute(column, "max").flatMap(Int.init),
          firstValue >= 1, lastValue >= firstValue, lastValue <= CellAddress.columnCount
        else { throw XLSXError.invalidFile }
        if let value = attribute(column, "width").flatMap(Double.init) {
          guard value.isFinite, value >= 0, value <= 255 else { throw XLSXError.invalidFile }
          for number in firstValue...lastValue { sheet.columnWidths[number - 1] = value }
        }
      }
    }
    sheet.originalCells = sheet.cells
    sheet.originalStyles = sheet.styles
    sheet.originalColumnWidths = sheet.columnWidths
    sheet.originalRowHeights = sheet.rowHeights
    return sheet
  }

  static func updateSheet(_ bytes: Data, sheet: Worksheet, usesFolioStyles: Bool) throws -> Data {
    guard sheet.cells.count <= maxCells, sheet.styles.count <= maxCells,
      sheet.cells.keys.allSatisfy(\.isValid), sheet.styles.keys.allSatisfy(\.isValid),
      sheet.styles.values.allSatisfy({ (0...65_535).contains($0) }),
      sheet.columnWidths.allSatisfy({
        (0..<CellAddress.columnCount).contains($0.key) && $0.value.isFinite
          && (0...255).contains($0.value)
      }),
      sheet.rowHeights.allSatisfy({
        (0..<CellAddress.rowCount).contains($0.key) && $0.value.isFinite
          && (0...409.5).contains($0.value * pointsPerPixel)
      })
    else { throw XLSXError.unsupportedEdit }
    let changedHeights = Set(sheet.rowHeights.keys).union(sheet.originalRowHeights.keys).filter {
      sheet.rowHeights[$0] != sheet.originalRowHeights[$0]
    }.sorted()
    guard changedHeights.isEmpty || usesFolioStyles,
      changedHeights.allSatisfy({ sheet.rowHeights[$0].map { (16...400).contains($0) } ?? true })
    else { throw XLSXError.unsupportedEdit }
    let xml = try document(bytes)
    guard let root = xml.rootElement(), let sheetData = first(root, "sheetData") else {
      throw XLSXError.invalidFile
    }
    let addresses = Set(sheet.cells.keys).union(sheet.originalCells.keys)
      .union(sheet.styles.keys).union(sheet.originalStyles.keys)
    let dirty = addresses.filter {
      sheet.inputChanged(at: $0)
        || (sheet.styles[$0] ?? 0) != (sheet.originalStyles[$0] ?? 0)
    }.sorted()
    let hasValueChanges = dirty.contains { sheet.inputChanged(at: $0) }
    let computed = hasValueChanges ? SheetCalculator.calculate(sheet.cells) : [:]
    var rows: [Int: XMLElement] = [:]
    var cells: [CellAddress: XMLElement] = [:]
    for row in children(sheetData, "row") {
      guard let rowNumber = attribute(row, "r").flatMap(Int.init),
        (1...CellAddress.rowCount).contains(rowNumber),
        rows[rowNumber - 1] == nil
      else { throw XLSXError.invalidFile }
      rows[rowNumber - 1] = row
      for cell in children(row, "c") {
        guard let coordinate = attribute(cell, "r"), let address = CellAddress(coordinate),
          address.row == rowNumber - 1, cells[address] == nil
        else { throw XLSXError.invalidFile }
        cells[address] = cell
      }
    }
    // Dirty addresses are sorted. Avoid rescanning every preceding row or column on append.
    func insert(_ element: XMLElement, into parent: XMLElement, before later: (XMLElement) -> Bool)
    {
      if parent.childCount > 0, let last = parent.child(at: parent.childCount - 1) as? XMLElement,
        last.localName == element.localName, !later(last)
      {
        parent.addChild(element)
        return
      }
      let index = parent.children?.firstIndex { node in
        guard let child = node as? XMLElement else { return false }
        return child.localName == "extLst" || (child.localName == element.localName && later(child))
      }
      if let index { parent.insertChild(element, at: index) } else { parent.addChild(element) }
    }
    func ensureRow(_ index: Int) -> XMLElement {
      if let existing = rows[index] { return existing }
      let row = XMLElement(name: "row")
      setAttribute(row, "r", String(index + 1))
      insert(row, into: sheetData) { (attribute($0, "r").flatMap(Int.init) ?? 0) > index + 1 }
      rows[index] = row
      return row
    }
    var cellCount = cells.count
    for address in dirty {
      let old = cells[address]
      let valueChanged = sheet.inputChanged(at: address)
      if !valueChanged, let old {
        let style = sheet.styles[address] ?? 0
        if style == 0 {
          old.removeAttribute(forName: "s")
        } else {
          setAttribute(old, "s", String(style))
        }
        continue
      }
      if let old {
        guard first(old, "extLst") == nil,
          !sheet.richSharedCells.contains(address),
          (old.attributes ?? []).allSatisfy({ ["r", "s", "t"].contains($0.name ?? "") }),
          first(old, "is").map({ children($0, "r").isEmpty }) ?? true
        else { throw XLSXError.unsupportedEdit }
        if let formula = first(old, "f"), (attribute(formula, "t") ?? "normal") != "normal" {
          throw XLSXError.unsupportedEdit
        }
      }
      let value = sheet.cells[address]
      let style = sheet.styles[address] ?? 0
      if value == nil && style == 0 {
        if old != nil { cellCount -= 1 }
        old?.detach()
        continue
      }
      let replacement = try cellElement(
        address, raw: value, style: style, calculated: computed[address],
        usesFolioStyles: usesFolioStyles)
      let row = ensureRow(address.row)
      if let old {
        let index = old.index
        old.detach()
        row.insertChild(replacement, at: index)
      } else {
        cellCount += 1
        insert(replacement, into: row) { element in
          guard let label = attribute(element, "r"), let other = CellAddress(label) else {
            return false
          }
          return other.column > address.column
        }
      }
    }
    guard cellCount <= maxCells else { throw XLSXError.tooLarge }
    for index in changedHeights {
      guard rows[index] != nil || sheet.rowHeights[index] != nil else { continue }
      let row = ensureRow(index)
      if let height = sheet.rowHeights[index] {
        setAttribute(row, "ht", String(height * pointsPerPixel))
        setAttribute(row, "customHeight", "1")
      } else {
        row.removeAttribute(forName: "ht")
        row.removeAttribute(forName: "customHeight")
      }
    }
    try expandDimension(
      root,
      addresses: dirty.filter {
        sheet.cells[$0] != nil || (sheet.styles[$0] ?? 0) != 0
      })
    if hasValueChanges {
      let previous = usesFolioStyles ? nil : SheetCalculator.calculate(sheet.originalCells)
      for (address, raw) in sheet.cells
      where raw.hasPrefix("=")
        && !sheet.inputChanged(at: address)
      {
        guard let old = cells[address], let formula = first(old, "f"),
          (attribute(formula, "t") ?? "normal") == "normal", let value = computed[address]
        else { continue }
        if let previous, previous[address] == value { continue }
        updateCachedValue(old, value: value)
      }
    }
    if sheet.columnWidths != sheet.originalColumnWidths {
      try updateColumns(root, sheet: sheet)
    }
    return xml.xmlData(options: [.nodePreserveAll])
  }

  static func updateCachedValue(_ cell: XMLElement, value: SheetValue) {
    let text: String
    switch value {
    case .number(let number) where number.isFinite:
      if attribute(cell, "t") == nil || attribute(cell, "t") == "n",
        first(cell, "v")?.stringValue.flatMap(Double.init) == number
      {
        return
      }
      cell.removeAttribute(forName: "t")
      text = String(number)
    case .boolean(let boolean):
      if attribute(cell, "t") == "b", first(cell, "v")?.stringValue == (boolean ? "1" : "0") {
        return
      }
      setAttribute(cell, "t", "b")
      text = boolean ? "1" : "0"
    case .text(let string):
      if attribute(cell, "t") == "str",
        first(cell, "v")?.stringValue?.utf8.elementsEqual(string.utf8) == true
      {
        return
      }
      setAttribute(cell, "t", "str")
      text = string
    case .error(let error) where ["#DIV/0!", "#REF!", "#NUM!"].contains(error):
      setAttribute(cell, "t", "e")
      text = error
    default: return
    }
    if let valueNode = first(cell, "v") {
      valueNode.stringValue = text
    } else if let formula = first(cell, "f"),
      let index = cell.children?.firstIndex(where: { $0 === formula })
    {
      cell.insertChild(XMLElement(name: "v", stringValue: text), at: index + 1)
    }
  }

  static func expandDimension(_ root: XMLElement, addresses: [CellAddress]) throws {
    guard !addresses.isEmpty, let dimension = first(root, "dimension") else { return }
    guard let reference = attribute(dimension, "ref") else { throw XLSXError.invalidFile }
    let endpoints = reference.split(separator: ":", omittingEmptySubsequences: false)
    guard (1...2).contains(endpoints.count), let first = CellAddress(String(endpoints[0])),
      let last = CellAddress(String(endpoints[endpoints.count - 1])), first.row <= last.row,
      first.column <= last.column
    else { throw XLSXError.invalidFile }
    var minRow = first.row
    var minColumn = first.column
    var maxRow = last.row
    var maxColumn = last.column
    for address in addresses {
      minRow = min(minRow, address.row)
      minColumn = min(minColumn, address.column)
      maxRow = max(maxRow, address.row)
      maxColumn = max(maxColumn, address.column)
    }
    let start = CellAddress(row: minRow, column: minColumn).description
    let end = CellAddress(row: maxRow, column: maxColumn).description
    let expanded = start == end ? start : start + ":" + end
    if expanded != reference { setAttribute(dimension, "ref", expanded) }
  }

  static func setAttribute(_ element: XMLElement, _ name: String, _ value: String) {
    element.removeAttribute(forName: name)
    element.addAttribute(XMLNode.attribute(withName: name, stringValue: value) as! XMLNode)
  }

  static func cellElement(
    _ address: CellAddress, raw: String?, style: Int, calculated: SheetValue?,
    usesFolioStyles: Bool
  ) throws -> XMLElement {
    let element = XMLElement(name: "c")
    setAttribute(element, "r", address.description)
    if style != 0 { setAttribute(element, "s", String(style)) }
    guard let raw else { return element }
    guard raw.utf16.count <= 32_767,
      !raw.unicodeScalars.contains(where: {
        $0.value < 32 && $0.value != 9 && $0.value != 10 && $0.value != 13
      })
    else { throw XLSXError.unsupportedEdit }
    if raw.hasPrefix("=") {
      guard !FormulaReferences.isIncomplete(raw) else { throw XLSXError.unsupportedEdit }
      element.addChild(XMLElement(name: "f", stringValue: String(raw.dropFirst())))
      if case .number(let number) = calculated, number.isFinite {
        element.addChild(XMLElement(name: "v", stringValue: String(number)))
      } else if case .boolean(let value) = calculated {
        setAttribute(element, "t", "b")
        element.addChild(XMLElement(name: "v", stringValue: value ? "1" : "0"))
      } else if case .text(let text) = calculated {
        setAttribute(element, "t", "str")
        element.addChild(XMLElement(name: "v", stringValue: text))
      } else if case .error(let error) = calculated,
        ["#DIV/0!", "#REF!", "#NUM!"].contains(error)
      {
        setAttribute(element, "t", "e")
        element.addChild(XMLElement(name: "v", stringValue: error))
      }
    } else if !raw.hasPrefix("'"), let value = numericPercent(raw) {
      element.addChild(XMLElement(name: "v", stringValue: String(value)))
    } else if !raw.hasPrefix("'"), let value = Double(raw), value.isFinite {
      element.addChild(XMLElement(name: "v", stringValue: raw))
    } else if !raw.hasPrefix("'"), raw.uppercased() == "TRUE" || raw.uppercased() == "FALSE" {
      setAttribute(element, "t", "b")
      element.addChild(XMLElement(name: "v", stringValue: raw.uppercased() == "TRUE" ? "1" : "0"))
    } else {
      setAttribute(element, "t", "inlineStr")
      let inline = XMLElement(name: "is")
      let text = XMLElement(
        name: "t", stringValue: raw.hasPrefix("'") ? String(raw.dropFirst()) : raw)
      setAttribute(text, "xml:space", "preserve")
      inline.addChild(text)
      element.addChild(inline)
    }
    return element
  }

  static func updateColumns(_ root: XMLElement, sheet: Worksheet) throws {
    let changed = Set(sheet.columnWidths.keys).union(sheet.originalColumnWidths.keys).filter {
      sheet.columnWidths[$0] != sheet.originalColumnWidths[$0]
    }
    if changed.isEmpty { return }
    let cols: XMLElement
    if let existing = first(root, "cols") {
      cols = existing
    } else {
      cols = XMLElement(name: "cols")
      guard let sheetData = first(root, "sheetData"),
        let index = root.children?.firstIndex(where: { $0 === sheetData })
      else { throw XLSXError.invalidFile }
      root.insertChild(cols, at: index)
    }
    // Split only ranges touched by a width change, retaining their other column attributes.
    for original in children(cols, "col") {
      guard let lower = attribute(original, "min").flatMap(Int.init),
        let upper = attribute(original, "max").flatMap(Int.init), lower <= upper,
        (1...CellAddress.columnCount).contains(lower), (1...CellAddress.columnCount).contains(upper)
      else { throw XLSXError.invalidFile }
      guard changed.contains(where: { (lower...upper).contains($0 + 1) }) else { continue }
      guard let index = cols.children?.firstIndex(where: { $0 === original }) else {
        throw XLSXError.invalidFile
      }
      var replacements: [XMLNode] = []
      for number in lower...upper {
        let column = original.copy() as! XMLElement
        setAttribute(column, "min", String(number))
        setAttribute(column, "max", String(number))
        if changed.contains(number - 1) {
          if let width = sheet.columnWidths[number - 1] {
            setAttribute(column, "width", String(width))
            setAttribute(column, "customWidth", "1")
          } else {
            column.removeAttribute(forName: "width")
            column.removeAttribute(forName: "customWidth")
          }
        }
        replacements.append(column)
      }
      original.detach()
      for (offset, replacement) in replacements.enumerated() {
        cols.insertChild(replacement, at: index + offset)
      }
    }
    let covered = Set(
      children(cols, "col").flatMap { column -> [Int] in
        guard let lower = attribute(column, "min").flatMap(Int.init),
          let upper = attribute(column, "max").flatMap(Int.init), lower <= upper,
          (1...CellAddress.columnCount).contains(lower),
          (1...CellAddress.columnCount).contains(upper)
        else { return [] }
        return Array((lower...upper).map { $0 - 1 })
      })
    for index in changed.sorted() where !covered.contains(index) {
      guard let width = sheet.columnWidths[index] else { continue }
      let column = XMLElement(name: "col")
      setAttribute(column, "min", String(index + 1))
      setAttribute(column, "max", String(index + 1))
      setAttribute(column, "width", String(width))
      setAttribute(column, "customWidth", "1")
      cols.addChild(column)
    }
  }
}
