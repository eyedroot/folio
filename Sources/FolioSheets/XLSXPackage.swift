import Foundation

extension XLSXCodec {
  static func escaped(_ value: String) -> String {
    value.replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
      .replacingOccurrences(of: "\"", with: "&quot;")
      .replacingOccurrences(of: "'", with: "&apos;")
  }

  static func createParts(_ book: Workbook) throws -> [String: Data] {
    guard book.usesFolioStyles,
      book.sheets.allSatisfy({
        $0.partPath.isEmpty && $0.originalCells.isEmpty && $0.originalStyles.isEmpty
          && $0.originalColumnWidths.isEmpty
      }),
      book.sheets.allSatisfy({
        $0.styles.values.allSatisfy { (0..<SheetFormat.count).contains($0) }
      })
    else { throw XLSXError.unsupportedEdit }
    let header = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
    var content = """
      \(header)<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
      """
    var workbook =
      "\(header)<workbook xmlns=\"\(mainNamespace)\" xmlns:r=\"\(relationNamespace)\"><sheets>"
    var relationships =
      "\(header)<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
    var parts: [String: Data] = [:]
    for (index, sheet) in book.sheets.enumerated() {
      let number = index + 1
      let path = "xl/worksheets/sheet\(number).xml"
      content +=
        "<Override PartName=\"/\(path)\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
      workbook +=
        "<sheet name=\"\(escaped(sheet.name))\" sheetId=\"\(number)\" r:id=\"rId\(number)\"/>"
      relationships +=
        "<Relationship Id=\"rId\(number)\" Type=\"\(relationNamespace)/worksheet\" Target=\"worksheets/sheet\(number).xml\"/>"
      let empty = Data(
        "\(header)<worksheet xmlns=\"\(mainNamespace)\"><sheetData/></worksheet>".utf8)
      parts[path] = try updateSheet(empty, sheet: sheet, usesFolioStyles: true)
    }
    content += "</Types>"
    workbook +=
      "</sheets><calcPr calcMode=\"auto\" fullCalcOnLoad=\"1\" forceFullCalc=\"1\"/></workbook>"
    relationships +=
      "<Relationship Id=\"rId\(book.sheets.count + 1)\" Type=\"\(relationNamespace)/styles\" Target=\"styles.xml\"/></Relationships>"
    parts["[Content_Types].xml"] = Data(content.utf8)
    parts["_rels/.rels"] = Data(
      "\(header)<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(relationNamespace)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"
        .utf8)
    parts["xl/workbook.xml"] = Data(workbook.utf8)
    parts["xl/_rels/workbook.xml.rels"] = Data(relationships.utf8)
    parts["xl/styles.xml"] = Data(stylesXML(header: header).utf8)
    return parts
  }

  static func stylesXML(header: String) -> String {
    var xml =
      "\(header)<styleSheet xmlns=\"\(mainNamespace)\"><numFmts count=\"1\"><numFmt numFmtId=\"164\" formatCode=\"₩#,##0;[Red]-₩#,##0\"/></numFmts><fonts count=\"4\">"
    for index in 0..<4 {
      xml += "<font>"
      if index & 1 != 0 { xml += "<b/>" }
      if index & 2 != 0 { xml += "<i/>" }
      xml += "<sz val=\"11\"/><color theme=\"1\"/><name val=\"Calibri\"/><family val=\"2\"/></font>"
    }
    xml +=
      "</fonts><fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills><borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs><cellXfs count=\"\(SheetFormat.count)\">"
    for index in 0..<SheetFormat.count {
      let format = SheetFormat(index: index)
      let font = (format.bold ? 1 : 0) | (format.italic ? 2 : 0)
      let number: Int
      switch format.number {
      case .automatic: number = 0
      case .number: number = 4
      case .percent: number = 10
      case .currency: number = 164
      }
      xml +=
        "<xf numFmtId=\"\(number)\" fontId=\"\(font)\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\" applyNumberFormat=\"1\""
      if format.alignment != .automatic {
        let alignment: String
        switch format.alignment {
        case .automatic: alignment = "general"
        case .left: alignment = "left"
        case .center: alignment = "center"
        case .right: alignment = "right"
        }
        xml += " applyAlignment=\"1\"><alignment horizontal=\"\(alignment)\"/></xf>"
      } else {
        xml += "/>"
      }
    }
    xml +=
      "</cellXfs><cellStyles count=\"2\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/><cellStyle name=\"Folio\" xfId=\"0\"/></cellStyles></styleSheet>"
    return xml
  }

  static func appendSheets(_ sheets: [Worksheet], parts: inout [String: Data]) throws {
    guard !sheets.isEmpty,
      sheets.allSatisfy({
        $0.partPath.isEmpty && $0.originalCells.isEmpty && $0.originalStyles.isEmpty
          && $0.originalColumnWidths.isEmpty
      }),
      sheets.allSatisfy({ $0.styles.values.allSatisfy { (0..<SheetFormat.count).contains($0) } }),
      let workbookBytes = parts["xl/workbook.xml"],
      let relationshipBytes = parts["xl/_rels/workbook.xml.rels"],
      let contentBytes = parts["[Content_Types].xml"]
    else { throw XLSXError.unsupportedEdit }
    let workbook = try document(workbookBytes)
    let relationships = try document(relationshipBytes)
    let content = try document(contentBytes)
    guard let workbookRoot = workbook.rootElement(),
      let workbookSheets = first(workbookRoot, "sheets"),
      let relationshipRoot = relationships.rootElement(), let contentRoot = content.rootElement(),
      first(workbookRoot, "workbookProtection") == nil,
      first(workbookRoot, "extLst") == nil
    else { throw XLSXError.unsupportedEdit }
    if workbookRoot.namespace(forPrefix: "r") == nil {
      workbookRoot.addNamespace(
        XMLNode.namespace(withName: "r", stringValue: relationNamespace) as! XMLNode)
    } else if workbookRoot.namespace(forPrefix: "r")?.stringValue != relationNamespace {
      throw XLSXError.unsupportedEdit
    }
    var usedRelationshipIDs = Set(
      children(relationshipRoot, "Relationship").compactMap { attribute($0, "Id") })
    var usedSheetIDs = Set(
      children(workbookSheets, "sheet").compactMap { attribute($0, "sheetId").flatMap(Int.init) })
    var number = 1
    for sheet in sheets {
      while parts["xl/worksheets/sheet\(number).xml"] != nil
        || usedRelationshipIDs.contains("rId\(number)") || usedSheetIDs.contains(number)
      { number += 1 }
      guard number < 1_000_000 else { throw XLSXError.unsupportedEdit }
      let path = "xl/worksheets/sheet\(number).xml"
      let id = "rId\(number)"
      let empty = Data(
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?><worksheet xmlns=\"\(mainNamespace)\"><sheetData/></worksheet>"
          .utf8)
      parts[path] = try updateSheet(empty, sheet: sheet, usesFolioStyles: true)
      let sheetNode = XMLElement(name: "sheet")
      setAttribute(sheetNode, "name", sheet.name)
      setAttribute(sheetNode, "sheetId", String(number))
      setAttribute(sheetNode, "r:id", id)
      workbookSheets.addChild(sheetNode)
      let relation = XMLElement(name: "Relationship")
      setAttribute(relation, "Id", id)
      setAttribute(relation, "Type", relationNamespace + "/worksheet")
      setAttribute(relation, "Target", "worksheets/sheet\(number).xml")
      relationshipRoot.addChild(relation)
      let override = XMLElement(name: "Override")
      setAttribute(override, "PartName", "/" + path)
      setAttribute(
        override, "ContentType",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml")
      contentRoot.addChild(override)
      usedRelationshipIDs.insert(id)
      usedSheetIDs.insert(number)
      number += 1
    }
    parts["xl/workbook.xml"] = workbook.xmlData(options: [.nodePreserveAll])
    parts["xl/_rels/workbook.xml.rels"] = relationships.xmlData(options: [.nodePreserveAll])
    parts["[Content_Types].xml"] = content.xmlData(options: [.nodePreserveAll])
  }

  static func requireRecalculation(_ data: Data) throws -> Data {
    let xml = try document(data)
    guard let root = xml.rootElement(), root.localName == "workbook" else {
      throw XLSXError.invalidFile
    }
    let calculation: XMLElement
    if let existing = first(root, "calcPr") {
      calculation = existing
    } else {
      calculation = XMLElement(name: "calcPr")
      root.addChild(calculation)
    }
    setAttribute(calculation, "calcMode", "auto")
    setAttribute(calculation, "fullCalcOnLoad", "1")
    setAttribute(calculation, "forceFullCalc", "1")
    return xml.xmlData(options: [.nodePreserveAll])
  }
}
