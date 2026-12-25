import Foundation

public struct AttachmentLookup: Sendable {
  private var files = [String: String]()

  public init() {}

  mutating func insert(_ path: String) {
    let key = (path as NSString).lastPathComponent.searchForm
    files[key] = files[key] == nil ? path : ""
  }

  public func uniquePath(named name: String) -> String? {
    guard !name.isEmpty, let match = files[name.searchForm], !match.isEmpty else { return nil }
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

extension String {
  public var isWorkbookPath: Bool {
    let file = (self as NSString).lastPathComponent
    return !file.hasPrefix("~$") && file.lowercased().hasSuffix(".xlsx")
  }

  public var isWebPagePath: Bool {
    ["html", "htm"].contains((self as NSString).pathExtension.lowercased())
  }

  /// Files that open as their own document without being Markdown notes.
  public var isOtherDocumentPath: Bool { isWorkbookPath || isWebPagePath }

  /// Browsers save a page's parts in a "_files" folder. `folder` is Obsidian's attachment folder:
  /// a vault path, or "./name" for a folder beside each note.
  func isAttachedWebPage(folder: String?) -> Bool {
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
