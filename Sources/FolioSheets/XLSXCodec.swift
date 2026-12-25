import FolioStrings
import Foundation
import ZIPFoundation

public enum XLSXError: Error, LocalizedError {
  case invalidFile, unsupportedFile, tooLarge, unsupportedEdit

  public var errorDescription: String? {
    switch self {
    case .invalidFile: L("This is not a valid Excel file.")
    case .unsupportedFile: L("This Excel file is not supported.")
    case .tooLarge: L("The Excel file is too large.")
    case .unsupportedEdit: L("This part of the Excel file cannot be changed safely.")
    }
  }
}

public enum XLSXCodec {
  static let mainNamespace = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
  static let relationNamespace =
    "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
  static let maxArchiveBytes = 80 * 1024 * 1024
  static let maxEntryBytes: UInt64 = 32 * 1024 * 1024
  static let maxTotalBytes: UInt64 = 128 * 1024 * 1024
  static let maxEntries = 4_000
  static let maxCells = 500_000

  public static func decode(_ data: Data) throws -> Workbook {
    let parts = try readArchive(data)
    guard let workbookData = parts["xl/workbook.xml"],
      let relationsData = parts["xl/_rels/workbook.xml.rels"]
    else { throw XLSXError.invalidFile }
    let workbook = try document(workbookData)
    let relations = try document(relationsData)
    guard let root = workbook.rootElement(), root.localName == "workbook",
      let sheetsElement = first(root, "sheets"), let relationRoot = relations.rootElement()
    else { throw XLSXError.invalidFile }
    var targets: [String: String] = [:]
    for relation in children(relationRoot, "Relationship") {
      guard attribute(relation, "TargetMode")?.lowercased() != "external" else { continue }
      guard let id = attribute(relation, "Id"), let target = attribute(relation, "Target"),
        let type = attribute(relation, "Type"), type.hasSuffix("/worksheet")
      else { continue }
      guard targets[id] == nil else { throw XLSXError.invalidFile }
      targets[id] = try relationshipPath(target)
    }
    let shared = try parts["xl/sharedStrings.xml"].map(readSharedStrings) ?? []
    var result = Workbook(sheets: [])
    result.parts = parts
    result.usesFolioStyles = try parts["xl/styles.xml"].map(isFolioStyles) ?? false
    for node in children(sheetsElement, "sheet") {
      guard let name = attribute(node, "name"), validSheetName(name),
        let id = attribute(node, "r:id") ?? attribute(node, "id"),
        let path = targets[id], let xml = parts[path]
      else { throw XLSXError.unsupportedFile }
      var sheet = try readSheet(xml, shared: shared)
      sheet.name = name
      sheet.partPath = path
      result.sheets.append(sheet)
    }
    result.originalSheetNames = result.sheets.map(\.name)
    result.originalSheetPaths = result.sheets.map(\.partPath)
    result.originalUsesFolioStyles = result.usesFolioStyles
    guard !result.sheets.isEmpty, result.sheets.count <= 256,
      Set(result.sheets.map { $0.name.lowercased() }).count == result.sheets.count
    else { throw XLSXError.invalidFile }
    return result
  }

  public static func encode(_ book: Workbook) throws -> Data {
    guard !book.sheets.isEmpty, book.sheets.count <= 256,
      book.sheets.allSatisfy({ validSheetName($0.name) }),
      Set(book.sheets.map { $0.name.lowercased() }).count == book.sheets.count
    else { throw XLSXError.unsupportedEdit }
    var parts = book.parts
    if parts.isEmpty {
      parts = try createParts(book)
    } else {
      let originalCount = book.originalSheetNames.count
      guard originalCount > 0, originalCount == book.originalSheetPaths.count,
        book.sheets.count >= originalCount, book.originalUsesFolioStyles == book.usesFolioStyles,
        book.sheets.prefix(originalCount).map(\.name) == book.originalSheetNames,
        book.sheets.prefix(originalCount).map(\.partPath) == book.originalSheetPaths
      else { throw XLSXError.unsupportedEdit }
      var changed = false
      for sheet in book.sheets.prefix(originalCount) {
        if book.usesFolioStyles {
          guard sheet.styles.values.allSatisfy({ (0..<SheetFormat.count).contains($0) }) else {
            throw XLSXError.unsupportedEdit
          }
        } else {
          guard sheet.styles == sheet.originalStyles else { throw XLSXError.unsupportedEdit }
        }
        if sheet.cells != sheet.originalCells || sheet.styles != sheet.originalStyles
          || sheet.columnWidths != sheet.originalColumnWidths
        {
          guard let source = parts[sheet.partPath] else { throw XLSXError.invalidFile }
          parts[sheet.partPath] = try updateSheet(
            source, sheet: sheet, usesFolioStyles: book.usesFolioStyles)
          changed = true
        }
      }
      if book.sheets.count > originalCount {
        guard book.usesFolioStyles else { throw XLSXError.unsupportedEdit }
        try appendSheets(Array(book.sheets.dropFirst(originalCount)), parts: &parts)
        changed = true
      }
      if changed, let originalWorkbook = parts["xl/workbook.xml"] {
        parts["xl/workbook.xml"] = try requireRecalculation(originalWorkbook)
      }
    }
    return try writeArchive(parts)
  }

  static func readArchive(_ data: Data) throws -> [String: Data] {
    guard data.count <= maxArchiveBytes else { throw XLSXError.tooLarge }
    let zip: Archive
    do { zip = try Archive(data: data, accessMode: .read) } catch { throw XLSXError.invalidFile }
    var result: [String: Data] = [:]
    var total: UInt64 = 0
    var count = 0
    for entry in zip {
      count += 1
      guard count <= maxEntries, entry.uncompressedSize <= maxEntryBytes,
        total <= maxTotalBytes - entry.uncompressedSize
      else { throw XLSXError.tooLarge }
      total += entry.uncompressedSize
      let path = entry.path
      guard validArchivePath(path, directory: entry.type == .directory) else {
        throw XLSXError.invalidFile
      }
      if entry.type == .directory { continue }
      guard entry.type == .file, result[path] == nil else { throw XLSXError.invalidFile }
      let lower = path.lowercased()
      guard !lower.hasSuffix("vbaproject.bin"), !lower.hasPrefix("xl/externallinks/"),
        !lower.hasSuffix(".exe"), !lower.hasSuffix(".dll")
      else { throw XLSXError.unsupportedFile }
      var bytes = Data()
      do {
        _ = try zip.extract(entry) { chunk in
          guard bytes.count <= Int(maxEntryBytes) - chunk.count else { throw XLSXError.tooLarge }
          bytes.append(chunk)
        }
      } catch { throw XLSXError.invalidFile }
      guard UInt64(bytes.count) == entry.uncompressedSize else { throw XLSXError.invalidFile }
      result[path] = bytes
    }
    return result
  }

  static func writeArchive(_ parts: [String: Data]) throws -> Data {
    guard parts.count <= maxEntries else { throw XLSXError.tooLarge }
    let zip = try Archive(accessMode: .create)
    var total: UInt64 = 0
    for (path, bytes) in parts.sorted(by: { $0.key < $1.key }) {
      guard validArchivePath(path, directory: false) else { throw XLSXError.invalidFile }
      guard bytes.count <= maxEntryBytes, total <= maxTotalBytes - UInt64(bytes.count) else {
        throw XLSXError.tooLarge
      }
      total += UInt64(bytes.count)
      try zip.addEntry(
        with: path, type: .file, uncompressedSize: Int64(bytes.count),
        compressionMethod: .deflate
      ) { position, size in
        bytes.subdata(in: Int(position)..<(Int(position) + size))
      }
    }
    guard let data = zip.data, data.count <= maxArchiveBytes else { throw XLSXError.tooLarge }
    return data
  }

  static func validArchivePath(_ path: String, directory: Bool) -> Bool {
    guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\"),
      !path.contains("\u{0}"), path.utf8.count <= 1024
    else { return false }
    let parts = path.split(separator: "/", omittingEmptySubsequences: false)
    return parts.enumerated().allSatisfy { index, part in
      if directory && index == parts.count - 1 { return part.isEmpty }
      return !part.isEmpty && part != "." && part != ".." && !part.contains(":")
    }
  }

  static func relationshipPath(_ target: String) throws -> String {
    guard let decoded = target.removingPercentEncoding, !decoded.contains("\\"),
      !decoded.contains(":"), !decoded.contains("#"), !decoded.contains("?")
    else { throw XLSXError.invalidFile }
    var components: [String] = decoded.hasPrefix("/") ? [] : ["xl"]
    for part in decoded.split(separator: "/") {
      if part == "." { continue }
      if part == ".." {
        guard !components.isEmpty else { throw XLSXError.invalidFile }
        components.removeLast()
      } else {
        components.append(String(part))
      }
    }
    let path = components.joined(separator: "/")
    guard path.hasPrefix("xl/"), validArchivePath(path, directory: false) else {
      throw XLSXError.invalidFile
    }
    return path
  }

  static func document(_ data: Data) throws -> XMLDocument {
    guard data.count <= Int(maxEntryBytes), let string = String(data: data, encoding: .utf8) else {
      throw XLSXError.invalidFile
    }
    let upper = string.uppercased()
    guard !upper.contains("<!DOCTYPE"), !upper.contains("<!ENTITY") else {
      throw XLSXError.invalidFile
    }
    do {
      return try XMLDocument(
        data: data, options: [.nodePreserveAll, .nodeLoadExternalEntitiesNever])
    } catch { throw XLSXError.invalidFile }
  }

  static func children(_ element: XMLElement, _ name: String) -> [XMLElement] {
    (element.children ?? []).compactMap { $0 as? XMLElement }.filter { $0.localName == name }
  }
  static func first(_ element: XMLElement, _ name: String) -> XMLElement? {
    children(element, name).first
  }
  static func attribute(_ element: XMLElement, _ name: String) -> String? {
    element.attribute(forName: name)?.stringValue
      ?? element.attributes?.first(where: { $0.localName == name })?.stringValue
  }
  static func validSheetName(_ name: String) -> Bool {
    !name.isEmpty && name.utf16.count <= 31 && !name.hasPrefix("'") && !name.hasSuffix("'")
      && name.rangeOfCharacter(
        from: CharacterSet(charactersIn: "[]:*?/\\").union(.controlCharacters)) == nil
  }
}
