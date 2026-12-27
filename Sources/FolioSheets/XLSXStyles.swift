import Foundation

extension XLSXCodec {
  static func readFormats(_ book: inout Workbook) throws {
    guard book.usesFolioStyles, let data = book.parts["xl/styles.xml"] else { return }
    guard let formats = try? parseFormats(data) else {
      book.usesFolioStyles = false
      return
    }
    book.formats = formats
    book.originalFormatCount = formats.count
    book.customIndexes = [:]
    for index in SheetFormat.count..<formats.count where book.customIndexes[formats[index]] == nil {
      book.customIndexes[formats[index]] = index
    }
  }

  static func writeFormats(_ book: Workbook, parts: inout [String: Data]) throws {
    guard book.usesFolioStyles else { return }
    guard book.formats.count >= SheetFormat.count, book.formats.count <= 65_536,
      book.formats.allSatisfy(\.isValid), let bytes = parts["xl/styles.xml"]
    else { throw XLSXError.unsupportedEdit }
    let original = try parseFormats(bytes)
    guard original.count <= book.formats.count,
      original == Array(book.formats.prefix(original.count))
    else { throw XLSXError.unsupportedEdit }
    guard original.count < book.formats.count else { return }
    let xml = try document(bytes)
    guard let root = xml.rootElement(), let fonts = first(root, "fonts"),
      let fills = first(root, "fills"), let borders = first(root, "borders"),
      let xfs = first(root, "cellXfs")
    else { throw XLSXError.invalidFile }
    for format in book.formats.dropFirst(original.count) {
      let font = try intern(formatFont(format), in: fonts, name: "font")
      let fill = try intern(formatFill(format), in: fills, name: "fill")
      let border = try intern(formatBorder(format), in: borders, name: "border")
      xfs.addChild(try element(formatXF(format, font: font, fill: fill, border: border)))
    }
    setCount(fonts, name: "font")
    setCount(fills, name: "fill")
    setCount(borders, name: "border")
    setCount(xfs, name: "xf")
    parts["xl/styles.xml"] = xml.xmlData(options: [.nodePreserveAll])
  }

  private static func parseFormats(_ data: Data) throws -> [SheetFormat] {
    let xml = try document(data)
    let baseXML = try document(Data(stylesXML(header: "").utf8))
    guard let root = xml.rootElement(), root.localName == "styleSheet",
      let base = baseXML.rootElement(),
      let fonts = first(root, "fonts"), let fills = first(root, "fills"),
      let borders = first(root, "borders"), let xfs = first(root, "cellXfs"),
      let baseFonts = first(base, "fonts"), let baseFills = first(base, "fills"),
      let baseBorders = first(base, "borders"), let baseXfs = first(base, "cellXfs"),
      let numFmts = first(root, "numFmts"),
      children(numFmts, "numFmt").contains(where: {
        attribute($0, "numFmtId") == "164"
          && attribute($0, "formatCode") == "₩#,##0;[Red]-₩#,##0"
      })
    else { throw XLSXError.unsupportedFile }
    let fontNodes = children(fonts, "font")
    let fillNodes = children(fills, "fill")
    let borderNodes = children(borders, "border")
    let xfNodes = children(xfs, "xf")
    guard fontNodes.count >= 4, fillNodes.count >= 2, borderNodes.count >= 1,
      (SheetFormat.count...65_536).contains(xfNodes.count),
      equalPrefix(fontNodes, children(baseFonts, "font")),
      equalPrefix(fillNodes, children(baseFills, "fill")),
      equalPrefix(borderNodes, children(baseBorders, "border")),
      equalPrefix(xfNodes, children(baseXfs, "xf"))
    else { throw XLSXError.unsupportedFile }
    var formats = (0..<SheetFormat.count).map(SheetFormat.init(index:))
    for xf in xfNodes.dropFirst(SheetFormat.count) {
      guard let fontID = attribute(xf, "fontId").flatMap(Int.init),
        fontNodes.indices.contains(fontID),
        let fillID = attribute(xf, "fillId").flatMap(Int.init), fillNodes.indices.contains(fillID),
        let borderID = attribute(xf, "borderId").flatMap(Int.init),
        borderNodes.indices.contains(borderID),
        let numberID = attribute(xf, "numFmtId").flatMap(Int.init)
      else { throw XLSXError.unsupportedFile }
      let format = try parseFormat(
        fontNodes[fontID], fill: fillNodes[fillID], border: borderNodes[borderID],
        xf: xf, number: numberID)
      guard format.isValid,
        equivalent(fontNodes[fontID], try element(formatFont(format))),
        equivalent(fillNodes[fillID], try element(formatFill(format))),
        equivalent(borderNodes[borderID], try element(formatBorder(format))),
        equivalent(xf, try element(formatXF(format, font: fontID, fill: fillID, border: borderID)))
      else { throw XLSXError.unsupportedFile }
      formats.append(format)
    }
    return formats
  }

  private static func parseFormat(
    _ font: XMLElement, fill: XMLElement, border: XMLElement, xf: XMLElement, number: Int
  ) throws -> SheetFormat {
    var format = SheetFormat()
    guard let name = first(font, "name").flatMap({ attribute($0, "val") }),
      let size = first(font, "sz").flatMap({ attribute($0, "val") }).flatMap(Int.init),
      let numberFormat = [
        0: SheetFormat.Number.automatic, 4: .number, 10: .percent, 164: .currency,
        3: .integer, 14: .date, 21: .time, 22: .dateTime, 11: .scientific,
      ][number]
    else { throw XLSXError.unsupportedFile }
    format.fontName = name
    format.fontSize = size
    format.bold = first(font, "b") != nil
    format.italic = first(font, "i") != nil
    format.underline = first(font, "u") != nil
    format.strikethrough = first(font, "strike") != nil
    format.textColor = try parseColor(first(font, "color"))
    format.number = numberFormat
    if let pattern = first(fill, "patternFill"), attribute(pattern, "patternType") == "solid" {
      format.fill = try parseColor(first(pattern, "fgColor"))
      guard format.fill != nil else { throw XLSXError.unsupportedFile }
    }
    format.borders.left = try parseBorder(first(border, "left"))
    format.borders.right = try parseBorder(first(border, "right"))
    format.borders.top = try parseBorder(first(border, "top"))
    format.borders.bottom = try parseBorder(first(border, "bottom"))
    if let alignment = first(xf, "alignment") {
      switch attribute(alignment, "horizontal") ?? "general" {
      case "general": format.alignment = .automatic
      case "left": format.alignment = .left
      case "center": format.alignment = .center
      case "right": format.alignment = .right
      default: throw XLSXError.unsupportedFile
      }
      guard
        let vertical = SheetFormat.Vertical(rawValue: attribute(alignment, "vertical") ?? "bottom")
      else {
        throw XLSXError.unsupportedFile
      }
      format.vertical = vertical
      format.wrap = attribute(alignment, "wrapText") == "1"
    }
    return format
  }

  private static func parseColor(_ node: XMLElement?) throws -> UInt32? {
    guard let node else { return nil }
    guard let rgb = attribute(node, "rgb") else {
      if attribute(node, "theme") == "1" || attribute(node, "auto") == "1" { return nil }
      throw XLSXError.unsupportedFile
    }
    guard rgb.count == 8, rgb.hasPrefix("FF"), let value = UInt32(rgb.suffix(6), radix: 16) else {
      throw XLSXError.unsupportedFile
    }
    return value
  }

  private static func parseBorder(_ edge: XMLElement?) throws -> SheetBorder? {
    guard let edge, let name = attribute(edge, "style") else { return nil }
    guard let line = SheetBorder.Line(rawValue: name) else { throw XLSXError.unsupportedFile }
    return SheetBorder(line: line, color: try parseColor(first(edge, "color")))
  }

  private static func formatFont(_ format: SheetFormat) -> String {
    let bold = format.bold ? "<b/>" : ""
    let italic = format.italic ? "<i/>" : ""
    let underline = format.underline ? "<u/>" : ""
    let strike = format.strikethrough ? "<strike/>" : ""
    let color =
      format.textColor.map { "<color rgb=\"FF\(styleColor($0))\"/>" } ?? "<color theme=\"1\"/>"
    return
      "<font>\(bold)\(italic)\(underline)\(strike)<sz val=\"\(format.fontSize)\"/>\(color)<name val=\"\(escaped(format.fontName))\"/><family val=\"2\"/></font>"
  }

  private static func formatFill(_ format: SheetFormat) -> String {
    guard let color = format.fill else { return "<fill><patternFill patternType=\"none\"/></fill>" }
    return
      "<fill><patternFill patternType=\"solid\"><fgColor rgb=\"FF\(styleColor(color))\"/><bgColor indexed=\"64\"/></patternFill></fill>"
  }

  private static func formatBorder(_ format: SheetFormat) -> String {
    func edge(_ name: String, _ border: SheetBorder?) -> String {
      guard let border else { return "<\(name)/>" }
      let color =
        border.color.map { "<color rgb=\"FF\(styleColor($0))\"/>" } ?? "<color auto=\"1\"/>"
      return "<\(name) style=\"\(border.line.rawValue)\">\(color)</\(name)>"
    }
    return "<border>" + edge("left", format.borders.left) + edge("right", format.borders.right)
      + edge("top", format.borders.top) + edge("bottom", format.borders.bottom)
      + "<diagonal/></border>"
  }

  private static func formatXF(_ format: SheetFormat, font: Int, fill: Int, border: Int) -> String {
    let number = format.number.xlsxFormatID
    let horizontal: String
    switch format.alignment {
    case .automatic: horizontal = "general"
    case .left: horizontal = "left"
    case .center: horizontal = "center"
    case .right: horizontal = "right"
    }
    return
      "<xf numFmtId=\"\(number)\" fontId=\"\(font)\" fillId=\"\(fill)\" borderId=\"\(border)\" xfId=\"0\" applyFont=\"1\" applyFill=\"1\" applyBorder=\"1\" applyNumberFormat=\"1\" applyAlignment=\"1\"><alignment horizontal=\"\(horizontal)\" vertical=\"\(format.vertical.rawValue)\" wrapText=\"\(format.wrap ? 1 : 0)\"/></xf>"
  }

  private static func styleColor(_ color: UInt32) -> String {
    String(format: "%06X", color)
  }

  private static func element(_ source: String) throws -> XMLElement {
    guard let root = try document(Data(source.utf8)).rootElement() else {
      throw XLSXError.invalidFile
    }
    root.detach()
    return root
  }

  private static func intern(_ xml: String, in container: XMLElement, name: String) throws -> Int {
    let candidate = try element(xml)
    let existing = children(container, name)
    if let index = existing.firstIndex(where: { equivalent($0, candidate) }) { return index }
    container.addChild(candidate)
    return existing.count
  }

  private static func setCount(_ node: XMLElement, name: String) {
    let value = String(children(node, name).count)
    if let attribute = node.attribute(forName: "count") {
      attribute.stringValue = value
    } else {
      node.addAttribute(XMLNode.attribute(withName: "count", stringValue: value) as! XMLNode)
    }
  }

  private static func equalPrefix(_ actual: [XMLElement], _ expected: [XMLElement]) -> Bool {
    actual.count >= expected.count && zip(actual, expected).allSatisfy { equivalent($0.0, $0.1) }
  }

  private static func equivalent(_ first: XMLElement, _ second: XMLElement) -> Bool {
    guard first.localName == second.localName else { return false }
    let firstAttributes = (first.attributes ?? []).map {
      "\($0.name ?? "")=\($0.stringValue ?? "")"
    }.sorted()
    let secondAttributes = (second.attributes ?? []).map {
      "\($0.name ?? "")=\($0.stringValue ?? "")"
    }.sorted()
    guard firstAttributes == secondAttributes else { return false }
    let firstChildren = (first.children ?? []).compactMap { $0 as? XMLElement }
    let secondChildren = (second.children ?? []).compactMap { $0 as? XMLElement }
    guard firstChildren.count == secondChildren.count else { return false }
    if firstChildren.isEmpty { return (first.stringValue ?? "") == (second.stringValue ?? "") }
    return zip(firstChildren, secondChildren).allSatisfy { equivalent($0.0, $0.1) }
  }
}
