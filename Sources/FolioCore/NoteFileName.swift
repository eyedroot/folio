import Foundation

extension VaultDocument {
  public func relocated(to path: String) -> VaultDocument {
    VaultDocument(
      path: path, text: text, version: version, modified: modified, created: created, size: size)
  }
}

extension Vault {
  /// Gives a note the file name of its new title. Returns nil when the file has a name of its own,
  /// the title stayed the same or the note has no title now.
  public static func fileStem(
    _ path: String, matching old: String, changedTo new: String
  ) -> String? {
    let previous = NoteMetadata.newFileStem(from: old).precomposedStringWithCanonicalMapping
    let current = path.noteStem.precomposedStringWithCanonicalMapping
    guard let next = NoteMetadata.fileStem(forTitleOf: new)?.precomposedStringWithCanonicalMapping,
      next != previous, current.hasPrefix(previous)
    else { return nil }
    let number = current.dropFirst(previous.count)
    guard number.isEmpty || number.wholeMatch(of: /\ [0-9]{1,4}/) != nil else { return nil }
    return next
  }

  /// Adds a number when another file has the name already.
  public func renameNote(_ path: String, toStem stem: String) throws -> VaultMove? {
    let folder = (path as NSString).deletingLastPathComponent
    for number in 1...1000 {
      let name = stem + (number == 1 ? "" : " \(number)") + "." + (path as NSString).pathExtension
      let destination = folder.isEmpty ? name : folder + "/" + name
      if destination == path.precomposedStringWithCanonicalMapping { return nil }
      do { return try move(path, to: destination) } catch VaultError.exists { continue }
    }
    throw VaultError.exists
  }
}
