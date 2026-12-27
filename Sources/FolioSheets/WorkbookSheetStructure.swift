import Foundation

extension Workbook {
  public var canEditSheetStructure: Bool {
    guard hasEditableSheetStructure,
      sheets.allSatisfy({ sheet in
        sheet.cells.values.allSatisfy {
          !$0.hasPrefix("=") || FormulaReferences.structuralTokens(in: $0) != nil
        }
      })
    else { return false }
    return true
  }

  public var hasEditableSheetStructure: Bool {
    guard usesFolioStyles else { return false }
    if let sheetStructureEditable { return sheetStructureEditable }
    guard !parts.isEmpty else { return true }
    let ordinary = Set([
      "[Content_Types].xml", "_rels/.rels", "xl/workbook.xml",
      "xl/_rels/workbook.xml.rels", "xl/styles.xml",
    ]).union(originalSheetPaths)
    guard !sheets.contains(where: \.hasForeignDrawing),
      parts.keys.allSatisfy({ path in
        ordinary.contains(path) || path.hasPrefix("xl/worksheets/_rels/")
          || path.hasPrefix("xl/drawings/folio-") || path.hasPrefix("xl/drawings/_rels/folio-")
          || path.hasPrefix("xl/charts/folio-") || path.hasPrefix("xl/media/folio-")
      }),
      let workbookData = parts["xl/workbook.xml"],
      let workbook = try? XLSXCodec.document(workbookData), let root = workbook.rootElement(),
      (root.children ?? []).compactMap({ $0 as? XMLElement }).allSatisfy({
        ["sheets", "calcPr"].contains($0.localName ?? "")
      })
    else { return false }
    return originalSheetPaths.allSatisfy { path in
      guard let bytes = parts[path], let xml = try? XLSXCodec.document(bytes),
        let worksheet = xml.rootElement()
      else { return false }
      guard
        (worksheet.children ?? []).compactMap({ $0 as? XMLElement }).allSatisfy({
          ["sheetData", "dimension", "cols", "drawing", "sheetFormatPr"].contains(
            $0.localName ?? "")
        }), let data = XLSXCodec.first(worksheet, "sheetData")
      else { return false }
      func attributes(_ element: XMLElement, allowed: Set<String>) -> Bool {
        (element.attributes ?? []).allSatisfy { allowed.contains($0.name ?? "") }
      }
      if let defaults = XLSXCodec.first(worksheet, "sheetFormatPr"),
        !attributes(defaults, allowed: ["defaultRowHeight", "defaultColWidth"])
      {
        return false
      }
      if let columns = XLSXCodec.first(worksheet, "cols"),
        !XLSXCodec.children(columns, "col").allSatisfy({
          attributes($0, allowed: ["min", "max", "width", "customWidth"])
        })
      {
        return false
      }
      return XLSXCodec.children(data, "row").allSatisfy { row in
        attributes(row, allowed: ["r", "ht", "customHeight"])
          && XLSXCodec.children(row, "c").allSatisfy { cell in
            XLSXCodec.attribute(cell, "t") != "s"
              && attributes(cell, allowed: ["r", "s", "t"])
              && (cell.children ?? []).compactMap { $0 as? XMLElement }.allSatisfy {
                ["f", "v", "is"].contains($0.localName ?? "")
                  && ($0.localName != "is" || XLSXCodec.children($0, "r").isEmpty)
              }
          }
      }
    }
  }
}

extension XLSXCodec {
  public static func validNewSheetName(_ name: String) -> Bool {
    validSheetName(name) && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && name.caseInsensitiveCompare("History") != .orderedSame
  }

  static func reorderSheets(_ book: Workbook, parts: inout [String: Data]) throws {
    guard let bytes = parts["xl/workbook.xml"] else { throw XLSXError.invalidFile }
    let xml = try document(bytes)
    guard let root = xml.rootElement(), let container = first(root, "sheets")
    else { throw XLSXError.invalidFile }
    let nodes = children(container, "sheet")
    guard nodes.count == book.sheets.count, nodes.count >= book.originalSheetPaths.count else {
      throw XLSXError.unsupportedEdit
    }
    let existing = Dictionary(uniqueKeysWithValues: zip(book.originalSheetPaths, nodes))
    var newIndex = book.originalSheetPaths.count
    var ordered: [XMLElement] = []
    for sheet in book.sheets {
      let node: XMLElement
      if sheet.partPath.isEmpty {
        guard nodes.indices.contains(newIndex) else { throw XLSXError.unsupportedEdit }
        node = nodes[newIndex]
        newIndex += 1
      } else {
        guard let found = existing[sheet.partPath] else { throw XLSXError.unsupportedEdit }
        node = found
      }
      setAttribute(node, "name", sheet.name)
      ordered.append(node)
    }
    for node in nodes { node.detach() }
    for node in ordered { container.addChild(node) }
    parts["xl/workbook.xml"] = xml.xmlData(options: [.nodePreserveAll])
  }
}
