import CryptoKit
import Darwin
import Foundation

public struct NoteHistory: Sendable {
  public struct Entry: Identifiable, Sendable, Hashable {
    public let id: String
    public let date: Date
    public let size: Int
  }

  public static let defaultLimit = 20
  public static let limitRange = 1...999
  public static let defaultInterval = 5
  /// Minutes between revisions while the user keeps typing. Zero records every save.
  public static let intervals = [0, 1, 5, 10, 30, 60]
  public static var standard: NoteHistory {
    NoteHistory(directory: URL.applicationSupportDirectory.appending(path: "Folio/History"))
  }

  public let directory: URL

  public init(directory: URL) {
    self.directory = directory.standardizedFileURL.resolvingSymlinksInPath()
  }

  public func limit() throws -> Int {
    guard FileManager.default.fileExists(atPath: directory.path) else { return Self.defaultLimit }
    return try locked(create: false) { try readLimit($0) }
  }

  public func interval() throws -> Int {
    guard FileManager.default.fileExists(atPath: directory.path) else {
      return Self.defaultInterval
    }
    return try locked(create: false) { try readInterval($0) }
  }

  public func setInterval(_ minutes: Int) throws {
    guard Self.intervals.contains(minutes) else { throw VaultError.invalidPath }
    try locked(create: true) { try replace("interval", with: minutes, in: $0) }
  }

  public func setLimit(_ count: Int) throws {
    guard Self.limitRange.contains(count) else { throw VaultError.invalidPath }
    try locked(create: true) { root in
      try replace("limit", with: count, in: root)
      for vaultName in try names(root) where isDigest(vaultName) {
        guard let vault = try child(root, vaultName, create: false) else { continue }
        for noteName in try names(vault) where isDigest(noteName) {
          guard let note = try child(vault, noteName, create: false) else { continue }
          try prune(note, limit: count)
        }
      }
    }
  }

  public func entries(vault: Vault, path: String) throws -> [Entry] {
    try validate(vault: vault, path: path)
    guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
    return try locked(create: false) { root in
      let noteID = digest(path.precomposedStringWithCanonicalMapping)
      guard let group = try child(root, vault.identifier, create: false),
        let note = try child(group, noteID, create: false)
      else { return [] }
      return try versions(note).map { item in
        Entry(
          id: vault.identifier + "/" + noteID + "/" + item.name, date: item.date, size: item.size)
      }
    }
  }

  public func bytes(for entry: Entry) throws -> Data {
    try locked(create: false) { root in
      let parts = entry.id.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
      guard parts.count == 3, isDigest(parts[0]), isDigest(parts[1]), revisionDate(parts[2]) != nil
      else { throw VaultError.invalidPath }
      guard let group = try child(root, parts[0], create: false),
        let note = try child(group, parts[1], create: false),
        let bytes = try read(note, name: parts[2])
      else { throw VaultError.notFound }
      return bytes
    }
  }

  public func text(for entry: Entry) throws -> String {
    let bytes = try bytes(for: entry)
    let utf8 = bytes.starts(with: [0xef, 0xbb, 0xbf]) ? bytes.dropFirst(3) : bytes[...]
    guard let text = String(data: Data(utf8), encoding: .utf8) else {
      throw VaultError.unsupportedEncoding
    }
    return text
  }

  /// With `continuing`, a recent revision already holds the text from before this stretch of
  /// typing, so only a large removal adds another one.
  func recordBeforeSave(
    vault: Vault, path: String, bytes: Data, updated: Data, continuing: Bool,
    write: () throws -> Void
  ) throws {
    try validate(vault: vault, path: path)
    try locked(create: true) { root in
      let count = try readLimit(root)
      guard let group = try child(root, vault.identifier, create: true),
        let note = try child(
          group, digest(path.precomposedStringWithCanonicalMapping), create: true)
      else { throw VaultError.invalidPath }
      let removed = bytes.count - updated.count
      if continuing, removed <= min(bytes.count / 4, 1000), let last = try versions(note).first {
        let age = Date().timeIntervalSince(last.date)
        if age >= 0, age < Double(try readInterval(root)) * 60 { return try write() }
      }
      let micros = UInt64(max(0, Date().timeIntervalSince1970) * 1_000_000)
      let name =
        String(format: "%020llu", micros) + "-" + UUID().uuidString.lowercased()
        + (path.isWorkbookPath ? ".xlsxhistory" : ".mdhistory")
      try writeExclusive(bytes, to: note, name: name)
      do {
        try write()
      } catch {
        _ = unlinkat(note.fd, name, 0)
        throw error
      }
      try? prune(note, limit: count)
    }
  }

  func move(vault: Vault, paths: [(String, String)], perform: () throws -> Void) throws {
    for (source, destination) in paths {
      try validate(vault: vault, path: source)
      try validate(vault: vault, path: destination)
    }
    guard FileManager.default.fileExists(atPath: directory.path) else { return try perform() }
    try locked(create: false) { root in
      guard let group = try child(root, vault.identifier, create: false) else {
        return try perform()
      }
      var pairs: [(String, String)] = []
      for (source, destination) in paths {
        let old = digest(source.precomposedStringWithCanonicalMapping)
        let new = digest(destination.precomposedStringWithCanonicalMapping)
        guard old != new else { continue }
        var existing = stat()
        if fstatat(group.fd, new, &existing, AT_SYMLINK_NOFOLLOW) == 0 {
          throw VaultError.exists
        }
        guard errno == ENOENT else { throw failure() }
        if fstatat(group.fd, old, &existing, AT_SYMLINK_NOFOLLOW) == 0 {
          guard existing.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR) else {
            throw VaultError.invalidPath
          }
          pairs.append((old, new))
        } else if errno != ENOENT {
          throw failure()
        }
      }
      var moved: [(String, String)] = []
      do {
        for pair in pairs {
          guard renameatx_np(group.fd, pair.0, group.fd, pair.1, UInt32(RENAME_EXCL)) == 0 else {
            throw failure()
          }
          moved.append(pair)
        }
        try perform()
      } catch {
        for pair in moved.reversed() {
          guard renameatx_np(group.fd, pair.1, group.fd, pair.0, UInt32(RENAME_EXCL)) == 0 else {
            throw VaultError.io("Could not restore history after a failed move.")
          }
        }
        throw error
      }
    }
  }

  private func validate(vault: Vault, path: String) throws {
    let root = try canonicalPath(vault.root)
    let location = try canonicalPath(directory)
    guard location != root, !location.hasPrefix(root + "/"), !root.hasPrefix(location + "/"),
      !path.isEmpty, !path.hasPrefix("/"),
      (path as NSString).pathExtension.lowercased() == "md" || path.isWorkbookPath,
      path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy({
        !$0.isEmpty && $0 != "." && $0 != ".." && !$0.hasPrefix(".") && !$0.contains("\\")
      })
    else { throw VaultError.invalidPath }
  }

  private func canonicalPath(_ url: URL) throws -> String {
    var ancestor = url.standardizedFileURL
    var remaining: [String] = []
    while true {
      if let resolved = realpath(ancestor.path, nil) {
        defer { free(resolved) }
        // Foundation can shorten /private/var to /var only when the leaf already exists.
        let base = String(cString: resolved)
        return remaining.reversed().reduce(base) { ($0 as NSString).appendingPathComponent($1) }
      }
      guard errno == ENOENT, ancestor.path != "/" else { throw failure() }
      remaining.append(ancestor.lastPathComponent)
      ancestor.deleteLastPathComponent()
    }
  }

  private func digest(_ value: String) -> String {
    SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  private func isDigest(_ name: String) -> Bool {
    name.utf8.count == 64
      && name.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
  }

  private func revisionDate(_ name: String) -> Date? {
    let pattern =
      #"^[0-9]{20}-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(?:md|xlsx)history$"#
    guard name.range(of: pattern, options: .regularExpression) != nil,
      let micros = Double(name.prefix(20))
    else { return nil }
    return Date(timeIntervalSince1970: micros / 1_000_000)
  }

  private final class Directory {
    let fd: Int32
    init(_ fd: Int32) { self.fd = fd }
    deinit { close(fd) }
  }

  private func locked<T>(create: Bool, _ action: (Directory) throws -> T) throws -> T {
    if create {
      try FileManager.default.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    let descriptor = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    guard descriptor >= 0 else { throw failure() }
    let root = Directory(descriptor)
    let lock = openat(root.fd, ".lock", O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard lock >= 0 else { throw failure() }
    defer { close(lock) }
    var info = stat()
    guard fstat(lock, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
      info.st_nlink == 1
    else { throw VaultError.invalidPath }
    guard flock(lock, LOCK_EX) == 0 else { throw failure() }
    defer { flock(lock, LOCK_UN) }
    return try action(root)
  }

  private func child(_ parent: Directory, _ name: String, create: Bool) throws -> Directory? {
    if create && mkdirat(parent.fd, name, 0o700) != 0 && errno != EEXIST { throw failure() }
    let fd = openat(parent.fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    if fd >= 0 { return Directory(fd) }
    if !create && (errno == ENOENT || errno == ELOOP || errno == ENOTDIR) { return nil }
    throw failure()
  }

  private func names(_ directory: Directory) throws -> [String] {
    let copy = dup(directory.fd)
    guard copy >= 0 else { throw failure() }
    guard let stream = fdopendir(copy) else {
      close(copy)
      throw failure()
    }
    defer { closedir(stream) }
    var result: [String] = []
    errno = 0
    while let item = readdir(stream) {
      let name = withUnsafePointer(to: &item.pointee.d_name) {
        $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
      }
      if name != "." && name != ".." { result.append(name) }
      errno = 0
    }
    if errno != 0 { throw failure() }
    return result
  }

  private func info(_ directory: Directory, name: String) throws -> stat? {
    var info = stat()
    if fstatat(directory.fd, name, &info, AT_SYMLINK_NOFOLLOW) != 0 {
      if errno == ENOENT { return nil }
      throw failure()
    }
    guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), info.st_nlink == 1 else { return nil }
    return info
  }

  private func read(_ directory: Directory, name: String) throws -> Data? {
    let fd = openat(directory.fd, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
    if fd < 0 {
      if errno == ENOENT || errno == ELOOP { return nil }
      throw failure()
    }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { try? handle.close() }
    var info = stat()
    guard fstat(fd, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
      info.st_nlink == 1
    else { throw VaultError.invalidPath }
    return try handle.readToEnd() ?? Data()
  }

  private func readLimit(_ root: Directory) throws -> Int {
    guard let bytes = try read(root, name: "limit") else { return Self.defaultLimit }
    guard let text = String(data: bytes, encoding: .utf8), let count = Int(text),
      Self.limitRange.contains(count)
    else { throw VaultError.io("Invalid history limit.") }
    return count
  }

  private func readInterval(_ root: Directory) throws -> Int {
    guard let bytes = try read(root, name: "interval") else { return Self.defaultInterval }
    // An unknown value must not stop a save, and recording every save loses nothing.
    return String(data: bytes, encoding: .utf8).flatMap(Int.init)
      .flatMap { Self.intervals.contains($0) ? $0 : nil } ?? 0
  }

  private func replace(_ name: String, with number: Int, in root: Directory) throws {
    let temporary = ".\(name)-" + UUID().uuidString
    try writeExclusive(Data(String(number).utf8), to: root, name: temporary)
    defer { _ = unlinkat(root.fd, temporary, 0) }
    guard renameat(root.fd, temporary, root.fd, name) == 0 else { throw failure() }
  }

  private func versions(_ note: Directory) throws -> [(name: String, date: Date, size: Int)] {
    try names(note).compactMap { name in
      guard let date = revisionDate(name), let file = try info(note, name: name) else { return nil }
      return (name, date, Int(file.st_size))
    }.sorted { $0.name > $1.name }
  }

  private func prune(_ note: Directory, limit: Int) throws {
    for item in try versions(note).dropFirst(limit) {
      if unlinkat(note.fd, item.name, 0) != 0 && errno != ENOENT { throw failure() }
    }
  }

  private func writeExclusive(_ bytes: Data, to directory: Directory, name: String) throws {
    let fd = openat(directory.fd, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard fd >= 0 else { throw failure() }
    var complete = false
    defer {
      close(fd)
      if !complete { unlinkat(directory.fd, name, 0) }
    }
    try bytes.withUnsafeBytes { buffer in
      var offset = 0
      while offset < buffer.count {
        let count = Darwin.write(
          fd, buffer.baseAddress!.advanced(by: offset), buffer.count - offset)
        if count < 0 && errno == EINTR { continue }
        guard count > 0 else { throw failure() }
        offset += count
      }
    }
    guard fsync(fd) == 0 else { throw failure() }
    complete = true
  }

  private func failure() -> VaultError {
    errno == EACCES || errno == EPERM ? .permissionDenied : .io(String(cString: strerror(errno)))
  }
}
