import CoreGraphics
import Foundation

extension XLSXCodec {
  private static let drawingUnitsPerPixel = 9_525.0
  private static var drawingType: String { relationNamespace + "/drawing" }
  private static var imageType: String { relationNamespace + "/image" }
  private static var chartType: String { relationNamespace + "/chart" }
  private static var packageRelations: String {
    "http://schemas.openxmlformats.org/package/2006/relationships"
  }
  private static var drawingContentType: String {
    "application/vnd.openxmlformats-officedocument.drawing+xml"
  }
  private static var chartContentType: String {
    "application/vnd.openxmlformats-officedocument.drawingml.chart+xml"
  }

  static func readDrawings(_ book: inout Workbook) throws {
    for index in book.sheets.indices where book.sheets[index].hasForeignDrawing {
      let path = book.sheets[index].partPath
      guard let sheetBytes = book.parts[path] else { throw XLSXError.invalidFile }
      let sheetXML = try document(sheetBytes)
      guard let root = sheetXML.rootElement() else { throw XLSXError.invalidFile }
      let drawings = children(root, "drawing")
      guard !drawings.isEmpty else { continue }
      guard drawings.count == 1, let relationID = attribute(drawings[0], "r:id"),
        let relationships = try? relationships(for: path, in: book.parts),
        let relation = relationships[relationID], relation.type == drawingType,
        let drawingPath = try? resolveTarget(relation.target, relativeTo: path),
        isOwnedDrawingPath(drawingPath),
        let drawingBytes = book.parts[drawingPath],
        let found = try? parseDrawing(
          drawingBytes, path: drawingPath, sheet: book.sheets[index], parts: book.parts)
      else { continue }
      book.sheets[index].drawings = found
      book.sheets[index].originalDrawings = found
      book.sheets[index].drawingPartPath = drawingPath
      book.sheets[index].hasForeignDrawing = false
    }
  }

  static func writeDrawings(_ book: Workbook, parts: inout [String: Data]) throws {
    let paths = try sheetPaths(in: parts)
    guard paths.count == book.sheets.count else { throw XLSXError.invalidFile }
    for (index, sheet) in book.sheets.enumerated() {
      let sheetPath = paths[index]
      let containsCharts = sheet.drawings.contains {
        if case .chart = $0.content { return true }
        return false
      }
      let originalIndex = book.originalSheetPaths.firstIndex(of: sheet.partPath)
      let oldName = originalIndex.map { book.originalSheetNames[$0] }
      let needsRefresh =
        containsCharts && (sheet.inputsChanged || oldName != sheet.name)
      guard sheet.drawings != sheet.originalDrawings || needsRefresh else { continue }
      guard !sheet.hasForeignDrawing, sheet.drawings.allSatisfy(\.isValid),
        sheet.drawings.allSatisfy({ validDrawingText($0.text) }),
        Set(sheet.drawings.map(\.id)).count == sheet.drawings.count
      else { throw XLSXError.unsupportedEdit }
      try writeDrawing(sheet, originalName: oldName, sheetPath: sheetPath, parts: &parts)
    }
  }

  private struct DrawingRelation {
    let type: String
    let target: String
  }

  static func relationshipFile(for path: String) -> String {
    let url = URL(fileURLWithPath: "/" + path)
    return String(url.deletingLastPathComponent().path.dropFirst()) + "/_rels/"
      + url.lastPathComponent + ".rels"
  }

  static func resolveTarget(_ target: String, relativeTo path: String) throws -> String {
    guard let decoded = target.removingPercentEncoding, !decoded.contains("\\"),
      !decoded.contains(":"), !decoded.contains("#"), !decoded.contains("?")
    else { throw XLSXError.invalidFile }
    var components =
      decoded.hasPrefix("/") ? [] : Array(path.split(separator: "/").dropLast().map(String.init))
    for part in decoded.split(separator: "/") {
      if part == "." { continue }
      if part == ".." {
        guard !components.isEmpty else { throw XLSXError.invalidFile }
        components.removeLast()
      } else {
        components.append(String(part))
      }
    }
    let resolved = components.joined(separator: "/")
    guard validArchivePath(resolved, directory: false) else {
      throw XLSXError.invalidFile
    }
    return resolved
  }

  private static func relationships(for path: String, in parts: [String: Data]) throws
    -> [String: DrawingRelation]
  {
    guard let bytes = parts[relationshipFile(for: path)] else { return [:] }
    let xml = try document(bytes)
    guard let root = xml.rootElement(), root.localName == "Relationships" else {
      throw XLSXError.invalidFile
    }
    var result: [String: DrawingRelation] = [:]
    for node in children(root, "Relationship") {
      guard let id = attribute(node, "Id"), let type = attribute(node, "Type"),
        let target = attribute(node, "Target"), result[id] == nil
      else { throw XLSXError.invalidFile }
      if attribute(node, "TargetMode")?.lowercased() == "external" { continue }
      result[id] = DrawingRelation(type: type, target: target)
    }
    return result
  }

  private static func sheetPaths(in parts: [String: Data]) throws -> [String] {
    guard let workbook = parts["xl/workbook.xml"] else { throw XLSXError.invalidFile }
    let xml = try document(workbook)
    guard let root = xml.rootElement(), let sheets = first(root, "sheets") else {
      throw XLSXError.invalidFile
    }
    let relations = try relationships(for: "xl/workbook.xml", in: parts)
    return try children(sheets, "sheet").map { sheet in
      guard let id = attribute(sheet, "r:id"), let relation = relations[id],
        relation.type == relationNamespace + "/worksheet"
      else { throw XLSXError.invalidFile }
      let path = try resolveTarget(relation.target, relativeTo: "xl/workbook.xml")
      guard path.hasPrefix("xl/") else { throw XLSXError.invalidFile }
      return path
    }
  }

  private static func isOwnedDrawingPath(_ path: String) -> Bool {
    guard path.hasPrefix("xl/drawings/folio-"), path.hasSuffix(".xml") else { return false }
    return UUID(uuidString: String(path.dropFirst("xl/drawings/folio-".count).dropLast(4))) != nil
  }

  private static func drawingStem(_ path: String) -> String {
    String(path.dropFirst("xl/drawings/".count).dropLast(4))
  }

  private static func assetPath(_ drawingPath: String, object: SheetDrawing, chart: Bool) -> String
  {
    "xl/\(chart ? "charts" : "media")/\(drawingStem(drawingPath))-\(object.id.uuidString.lowercased()).\(chart ? "xml" : "png")"
  }

  private static func drawingXML(
    _ drawings: [SheetDrawing], path: String, sheet: Worksheet, includeAssets: Bool = true
  ) throws -> (Data, Data, [String: Data]) {
    let header = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
    var xml = """
      \(header)<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="\(relationNamespace)" xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart">
      """
    var rels = "\(header)<Relationships xmlns=\"\(packageRelations)\">"
    var assets: [String: Data] = [:]
    let values =
      includeAssets
        && drawings.contains(where: { if case .chart = $0.content { true } else { false } })
      ? SheetCalculator.calculate(sheet.cells) : [:]
    for (offset, drawing) in drawings.enumerated() {
      let number = offset + 1
      let id = "rId\(number)"
      let name = "Folio-\(drawing.id.uuidString.lowercased())"
      let x = Int64((drawing.frame.minX * drawingUnitsPerPixel).rounded())
      let y = Int64((drawing.frame.minY * drawingUnitsPerPixel).rounded())
      let width = Int64((drawing.frame.width * drawingUnitsPerPixel).rounded())
      let height = Int64((drawing.frame.height * drawingUnitsPerPixel).rounded())
      xml +=
        "<xdr:absoluteAnchor><xdr:pos x=\"\(x)\" y=\"\(y)\"/><xdr:ext cx=\"\(width)\" cy=\"\(height)\"/>"
      switch drawing.content {
      case .image(let png):
        let asset = assetPath(path, object: drawing, chart: false)
        if includeAssets { assets[asset] = png }
        rels +=
          "<Relationship Id=\"\(id)\" Type=\"\(imageType)\" Target=\"../media/\((asset as NSString).lastPathComponent)\"/>"
        xml += """
          <xdr:pic><xdr:nvPicPr><xdr:cNvPr id="\(number)" name="\(name)"/><xdr:cNvPicPr/></xdr:nvPicPr><xdr:blipFill><a:blip r:embed="\(id)"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="\(width)" cy="\(height)"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic>
          """
      case .shape(let shape):
        let geometry: String
        switch shape {
        case .rect, .textBox: geometry = "rect"
        case .roundRect: geometry = "roundRect"
        case .ellipse: geometry = "ellipse"
        case .triangle: geometry = "triangle"
        case .diamond: geometry = "diamond"
        case .line, .arrow: geometry = "line"
        }
        let kind = shape.rawValue
        let fill =
          drawing.fill.map { "<a:solidFill><a:srgbClr val=\"\(color($0))\"/></a:solidFill>" }
          ?? "<a:noFill/>"
        let stroke =
          drawing.stroke.map { "<a:solidFill><a:srgbClr val=\"\(color($0))\"/></a:solidFill>" }
          ?? "<a:noFill/>"
        let arrow = shape == .arrow ? "<a:tailEnd type=\"triangle\"/>" : ""
        let paragraphs = drawing.text.components(separatedBy: "\n").map {
          "<a:p><a:r><a:rPr sz=\"\(Int((drawing.fontSize * 100).rounded()))\"><a:solidFill><a:srgbClr val=\"\(color(drawing.textColor))\"/></a:solidFill></a:rPr><a:t xml:space=\"preserve\">\(escaped($0).replacingOccurrences(of: "\r", with: "&#13;"))</a:t></a:r></a:p>"
        }.joined()
        xml += """
          <xdr:sp><xdr:nvSpPr><xdr:cNvPr id="\(number)" name="\(name)" descr="\(kind)"/><xdr:cNvSpPr/></xdr:nvSpPr><xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="\(width)" cy="\(height)"/></a:xfrm><a:prstGeom prst="\(geometry)"><a:avLst/></a:prstGeom>\(fill)<a:ln w="\(Int64((drawing.lineWidth * 12_700).rounded()))">\(stroke)\(arrow)</a:ln></xdr:spPr><xdr:txBody><a:bodyPr/><a:lstStyle/>\(paragraphs)</xdr:txBody></xdr:sp>
          """
      case .chart(let chart):
        let asset = assetPath(path, object: drawing, chart: true)
        if includeAssets {
          assets[asset] = try chartXML(chart, title: drawing.text, sheet: sheet, values: values)
        }
        rels +=
          "<Relationship Id=\"\(id)\" Type=\"\(chartType)\" Target=\"../charts/\((asset as NSString).lastPathComponent)\"/>"
        xml += """
          <xdr:graphicFrame><xdr:nvGraphicFramePr><xdr:cNvPr id="\(number)" name="\(name)"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr><xdr:xfrm><a:off x="0" y="0"/><a:ext cx="\(width)" cy="\(height)"/></xdr:xfrm><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart"><c:chart r:id="\(id)"/></a:graphicData></a:graphic></xdr:graphicFrame>
          """
      }
      xml += "<xdr:clientData/></xdr:absoluteAnchor>"
    }
    xml += "</xdr:wsDr>"
    rels += "</Relationships>"
    return (Data(xml.utf8), Data(rels.utf8), assets)
  }

  private static func color(_ value: UInt32) -> String {
    String(format: "%06X", value)
  }

  private static func validDrawingText(_ text: String) -> Bool {
    text.unicodeScalars.allSatisfy {
      $0.value == 9 || $0.value == 10 || $0.value == 13 || (0x20...0xD7FF).contains($0.value)
        || (0xE000...0xFFFD).contains($0.value) || (0x10000...0x10FFFF).contains($0.value)
    }
  }

  private static func parseDrawing(
    _ bytes: Data, path: String, sheet: Worksheet, parts: [String: Data]
  ) throws -> [SheetDrawing] {
    let xml = try document(bytes)
    guard let root = xml.rootElement(), root.localName == "wsDr" else {
      throw XLSXError.invalidFile
    }
    let relations = try relationships(for: path, in: parts)
    var drawings: [SheetDrawing] = []
    for anchor in children(root, "absoluteAnchor") {
      guard let pos = first(anchor, "pos"), let ext = first(anchor, "ext"),
        let x = attribute(pos, "x").flatMap(Double.init),
        let y = attribute(pos, "y").flatMap(Double.init),
        let width = attribute(ext, "cx").flatMap(Double.init),
        let height = attribute(ext, "cy").flatMap(Double.init)
      else { throw XLSXError.invalidFile }
      let frame = CGRect(
        x: x / drawingUnitsPerPixel, y: y / drawingUnitsPerPixel,
        width: width / drawingUnitsPerPixel, height: height / drawingUnitsPerPixel)
      let content: SheetDrawing.Content
      let property: XMLElement
      var text = ""
      var fill: UInt32?
      var stroke: UInt32?
      var textColor: UInt32 = 0x222222
      var lineWidth = 1.5
      var fontSize = 14.0
      if let picture = first(anchor, "pic"), let nv = first(picture, "nvPicPr"),
        let cv = first(nv, "cNvPr"), let blipFill = first(picture, "blipFill"),
        let blip = first(blipFill, "blip"), let id = attribute(blip, "r:embed"),
        let relation = relations[id], relation.type == imageType,
        let image = parts[try resolveTarget(relation.target, relativeTo: path)]
      {
        property = cv
        content = .image(image)
      } else if let shape = first(anchor, "sp"), let nv = first(shape, "nvSpPr"),
        let cv = first(nv, "cNvPr"),
        let kind = attribute(cv, "descr").flatMap(SheetDrawing.Shape.init(rawValue:)),
        let spPr = first(shape, "spPr"), let line = first(spPr, "ln"),
        let lineSize = attribute(line, "w").flatMap(Double.init),
        let body = first(shape, "txBody")
      {
        property = cv
        content = .shape(kind)
        lineWidth = lineSize / 12_700
        fill = solidColor(spPr)
        stroke = solidColor(line)
        let paragraphs = children(body, "p")
        text = paragraphs.map(stringContents).joined(separator: "\n")
        if let paragraph = paragraphs.first, let run = first(paragraph, "r"),
          let rPr = first(run, "rPr"), let size = attribute(rPr, "sz").flatMap(Double.init),
          let value = solidColor(rPr)
        {
          fontSize = size / 100
          textColor = value
        } else {
          throw XLSXError.invalidFile
        }
      } else if let frameNode = first(anchor, "graphicFrame"),
        let nv = first(frameNode, "nvGraphicFramePr"), let cv = first(nv, "cNvPr"),
        let graphic = first(frameNode, "graphic"), let data = first(graphic, "graphicData"),
        let chartNode = first(data, "chart"), let id = attribute(chartNode, "r:id"),
        let relation = relations[id], relation.type == chartType,
        let bytes = parts[try resolveTarget(relation.target, relativeTo: path)]
      {
        property = cv
        let parsed = try readChart(bytes, sheetName: sheet.name)
        content = .chart(parsed.chart)
        text = parsed.title
      } else {
        throw XLSXError.unsupportedFile
      }
      guard let name = attribute(property, "name"), name.hasPrefix("Folio-"),
        let id = UUID(uuidString: String(name.dropFirst("Folio-".count)))
      else { throw XLSXError.unsupportedFile }
      let drawing = SheetDrawing(
        id: id, content: content, frame: frame, text: text, fill: fill, stroke: stroke,
        textColor: textColor, lineWidth: lineWidth, fontSize: fontSize)
      guard drawing.isValid else { throw XLSXError.unsupportedFile }
      drawings.append(drawing)
    }
    let expected = try drawingXML(drawings, path: path, sheet: sheet, includeAssets: false)
    guard try sameDrawingXML(xml, document(expected.0)),
      let actualRels = parts[relationshipFile(for: path)],
      try sameDrawingXML(document(actualRels), document(expected.1))
    else { throw XLSXError.unsupportedFile }
    return drawings
  }

  private static func solidColor(_ parent: XMLElement) -> UInt32? {
    guard let fill = first(parent, "solidFill"), let value = first(fill, "srgbClr"),
      let string = attribute(value, "val")
    else { return nil }
    return UInt32(string, radix: 16)
  }

  static func sameDrawingXML(_ original: XMLDocument, _ generated: XMLDocument) -> Bool {
    func labelsMatch(_ lhs: [XMLNode]?, _ rhs: [XMLNode]?) -> Bool {
      let a = lhs ?? []
      let b = rhs ?? []
      guard a.count == b.count else { return false }
      return a.allSatisfy { item in
        b.contains { other in
          item.name == other.name && item.uri == other.uri
            && (item.stringValue ?? "").utf8.elementsEqual((other.stringValue ?? "").utf8)
        }
      }
    }
    func nodesMatch(_ lhs: XMLNode, _ rhs: XMLNode) -> Bool {
      guard lhs.kind == rhs.kind, lhs.name == rhs.name, lhs.uri == rhs.uri else { return false }
      if lhs.kind == .text {
        return (lhs.stringValue ?? "").utf8.elementsEqual((rhs.stringValue ?? "").utf8)
      }
      if let a = lhs as? XMLElement, let b = rhs as? XMLElement {
        guard labelsMatch(a.attributes, b.attributes), labelsMatch(a.namespaces, b.namespaces)
        else {
          return false
        }
      } else if lhs.kind != .document {
        return false
      }
      func contents(_ node: XMLNode) -> [XMLNode] {
        let children = node.children ?? []
        guard children.contains(where: { $0.kind == .element }) else { return children }
        return children.filter {
          $0.kind != .text
            || !($0.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
      }
      let a = contents(lhs)
      let b = contents(rhs)
      return a.count == b.count && zip(a, b).allSatisfy { nodesMatch($0, $1) }
    }
    return nodesMatch(original, generated)
  }

  static func writeDrawing(
    _ sheet: Worksheet, originalName: String?, sheetPath: String, parts: inout [String: Data]
  ) throws {
    guard let sheetBytes = parts[sheetPath], let typesBytes = parts["[Content_Types].xml"] else {
      throw XLSXError.invalidFile
    }
    let sheetXML = try document(sheetBytes)
    let typesXML = try document(typesBytes)
    guard let sheetRoot = sheetXML.rootElement(), let typesRoot = typesXML.rootElement() else {
      throw XLSXError.invalidFile
    }
    let relPath = relationshipFile(for: sheetPath)
    let relXML: XMLDocument
    if let bytes = parts[relPath] {
      relXML = try document(bytes)
    } else {
      relXML = try document(Data("<Relationships xmlns=\"\(packageRelations)\"/>".utf8))
    }
    guard let relRoot = relXML.rootElement(), relRoot.localName == "Relationships" else {
      throw XLSXError.invalidFile
    }
    var oldParts: Set<String> = []
    if let oldPath = sheet.drawingPartPath {
      var originalSheet = sheet
      originalSheet.name = originalName ?? sheet.name
      guard isOwnedDrawingPath(oldPath), let oldBytes = parts[oldPath],
        (try? parseDrawing(oldBytes, path: oldPath, sheet: originalSheet, parts: parts)) != nil,
        let drawingNode = children(sheetRoot, "drawing").only,
        let id = attribute(drawingNode, "r:id"),
        let relationNode = children(relRoot, "Relationship").first(where: {
          attribute($0, "Id") == id
        }),
        attribute(relationNode, "Type") == drawingType,
        let target = attribute(relationNode, "Target"),
        try resolveTarget(target, relativeTo: sheetPath) == oldPath
      else { throw XLSXError.unsupportedEdit }
      let oldRelations = try relationships(for: oldPath, in: parts)
      oldParts.insert(oldPath)
      oldParts.insert(relationshipFile(for: oldPath))
      for relation in oldRelations.values {
        oldParts.insert(try resolveTarget(relation.target, relativeTo: oldPath))
      }
      try ensureNotReferenced(
        oldParts, excluding: [relPath, relationshipFile(for: oldPath)], parts: parts)
      drawingNode.detach()
      relationNode.detach()
      for path in oldParts { parts[path] = nil }
      for node in children(typesRoot, "Override") {
        if let name = attribute(node, "PartName"), oldParts.contains(String(name.dropFirst())) {
          node.detach()
        }
      }
    } else {
      guard children(sheetRoot, "drawing").isEmpty else { throw XLSXError.unsupportedEdit }
    }
    if !sheet.drawings.isEmpty {
      let drawingPath = "xl/drawings/folio-\(UUID().uuidString.lowercased()).xml"
      let rendered = try drawingXML(sheet.drawings, path: drawingPath, sheet: sheet)
      guard parts[drawingPath] == nil, parts[relationshipFile(for: drawingPath)] == nil,
        rendered.2.keys.allSatisfy({ parts[$0] == nil })
      else { throw XLSXError.unsupportedEdit }
      let existingIDs = Set(children(relRoot, "Relationship").compactMap { attribute($0, "Id") })
      var number = 1
      while existingIDs.contains("rId\(number)") { number += 1 }
      let relationID = "rId\(number)"
      let relationship = XMLElement(name: "Relationship")
      relationship.addAttribute(
        XMLNode.attribute(withName: "Id", stringValue: relationID) as! XMLNode)
      relationship.addAttribute(
        XMLNode.attribute(withName: "Type", stringValue: drawingType) as! XMLNode)
      relationship.addAttribute(
        XMLNode.attribute(withName: "Target", stringValue: "/" + drawingPath) as! XMLNode)
      relRoot.addChild(relationship)
      if let existing = sheetRoot.namespaces?.first(where: { $0.name == "r" }) {
        guard existing.stringValue == relationNamespace else { throw XLSXError.unsupportedEdit }
      } else {
        sheetRoot.addNamespace(
          XMLNode.namespace(withName: "r", stringValue: relationNamespace) as! XMLNode)
      }
      let drawing = XMLElement(name: "drawing")
      drawing.addAttribute(XMLNode.attribute(withName: "r:id", stringValue: relationID) as! XMLNode)
      let following: Set<String> = [
        "legacyDrawing", "legacyDrawingHF", "picture", "oleObjects", "controls", "webPublishItems",
        "tableParts", "extLst",
      ]
      let position =
        (sheetRoot.children ?? []).firstIndex {
          ($0 as? XMLElement).map { following.contains($0.localName ?? "") } ?? false
        } ?? (sheetRoot.children?.count ?? 0)
      sheetRoot.insertChild(drawing, at: position)
      parts[drawingPath] = rendered.0
      parts[relationshipFile(for: drawingPath)] = rendered.1
      for (path, data) in rendered.2 { parts[path] = data }
      addOverride(typesRoot, path: drawingPath, type: drawingContentType)
      for path in rendered.2.keys where path.hasSuffix(".xml") {
        addOverride(typesRoot, path: path, type: chartContentType)
      }
      if rendered.2.keys.contains(where: { $0.hasSuffix(".png") }) {
        let png = children(typesRoot, "Default").first {
          attribute($0, "Extension")?.lowercased() == "png"
        }
        if let png {
          guard attribute(png, "ContentType") == "image/png" else {
            throw XLSXError.unsupportedEdit
          }
        } else {
          let node = XMLElement(name: "Default")
          node.addAttribute(
            XMLNode.attribute(withName: "Extension", stringValue: "png") as! XMLNode)
          node.addAttribute(
            XMLNode.attribute(withName: "ContentType", stringValue: "image/png") as! XMLNode)
          typesRoot.addChild(node)
        }
      }
    }
    parts[sheetPath] = sheetXML.xmlData(options: [.nodePreserveAll])
    parts[relPath] = relXML.xmlData(options: [.nodePreserveAll])
    parts["[Content_Types].xml"] = typesXML.xmlData(options: [.nodePreserveAll])
  }

  private static func addOverride(_ root: XMLElement, path: String, type: String) {
    let node = XMLElement(name: "Override")
    node.addAttribute(XMLNode.attribute(withName: "PartName", stringValue: "/" + path) as! XMLNode)
    node.addAttribute(XMLNode.attribute(withName: "ContentType", stringValue: type) as! XMLNode)
    root.addChild(node)
  }

  static func ensureNotReferenced(
    _ paths: Set<String>, excluding excluded: Set<String>, parts: [String: Data]
  ) throws {
    for (relPath, bytes) in parts where relPath.hasSuffix(".rels") && !excluded.contains(relPath) {
      let owner: String
      if relPath == "_rels/.rels" {
        owner = "[Content_Types].xml"
      } else if let marker = relPath.range(of: "/_rels/") {
        owner =
          String(relPath[..<marker.lowerBound]) + "/"
          + String(relPath[marker.upperBound...].dropLast(".rels".count))
      } else {
        continue
      }
      let xml = try document(bytes)
      guard let root = xml.rootElement() else { throw XLSXError.invalidFile }
      for relation in children(root, "Relationship") {
        if attribute(relation, "TargetMode")?.lowercased() == "external" { continue }
        guard let target = attribute(relation, "Target") else { throw XLSXError.invalidFile }
        let path = try resolveTarget(target, relativeTo: owner)
        guard !paths.contains(path) else { throw XLSXError.unsupportedEdit }
      }
    }
  }
}

extension Array {
  fileprivate var only: Element? { count == 1 ? first : nil }
}
