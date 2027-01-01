import Foundation

public struct AttachmentLookup: Sendable {
  public private(set) var scanID = UUID()
  private var files = [String: String]()
  private var paths = [String: String]()

  public init() {}

  mutating func insert(_ path: String) {
    let key = (path as NSString).lastPathComponent.searchForm
    files[key] = files[key] == nil ? path : ""
    if path.isWebPagePath {
      let pathKey = path.searchForm
      paths[pathKey] = paths[pathKey] == nil ? path : ""
    }
  }

  public mutating func applyFolderMove(_ move: VaultMove) {
    guard move.isDirectory else { return }
    scanID = UUID()
    files = files.mapValues(move.relocated)
    paths = Dictionary(
      paths.values.filter { !$0.isEmpty }.map {
        (move.relocated($0).searchForm, move.relocated($0))
      },
      uniquingKeysWith: { _, _ in "" })
  }

  public func uniquePath(named name: String) -> String? {
    guard !name.isEmpty, let match = files[name.searchForm], !match.isEmpty else { return nil }
    return match
  }

  public func path(matching path: String) -> String? {
    guard let match = paths[path.searchForm], !match.isEmpty else { return nil }
    return match
  }
}

public struct WorkbookFile: Sendable {
  public let path: String
  public let bytes: Data
  public let version: String
  public let modified: Date
  public let created: Date
}

public enum VaultFileKind: CaseIterable, Sendable {
  case markdown, workbook, webPage, pdf, json, csv, xls

  public var extensions: [String] {
    switch self {
    case .markdown: ["md"]
    case .workbook: ["xlsx"]
    case .webPage: ["html", "htm"]
    case .pdf: ["pdf"]
    case .json: ["json"]
    case .csv: ["csv"]
    case .xls: ["xls"]
    }
  }

  public var primaryExtension: String { extensions[0] }

  public init?(fileExtension: String) {
    guard let kind = Self.byExtension[fileExtension.lowercased()] else { return nil }
    self = kind
  }

  private static let byExtension: [String: VaultFileKind] = Dictionary(
    uniqueKeysWithValues: allCases.flatMap { kind in
      kind.extensions.map { ($0, kind) }
    })
}

extension String {
  public var vaultFileKind: VaultFileKind? {
    let file = (self as NSString).lastPathComponent
    guard !file.hasPrefix("~$") else { return nil }
    return VaultFileKind(fileExtension: (file as NSString).pathExtension)
  }

  public var isWorkbookPath: Bool {
    vaultFileKind == .workbook
  }

  public var isWebPagePath: Bool {
    vaultFileKind == .webPage
  }

  public var isPDFPath: Bool {
    vaultFileKind == .pdf
  }

  /// Files that open as their own document without being Markdown notes.
  public var isOtherDocumentPath: Bool {
    switch vaultFileKind {
    case .workbook, .webPage, .pdf, .json, .csv, .xls: true
    default: false
    }
  }

  /// Browsers save a page's parts in a "_files" folder. `folder` is Obsidian's attachment folder:
  /// a vault path, or "./name" for a folder beside each note.
  func isInAttachmentFolder(folder: String?) -> Bool {
    let folders = split(separator: "/").dropLast()
    if folders.contains(where: { $0.hasSuffix("_files") || $0.hasSuffix(".files") }) { return true }
    guard let folder else { return false }
    let name = folder.precomposedStringWithCanonicalMapping
      .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    if name.hasPrefix("./") {
      let nested = name.dropFirst(2)
      return !nested.isEmpty && ("/" + folders.joined(separator: "/") + "/").contains("/\(nested)/")
    }
    return !name.isEmpty && name != "." && hasPrefix(name + "/")
  }
}
