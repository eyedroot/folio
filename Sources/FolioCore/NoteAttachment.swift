import Foundation

public enum NoteAttachment {
  public static let imageTypes: Set<String> = [
    "jpg", "jpeg", "png", "webp", "gif", "heic", "tiff", "avif",
  ]

  private static let destinationCharacters = CharacterSet(
    charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/")

  fileprivate static func validateFilename(_ filename: String) throws {
    guard !filename.isEmpty, filename != ".", filename != "..", !filename.hasPrefix("."),
      !filename.contains("/"), !filename.contains("\\"), !filename.contains(":"),
      filename.rangeOfCharacter(from: .controlCharacters) == nil,
      (filename as NSString).pathExtension.lowercased() != "md"
    else { throw VaultError.invalidPath }
  }

  fileprivate static func link(filename: String, destination: String) -> String {
    let label = filename.replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "[", with: "\\[")
      .replacingOccurrences(of: "]", with: "\\]")
    let encoded =
      destination.addingPercentEncoding(withAllowedCharacters: destinationCharacters)
      ?? destination
    let image = imageTypes.contains((filename as NSString).pathExtension.lowercased())
    return (image ? "!" : "") + "[\(label)](\(encoded))"
  }
}

package struct RemoteImageTarget: Equatable, Sendable {
  package let url: URL

  package init?(_ target: String) {
    guard target.prefix(8).lowercased() == "https://" else { return nil }
    let address = String(target.prefix { $0 != "|" })
    guard let url = URL(string: address), let host = url.host, !host.isEmpty,
      url.user == nil, url.password == nil
    else { return nil }
    self.url = url
  }

  static func isDirectImage(_ text: String) -> Bool {
    guard let target = RemoteImageTarget(text),
      NoteAttachment.imageTypes.contains(target.url.pathExtension.lowercased()),
      !text.contains(where: { $0.isWhitespace || "|<>".contains($0) })
    else { return false }
    return true
  }

  package static func pastedMarkdown(_ text: String) -> String? {
    let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard isDirectImage(address) else { return nil }
    return markdown(address)
  }

  package static func imageMarkdown(_ text: String) -> String? {
    let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !address.contains(where: { $0.isWhitespace || $0.isNewline || "|<>\\".contains($0) }),
      RemoteImageTarget(address) != nil
    else { return nil }
    return markdown(address)
  }

  private static func markdown(_ address: String) -> String {
    // CommonMark decodes character references even inside an angle-bracket destination.
    let destination = address.replacingOccurrences(
      of: #"&(?=(?:[a-zA-Z][a-zA-Z0-9]*|#[0-9]+|#[xX][0-9a-fA-F]+);)"#,
      with: "&amp;", options: .regularExpression)
    return "![](<\(destination)>)"
  }
}

extension Vault {
  public func importAttachment(from source: URL, into folder: String) throws -> String {
    guard source.isFileURL else { throw VaultError.invalidPath }
    let url = source.standardizedFileURL
    let filename = url.lastPathComponent.precomposedStringWithCanonicalMapping
    try NoteAttachment.validateFilename(filename)
    let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
    guard values.isRegularFile == true, values.isSymbolicLink != true else {
      throw VaultError.invalidPath
    }
    try validateAttachmentFolder(folder)

    let base = root.standardizedFileURL.path.precomposedStringWithCanonicalMapping
    let prefix = base.hasSuffix("/") ? base : base + "/"
    let sourcePath = url.path.precomposedStringWithCanonicalMapping
    if sourcePath.hasPrefix(prefix) {
      let path = String(sourcePath.dropFirst(prefix.count))
      let checked = try validateAttachmentPath(path)
      guard (try checked.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else {
        throw VaultError.invalidPath
      }
      return NoteAttachment.link(
        filename: filename, destination: relativeAttachment(path, from: folder))
    }
    return try importAttachment(
      data: Data(contentsOf: url, options: .mappedIfSafe), filename: filename, into: folder)
  }

  public func importAttachment(data: Data, filename: String, into folder: String) throws -> String {
    let filename = filename.precomposedStringWithCanonicalMapping
    try NoteAttachment.validateFilename(filename)
    try validateAttachmentFolder(folder)
    let destination = try attachmentDestination(from: folder)
    let ext = (filename as NSString).pathExtension
    let stem = (filename as NSString).deletingPathExtension
    for index in 1...1000 {
      let name = stem + (index == 1 ? "" : " \(index)") + (ext.isEmpty ? "" : "." + ext)
      let path = destination.isEmpty ? name : destination + "/" + name
      // Skip known collisions before writing the bytes. The exclusive rename still resolves races.
      if FileManager.default.fileExists(atPath: try validateAttachmentPath(path).path) { continue }
      do {
        _ = try addAttachment(path, data: data)
        return NoteAttachment.link(
          filename: name, destination: relativeAttachment(path, from: folder))
      } catch VaultError.exists { continue }
    }
    throw VaultError.exists
  }

  private func attachmentDestination(from folder: String) throws -> String {
    guard var setting = attachmentFolderSetting(), !setting.isEmpty else { return folder }
    if setting == "/" { return "" }
    if setting.hasSuffix("/") { setting.removeLast() }
    if setting == "." { return folder }

    let destination: String
    if setting.hasPrefix("./") {
      let relative = String(setting.dropFirst(2))
      destination = folder.isEmpty ? relative : folder + "/" + relative
    } else {
      destination = setting
    }
    let normalized = destination.precomposedStringWithCanonicalMapping
    guard !normalized.contains("\\"), !normalized.contains(":"),
      normalized.rangeOfCharacter(from: .controlCharacters) == nil
    else { throw VaultError.invalidPath }
    let parts = try components(normalized)
    var path = ""
    for part in parts {
      path = path.isEmpty ? part : path + "/" + part
      let url = try validateAttachmentPath(path)
      if !FileManager.default.fileExists(atPath: url.path) {
        do { try createFolder(path) } catch VaultError.exists {}
      }
      try validateAttachmentFolder(path)
    }
    return normalized
  }

  private func validateAttachmentFolder(_ folder: String) throws {
    guard !folder.hasPrefix("/"), !folder.hasSuffix("/"), !folder.contains("\u{0}") else {
      throw VaultError.invalidPath
    }
    if !folder.isEmpty {
      let directory = try validateAttachmentPath(folder)
      guard try directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
        throw VaultError.invalidPath
      }
    }
  }

  private func relativeAttachment(_ path: String, from folder: String) -> String {
    let from = folder.split(separator: "/").map(String.init)
    let to = path.split(separator: "/").map(String.init)
    var common = 0
    while common < from.count && common < to.count && from[common] == to[common] { common += 1 }
    return (Array(repeating: "..", count: from.count - common) + to.dropFirst(common)).joined(
      separator: "/")
  }
}
