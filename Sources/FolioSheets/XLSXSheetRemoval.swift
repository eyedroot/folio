import Foundation

extension Workbook {
  @discardableResult
  public mutating func removeSheet(at index: Int) -> Worksheet? {
    guard sheets.indices.contains(index), sheets.count > 1, canEditSheetStructure else {
      return nil
    }
    let removed = sheets.remove(at: index)
    if !removed.partPath.isEmpty { removedOriginalSheets[removed.partPath] = removed }
    return removed
  }

  @discardableResult
  public mutating func restoreSheet(_ sheet: Worksheet, at index: Int) -> Bool {
    guard (0...sheets.count).contains(index), sheets.count < 256, canEditSheetStructure,
      !sheets.contains(where: {
        $0.id == sheet.id || $0.name.caseInsensitiveCompare(sheet.name) == .orderedSame
      }),
      XLSXCodec.validSheetName(sheet.name)
    else { return false }
    if !sheet.partPath.isEmpty {
      guard removedOriginalSheets[sheet.partPath]?.id == sheet.id else { return false }
      removedOriginalSheets[sheet.partPath] = nil
    }
    sheets.insert(sheet, at: index)
    return true
  }
}

extension XLSXCodec {
  static func removeOriginalSheets(_ book: Workbook, parts: inout [String: Data]) throws {
    guard book.hasEditableSheetStructure,
      let workbookBytes = parts["xl/workbook.xml"],
      let relationBytes = parts["xl/_rels/workbook.xml.rels"]
    else { throw XLSXError.unsupportedEdit }
    let workbook = try document(workbookBytes)
    let relations = try document(relationBytes)
    guard let root = workbook.rootElement(), let sheets = first(root, "sheets"),
      let relationRoot = relations.rootElement()
    else { throw XLSXError.invalidFile }
    for (path, sheet) in book.removedOriginalSheets {
      guard let originalIndex = book.originalSheetPaths.firstIndex(of: path),
        book.originalSheetNames.indices.contains(originalIndex), parts[path] != nil,
        !sheet.hasForeignDrawing
      else { throw XLSXError.unsupportedEdit }
      let matches = try children(relationRoot, "Relationship").filter { relation in
        guard attribute(relation, "Type") == relationNamespace + "/worksheet",
          attribute(relation, "TargetMode")?.lowercased() != "external",
          let target = attribute(relation, "Target")
        else { return false }
        return try relationshipPath(target) == path
      }
      guard matches.count == 1, let relation = matches.first, let id = attribute(relation, "Id")
      else { throw XLSXError.unsupportedEdit }
      let nodes = children(sheets, "sheet").filter { attribute($0, "r:id") == id }
      guard nodes.count == 1, let node = nodes.first else { throw XLSXError.unsupportedEdit }
      let sheetRelations = relationshipFile(for: path)
      if sheet.drawingPartPath != nil {
        var empty = sheet
        empty.drawings = []
        try writeDrawing(
          empty, originalName: book.originalSheetNames[originalIndex], sheetPath: path,
          parts: &parts)
      }
      if let bytes = parts[sheetRelations] {
        let xml = try document(bytes)
        guard let relRoot = xml.rootElement(), relRoot.localName == "Relationships",
          (relRoot.attributes ?? []).isEmpty,
          (relRoot.children ?? []).allSatisfy({ node in
            node.kind == .text
              && (node.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          })
        else { throw XLSXError.unsupportedEdit }
      }
      try ensureNotReferenced([path], excluding: ["xl/_rels/workbook.xml.rels"], parts: parts)
      guard let typeBytes = parts["[Content_Types].xml"] else { throw XLSXError.invalidFile }
      let types = try document(typeBytes)
      guard let typesRoot = types.rootElement() else { throw XLSXError.invalidFile }
      let overrides = children(typesRoot, "Override").filter {
        attribute($0, "PartName") == "/" + path
      }
      guard overrides.count == 1 else { throw XLSXError.unsupportedEdit }
      overrides[0].detach()
      node.detach()
      relation.detach()
      parts[path] = nil
      parts[sheetRelations] = nil
      parts["[Content_Types].xml"] = types.xmlData(options: [.nodePreserveAll])
    }
    parts["xl/workbook.xml"] = workbook.xmlData(options: [.nodePreserveAll])
    parts["xl/_rels/workbook.xml.rels"] = relations.xmlData(options: [.nodePreserveAll])
  }
}
